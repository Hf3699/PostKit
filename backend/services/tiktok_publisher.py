"""
TikTok publishing via Login Kit OAuth + the Content Posting API (Direct Post, photos).

PostKit posts are images, so they go out as TikTok photo posts. TikTok only downloads
photos from a URL on a domain verified in the TikTok developer portal (PULL_FROM_URL).

Required env vars: TIKTOK_CLIENT_KEY, TIKTOK_CLIENT_SECRET, TIKTOK_REDIRECT_URI,
                   TIKTOK_MEDIA_BASE_URL
Optional env vars: TIKTOK_AUDITED=true once TikTok has approved the app. Until then
                   TikTok only accepts private (SELF_ONLY) posts, so we force that.

TikTok products the app needs: Login Kit (scope user.info.basic) and Content Posting API
(scope video.publish) with Direct Post turned on.
"""
import hashlib
import hmac
import io
import logging
import time
from urllib.parse import urlencode

import requests
from PIL import Image, UnidentifiedImageError

from config import (
    TIKTOK_AUDITED,
    TIKTOK_CLIENT_KEY,
    TIKTOK_CLIENT_SECRET,
    TIKTOK_REDIRECT_URI,
)

logger = logging.getLogger(__name__)

AUTH_URL = "https://www.tiktok.com/v2/auth/authorize/"
API_BASE = "https://open.tiktokapis.com"
TOKEN_URL = f"{API_BASE}/v2/oauth/token/"
USERINFO_URL = f"{API_BASE}/v2/user/info/"
CREATOR_INFO_URL = f"{API_BASE}/v2/post/publish/creator_info/query/"
PHOTO_INIT_URL = f"{API_BASE}/v2/post/publish/content/init/"
STATUS_URL = f"{API_BASE}/v2/post/publish/status/fetch/"

SCOPES = "user.info.basic,video.publish"
REQUIRED_SCOPE = "video.publish"
STATE_MAX_AGE_SECONDS = 15 * 60
MAX_TITLE_CHARS = 90
MAX_DESCRIPTION_CHARS = 4000
PRIVACY_LEVELS = {"PUBLIC_TO_EVERYONE", "MUTUAL_FOLLOW_FRIENDS", "FOLLOWER_OF_CREATOR", "SELF_ONLY"}

RECONNECT_MESSAGE = "TikTok connection expired or is missing permission — reconnect TikTok in Profile"


def is_configured() -> bool:
    return bool(TIKTOK_CLIENT_KEY and TIKTOK_CLIENT_SECRET and TIKTOK_REDIRECT_URI)


def _require_configured() -> None:
    if not is_configured():
        raise ValueError("TikTok is not configured on the server")


# ─── OAuth state (stateless, signed — safe across multiple Cloud Run instances) ───
def _sign(payload: str) -> str:
    return hmac.new(
        TIKTOK_CLIENT_SECRET.encode(), payload.encode(), hashlib.sha256
    ).hexdigest()[:32]


def make_state(user_id: str) -> str:
    """State = <user_id>.<unix_ts>.<signature>. Ties the OAuth round-trip to one user."""
    payload = f"{user_id}.{int(time.time())}"
    return f"{payload}.{_sign(payload)}"


def verify_state(state: str, user_id: str) -> bool:
    try:
        uid, ts, sig = state.rsplit(".", 2)
        age = time.time() - int(ts)
    except (ValueError, AttributeError):
        return False
    if not hmac.compare_digest(sig, _sign(f"{uid}.{ts}")):
        return False
    return uid == str(user_id) and 0 <= age <= STATE_MAX_AGE_SECONDS


def get_oauth_url(state: str) -> str:
    """Authorization URL the user opens in the browser."""
    _require_configured()
    return f"{AUTH_URL}?" + urlencode({
        "client_key": TIKTOK_CLIENT_KEY,
        "scope": SCOPES,
        "response_type": "code",
        "redirect_uri": TIKTOK_REDIRECT_URI,
        "state": state,
    }, safe=",")


# ─── Token handling ───
def _token_request(data: dict, failure: str) -> dict:
    resp = requests.post(
        TOKEN_URL,
        data={"client_key": TIKTOK_CLIENT_KEY, "client_secret": TIKTOK_CLIENT_SECRET, **data},
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        timeout=30,
    )
    try:
        payload = resp.json()
    except ValueError:
        payload = {}
    if not resp.ok or not payload.get("access_token"):
        detail = payload.get("error_description") or payload.get("error") or f"HTTP {resp.status_code}"
        raise ValueError(f"{failure}: {detail}")
    return payload


def exchange_code_for_token(code: str) -> dict:
    """Exchange the OAuth code. Returns access_token (24h), refresh_token (~1 year), open_id, scope."""
    _require_configured()
    return _token_request(
        {"grant_type": "authorization_code", "code": code, "redirect_uri": TIKTOK_REDIRECT_URI},
        "TikTok token exchange failed",
    )


def refresh_access_token(refresh_token: str) -> dict:
    """Get a new access token. TikTok rotates refresh tokens, so callers MUST store the new one."""
    _require_configured()
    if not refresh_token:
        raise ValueError(RECONNECT_MESSAGE)
    try:
        return _token_request(
            {"grant_type": "refresh_token", "refresh_token": refresh_token},
            "TikTok token refresh failed",
        )
    except ValueError as e:
        logger.warning("TikTok refresh failed: %s", e)
        raise ValueError(RECONNECT_MESSAGE)


def has_required_scope(granted: str | None) -> bool:
    return REQUIRED_SCOPE in (granted or "").split(",")


def get_display_name(access_token: str) -> str:
    """Best-effort display name; connecting must not fail just because this lookup does."""
    try:
        resp = requests.get(
            USERINFO_URL,
            params={"fields": "open_id,display_name"},
            headers={"Authorization": f"Bearer {access_token}"},
            timeout=30,
        )
        user = (resp.json().get("data") or {}).get("user") or {}
        return user.get("display_name") or "TikTok account"
    except Exception as e:  # noqa: BLE001
        logger.warning("TikTok user info lookup failed: %s", e)
        return "TikTok account"


# ─── Posting ───
def _api_error(resp: requests.Response) -> tuple[str, str]:
    """Return (code, message) from a Content Posting API response. code == 'ok' means success."""
    try:
        err = resp.json().get("error") or {}
    except ValueError:
        err = {}
    code = err.get("code") or ("ok" if resp.ok else f"http_{resp.status_code}")
    return code, err.get("message") or f"HTTP {resp.status_code}"


def _raise_for_error(code: str, message: str) -> None:
    if code == "ok":
        return
    if code == "unaudited_client_can_only_post_to_private_accounts":
        raise ValueError(
            "TikTok hasn't approved PostKit yet, so it can only post to private TikTok accounts. "
            "Set your TikTok account to private, or wait for approval."
        )
    if "token" in code or "scope" in code:
        raise ValueError(RECONNECT_MESSAGE)
    raise ValueError(f"TikTok error: {message}")


def query_creator_info(access_token: str) -> dict:
    """The creator's allowed privacy levels, whether comments are locked off, etc."""
    resp = requests.post(
        CREATOR_INFO_URL,
        headers={
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json; charset=UTF-8",
        },
        timeout=30,
    )
    code, message = _api_error(resp)
    _raise_for_error(code, message)
    return resp.json().get("data") or {}


def choose_privacy(requested: str | None, options: list[str], audited: bool | None = None,
                   branded: bool = False) -> str:
    """Validate the privacy level the user picked. There is no default: TikTok requires an explicit choice.

    Unaudited apps can only post SELF_ONLY, so that is what gets sent (the caller tells the user).
    Branded content can never be private.
    """
    audited = TIKTOK_AUDITED if audited is None else audited
    if requested not in PRIVACY_LEVELS:
        raise ValueError("Choose who can see this TikTok post")
    if branded and requested == "SELF_ONLY":
        raise ValueError("Branded content visibility cannot be set to private.")
    wanted = requested
    if not audited:
        if branded:
            raise ValueError(
                "Branded content cannot be private, and TikTok must approve PostKit before it can post publicly."
            )
        wanted = "SELF_ONLY"
    if options and wanted not in options:
        allowed = ", ".join(options)
        raise ValueError(f"TikTok doesn't allow '{wanted}' posts for this account (allowed: {allowed})")
    return wanted


def to_jpeg(image_bytes: bytes) -> bytes:
    """TikTok photo posts take JPEG/WebP, not PNG, and cap resolution at 1080x1920 (either way)."""
    try:
        img = Image.open(io.BytesIO(image_bytes))
        img.load()
    except (UnidentifiedImageError, OSError):
        raise ValueError("Could not read the image for TikTok")
    if img.mode in ("RGBA", "LA", "P"):
        img = img.convert("RGBA")
        background = Image.new("RGB", img.size, (255, 255, 255))
        background.paste(img, mask=img.split()[-1])
        img = background
    else:
        img = img.convert("RGB")
    limit = (1920, 1080) if img.width >= img.height else (1080, 1920)
    img.thumbnail(limit, Image.LANCZOS)
    out = io.BytesIO()
    img.save(out, format="JPEG", quality=90, optimize=True)
    return out.getvalue()


def publish_photo(access_token: str, caption: str, image_url: str, privacy_level: str,
                  commercial: bool = False, disable_comment: bool = False, branded: bool = False) -> str:
    """Start a Direct Post photo upload. Returns TikTok's publish_id (processing finishes async)."""
    caption = (caption or "").strip()
    first_line = caption.splitlines()[0].strip() if caption else ""
    post_info = {
        "description": caption[:MAX_DESCRIPTION_CHARS],
        "privacy_level": privacy_level,
        "disable_comment": bool(disable_comment),
        "auto_add_music": True,
        "brand_content_toggle": bool(branded),   # "Branded content" (paid partnership)
        "brand_organic_toggle": bool(commercial),  # "Your brand" (promotional content)
    }
    if first_line:
        post_info["title"] = first_line[:MAX_TITLE_CHARS]

    resp = requests.post(
        PHOTO_INIT_URL,
        headers={
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json; charset=UTF-8",
        },
        json={
            "post_info": post_info,
            "source_info": {
                "source": "PULL_FROM_URL",
                "photo_images": [image_url],
                "photo_cover_index": 1,
            },
            "post_mode": "DIRECT_POST",
            "media_type": "PHOTO",
        },
        timeout=30,
    )
    code, message = _api_error(resp)
    if code != "ok":
        logger.warning("TikTok photo init failed code=%s message=%s", code, message)
    _raise_for_error(code, message)
    publish_id = (resp.json().get("data") or {}).get("publish_id")
    if not publish_id:
        raise ValueError("TikTok did not return a publish ID")
    return str(publish_id)


def fetch_publish_status(access_token: str, publish_id: str) -> dict:
    """Ask TikTok how a post is going: PROCESSING_*, PUBLISH_COMPLETE, FAILED (with fail_reason)."""
    resp = requests.post(
        STATUS_URL,
        headers={
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json; charset=UTF-8",
        },
        json={"publish_id": publish_id},
        timeout=30,
    )
    code, message = _api_error(resp)
    _raise_for_error(code, message)
    data = resp.json().get("data") or {}
    return {"status": data.get("status") or "PROCESSING_DOWNLOAD", "fail_reason": data.get("fail_reason")}

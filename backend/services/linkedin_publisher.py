"""
LinkedIn publishing (member profile) via OAuth 2.0 + the versioned Posts API.

Posts to the connected member's personal profile. Company Page posting needs
LinkedIn's Community Management API approval (w_organization_social) and is not
handled here.

Required env vars: LINKEDIN_CLIENT_ID, LINKEDIN_CLIENT_SECRET, LINKEDIN_REDIRECT_URI
Optional env vars: LINKEDIN_API_VERSION (YYYYMM)

LinkedIn products the app needs: "Sign In with LinkedIn using OpenID Connect"
(scopes openid, profile) and "Share on LinkedIn" (scope w_member_social).
"""
import hashlib
import hmac
import logging
import re
import time
from urllib.parse import urlencode

import requests

from config import (
    LINKEDIN_API_VERSION,
    LINKEDIN_CLIENT_ID,
    LINKEDIN_CLIENT_SECRET,
    LINKEDIN_REDIRECT_URI,
)

logger = logging.getLogger(__name__)

AUTH_URL = "https://www.linkedin.com/oauth/v2/authorization"
TOKEN_URL = "https://www.linkedin.com/oauth/v2/accessToken"
USERINFO_URL = "https://api.linkedin.com/v2/userinfo"
REST_BASE = "https://api.linkedin.com/rest"

SCOPES = "openid profile w_member_social"
MAX_COMMENTARY_CHARS = 3000
STATE_MAX_AGE_SECONDS = 15 * 60

# Characters with meaning in LinkedIn's "little text" commentary format. Left
# unescaped, e.g. "(" can truncate a post. "#" is intentionally NOT escaped so
# hashtags keep working.
_RESERVED = re.compile(r"([\\|{}@\[\]()<>*_~])")


def is_configured() -> bool:
    return bool(LINKEDIN_CLIENT_ID and LINKEDIN_CLIENT_SECRET and LINKEDIN_REDIRECT_URI)


def _require_configured() -> None:
    if not is_configured():
        raise ValueError("LinkedIn is not configured on the server")


# ─── OAuth state (stateless, signed — safe across multiple Cloud Run instances) ───
def _sign(payload: str) -> str:
    return hmac.new(
        LINKEDIN_CLIENT_SECRET.encode(), payload.encode(), hashlib.sha256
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
        "response_type": "code",
        "client_id": LINKEDIN_CLIENT_ID,
        "redirect_uri": LINKEDIN_REDIRECT_URI,
        "state": state,
        "scope": SCOPES,
    })


def _error_message(response: requests.Response) -> str:
    try:
        payload = response.json()
    except ValueError:
        return f"HTTP {response.status_code}"
    return str(
        payload.get("error_description")
        or payload.get("message")
        or payload.get("error")
        or f"HTTP {response.status_code}"
    )


def exchange_code_for_token(code: str) -> dict:
    """Exchange the OAuth code for an access token (60-day lifetime, no refresh for standard apps)."""
    _require_configured()
    resp = requests.post(
        TOKEN_URL,
        data={
            "grant_type": "authorization_code",
            "code": code,
            "client_id": LINKEDIN_CLIENT_ID,
            "client_secret": LINKEDIN_CLIENT_SECRET,
            "redirect_uri": LINKEDIN_REDIRECT_URI,
        },
        headers={"Content-Type": "application/x-www-form-urlencoded"},
        timeout=30,
    )
    if not resp.ok:
        raise ValueError(f"LinkedIn token exchange failed: {_error_message(resp)}")
    payload = resp.json()
    if not payload.get("access_token"):
        raise ValueError("LinkedIn did not return an access token")
    return payload


def get_me(access_token: str) -> dict:
    """Return {'id': <member id>, 'name': <display name>} from the OpenID userinfo endpoint."""
    resp = requests.get(
        USERINFO_URL,
        headers={"Authorization": f"Bearer {access_token}"},
        timeout=30,
    )
    if not resp.ok:
        raise ValueError(f"LinkedIn profile lookup failed: {_error_message(resp)}")
    info = resp.json()
    if not info.get("sub"):
        raise ValueError("LinkedIn did not return a member id")
    name = info.get("name") or " ".join(
        p for p in (info.get("given_name"), info.get("family_name")) if p
    )
    return {"id": info["sub"], "name": name or "LinkedIn member"}


# ─── Publishing ───
def _headers(access_token: str) -> dict:
    return {
        "Authorization": f"Bearer {access_token}",
        "LinkedIn-Version": LINKEDIN_API_VERSION,
        "X-Restli-Protocol-Version": "2.0.0",
        "Content-Type": "application/json",
    }


def escape_commentary(text: str) -> str:
    """Backslash-escape reserved characters so captions post exactly as written."""
    return _RESERVED.sub(r"\\\1", text)


def _upload_image(access_token: str, author_urn: str, image_bytes: bytes) -> str:
    """Register an image upload, send the bytes, and return the image URN."""
    init = requests.post(
        f"{REST_BASE}/images?action=initializeUpload",
        headers=_headers(access_token),
        json={"initializeUploadRequest": {"owner": author_urn}},
        timeout=30,
    )
    if not init.ok:
        raise ValueError(f"LinkedIn image init failed: {_error_message(init)}")
    value = init.json().get("value", {})
    upload_url, image_urn = value.get("uploadUrl"), value.get("image")
    if not upload_url or not image_urn:
        raise ValueError("LinkedIn did not return an image upload URL")

    put = requests.put(
        upload_url,
        data=image_bytes,
        headers={"Authorization": f"Bearer {access_token}"},
        timeout=60,
    )
    if not put.ok:
        raise ValueError(f"LinkedIn image upload failed: HTTP {put.status_code}")
    return image_urn


def publish_post(access_token: str, member_id: str, caption: str,
                 image_bytes: bytes | None = None) -> str:
    """Publish a text or single-image post to the member's profile. Returns the post URN."""
    caption = (caption or "").strip()[:MAX_COMMENTARY_CHARS]
    if not caption:
        raise ValueError("LinkedIn posts need a caption")

    author_urn = f"urn:li:person:{member_id}"
    body = {
        "author": author_urn,
        "commentary": escape_commentary(caption),
        "visibility": "PUBLIC",
        "distribution": {
            "feedDistribution": "MAIN_FEED",
            "targetEntities": [],
            "thirdPartyDistributionChannels": [],
        },
        "lifecycleState": "PUBLISHED",
        "isReshareDisabledByAuthor": False,
    }
    if image_bytes:
        body["content"] = {
            "media": {"id": _upload_image(access_token, author_urn, image_bytes)}
        }

    resp = requests.post(
        f"{REST_BASE}/posts", headers=_headers(access_token), json=body, timeout=30
    )
    if resp.status_code == 401:
        raise ValueError("LinkedIn connection expired — reconnect it in Profile")
    if resp.status_code != 201:
        logger.warning("LinkedIn post failed status=%s body=%s", resp.status_code, resp.text[:500])
        raise ValueError(f"LinkedIn error: {_error_message(resp)}")
    post_urn = resp.headers.get("x-restli-id")
    if not post_urn:
        raise ValueError("LinkedIn did not return the post ID")
    return post_urn

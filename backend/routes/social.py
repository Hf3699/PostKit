"""Social account connection routes — Meta (Facebook/Instagram), X (Twitter), LinkedIn and TikTok."""
import html
import secrets
from urllib.parse import urlencode
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from config import TIKTOK_AUDITED
from database import get_db
from services import meta_publisher, twitter_publisher, linkedin_publisher, tiktok_publisher

router = APIRouter(prefix="/api/social", tags=["Social"])


class ConnectMetaRequest(BaseModel):
    code: str
    state: str = ""


class SelectedMetaAccount(BaseModel):
    platform: str
    account_name: str
    platform_user_id: str
    access_token: str
    metrics_access_token: str | None = None


class SaveSelectedMetaRequest(BaseModel):
    accounts: list[SelectedMetaAccount]


class ConnectTwitterRequest(BaseModel):
    code: str
    state: str


class ConnectLinkedInRequest(BaseModel):
    code: str
    state: str


class ConnectTikTokRequest(BaseModel):
    code: str
    state: str


# ─── Meta (Facebook/Instagram) ────────────────────────────
@router.get("/meta/auth-url")
def meta_auth_url(user: dict = Depends(get_current_user)):
    """Get Meta OAuth URL to start Facebook/Instagram connection."""
    state = f"{user['id']}_{secrets.token_urlsafe(16)}"
    return {"url": meta_publisher.get_oauth_url(state), "state": state}


@router.get("/meta/callback", response_class=HTMLResponse)
def meta_callback(code: str = "", state: str = "", error: str = ""):
    """OAuth redirect target from Meta — forwards code/state back to the mobile app."""
    params = urlencode({"provider": "meta", "code": code, "state": state, "error": error})
    deep_link = f"com.socialmarketing.app://social-callback?{params}"
    return HTMLResponse(f"""<!doctype html>
<html>
  <head><meta charset="utf-8"><title>Returning to PostKit…</title></head>
  <body style="background:#131314;color:#E3E3E3;font-family:sans-serif;text-align:center;padding:48px;">
    <h2>Connecting your account…</h2>
    <p>Tap below to return to PostKit and finish connecting your account.</p>
    <a href="{deep_link}" style="display:inline-block;margin-top:16px;padding:12px 24px;background:#6C8EEF;color:#0A1429;border-radius:12px;text-decoration:none;font-weight:700;">Return to PostKit</a>
    <script>
      history.replaceState(null, "", window.location.pathname);
      window.location.replace({deep_link!r});
    </script>
  </body>
</html>""", headers={"Cache-Control": "no-store", "Referrer-Policy": "no-referrer"})


@router.post("/meta/pages")
def fetch_meta_pages(
    data: ConnectMetaRequest,
    user: dict = Depends(get_current_user),
):
    """Exchange Meta OAuth code and return available Facebook Pages & linked Instagram accounts for selection."""
    try:
        short_token = meta_publisher.exchange_code_for_token(data.code)
        long_token = meta_publisher.get_long_lived_token(short_token)
        pages = meta_publisher.list_pages(long_token)
    except Exception as e:
        raise HTTPException(400, f"Meta connection failed: {e}")

    available = []
    for page in pages:
        available.append({
            "platform": "facebook",
            "account_name": page["name"],
            "platform_user_id": page["id"],
            "access_token": page["access_token"],
        })
        ig_id = meta_publisher.get_linked_instagram_id(page["id"], page["access_token"])
        if ig_id:
            available.append({
                "platform": "instagram",
                "account_name": f"{page['name']} (IG)",
                "platform_user_id": ig_id,
                "access_token": page["access_token"],
                "metrics_access_token": long_token,
            })

    return {"pages": available}


@router.post("/meta/save-selected")
def save_selected_meta(
    data: SaveSelectedMetaRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Save only the Facebook/Instagram accounts the user ticked."""
    saved = []
    for acc in data.accounts:
        db.execute(
            text("""
                INSERT INTO social_accounts (user_id, platform, account_name, platform_user_id, access_token, metrics_access_token, status)
                VALUES (:uid, :platform, :name, :pid, :token, :metrics_token, 'connected')
                ON CONFLICT (user_id, platform, platform_user_id)
                DO UPDATE SET access_token = :token, metrics_access_token = :metrics_token, account_name = :name, status = 'connected'
            """),
            {
                "uid": user["id"],
                "platform": acc.platform,
                "name": acc.account_name,
                "pid": acc.platform_user_id,
                "token": acc.access_token,
                "metrics_token": acc.metrics_access_token,
            },
        )
        saved.append({"platform": acc.platform, "name": acc.account_name})
    db.commit()
    return {"connected": saved}


@router.post("/meta/connect")
def connect_meta(
    data: ConnectMetaRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Backwards-compatible: exchange Meta OAuth code and save all pages."""
    pages_resp = fetch_meta_pages(data, user)
    items = [SelectedMetaAccount(**p) for p in pages_resp["pages"]]
    return save_selected_meta(SaveSelectedMetaRequest(accounts=items), user, db)


# ─── X (Twitter) ──────────────────────────────────────────
@router.get("/twitter/auth-url")
def twitter_auth_url(user: dict = Depends(get_current_user)):
    """Get X OAuth URL to start Twitter connection."""
    state = f"{user['id']}_{secrets.token_urlsafe(16)}"
    return {"url": twitter_publisher.get_oauth_url(state), "state": state}


@router.post("/twitter/connect")
def connect_twitter(
    data: ConnectTwitterRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Exchange X OAuth code and save the connected account."""
    try:
        tokens = twitter_publisher.exchange_code_for_token(data.code, data.state)
        me = twitter_publisher.get_me(tokens["access_token"])
    except Exception as e:
        raise HTTPException(400, f"Twitter connection failed: {e}")

    db.execute(
        text("""
            INSERT INTO social_accounts (user_id, platform, account_name, platform_user_id, access_token, refresh_token, status)
            VALUES (:uid, 'twitter', :name, :pid, :token, :refresh, 'connected')
            ON CONFLICT (user_id, platform, platform_user_id)
            DO UPDATE SET access_token = :token, refresh_token = :refresh, account_name = :name, status = 'connected'
        """),
        {
            "uid": user["id"], "name": f"@{me['username']}", "pid": me["id"],
            "token": tokens["access_token"], "refresh": tokens.get("refresh_token", ""),
        },
    )
    db.commit()
    return {"platform": "twitter", "name": f"@{me['username']}"}


# ─── LinkedIn ─────────────────────────────────────────────
@router.get("/linkedin/auth-url")
def linkedin_auth_url(user: dict = Depends(get_current_user)):
    """Get LinkedIn OAuth URL to start connecting a personal profile."""
    if not linkedin_publisher.is_configured():
        raise HTTPException(503, "LinkedIn is not configured on the server yet")
    state = linkedin_publisher.make_state(user["id"])
    return {"url": linkedin_publisher.get_oauth_url(state), "state": state}


def _oauth_return_page(provider: str, code: str, state: str, error: str) -> HTMLResponse:
    """Page an OAuth provider redirects to; hands code/state back to the mobile app via deep link."""
    params = urlencode({"provider": provider, "code": code, "state": state, "error": error})
    deep_link = f"com.socialmarketing.app://social-callback?{params}"
    safe_link = html.escape(deep_link, quote=True)
    return HTMLResponse(f"""<!doctype html>
<html>
  <head><meta charset="utf-8"><title>Returning to PostKit…</title></head>
  <body style="background:#131314;color:#E3E3E3;font-family:sans-serif;text-align:center;padding:48px;">
    <h2>Connecting your account…</h2>
    <p>Tap below to return to PostKit and finish connecting your account.</p>
    <a href="{safe_link}" style="display:inline-block;margin-top:16px;padding:12px 24px;background:#6C8EEF;color:#0A1429;border-radius:12px;text-decoration:none;font-weight:700;">Return to PostKit</a>
    <script>
      history.replaceState(null, "", window.location.pathname);
      window.location.replace({deep_link!r});
    </script>
  </body>
</html>""", headers={"Cache-Control": "no-store", "Referrer-Policy": "no-referrer"})


@router.get("/linkedin/callback", response_class=HTMLResponse)
def linkedin_callback(code: str = "", state: str = "", error: str = "", error_description: str = ""):
    """OAuth redirect target from LinkedIn — forwards code/state back to the mobile app."""
    return _oauth_return_page("linkedin", code, state, error_description or error)


@router.post("/linkedin/connect")
def connect_linkedin(
    data: ConnectLinkedInRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Exchange LinkedIn OAuth code and save the connected profile."""
    if not linkedin_publisher.verify_state(data.state, user["id"]):
        raise HTTPException(400, "LinkedIn connection failed: invalid or expired state, please try again")
    try:
        tokens = linkedin_publisher.exchange_code_for_token(data.code)
        me = linkedin_publisher.get_me(tokens["access_token"])
    except Exception as e:
        raise HTTPException(400, f"LinkedIn connection failed: {e}")

    # LinkedIn access tokens last ~60 days; standard apps get no refresh token.
    expires_in = int(tokens.get("expires_in") or 5184000)
    db.execute(
        text("""
            INSERT INTO social_accounts (user_id, platform, account_name, platform_user_id, access_token, refresh_token, token_expires_at, status)
            VALUES (:uid, 'linkedin', :name, :pid, :token, :refresh, NOW() + :expires * INTERVAL '1 second', 'connected')
            ON CONFLICT (user_id, platform, platform_user_id)
            DO UPDATE SET access_token = :token, refresh_token = :refresh, token_expires_at = NOW() + :expires * INTERVAL '1 second',
                          account_name = :name, status = 'connected'
        """),
        {
            "uid": user["id"], "name": me["name"], "pid": me["id"],
            "token": tokens["access_token"], "refresh": tokens.get("refresh_token", ""),
            "expires": expires_in,
        },
    )
    db.commit()
    return {"platform": "linkedin", "name": me["name"]}


# ─── TikTok ───────────────────────────────────────────────
@router.get("/tiktok/auth-url")
def tiktok_auth_url(user: dict = Depends(get_current_user)):
    """Get TikTok OAuth URL to start connecting a TikTok account."""
    if not tiktok_publisher.is_configured():
        raise HTTPException(503, "TikTok is not configured on the server yet")
    state = tiktok_publisher.make_state(user["id"])
    return {"url": tiktok_publisher.get_oauth_url(state), "state": state}


@router.get("/tiktok/callback", response_class=HTMLResponse)
def tiktok_callback(code: str = "", state: str = "", error: str = "", error_description: str = ""):
    """OAuth redirect target from TikTok — forwards code/state back to the mobile app."""
    return _oauth_return_page("tiktok", code, state, error_description or error)


@router.post("/tiktok/connect")
def connect_tiktok(
    data: ConnectTikTokRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Exchange TikTok OAuth code and save the connected account."""
    if not tiktok_publisher.verify_state(data.state, user["id"]):
        raise HTTPException(400, "TikTok connection failed: invalid or expired state, please try again")
    try:
        tokens = tiktok_publisher.exchange_code_for_token(data.code)
    except Exception as e:
        raise HTTPException(400, f"TikTok connection failed: {e}")
    if not tiktok_publisher.has_required_scope(tokens.get("scope")):
        raise HTTPException(
            400, "TikTok connection failed: posting permission was not granted. Please try again and allow it."
        )
    open_id = tokens.get("open_id")
    if not open_id:
        raise HTTPException(400, "TikTok connection failed: TikTok did not return an account id")
    name = tiktok_publisher.get_display_name(tokens["access_token"])

    # access token ~24h (renewed automatically at publish time); refresh token ~1 year.
    # token_expires_at tracks the refresh token, so Profile only shows "Expired" when a reconnect is needed.
    db.execute(
        text("""
            INSERT INTO social_accounts (user_id, platform, account_name, platform_user_id, access_token, refresh_token,
                                         token_expires_at, access_token_expires_at, status)
            VALUES (:uid, 'tiktok', :name, :pid, :token, :refresh,
                    NOW() + :refresh_exp * INTERVAL '1 second', NOW() + :access_exp * INTERVAL '1 second', 'connected')
            ON CONFLICT (user_id, platform, platform_user_id)
            DO UPDATE SET access_token = :token, refresh_token = :refresh,
                          token_expires_at = NOW() + :refresh_exp * INTERVAL '1 second',
                          access_token_expires_at = NOW() + :access_exp * INTERVAL '1 second',
                          account_name = :name, status = 'connected'
        """),
        {
            "uid": user["id"], "name": name, "pid": open_id,
            "token": tokens["access_token"], "refresh": tokens.get("refresh_token", ""),
            "refresh_exp": int(tokens.get("refresh_expires_in") or 31536000),
            "access_exp": int(tokens.get("expires_in") or 86400),
        },
    )
    db.commit()
    return {"platform": "tiktok", "name": name}


def _tiktok_account(db: Session, user: dict, account_id: int):
    row = db.execute(
        text("""
            SELECT id, account_name, access_token, refresh_token, access_token_expires_at
            FROM social_accounts
            WHERE id = :id AND user_id = :uid AND platform = 'tiktok' AND status = 'connected'
        """),
        {"id": account_id, "uid": user["id"]},
    ).mappings().first()
    if not row:
        raise HTTPException(404, "TikTok account not found")
    return row


@router.get("/tiktok/creator-info")
def tiktok_creator_info(
    account_id: int,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """What the TikTok composer needs: the creator's nickname, allowed privacy levels and locked-off interactions."""
    from routes.publish import _fresh_tiktok_token  # local import: publish already imports this module's services

    account = _tiktok_account(db, user, account_id)
    try:
        token = _fresh_tiktok_token(db, account)
        info = tiktok_publisher.query_creator_info(token)
    except Exception as e:
        raise HTTPException(400, str(e))
    return {
        "nickname": info.get("creator_nickname") or account["account_name"],
        "username": info.get("creator_username"),
        "privacy_level_options": info.get("privacy_level_options") or [],
        "comment_disabled": bool(info.get("comment_disabled")),
        "duet_disabled": bool(info.get("duet_disabled")),
        "stitch_disabled": bool(info.get("stitch_disabled")),
        "audited": TIKTOK_AUDITED,
    }


@router.get("/tiktok/status")
def tiktok_publish_status(
    account_id: int,
    publish_id: str,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Processing status of a TikTok post, so the app can show it finishing."""
    from routes.publish import _fresh_tiktok_token

    account = _tiktok_account(db, user, account_id)
    try:
        token = _fresh_tiktok_token(db, account)
        return tiktok_publisher.fetch_publish_status(token, publish_id)
    except Exception as e:
        raise HTTPException(400, str(e))


# ─── Common ───────────────────────────────────────────────
@router.get("/accounts")
def list_accounts(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """List all connected social accounts."""
    rows = db.execute(
        text("""
            SELECT id, platform, account_name, status, connected_at,
                   (token_expires_at IS NOT NULL AND token_expires_at < NOW()) AS is_expired
            FROM social_accounts
            WHERE user_id = :uid AND status = 'connected'
        """),
        {"uid": user["id"]},
    ).mappings().all()
    return [dict(r) for r in rows]


@router.delete("/accounts/{account_id}")
def disconnect_account(
    account_id: int,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Disconnect a social account."""
    result = db.execute(
        text("UPDATE social_accounts SET status = 'disconnected' WHERE id = :id AND user_id = :uid"),
        {"id": account_id, "uid": user["id"]},
    )
    if result.rowcount == 0:
        raise HTTPException(404, "Account not found")
    db.commit()
    return {"message": "Disconnected"}

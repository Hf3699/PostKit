"""Publish posts to connected social accounts — 1-click multi-platform posting with image upload."""
import base64
import json
import uuid
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user, supabase
from database import get_db
from config import TIKTOK_AUDITED, TIKTOK_MEDIA_BASE_URL
from services import meta_publisher, twitter_publisher, linkedin_publisher, tiktok_publisher

router = APIRouter(prefix="/api/publish", tags=["Publish"])

STORAGE_BUCKET = "post-images"


class PublishRequest(BaseModel):
    caption: str = ""
    account_ids: list[int]
    post_id: int | None = None
    image_url: str | None = None
    image_base64: str | None = None
    platform_settings: dict = {}  # e.g. {"tiktok_privacy": "SELF_ONLY", "tiktok_commercial": false}


def _store_tiktok_image(jpeg_bytes: bytes) -> str:
    """Save the JPEG and return the URL on the TikTok-verified domain that TikTok will pull it from."""
    if not TIKTOK_MEDIA_BASE_URL:
        raise ValueError("TikTok image domain is not configured on the server")
    if not supabase:
        raise ValueError("Supabase Storage is not configured")
    try:
        buckets = supabase.storage.list_buckets()
        if not any(getattr(b, "name", None) == STORAGE_BUCKET for b in buckets):
            supabase.storage.create_bucket(STORAGE_BUCKET, options={"public": True})
    except Exception:
        pass  # bucket may already exist
    name = uuid.uuid4().hex
    supabase.storage.from_(STORAGE_BUCKET).upload(
        f"tiktok/{name}.jpg", jpeg_bytes, {"content-type": "image/jpeg", "upsert": "true"},
    )
    return f"{TIKTOK_MEDIA_BASE_URL}/api/media/tiktok/{name}.jpg"


def _fresh_tiktok_token(db: Session, account) -> str:
    """TikTok access tokens last 24h. Renew when (nearly) expired and save the rotated refresh token
    straight away — the old one stops working immediately, so it must not be lost to a later rollback."""
    expires_at = account["access_token_expires_at"]
    if expires_at is not None and expires_at.tzinfo is None:
        expires_at = expires_at.replace(tzinfo=timezone.utc)
    if expires_at is not None and expires_at > datetime.now(timezone.utc) + timedelta(minutes=5):
        return account["access_token"]

    tokens = tiktok_publisher.refresh_access_token(account["refresh_token"])
    now = datetime.now(timezone.utc)
    db.execute(
        text("""
            UPDATE social_accounts
            SET access_token = :token, refresh_token = :refresh,
                access_token_expires_at = :access_exp, token_expires_at = :refresh_exp
            WHERE id = :id
        """),
        {
            "token": tokens["access_token"],
            "refresh": tokens.get("refresh_token") or account["refresh_token"],
            "access_exp": now + timedelta(seconds=int(tokens.get("expires_in") or 86400)),
            "refresh_exp": now + timedelta(seconds=int(tokens.get("refresh_expires_in") or 31536000)),
            "id": account["id"],
        },
    )
    db.commit()
    return tokens["access_token"]


def _upload_public_image(image_bytes: bytes, user_id: str) -> str:
    """Upload image bytes to Supabase Storage public bucket and return a public HTTPS URL."""
    if not supabase:
        raise ValueError("Supabase Storage is not configured")

    try:
        buckets = supabase.storage.list_buckets()
        if not any(getattr(b, "name", None) == STORAGE_BUCKET for b in buckets):
            supabase.storage.create_bucket(STORAGE_BUCKET, options={"public": True})
    except Exception:
        pass  # bucket may already exist

    path = f"{user_id}/{uuid.uuid4().hex}.png"
    supabase.storage.from_(STORAGE_BUCKET).upload(
        path,
        image_bytes,
        {"content-type": "image/png", "upsert": "true"},
    )
    return supabase.storage.from_(STORAGE_BUCKET).get_public_url(path)


@router.post("/")
def publish_post(
    data: PublishRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Publish a post (text and/or image) to selected social accounts."""
    if not data.account_ids:
        raise HTTPException(400, "Select at least one account")
    if not data.caption.strip() and not data.image_base64 and not data.image_url:
        raise HTTPException(400, "Caption or image is required")

    image_bytes: bytes | None = None
    if data.image_base64:
        try:
            image_bytes = base64.b64decode(data.image_base64)
        except Exception:
            raise HTTPException(400, "Invalid image data")

    placeholders = ", ".join(f":id_{i}" for i in range(len(data.account_ids)))
    params = {"uid": user["id"]}
    params.update({f"id_{i}": aid for i, aid in enumerate(data.account_ids)})

    accounts = db.execute(
        text(f"""
            SELECT id, platform, account_name, platform_user_id, access_token, refresh_token,
                   token_expires_at, access_token_expires_at
            FROM social_accounts
            WHERE user_id = :uid AND status = 'connected' AND id IN ({placeholders})
        """),
        params,
    ).mappings().all()

    if not accounts:
        raise HTTPException(404, "No connected accounts found")

    public_image_url = data.image_url
    results = []

    for account in accounts:
        try:
            platform = account["platform"]
            token = account["access_token"]
            pid = account["platform_user_id"]

            if platform == "facebook":
                post_id = meta_publisher.publish_to_page(
                    pid, token, data.caption, image_bytes=image_bytes,
                )
                results.append({
                    "platform": "facebook", "account": account["account_name"], "account_id": account["id"],
                    "status": "posted", "post_id": post_id,
                })

            elif platform == "instagram":
                if not public_image_url and image_bytes:
                    public_image_url = _upload_public_image(image_bytes, user["id"])
                if not public_image_url:
                    results.append({
                        "platform": "instagram", "account": account["account_name"],
                        "status": "failed", "error": "Instagram requires an image",
                    })
                    continue
                post_id = meta_publisher.publish_to_instagram(
                    pid, token, data.caption, public_image_url,
                )
                results.append({
                    "platform": "instagram", "account": account["account_name"], "account_id": account["id"],
                    "status": "posted", "post_id": post_id,
                })

            elif platform == "twitter":
                trimmed = data.caption[:280]
                post_id = twitter_publisher.post_tweet(token, trimmed)
                results.append({
                    "platform": "twitter", "account": account["account_name"], "account_id": account["id"],
                    "status": "posted", "post_id": post_id,
                })

            elif platform == "linkedin":
                expires_at = account["token_expires_at"]
                if expires_at is not None:
                    if expires_at.tzinfo is None:
                        expires_at = expires_at.replace(tzinfo=timezone.utc)
                    if expires_at <= datetime.now(timezone.utc):
                        raise ValueError("LinkedIn connection expired — reconnect it in Profile")
                post_id = linkedin_publisher.publish_post(
                    token, pid, data.caption, image_bytes=image_bytes,
                )
                results.append({
                    "platform": "linkedin", "account": account["account_name"], "account_id": account["id"],
                    "status": "posted", "post_id": post_id,
                })

            elif platform == "tiktok":
                if not image_bytes:
                    raise ValueError("TikTok photo posts need an image")
                settings = data.platform_settings or {}
                # TikTok requires the user to have seen the settings screen and agreed before we send anything.
                if settings.get("tiktok_consent") is not True:
                    raise ValueError("Confirm the TikTok settings and consent on the TikTok screen before posting")
                disclosure = bool(settings.get("tiktok_commercial"))
                your_brand = disclosure and bool(settings.get("tiktok_your_brand"))
                branded = disclosure and bool(settings.get("tiktok_branded"))
                if disclosure and not (your_brand or branded):
                    raise ValueError("You need to indicate if your content promotes yourself, a third party, or both.")
                token = _fresh_tiktok_token(db, account)
                creator = tiktok_publisher.query_creator_info(token)
                privacy = tiktok_publisher.choose_privacy(
                    settings.get("tiktok_privacy"), creator.get("privacy_level_options") or [], branded=branded,
                )
                image_url = _store_tiktok_image(tiktok_publisher.to_jpeg(image_bytes))
                publish_id = tiktok_publisher.publish_photo(
                    token, data.caption, image_url, privacy,
                    commercial=your_brand, branded=branded,
                    # comments are off unless the user turned them on and the creator allows them
                    disable_comment=bool(creator.get("comment_disabled")) or settings.get("tiktok_comment") is not True,
                )
                message = "Sent to TikTok. It may take a few minutes to process and appear on your profile."
                if privacy == "SELF_ONLY":
                    message = "Sent to TikTok as a private post (only you can see it). It may take a few minutes to appear."
                    if not TIKTOK_AUDITED:
                        message += " TikTok must approve PostKit before it can post publicly."
                results.append({
                    "platform": "tiktok", "account": account["account_name"], "account_id": account["id"],
                    "status": "posted", "post_id": publish_id, "message": message,
                })

        except Exception as e:
            results.append({
                "platform": account["platform"], "account": account["account_name"],
                "status": "failed", "error": str(e),
            })

    for r in results:
        db.execute(
            text("""
                INSERT INTO publish_log (user_id, platform, account_name, caption, status, external_post_id, error_message)
                VALUES (:uid, :platform, :account, :caption, :status, :post_id, :error)
            """),
            {
                "uid": user["id"], "platform": r["platform"], "account": r.get("account", ""),
                "caption": data.caption[:500], "status": r["status"],
                "post_id": r.get("post_id"), "error": r.get("error"),
            },
        )

    posted = sum(r["status"] == "posted" for r in results)
    status = "published" if posted == len(results) else "partial" if posted else "failed"
    result = db.execute(
        text("""
            UPDATE posts
            SET status = :status,
                published_at = CASE WHEN :posted > 0 THEN NOW() ELSE published_at END,
                caption = :caption,
                target_accounts = CAST(:accounts AS JSONB),
                publish_results = CAST(:results AS JSONB),
                image_base64 = COALESCE(:image_base64, image_base64),
                image_url = COALESCE(:image_url, image_url)
            -- shortcut: caption matching can collide, pass post_id to remove ambiguity.
            WHERE id = COALESCE(
                :post_id,
                (SELECT id FROM posts
                 WHERE user_id = :uid AND status = 'draft'
                   AND :caption <> '' AND caption = :caption
                 ORDER BY created_at DESC LIMIT 1)
            ) AND user_id = :uid
        """),
        {
            "status": status,
            "posted": posted,
            "caption": data.caption,
            "accounts": json.dumps(data.account_ids),
            "results": json.dumps(results),
            "image_base64": data.image_base64,
            "image_url": data.image_url,
            "post_id": data.post_id,
            "uid": user["id"],
        },
    )
    if result.rowcount == 0 and data.post_id is not None:
        db.rollback()
        raise HTTPException(404, "Post not found")
    if result.rowcount == 0:
        db.execute(
            text("""
                INSERT INTO posts (
                    user_id, kind, title, caption, image_base64, image_url,
                    target_accounts, publish_results, status, published_at
                ) VALUES (
                    :uid, :kind, :title, :caption, :image_base64, :image_url,
                    CAST(:accounts AS JSONB), CAST(:results AS JSONB), :status,
                    CASE WHEN :posted > 0 THEN NOW() ELSE NULL END
                )
            """),
            {
                "uid": user["id"],
                "kind": "image" if data.image_base64 or data.image_url else "text",
                "title": data.caption[:80] or "Published post",
                "caption": data.caption,
                "image_base64": data.image_base64,
                "image_url": data.image_url,
                "accounts": json.dumps(data.account_ids),
                "results": json.dumps(results),
                "status": status,
                "posted": posted,
            },
        )
    db.commit()
    return {"results": results}


@router.get("/history")
def publish_history(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Get publishing history for the current user."""
    rows = db.execute(
        text("SELECT * FROM publish_log WHERE user_id = :uid ORDER BY published_at DESC LIMIT 50"),
        {"uid": user["id"]},
    ).mappings().all()
    return [dict(r) for r in rows]

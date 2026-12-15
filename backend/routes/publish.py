"""Publish posts to connected social accounts — 1-click multi-platform posting with image upload."""
import base64
import json
import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user, supabase
from database import get_db
from services import meta_publisher, twitter_publisher, linkedin_publisher

router = APIRouter(prefix="/api/publish", tags=["Publish"])

STORAGE_BUCKET = "post-images"


class PublishRequest(BaseModel):
    caption: str = ""
    account_ids: list[int]
    post_id: int | None = None
    image_url: str | None = None
    image_base64: str | None = None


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
            SELECT id, platform, account_name, platform_user_id, access_token, refresh_token, token_expires_at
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

"""Posts routes — list (Scheduled / Published / Drafts) with likes & latest comments, create, schedule, delete."""
import json
import logging
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db

router = APIRouter(prefix="/api/posts", tags=["Posts"])
logger = logging.getLogger(__name__)


class PostCreateRequest(BaseModel):
    brief: str = ""
    kind: Literal["image", "text", "caption_only"] = "text"
    template: str = "news"
    title: str = ""
    caption: str = ""


class ScheduleRequest(BaseModel):
    scheduled_at: str
    caption: str | None = None
    account_ids: list[int] = []
    platform_settings: dict = {}


def _attach_comments_and_likes(db: Session, user_id: str, rows: list[dict]) -> list[dict]:
    if not rows:
        return []
    accounts = db.execute(text("""
        SELECT id, platform, account_name, access_token, metrics_access_token
        FROM social_accounts WHERE user_id = :uid AND status = 'connected'
    """), {"uid": user_id}).mappings().all()
    accounts_by_id = {int(a["id"]): a for a in accounts}
    post_ids = [r["id"] for r in rows]
    placeholders = ", ".join(f":pid_{i}" for i in range(len(post_ids)))
    params = {"uid": user_id}
    params.update({f"pid_{i}": pid for i, pid in enumerate(post_ids)})

    comment_rows = db.execute(
        text(f"""
            SELECT id, post_id, platform, author_name, author_handle, message, received_at
            FROM inbox_comments
            WHERE user_id = :uid AND post_id IN ({placeholders})
            ORDER BY received_at DESC
        """),
        params,
    ).mappings().all()

    comments_by_post: dict[int, list[dict]] = {}
    for c in comment_rows:
        pid = c["post_id"]
        bucket = comments_by_post.setdefault(pid, [])
        if len(bucket) < 3:
            bucket.append({
                "id": c["id"],
                "platform": c["platform"],
                "author": c["author_name"] or c["author_handle"] or "User",
                "text": c["message"],
                "created_at": c["received_at"].isoformat() if c["received_at"] else None,
            })

    out = []
    for r in rows:
        item = dict(r)
        def as_json(value, default):
            if isinstance(value, str):
                try:
                    value = json.loads(value)
                except (TypeError, ValueError):
                    return default
            return value if isinstance(value, type(default)) else default

        likes = as_json(item.get("likes_by_platform"), {})
        errors = as_json(item.get("likes_errors"), {})
        comment_counts = as_json(item.get("comments_count_by_platform"), {})
        comment_errors = as_json(item.get("comments_errors"), {})
        latest = as_json(item.get("latest_comments_cache"), [])
        results = as_json(item.get("publish_results"), [])
        refreshed_platforms = set()
        for result in results:
            if result.get("status") != "posted" or result.get("platform") not in ("facebook", "instagram"):
                continue
            account = accounts_by_id.get(int(result["account_id"])) if result.get("account_id") else None
            if account is None:
                account = next((a for a in accounts if a["platform"] == result.get("platform") and a["account_name"] == result.get("account")), None)
            if account is None:
                message = "Reconnect this account to refresh its metrics."
                errors[result["platform"]] = message
                comment_errors[result["platform"]] = message
                continue
            try:
                from services.meta_publisher import fetch_post_metrics
                token = account["metrics_access_token"] if result["platform"] == "instagram" else account["access_token"]
                if not token:
                    raise ValueError("Reconnect this Instagram account to refresh its metrics.")
                metrics = fetch_post_metrics(str(result["post_id"]), token, result["platform"])
                if metrics["likes"] is None or metrics["comments"] is None:
                    raise ValueError("Meta returned no count fields for this post.")
                if result["platform"] not in refreshed_platforms:
                    likes[result["platform"]] = 0
                    comment_counts[result["platform"]] = 0
                    latest = [c for c in latest if c.get("platform") != result["platform"]]
                    refreshed_platforms.add(result["platform"])
                likes[result["platform"]] += int(metrics["likes"])
                comment_counts[result["platform"]] += int(metrics["comments"])
                latest = [*latest, *metrics["latest_comments"]]
                errors.pop(result["platform"], None)
                comment_errors.pop(result["platform"], None)
            except Exception as exc:
                logger.warning("Meta metrics refresh failed user=%s post=%s platform=%s error=%s", user_id, item["id"], result["platform"], exc)
                errors[result["platform"]] = str(exc)
                comment_errors[result["platform"]] = str(exc)
        latest = sorted(latest, key=lambda c: c.get("created_at") or "", reverse=True)[:3]
        item["likes_by_platform"] = likes
        item["likes_errors"] = errors
        item["comments_count_by_platform"] = comment_counts
        item["comments_errors"] = comment_errors
        item["latest_comments"] = latest or comments_by_post.get(item["id"], [])
        db.execute(text("""
            UPDATE posts SET likes_by_platform = CAST(:likes AS JSONB),
                likes_errors = CAST(:errors AS JSONB),
                comments_count_by_platform = CAST(:comment_counts AS JSONB),
                comments_errors = CAST(:comment_errors AS JSONB),
                latest_comments_cache = CAST(:latest AS JSONB)
            WHERE id = :id AND user_id = :uid
        """), {"likes": json.dumps(likes), "errors": json.dumps(errors),
               "comment_counts": json.dumps(comment_counts), "comment_errors": json.dumps(comment_errors),
               "latest": json.dumps(latest), "id": item["id"], "uid": user_id})
        out.append(item)
    db.commit()
    return out


@router.post("/")
def create_post(
    data: PostCreateRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Create a non-AI draft post (Cases C, D, E) without consuming AI quota."""
    post_id = db.execute(
        text("""
            INSERT INTO posts (user_id, brief, kind, template, title, caption, status)
            VALUES (:uid, :brief, :kind, :template, :title, :caption, 'draft')
            RETURNING id
        """),
        {
            "uid": user["id"],
            "brief": data.brief,
            "kind": data.kind,
            "template": data.template,
            "title": data.title or data.caption[:80] or "Untitled post",
            "caption": data.caption,
        },
    ).scalar()
    db.commit()
    return {"post_id": post_id, "status": "draft"}


@router.get("/")
def list_posts(
    status: Literal["all", "scheduled", "published", "draft"] = Query("all"),
    limit: int = Query(20, ge=1, le=100),
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """List user's posts with likes_by_platform and up to 3 latest comments."""
    cols = """
        id, brief, kind, template, title, caption, image_url, image_base64, status,
        scheduled_at, published_at, created_at, target_accounts,
        publish_results, likes_by_platform, likes_errors,
        comments_count_by_platform, comments_errors, latest_comments_cache
    """
    if status == "all":
        rows = db.execute(
            text(f"""
                SELECT {cols} FROM posts
                WHERE user_id = :uid
                ORDER BY created_at DESC
                LIMIT :limit
            """),
            {"uid": user["id"], "limit": limit},
        ).mappings().all()
    else:
        rows = db.execute(
            text(f"""
                SELECT {cols} FROM posts
                WHERE user_id = :uid
                  AND (status = :status OR (:status = 'published' AND status = 'partial'))
                ORDER BY created_at DESC
                LIMIT :limit
            """),
            {"uid": user["id"], "status": status, "limit": limit},
        ).mappings().all()

    return _attach_comments_and_likes(db, user["id"], [dict(r) for r in rows])


@router.post("/{post_id}/schedule")
def schedule_post(
    post_id: int,
    data: ScheduleRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Schedule a draft post for future publishing."""
    result = db.execute(
        text("""
            UPDATE posts
            SET status = 'scheduled',
                scheduled_at = :sched,
                caption = COALESCE(:caption, caption),
                target_accounts = :accounts,
                platform_settings = :settings
            WHERE id = :id AND user_id = :uid
        """),
        {
            "id": post_id,
            "uid": user["id"],
            "sched": data.scheduled_at,
            "caption": data.caption,
            "accounts": json.dumps(data.account_ids),
            "settings": json.dumps(data.platform_settings),
        },
    )
    if result.rowcount == 0:
        raise HTTPException(404, "Post not found")
    db.commit()
    return {"status": "scheduled", "post_id": post_id, "scheduled_at": data.scheduled_at}


class PostImageUpdate(BaseModel):
    image_base64: str


@router.put("/{post_id}/image")
def update_post_image(
    post_id: int,
    data: PostImageUpdate,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Persist the user's selected image_base64 onto a post."""
    result = db.execute(
        text("UPDATE posts SET image_base64 = :img WHERE id = :id AND user_id = :uid"),
        {"img": data.image_base64, "id": post_id, "uid": user["id"]},
    )
    if result.rowcount == 0:
        raise HTTPException(404, "Post not found")
    db.commit()
    return {"updated": True}


@router.delete("/{post_id}")
def delete_post(
    post_id: int,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Delete a draft or scheduled post."""
    result = db.execute(
        text("DELETE FROM posts WHERE id = :id AND user_id = :uid"),
        {"id": post_id, "uid": user["id"]},
    )
    if result.rowcount == 0:
        raise HTTPException(404, "Post not found")
    db.commit()
    return {"deleted": True}

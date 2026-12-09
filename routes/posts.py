"""Posts routes — list (Scheduled / Published / Drafts) with likes & latest comments, create, schedule, delete."""
import json
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db

router = APIRouter(prefix="/api/posts", tags=["Posts"])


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


def _ensure_engagement_columns(db: Session) -> None:
    db.execute(text("ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_by_platform JSONB DEFAULT '{}'"))
    db.execute(text("ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_errors JSONB DEFAULT '{}'"))
    db.execute(text("ALTER TABLE posts ADD COLUMN IF NOT EXISTS image_base64 TEXT"))
    db.commit()


def _attach_comments_and_likes(db: Session, user_id: str, rows: list[dict]) -> list[dict]:
    if not rows:
        return []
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
        likes = item.get("likes_by_platform") or {}
        if isinstance(likes, str):
            likes = json.loads(likes)
        errors = item.get("likes_errors") or {}
        if isinstance(errors, str):
            errors = json.loads(errors)
        item["likes_by_platform"] = likes
        item["likes_errors"] = errors
        item["latest_comments"] = comments_by_post.get(item["id"], [])
        out.append(item)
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
    _ensure_engagement_columns(db)
    cols = """
        id, brief, kind, template, title, caption, image_url, image_base64, status,
        scheduled_at, published_at, created_at, target_accounts,
        publish_results, likes_by_platform, likes_errors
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
    _ensure_engagement_columns(db)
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

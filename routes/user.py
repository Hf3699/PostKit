"""User profile, onboarding status, and AI quota endpoints."""
from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db
from services.quota import get_quota_status

router = APIRouter(prefix="/api/user", tags=["User"])


@router.get("/quota")
def quota(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Get current user's AI usage and daily limit."""
    return get_quota_status(db, user["id"])


@router.get("/profile")
def profile(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Get user profile, onboarding state, and quota."""
    row = db.execute(
        text("""
            SELECT id, full_name, avatar_url, plan, auto_reply_enabled,
                   onboarding_completed, onboarding_skipped
            FROM profiles WHERE id = :uid
        """),
        {"uid": user["id"]},
    ).mappings().first()
    return {
        "user": dict(row) if row else {
            "id": user["id"],
            "full_name": user.get("full_name", ""),
            "plan": "free",
            "auto_reply_enabled": False,
            "onboarding_completed": False,
            "onboarding_skipped": False,
        },
        "quota": get_quota_status(db, user["id"]),
    }


@router.post("/onboarding-complete")
def complete_onboarding(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Mark onboarding as completed."""
    db.execute(
        text("""
            INSERT INTO profiles (id, full_name, onboarding_completed, onboarding_skipped)
            VALUES (:uid, :name, TRUE, FALSE)
            ON CONFLICT (id) DO UPDATE
            SET onboarding_completed = TRUE, onboarding_skipped = FALSE
        """),
        {"uid": user["id"], "name": user.get("full_name", "")},
    )
    db.commit()
    return {"onboarding_completed": True}


@router.post("/onboarding-skip")
def skip_onboarding(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Remember that this user deliberately skipped onboarding."""
    db.execute(
        text("""
            INSERT INTO profiles (id, full_name, onboarding_completed, onboarding_skipped)
            VALUES (:uid, :name, FALSE, TRUE)
            ON CONFLICT (id) DO UPDATE
            SET onboarding_skipped = TRUE
        """),
        {"uid": user["id"], "name": user.get("full_name", "")},
    )
    db.commit()
    return {"onboarding_skipped": True}


@router.get("/home-summary")
def home_summary(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Fetch the profile, quota, brand and recent posts in one authenticated request."""
    user_profile = profile(user=user, db=db)
    from routes.posts import _attach_comments_and_likes
    rows = db.execute(text("""
        SELECT id, brief, kind, template, title, caption, image_url, image_base64,
               status, scheduled_at, published_at, created_at, target_accounts,
               publish_results, likes_by_platform, likes_errors,
               comments_count_by_platform, comments_errors, latest_comments_cache
        FROM posts WHERE user_id = :uid
        ORDER BY created_at DESC LIMIT 5
    """), {"uid": user["id"]}).mappings().all()
    brand = db.execute(text("SELECT settings FROM brands WHERE user_id = :uid"),
                       {"uid": user["id"]}).scalar()
    if isinstance(brand, str):
        import json
        brand = json.loads(brand)
    unread_count = db.execute(text("""
        SELECT COUNT(*) FROM (
            SELECT 1 FROM inbox_comments
            WHERE user_id = :uid AND unread = TRUE
            ORDER BY received_at DESC LIMIT 50
        ) recent_unread
    """), {"uid": user["id"]}).scalar() or 0
    return {
        "user": user_profile["user"],
        "quota": user_profile["quota"],
        "recent_posts": _attach_comments_and_likes(db, user["id"], [dict(row) for row in rows]),
        "branding": brand,
        "unread_count": unread_count,
    }

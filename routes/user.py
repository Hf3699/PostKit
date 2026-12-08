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
            SELECT id, full_name, avatar_url, plan, auto_reply_enabled, onboarding_completed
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
        },
        "quota": get_quota_status(db, user["id"]),
    }


@router.post("/onboarding-complete")
def complete_onboarding(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Mark onboarding as completed."""
    db.execute(
        text("""
            INSERT INTO profiles (id, full_name, onboarding_completed)
            VALUES (:uid, :name, TRUE)
            ON CONFLICT (id) DO UPDATE SET onboarding_completed = TRUE
        """),
        {"uid": user["id"], "name": user.get("full_name", "")},
    )
    db.commit()
    return {"onboarding_completed": True}

"""Server-side AI daily quota enforcement with up to 3 free tweaks per post."""
from fastapi import HTTPException
from sqlalchemy import text
from sqlalchemy.orm import Session
from config import FREE_DAILY_AI_LIMIT

FREE_TWEAKS_PER_POST = 3


def get_quota_status(db: Session, user_id: str) -> dict:
    """Return {plan, used_today, limit, remaining, is_unlimited}."""
    row = db.execute(
        text("SELECT plan, custom_daily_limit FROM profiles WHERE id = :uid"),
        {"uid": user_id},
    ).mappings().first()

    plan = (row["plan"] if row else "free") or "free"
    custom_limit = row["custom_daily_limit"] if row else None

    if plan == "pro" and custom_limit is None:
        return {
            "plan": "pro",
            "used_today": 0,
            "limit": None,
            "remaining": None,
            "is_unlimited": True,
        }

    limit = custom_limit if custom_limit is not None else FREE_DAILY_AI_LIMIT
    used = db.execute(
        text("""
            SELECT COUNT(*) FROM ai_usage_log
            WHERE user_id = :uid
              AND created_at >= DATE_TRUNC('day', NOW() AT TIME ZONE 'UTC')
        """),
        {"uid": user_id},
    ).scalar() or 0

    remaining = max(0, limit - used)
    return {
        "plan": plan,
        "used_today": used,
        "limit": limit,
        "remaining": remaining,
        "is_unlimited": False,
    }


def _ensure_tweak_column(db: Session) -> None:
    db.execute(text("ALTER TABLE posts ADD COLUMN IF NOT EXISTS ai_tweak_count INT DEFAULT 0"))
    db.commit()


def check_and_consume_quota(
    db: Session,
    user_id: str,
    action: str = "generate_draft",
    is_tweak: bool = False,
    post_id: int | None = None,
) -> tuple[dict, int]:
    """
    Verify quota or free-tweak allowance.
    Returns (quota_status, tweaks_remaining_for_post).
    """
    _ensure_tweak_column(db)

    if is_tweak and post_id is not None:
        tweak_count = db.execute(
            text("SELECT COALESCE(ai_tweak_count, 0) FROM posts WHERE id = :pid AND user_id = :uid"),
            {"pid": post_id, "uid": user_id},
        ).scalar()
        if tweak_count is not None and tweak_count < FREE_TWEAKS_PER_POST:
            new_count = tweak_count + 1
            db.execute(
                text("UPDATE posts SET ai_tweak_count = :c WHERE id = :pid AND user_id = :uid"),
                {"c": new_count, "pid": post_id, "uid": user_id},
            )
            db.commit()
            return get_quota_status(db, user_id), max(0, FREE_TWEAKS_PER_POST - new_count)

    status = get_quota_status(db, user_id)
    if not status["is_unlimited"] and status["remaining"] <= 0:
        raise HTTPException(
            status_code=429,
            detail={
                "error": "daily_limit_reached",
                "message": f"You've used all {status['limit']} free AI post(s) for today.",
                "used": status["used_today"],
                "limit": status["limit"],
            },
        )

    db.execute(
        text("INSERT INTO ai_usage_log (user_id, action) VALUES (:uid, :action)"),
        {"uid": user_id, "action": action},
    )
    db.commit()

    if not status["is_unlimited"]:
        status["used_today"] += 1
        status["remaining"] = max(0, status["limit"] - status["used_today"])
    return status, FREE_TWEAKS_PER_POST

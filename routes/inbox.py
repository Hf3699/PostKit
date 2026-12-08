"""Inbox routes — social comments, AI suggested replies, and auto-reply toggle."""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db
from services.caption_generator import get_client
from config import GROQ_MODEL

router = APIRouter(prefix="/api/inbox", tags=["Inbox"])


class ReplyRequest(BaseModel):
    reply_text: str = Field(min_length=1, max_length=1000)


class AutoReplyToggle(BaseModel):
    enabled: bool


@router.get("/")
def list_comments(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """List inbox comments and unread count."""
    rows = db.execute(
        text("""
            SELECT id, platform, author_name, author_handle, message,
                   suggested_reply, replied, reply_text, unread, received_at
            FROM inbox_comments
            WHERE user_id = :uid
            ORDER BY received_at DESC
            LIMIT 50
        """),
        {"uid": user["id"]},
    ).mappings().all()

    unread_count = sum(1 for r in rows if r["unread"])
    auto_reply = db.execute(
        text("SELECT auto_reply_enabled FROM profiles WHERE id = :uid"),
        {"uid": user["id"]},
    ).scalar() or False

    return {
        "comments": [dict(r) for r in rows],
        "unread_count": unread_count,
        "auto_reply_enabled": bool(auto_reply),
    }


@router.post("/{comment_id}/suggest-reply")
def suggest_reply(
    comment_id: int,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Generate a short AI-suggested reply for a comment."""
    comment = db.execute(
        text("SELECT id, message, platform FROM inbox_comments WHERE id = :id AND user_id = :uid"),
        {"id": comment_id, "uid": user["id"]},
    ).mappings().first()
    if not comment:
        raise HTTPException(404, "Comment not found")

    try:
        client = get_client()
        resp = client.chat.completions.create(
            model=GROQ_MODEL,
            messages=[
                {
                    "role": "system",
                    "content": "Write a friendly, concise 1-sentence social media reply to this customer comment. Return only the reply text.",
                },
                {"role": "user", "content": comment["message"]},
            ],
            temperature=0.4,
            max_tokens=120,
        )
        suggestion = (resp.choices[0].message.content or "").strip()
    except Exception as e:
        raise HTTPException(502, f"Could not generate reply: {e}")

    db.execute(
        text("UPDATE inbox_comments SET suggested_reply = :s WHERE id = :id"),
        {"s": suggestion, "id": comment_id},
    )
    db.commit()
    return {"suggested_reply": suggestion}


@router.post("/{comment_id}/reply")
def send_reply(
    comment_id: int,
    data: ReplyRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Approve & send a reply to a comment."""
    result = db.execute(
        text("""
            UPDATE inbox_comments
            SET replied = TRUE, unread = FALSE, reply_text = :reply
            WHERE id = :id AND user_id = :uid
        """),
        {"reply": data.reply_text, "id": comment_id, "uid": user["id"]},
    )
    if result.rowcount == 0:
        raise HTTPException(404, "Comment not found")
    db.commit()
    return {"status": "replied", "reply_text": data.reply_text}


@router.put("/auto-reply")
def toggle_auto_reply(
    data: AutoReplyToggle,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Toggle AI auto-reply for incoming comments."""
    db.execute(
        text("UPDATE profiles SET auto_reply_enabled = :enabled WHERE id = :uid"),
        {"enabled": data.enabled, "uid": user["id"]},
    )
    db.commit()
    return {"auto_reply_enabled": data.enabled}

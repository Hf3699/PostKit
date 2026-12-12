"""User templates library routes — starter templates + custom templates with full design state."""
import base64
import hashlib
import io
import json
from typing import Any, Literal
from fastapi import APIRouter, Depends, HTTPException, Request, Response
from fastapi.encoders import jsonable_encoder
from fastapi.responses import JSONResponse
from PIL import Image, ImageOps
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db

router = APIRouter(prefix="/api/templates", tags=["Templates"])

STARTER_TEMPLATES = [
    {"name": "News Headline", "base_layout": "news", "background": "#17171C", "foreground": "#F5F7FA", "accent": "#1DD1A1", "font": "modern"},
    {"name": "Spotlight", "base_layout": "center", "background": "#0F0F12", "foreground": "#FFFFFF", "accent": "#1DD1A1", "font": "clean"},
    {"name": "Side by Side", "base_layout": "split", "background": "#1B1E26", "foreground": "#F5F7FA", "accent": "#FECA57", "font": "elegant"},
    {"name": "Full Image", "base_layout": "overlay", "background": "#0F0F12", "foreground": "#FFFFFF", "accent": "#FF6B6B", "font": "impact"},
    {"name": "Promo Card", "base_layout": "offer", "background": "#17171C", "foreground": "#F5F7FA", "accent": "#1DD1A1", "font": "modern"},
]


def _thumbnail_data(encoded: str | None) -> str | None:
    if not encoded:
        return None
    try:
        raw = base64.b64decode(encoded, validate=True)
        if len(raw) > 5 * 1024 * 1024:
            raise ValueError("Template preview is too large.")
        with Image.open(io.BytesIO(raw)) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")
            image.thumbnail((300, 300), Image.Resampling.LANCZOS)
            output = io.BytesIO()
            image.save(output, "WEBP", quality=78, method=4)
        return base64.b64encode(output.getvalue()).decode("ascii")
    except (ValueError, OSError) as error:
        raise HTTPException(400, "Template preview must be a valid image.") from error


class TemplatePayload(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    base_layout: Literal["news", "center", "split", "overlay", "offer"] = "news"
    background: str = Field("#17171C", pattern=r"^#[0-9a-fA-F]{6}$")
    foreground: str = Field("#F5F7FA", pattern=r"^#[0-9a-fA-F]{6}$")
    accent: str = Field("#1DD1A1", pattern=r"^#[0-9a-fA-F]{6}$")
    font: Literal["modern", "clean", "elegant", "impact", "condensed", "times"] = "modern"
    design_data: dict[str, Any] = Field(default_factory=dict)
    preview_image: str | None = None


@router.get("/")
def list_templates(
    request: Request,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """List user's templates; seed starter templates on first visit."""
    rows = db.execute(
        text("SELECT * FROM user_templates WHERE user_id = :uid ORDER BY updated_at DESC"),
        {"uid": user["id"]},
    ).mappings().all()

    if not rows:
        for t in STARTER_TEMPLATES:
            db.execute(
                text("""
                    INSERT INTO user_templates (user_id, name, base_layout, background, foreground, accent, font)
                    VALUES (:uid, :name, :layout, :bg, :fg, :accent, :font)
                """),
                {
                    "uid": user["id"],
                    "name": t["name"],
                    "layout": t["base_layout"],
                    "bg": t["background"],
                    "fg": t["foreground"],
                    "accent": t["accent"],
                    "font": t["font"],
                },
            )
        db.commit()
        rows = db.execute(
            text("SELECT * FROM user_templates WHERE user_id = :uid ORDER BY updated_at DESC"),
            {"uid": user["id"]},
        ).mappings().all()

    templates = [dict(r) for r in rows]
    version = hashlib.sha256(
        ",".join(f"{row['id']}:{row.get('updated_at')}" for row in templates).encode()
    ).hexdigest()
    etag = f'"{version}"'
    headers = {"ETag": etag, "Cache-Control": "private, max-age=60"}
    if request.headers.get("if-none-match") == etag:
        return Response(status_code=304, headers=headers)
    return JSONResponse(content=jsonable_encoder(templates), headers=headers)


@router.post("/")
def create_template(
    data: TemplatePayload,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Create a new custom template."""
    row = db.execute(
        text("""
            INSERT INTO user_templates (
                user_id, name, base_layout, background, foreground, accent, font,
                design_data, preview_image
            )
            VALUES (:uid, :name, :layout, :bg, :fg, :accent, :font, CAST(:design AS JSONB), :preview)
            RETURNING *
        """),
        {
            "uid": user["id"],
            "name": data.name,
            "layout": data.base_layout,
            "bg": data.background,
            "fg": data.foreground,
            "accent": data.accent,
            "font": data.font,
            "design": json.dumps(data.design_data),
            "preview": _thumbnail_data(data.preview_image),
        },
    ).mappings().first()
    db.commit()
    return dict(row)


@router.put("/{template_id}")
def update_template(
    template_id: int,
    data: TemplatePayload,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Update an existing template."""
    row = db.execute(
        text("""
            UPDATE user_templates
            SET name = :name, base_layout = :layout, background = :bg,
                foreground = :fg, accent = :accent, font = :font,
                design_data = CAST(:design AS JSONB),
                preview_image = COALESCE(:preview, preview_image),
                updated_at = NOW()
            WHERE id = :id AND user_id = :uid
            RETURNING *
        """),
        {
            "id": template_id,
            "uid": user["id"],
            "name": data.name,
            "layout": data.base_layout,
            "bg": data.background,
            "fg": data.foreground,
            "accent": data.accent,
            "font": data.font,
            "design": json.dumps(data.design_data),
            "preview": _thumbnail_data(data.preview_image),
        },
    ).mappings().first()
    if not row:
        raise HTTPException(404, "Template not found")
    db.commit()
    return dict(row)

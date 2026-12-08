"""One-shot AI draft generation, tweaks, and free template rendering."""
import base64
import json
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db
from services.caption_generator import generate_structured_post, TEMPLATE_CATALOG
from services.image_renderer import render
from services import stock_photos
from services.quota import check_and_consume_quota

router = APIRouter(prefix="/api/assistant", tags=["Assistant"])


class DraftGenerateRequest(BaseModel):
    brief: str = Field(min_length=1, max_length=3000)
    mode: Literal["full", "caption_only"] = "full"
    template: str | None = None
    template_id: int | None = None
    tone_override: str | None = None
    length_override: Literal["Short", "Medium", "Long"] | None = None
    timezone: str = "Asia/Karachi"
    platforms: list[str] = Field(default_factory=lambda: ["instagram", "facebook"])
    is_tweak: bool = False
    post_id: int | None = None
    tweak_instruction: str = Field("", max_length=1000)
    prior_copy: dict | None = None


class TemplateRenderRequest(BaseModel):
    headline: str = Field(min_length=1, max_length=120)
    subtext: str = Field("", max_length=220)
    template: Literal["news", "center", "split", "overlay", "offer"] = "news"
    cta: str = Field("", max_length=45)


def _load_brand(db: Session, user_id: str, fallback_name: str) -> dict:
    row = db.execute(
        text("SELECT settings FROM brands WHERE user_id = :uid"),
        {"uid": user_id},
    ).scalar()
    if row:
        return json.loads(row) if isinstance(row, str) else dict(row)
    return {
        "business_name": fallback_name or "My Brand",
        "background": "#131314",
        "foreground": "#E3E3E3",
        "accent": "#6C8EEF",
        "font": "modern",
        "size": "square",
        "tones": ["Friendly"],
        "caption_length": "Medium",
        "emoji_level": "A few",
        "language": "English",
        "footer": "",
        "default_cta": "",
        "show_logo": False,
    }


@router.get("/templates")
def list_catalog():
    """Return available Pillow templates for Case A."""
    return TEMPLATE_CATALOG


@router.post("/generate-draft")
def generate_draft(
    data: DraftGenerateRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Generate Case A ('full': AI copy + Pillow branded image)
    or Case B ('caption_only': AI caption only for user's own image).
    """
    quota, tweaks_remaining = check_and_consume_quota(
        db,
        user["id"],
        action="tweak_draft" if data.is_tweak else "generate_draft",
        is_tweak=data.is_tweak,
        post_id=data.post_id,
    )
    brand = _load_brand(db, user["id"], user.get("full_name", ""))

    result = generate_structured_post(
        brief=data.brief,
        mode=data.mode,
        brand=brand,
        platforms=data.platforms,
        tz_name=data.timezone,
        template_override=data.template,
        tone_override=data.tone_override,
        length_override=data.length_override,
        tweak_instruction=data.tweak_instruction,
        prior_copy=data.prior_copy,
    )

    image_b64 = None
    image_options: list[dict] = []
    chosen_template = result.get("template_id") or data.template or "news"
    render_brand = dict(brand)

    # Apply user's custom template styling (colors, font, layout, ratio, logo position, text effect)
    if data.template_id and data.template_id > 0:
        tpl_row = db.execute(
            text("SELECT * FROM user_templates WHERE id = :tid AND user_id = :uid"),
            {"tid": data.template_id, "uid": user["id"]},
        ).mappings().first()
        if tpl_row:
            chosen_template = tpl_row.get("base_layout") or chosen_template
            render_brand["background"] = tpl_row.get("background") or render_brand.get("background", "#17171C")
            render_brand["foreground"] = tpl_row.get("foreground") or render_brand.get("foreground", "#F5F7FA")
            render_brand["accent"] = tpl_row.get("accent") or render_brand.get("accent", "#1DD1A1")
            render_brand["font"] = tpl_row.get("font") or render_brand.get("font", "modern")
            design_data = tpl_row.get("design_data") or {}
            if isinstance(design_data, str):
                try:
                    design_data = json.loads(design_data)
                except Exception:
                    design_data = {}
            if isinstance(design_data, dict):
                if design_data.get("ratio"):
                    render_brand["size"] = design_data["ratio"]
                for layer in design_data.get("layers") or []:
                    if layer.get("type") == "logo":
                        if layer.get("x") is not None:
                            render_brand["logo_x"] = layer["x"]
                        if layer.get("y") is not None:
                            render_brand["logo_y"] = layer["y"]
                        if layer.get("width"):
                            render_brand["logo_scale"] = max(0.5, min(2.2, float(layer["width"]) / 0.16))
                    elif layer.get("id") == "title" and layer.get("textEffect"):
                        render_brand["text_effect"] = layer["textEffect"]

    if data.mode == "full":
        logo_bytes = None
        if render_brand.get("logo_base64"):
            try:
                logo_bytes = base64.b64decode(render_brand["logo_base64"])
            except Exception:
                logo_bytes = None

        render_copy = {
            "title": result.get("headline", data.brief[:60]),
            "description": result.get("subtext", ""),
            "cta": render_brand.get("default_cta", ""),
            "caption": result.get("caption", ""),
        }

        query = result.get("image_query") or data.brief[:60]
        photos = stock_photos.search(query, per_page=2)

        for idx, p in enumerate(photos[:2]):
            photo_bytes = stock_photos.download(p["large"])
            if not photo_bytes:
                continue
            try:
                png_bytes = render(
                    chosen_template,
                    {**render_brand, "show_logo": logo_bytes is not None},
                    render_copy,
                    photo=photo_bytes,
                    logo=logo_bytes,
                    preview=False,
                )
                b64 = base64.b64encode(png_bytes).decode("ascii")
                image_options.append({
                    "id": idx,
                    "image_base64": b64,
                    "stock_photo_url": p["large"],
                    "photographer": p.get("photographer", ""),
                })
            except Exception:
                continue

        # Fallback if stock search returned nothing
        if not image_options:
            try:
                png_bytes = render(
                    chosen_template,
                    {**render_brand, "show_logo": logo_bytes is not None},
                    render_copy,
                    photo=None,
                    logo=logo_bytes,
                    preview=True,
                )
                b64 = base64.b64encode(png_bytes).decode("ascii")
                image_options.append({"id": 0, "image_base64": b64, "stock_photo_url": None})
            except Exception as e:
                raise HTTPException(400, f"Image render failed: {e}")

        image_b64 = image_options[0]["image_base64"]

    # Persist or update draft row
    caption_with_tags = result.get("caption", "")
    if result.get("hashtags"):
        caption_with_tags = f"{caption_with_tags}\n\n{result['hashtags']}".strip()

    db.execute(text("ALTER TABLE posts ADD COLUMN IF NOT EXISTS image_base64 TEXT"))
    db.execute(text("ALTER TABLE posts ALTER COLUMN kind TYPE VARCHAR(20)"))
    db.commit()

    if data.post_id:
        db.execute(
            text("""
                UPDATE posts
                SET template = :template, title = :title, description = :desc,
                    caption = :caption,
                    image_base64 = COALESCE(:img, image_base64)
                WHERE id = :pid AND user_id = :uid
            """),
            {
                "pid": data.post_id,
                "uid": user["id"],
                "template": chosen_template,
                "title": result.get("headline", data.brief[:80]),
                "desc": result.get("subtext", ""),
                "caption": caption_with_tags,
                "img": image_b64,
            },
        )
        post_id = data.post_id
    else:
        post_id = db.execute(
            text("""
                INSERT INTO posts (user_id, brief, kind, template, title, description, caption, image_base64, status)
                VALUES (:uid, :brief, :kind, :template, :title, :desc, :caption, :img, 'draft')
                RETURNING id
            """),
            {
                "uid": user["id"],
                "brief": data.brief,
                "kind": "image" if data.mode == "full" else "caption_only",
                "template": chosen_template,
                "title": result.get("headline", data.brief[:80]),
                "desc": result.get("subtext", ""),
                "caption": caption_with_tags,
                "img": image_b64,
            },
        ).scalar()
    db.commit()

    return {
        "post_id": post_id,
        "mode": data.mode,
        "template": chosen_template,
        "copy": {
            "title": result.get("headline", ""),
            "description": result.get("subtext", ""),
            "caption": caption_with_tags,
            "raw_caption": result.get("caption", ""),
            "hashtags": result.get("hashtags", ""),
            "cta": brand.get("default_cta", ""),
        },
        "image_base64": image_b64,
        "image_options": image_options,
        "brand": {k: v for k, v in brand.items() if k != "logo_base64"},
        "facts_check": result.get("facts_check", "not_needed"),
        "conflict_message": result.get("conflict_message", ""),
        "user_wording_caption": result.get("user_wording_caption", ""),
        "sources": result.get("sources", []),
        "used_search": result.get("used_search", False),
        "suggestion": result.get("suggestion", ""),
        "tweaks_remaining": tweaks_remaining,
        "quota": quota,
    }


@router.post("/render-template-post")
def render_template_post_free(
    data: TemplateRenderRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Free non-AI Pillow render (Case E 'Make an image from a template'). Does NOT use AI quota."""
    brand = _load_brand(db, user["id"], user.get("full_name", ""))
    logo_bytes = None
    if brand.get("logo_base64"):
        try:
            logo_bytes = base64.b64decode(brand["logo_base64"])
        except Exception:
            logo_bytes = None

    png_bytes = render(
        data.template,
        {**brand, "show_logo": logo_bytes is not None},
        {
            "title": data.headline,
            "description": data.subtext,
            "cta": data.cta or brand.get("default_cta", ""),
            "caption": "",
        },
        photo=None,
        logo=logo_bytes,
        preview=True,
    )
    return {"image_base64": base64.b64encode(png_bytes).decode("ascii")}

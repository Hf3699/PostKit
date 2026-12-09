"""Post design routes — AI caption generation + template image rendering."""
import json
from typing import Literal
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form
from fastapi.responses import Response
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db
from services.image_renderer import render, normalize_image, TEMPLATES
from services.caption_generator import generate_caption
from services import stock_photos

router = APIRouter(prefix="/api/design", tags=["Design"])


# ─── Schemas ──────────────────────────────────────────────
class GenerateRequest(BaseModel):
    brief: str = Field(min_length=3, max_length=3000)
    kind: Literal["text", "image"] = "image"
    template: Literal["news", "center", "split", "overlay", "offer"] = "center"
    instructions: str = Field("", max_length=2000)


class BrandSettings(BaseModel):
    business_name: str = Field(min_length=1, max_length=80)
    category: str = Field("", max_length=60)
    description: str = Field("", max_length=150)
    background: str = Field("#17171C", pattern=r"^#[0-9a-fA-F]{6}$")
    foreground: str = Field("#F5F7FA", pattern=r"^#[0-9a-fA-F]{6}$")
    accent: str = Field("#1DD1A1", pattern=r"^#[0-9a-fA-F]{6}$")
    font: Literal["modern", "clean", "elegant", "impact", "condensed", "times"] = "modern"
    title_font: str | None = None
    body_font: str | None = None
    detail_font: str | None = None
    logo_position: Literal["top-left", "top-right", "bottom-left", "bottom-right"] = "top-left"
    show_logo: bool = True
    text_effect: Literal["none", "shadow", "stroke", "glow"] = "none"
    effect_color: str = Field("#000000", pattern=r"^#[0-9a-fA-F]{6}$")
    text_scale: float = Field(1.0, ge=0.65, le=1.25)
    size: Literal["square", "portrait", "story", "landscape"] = "square"
    tone: str = Field("friendly", max_length=30)
    tones: list[str] = Field(default_factory=lambda: ["Friendly"], max_length=2)
    caption_length: Literal["Short", "Medium", "Long"] = "Medium"
    emoji_level: Literal["None", "A few", "Lots"] = "A few"
    language: Literal["English", "Urdu", "Roman Urdu", "Mixed"] = "English"
    phone: str = Field("", max_length=40)
    address: str = Field("", max_length=160)
    hours: str = Field("", max_length=100)
    default_hashtags: str = Field("", max_length=200)
    footer: str = Field("", max_length=100)
    default_cta: str = Field("", max_length=45)
    brand_kit_completed: bool = False


# ─── Endpoints ────────────────────────────────────────────
@router.get("/templates")
def list_templates():
    """List available image templates."""
    return TEMPLATES


@router.post("/generate-caption")
def api_generate_caption(
    data: GenerateRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Generate AI caption and copy from a brief."""
    brand_row = db.execute(
        text("SELECT settings FROM brands WHERE user_id = :uid"),
        {"uid": user["id"]},
    ).scalar()

    brand = {}
    if brand_row:
        brand = json.loads(brand_row) if isinstance(brand_row, str) else brand_row

    try:
        copy = generate_caption(
            brief=data.brief,
            business_name=brand.get("business_name", ""),
            tone=brand.get("tone", "friendly"),
            kind=data.kind,
            template=data.template,
            instructions=data.instructions,
        )
        return copy
    except RuntimeError as e:
        raise HTTPException(503, str(e))
    except Exception:
        raise HTTPException(502, "AI service failed. Please try again.")


@router.post("/generate-image")
def api_generate_image(
    data: GenerateRequest,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Generate a branded preview image from a brief + template."""
    brand_row = db.execute(
        text("SELECT settings FROM brands WHERE user_id = :uid"),
        {"uid": user["id"]},
    ).scalar()
    if not brand_row:
        raise HTTPException(409, "Save your brand settings first")
    brand = json.loads(brand_row) if isinstance(brand_row, str) else brand_row

    try:
        copy = generate_caption(
            brief=data.brief,
            business_name=brand.get("business_name", ""),
            tone=brand.get("tone", "friendly"),
            kind=data.kind,
            template=data.template,
            instructions=data.instructions,
        )
    except Exception:
        raise HTTPException(502, "AI caption generation failed")

    try:
        image_bytes = render(data.template, brand, copy, preview=True)
    except ValueError as e:
        raise HTTPException(400, str(e))

    return Response(image_bytes, media_type="image/png")


@router.post("/render")
async def api_render_image(
    user: dict = Depends(get_current_user),
    template: str = Form("center"),
    title: str = Form(""),
    description: str = Form(""),
    cta: str = Form(""),
    caption: str = Form(""),
    brand_json: str = Form("{}"),
    photo: UploadFile = File(None),
    logo: UploadFile = File(None),
):
    """Render a final image with provided copy, brand settings, and photo."""
    brand = json.loads(brand_json)
    if "image_layers" not in brand and isinstance(brand.get("design_data"), dict):
        brand["image_layers"] = brand["design_data"].get("layers", [])
    copy = {
        "title": title,
        "description": description,
        "cta": cta,
        "caption": caption,
        "extra_text": brand.get("extra_text", ""),
    }

    photo_bytes = None
    if photo:
        raw = await photo.read(10 * 1024 * 1024 + 1)
        photo_bytes = normalize_image(raw)

    logo_bytes = None
    if logo:
        logo_bytes = await logo.read(5 * 1024 * 1024)

    try:
        image_bytes = render(
            template, brand, copy,
            photo=photo_bytes, logo=logo_bytes,
            preview=photo_bytes is None,
        )
    except ValueError as e:
        raise HTTPException(400, str(e))

    return Response(image_bytes, media_type="image/png")


@router.get("/stock")
def search_stock(q: str, user: dict = Depends(get_current_user)):
    """Search Pexels for stock photos."""
    return stock_photos.search(q)

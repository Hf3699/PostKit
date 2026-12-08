"""Brand settings and persistent logo routes."""
import base64
import io
import json
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File
from PIL import Image
from sqlalchemy import text
from sqlalchemy.orm import Session
from auth import get_current_user
from database import get_db
from routes.design import BrandSettings
from services.image_renderer import normalize_image

router = APIRouter(prefix="/api/brand", tags=["Brand"])


def _get_brand_dict(db: Session, user_id: str) -> dict:
    row = db.execute(
        text("SELECT settings FROM brands WHERE user_id = :uid"),
        {"uid": user_id},
    ).scalar()
    if not row:
        return {}
    return json.loads(row) if isinstance(row, str) else dict(row)


def _upsert_brand_dict(db: Session, user_id: str, settings: dict) -> None:
    payload = json.dumps(settings, ensure_ascii=False)
    existing = db.execute(
        text("SELECT id FROM brands WHERE user_id = :uid"), {"uid": user_id}
    ).scalar()
    if existing:
        db.execute(
            text("UPDATE brands SET settings = :s, updated_at = NOW() WHERE user_id = :uid"),
            {"s": payload, "uid": user_id},
        )
    else:
        db.execute(
            text("INSERT INTO brands (user_id, settings) VALUES (:uid, :s)"),
            {"uid": user_id, "s": payload},
        )
    db.commit()


def _extract_dominant_color(png_bytes: bytes) -> str:
    """Extract the most prominent non-neutral color from a logo image."""
    try:
        with Image.open(io.BytesIO(png_bytes)) as img:
            rgba = img.convert("RGBA").resize((32, 32), Image.Resampling.LANCZOS)
            pixels = [
                (r, g, b)
                for (r, g, b, a) in rgba.getdata()
                if a > 128 and not (r > 240 and g > 240 and b > 240) and not (r < 15 and g < 15 and b < 15)
            ]
            if not pixels:
                return "#1DD1A1"
            # Quantize slightly to group similar shades
            buckets: dict[tuple[int, int, int], int] = {}
            for r, g, b in pixels:
                key = ((r // 16) * 16, (g // 16) * 16, (b // 16) * 16)
                buckets[key] = buckets.get(key, 0) + 1
            best = max(buckets.items(), key=lambda x: x[1])[0]
            return f"#{best[0]:02X}{best[1]:02X}{best[2]:02X}"
    except Exception:
        return "#1DD1A1"


@router.get("/")
def get_brand(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Get current brand profile."""
    data = _get_brand_dict(db, user["id"])
    return {"branding": data or None}


@router.put("/")
def save_brand(
    data: BrandSettings,
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Save or update brand profile while preserving saved logo."""
    current = _get_brand_dict(db, user["id"])
    dump = data.model_dump()
    if dump.get("tones"):
        dump["tone"] = dump["tones"][0].lower()
    merged = {**current, **dump}
    _upsert_brand_dict(db, user["id"], merged)
    return {"branding": merged}


@router.post("/logo")
async def upload_logo(
    file: UploadFile = File(...),
    user: dict = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Validate, compress, and persist user's brand logo + extract dominant color."""
    if file.content_type and file.content_type.lower() not in (
        "image/png", "image/jpeg", "image/jpg", "image/webp"
    ):
        raise HTTPException(400, "Please choose a PNG, JPG, or WebP image.")

    raw = await file.read(10 * 1024 * 1024 + 1)
    if len(raw) > 10 * 1024 * 1024:
        raise HTTPException(400, "Logo image must be under 10 MB.")

    try:
        normalized = normalize_image(raw)
        # Compress logo to max 512x512 for fast storage & rendering
        with Image.open(io.BytesIO(normalized)) as img:
            img.thumbnail((512, 512), Image.Resampling.LANCZOS)
            out = io.BytesIO()
            img.save(out, "PNG", optimize=True)
            compressed = out.getvalue()
    except ValueError as e:
        raise HTTPException(400, str(e))

    dominant_color = _extract_dominant_color(compressed)
    logo_b64 = base64.b64encode(compressed).decode("ascii")

    current = _get_brand_dict(db, user["id"])
    current["logo_base64"] = logo_b64
    current["dominant_color"] = dominant_color
    _upsert_brand_dict(db, user["id"], current)
    return {"logo_base64": logo_b64, "dominant_color": dominant_color}


@router.get("/logo")
def get_logo(user: dict = Depends(get_current_user), db: Session = Depends(get_db)):
    """Get saved brand logo and dominant color (if any)."""
    current = _get_brand_dict(db, user["id"])
    return {
        "logo_base64": current.get("logo_base64"),
        "dominant_color": current.get("dominant_color"),
    }

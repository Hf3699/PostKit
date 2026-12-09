"""
Deterministic Pillow image renderer for social media posts.
Extracted from BusinessGPT marketing_design_renderer.py — standalone, zero company dependencies.

Supports 5 templates: news, center, split, overlay, offer
Supports branding: colors, fonts (3 roles), logo, text effects (shadow, stroke, glow)
"""
import base64
import binascii
import io
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageColor, ImageDraw, ImageFont, ImageOps, ImageFilter

TEMPLATES = [
    {"id": "news", "name": "News headline", "description": "Large rounded photo, bold headline and short description"},
    {"id": "center", "name": "Spotlight", "description": "Hero image above a bold title"},
    {"id": "split", "name": "Side by side", "description": "Photo on the right, story on the left"},
    {"id": "overlay", "name": "Full image", "description": "Full photo with a dark text overlay"},
    {"id": "offer", "name": "Promotion card", "description": "Large headline and product photograph"},
]

FONTS = {
    "modern": ("arial.ttf", "arialbd.ttf"),
    "clean": ("segoeui.ttf", "segoeuib.ttf"),
    "elegant": ("georgia.ttf", "georgiab.ttf"),
    "impact": ("impact.ttf", "impact.ttf"),
    "condensed": ("arialn.ttf", "arialnb.ttf"),
    "times": ("times.ttf", "timesbd.ttf"),
}


def normalize_image(raw: bytes) -> bytes:
    """Validate and normalize an uploaded image to PNG."""
    if not raw or len(raw) > 10 * 1024 * 1024:
        raise ValueError("Choose a PNG, JPG or WebP image up to 10 MB.")
    try:
        with Image.open(io.BytesIO(raw)) as source:
            if source.format not in ("JPEG", "PNG", "WEBP") or source.width * source.height > 20_000_000:
                raise ValueError("Choose a PNG, JPG or WebP image under 20 megapixels.")
            image = ImageOps.exif_transpose(source).convert("RGBA")
            image.thumbnail((2400, 2400), Image.Resampling.LANCZOS)
            out = io.BytesIO()
            image.save(out, "PNG")
            return out.getvalue()
    except (Image.DecompressionBombError, Image.DecompressionBombWarning):
        raise ValueError("This image is too large. Resize it before uploading.")
    except (OSError, SyntaxError):
        raise ValueError("This image could not be read. Choose a valid PNG, JPG or WebP.")


def _font(style: str, size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    """Load a font by style name, falling back to macOS system fonts or DejaVu Sans."""
    filename = FONTS.get(style, FONTS["modern"])[1 if bold else 0]
    font_dir = os.getenv("FONT_DIR", "/usr/share/fonts/truetype/dejavu")
    roots = [
        Path(font_dir),
        Path("/usr/share/fonts/truetype/dejavu"),
        Path("/System/Library/Fonts/Supplemental"),
        Path("/Library/Fonts"),
    ]
    mac_fallbacks = ("Arial Bold.ttf", "Arial.ttf") if bold else ("Arial.ttf",)
    linux_fallbacks = ("DejaVuSans-Bold.ttf",) if bold else ("DejaVuSans.ttf",)
    for root in roots:
        for name in (filename, *linux_fallbacks, *mac_fallbacks):
            if (root / name).is_file():
                return ImageFont.truetype(str(root / name), size)
    raise ValueError("Fonts are unavailable. Set FONT_DIR environment variable.")


def _text(draw, value, box, color, style, max_size, min_size=20, bold=False,
          center=False, max_lines=6, canvas=None, effect="none", effect_color="#000000"):
    """Render text into a bounding box, auto-sizing to fit."""
    if not value:
        return
    x, y, w, h = box
    if effect != "none":
        padding = min(8, max(0, (h - 26) / 2))
        x += padding; y += padding; w -= padding * 2; h -= padding * 2
    for size in range(max_size, min_size - 1, -2):
        font = _font(style, size, bold)
        lines = []
        for paragraph in str(value).splitlines():
            line = ""
            for word in paragraph.split():
                proposed = (line + " " + word).strip()
                if draw.textlength(proposed, font=font) <= w:
                    line = proposed
                else:
                    if line:
                        lines.append(line)
                    line = ""
                    for char in word:
                        if line and draw.textlength(line + char, font=font) > w:
                            lines.append(line)
                            line = ""
                        line += char
            if line:
                lines.append(line)
        height = size * 1.25
        if len(lines) <= max_lines and len(lines) * height <= h:
            for n, line_text in enumerate(lines):
                point = (
                    x + (w - draw.textlength(line_text, font=font)) / 2 if center else x,
                    y + n * height,
                )
                thickness = max(1, round(size * 0.035))
                if effect in ("shadow", "glow") and canvas is not None:
                    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
                    ld = ImageDraw.Draw(layer)
                    offset = max(2, round(size * 0.045)) if effect == "shadow" else 0
                    ld.text(
                        (point[0] + offset, point[1] + offset), line_text, font=font,
                        fill=effect_color, anchor="lt",
                        stroke_width=thickness if effect == "glow" else 0,
                        stroke_fill=effect_color,
                    )
                    layer = layer.filter(ImageFilter.GaussianBlur(3 if effect == "glow" else 1.5))
                    canvas.paste(layer, (0, 0), layer)
                draw.text(
                    point, line_text, font=font, fill=color, anchor="lt",
                    stroke_width=thickness if effect == "stroke" else 0,
                    stroke_fill=effect_color,
                )
            return
    raise ValueError("The text is too long for this template. Shorten the title or description.")


def _composite_image_layers(canvas: Image.Image, layers: list[dict]) -> Image.Image:
    """Composite versioned editor image layers with alpha-based outline/shadow."""
    canvas = canvas.convert("RGBA")
    if not isinstance(layers, list):
        return canvas
    width, height = canvas.size
    scale = min(width, height) / 300
    for layer in layers:
        if not isinstance(layer, dict):
            continue
        if layer.get("type") not in ("image", "photo") or not layer.get("visible", True):
            continue
        try:
            raw = base64.b64decode(layer["image_base64"], validate=True)
            if not raw or len(raw) > 10 * 1024 * 1024:
                continue
            with Image.open(io.BytesIO(raw)) as source:
                image = ImageOps.exif_transpose(source).convert("RGBA")
            image = image.rotate(-int(layer.get("crop_rotation", 0)) % 360, expand=True)
            if layer.get("crop_flip_h"):
                image = ImageOps.mirror(image)
            crop = layer.get("crop") or {}
            left = max(0, min(image.width - 1, round(float(crop.get("left", 0)) * image.width)))
            top = max(0, min(image.height - 1, round(float(crop.get("top", 0)) * image.height)))
            right = max(left + 1, min(image.width, round(float(crop.get("right", 1)) * image.width)))
            bottom = max(top + 1, min(image.height, round(float(crop.get("bottom", 1)) * image.height)))
            image = image.crop((left, top, right, bottom))
            zoom = max(1, min(5, float(layer.get("image_zoom", 1))))
            if zoom > 1:
                offset_x = max(-(zoom - 1) / 2, min((zoom - 1) / 2, float(layer.get("image_offset_x", 0))))
                offset_y = max(-(zoom - 1) / 2, min((zoom - 1) / 2, float(layer.get("image_offset_y", 0))))
                crop_w, crop_h = image.width / zoom, image.height / zoom
                center_x = max(crop_w / 2, min(image.width - crop_w / 2, image.width * (0.5 - offset_x)))
                center_y = max(crop_h / 2, min(image.height - crop_h / 2, image.height * (0.5 - offset_y)))
                image = image.crop((round(center_x - crop_w / 2), round(center_y - crop_h / 2), round(center_x + crop_w / 2), round(center_y + crop_h / 2)))
            x = int(float(layer.get("x", 0)) * width)
            y = int(float(layer.get("y", 0)) * height)
            target = (
                max(1, min(width * 2, int(float(layer.get("width", .5)) * width))),
                max(1, min(height * 2, int(float(layer.get("height", .5)) * height))),
            )
            image = ImageOps.fit(image, target, method=Image.Resampling.LANCZOS)
            image = image.rotate(-float(layer.get("rotation", 0)), expand=True,
                                 resample=Image.Resampling.BICUBIC)
            alpha = image.getchannel("A").point(
                lambda value: round(value * max(0, min(1, float(layer.get("opacity", 1)))))
            )
            image.putalpha(alpha)
            center_x, center_y = x + target[0] // 2, y + target[1] // 2
            left, top = center_x - image.width // 2, center_y - image.height // 2

            shadow = layer.get("shadow") or {}
            blur = max(0, min(100, round(float(shadow.get("blur", 0)) * scale)))
            shadow_alpha = max(0, min(1, float(shadow.get("opacity", 0))))
            if blur and shadow_alpha:
                mask = Image.new("L", canvas.size, 0)
                mask.paste(image.getchannel("A"), (
                    left + round(float(shadow.get("offset_x", 0)) * scale),
                    top + round(float(shadow.get("offset_y", 0)) * scale),
                ))
                mask = mask.filter(ImageFilter.GaussianBlur(blur))
                color = ImageColor.getrgb(shadow.get("color", "#000000"))
                shade = Image.new("RGBA", canvas.size, (*color[:3], 0))
                shade.putalpha(mask.point(lambda value: round(value * shadow_alpha)))
                canvas = Image.alpha_composite(canvas, shade)

            stroke = layer.get("stroke") or {}
            stroke_width = max(0, min(50, round(float(stroke.get("width", 0)) * scale)))
            if stroke_width:
                radius = stroke_width * 2 + 1
                dilated = image.getchannel("A").filter(ImageFilter.MaxFilter(radius))
                outline = ImageChops.subtract(dilated, image.getchannel("A"))
                color = ImageColor.getrgb(stroke.get("color", "#FFFFFF"))
                border = Image.new("RGBA", image.size, (*color[:3], 0))
                stroke_opacity = max(0, min(1, float(stroke.get("opacity", 1))))
                border.putalpha(
                    outline.point(lambda value: round(value * stroke_opacity))
                )
                canvas.alpha_composite(border, (left - stroke_width, top - stroke_width))
            canvas.alpha_composite(image, (left, top))
        except (KeyError, ValueError, TypeError, OSError, binascii.Error):
            continue
    return canvas


def render(template: str, brand: dict, copy: dict,
           photo: bytes | None = None, logo: bytes | None = None,
           preview: bool = False) -> bytes:
    """
    Render a branded social media image.

    Args:
        template: One of news, center, split, overlay, offer
        brand: Dict with business_name, background, foreground, accent, font, etc.
        copy: Dict with title, description, cta, caption
        photo: Raw image bytes for the main photo
        logo: Raw image bytes for the logo
        preview: If True, generate a placeholder landscape

    Returns:
        PNG image as bytes
    """
    if template not in {t["id"] for t in TEMPLATES}:
        raise ValueError("Choose one of the available templates.")

    SIZES = {
        "square": (1080, 1080),
        "portrait": (1080, 1440),   # 3:4
        "story": (1080, 1920),      # 9:16 Insta Story
        "landscape": (1920, 1080),  # 16:9
    }
    w, h = SIZES.get(brand.get("size", "square"), (1080, 1080))
    bg = brand.get("background", "#F7F2E9")
    fg = brand.get("foreground", "#18243B")
    accent = brand.get("accent", "#D66D45")
    style = brand.get("font", "modern")

    canvas = Image.new("RGB", (w, h), bg)
    draw = ImageDraw.Draw(canvas)

    if photo:
        with Image.open(io.BytesIO(photo)) as image:
            hero = ImageOps.exif_transpose(image).convert("RGB")
    elif preview:
        hero = Image.new("RGB", (1080, 900), "#A8BEB4")
        hd = ImageDraw.Draw(hero)
        hd.ellipse((630, 100, 880, 350), fill="#F0D9A8")
        hd.polygon([(0, 900), (450, 230), (950, 900)], fill="#6B8B80")
        hd.polygon([(430, 900), (850, 390), (1080, 900)], fill="#819F94")
    else:
        raise ValueError("Choose an image before creating the preview.")

    photo_scale = max(0.5, min(1.8, float(brand.get("photo_scale", 1.0))))

    def fit_photo(bw, bh):
        if photo_scale == 1.0:
            return ImageOps.fit(hero, (bw, bh), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))
        scaled_w = max(1, int(bw * photo_scale))
        scaled_h = max(1, int(bh * photo_scale))
        resized = ImageOps.fit(hero, (scaled_w, scaled_h), method=Image.Resampling.LANCZOS, centering=(0.5, 0.5))
        if photo_scale > 1.0:
            left = (scaled_w - bw) // 2
            top = (scaled_h - bh) // 2
            return resized.crop((left, top, left + bw, top + bh))
        frame = Image.new("RGB", (bw, bh), bg)
        frame.paste(resized, ((bw - scaled_w) // 2, (bh - scaled_h) // 2))
        return frame

    def photo_box(box):
        bx, by, bw, bh = map(int, box)
        canvas.paste(fit_photo(bw, bh), (bx, by))

    footer_y = h - 72
    pad = int(w * 0.055)
    inner_w = w - 2 * pad

    if template == "news":
        ph = int(h * (0.42 if copy.get("cta") else 0.48))
        picture = fit_photo(inner_w, ph)
        mask = Image.new("L", (inner_w, ph), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, inner_w - 1, ph - 1), radius=34, fill=255)
        canvas.paste(picture, (pad, 145), mask)
        ty = 145 + ph + 28
        title = (pad, ty, inner_w, 150)
        desc = (pad, ty + 162, inner_w, 105)
        cta = (pad, h - 153, min(550, inner_w), 58)
    elif template == "overlay":
        photo_box((0, 0, w, h))
        layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        for y_pos in range(h):
            ld.line((0, y_pos, w, y_pos), fill=(5, 12, 24, int(110 + 115 * y_pos / h)))
        canvas = Image.alpha_composite(canvas.convert("RGBA"), layer).convert("RGB")
        draw = ImageDraw.Draw(canvas)
        fg = "#FFFFFF"
        title = (pad, int(h * 0.46), inner_w, 210)
        desc = (pad, int(h * 0.46) + 235, inner_w - 40, 130)
        cta = (pad, h - 175, min(620, inner_w), 64)
    elif template == "split":
        photo_x = int(w * 0.53)
        photo_w = w - photo_x - pad
        photo_box((photo_x, 165, photo_w, h - 280))
        left_w = photo_x - pad - 35
        title = (pad, 220, left_w, 260)
        desc = (pad, 510, left_w, 180)
        cta = (pad, h - 215, left_w, 68)
    elif template == "offer":
        draw.rounded_rectangle((35, 150, w - 35, h - 105), radius=38, fill=accent)
        photo_x = int(w * 0.52)
        photo_box((photo_x, 195, w - photo_x - 60, h - 355))
        fg = brand.get("foreground", "#18243B")
        panel_r = photo_x - 20
        draw.rounded_rectangle((pad, 195, panel_r, h - 160), radius=22, fill=bg)
        panel_w = panel_r - pad - 60
        title = (pad + 30, 245, panel_w, 280)
        desc = (pad + 30, 550, panel_w, 150)
        cta = (pad + 30, h - 270, panel_w, 68)
    else:  # center
        photo_box((pad, 160, inner_w, int(h * 0.40)))
        ty = 180 + int(h * 0.40)
        title = (pad + 15, ty, inner_w - 30, 155)
        desc = (pad + 40, ty + 168, inner_w - 80, 100)
        cta_w = min(600, inner_w - 80)
        cta = ((w - cta_w) // 2, h - 160, cta_w, 62)

    # Logo (supports either corner preset OR custom dragged logo_x/logo_y + logo_scale)
    name_x = 60
    position = brand.get("logo_position", "top-left")
    logo_scale = max(0.4, min(2.5, float(brand.get("logo_scale", 1.0))))
    if logo and brand.get("show_logo", True):
        bottom = position.startswith("bottom")
        with Image.open(io.BytesIO(logo)) as image:
            mark = image.convert("RGBA")
            max_w = int(110 * logo_scale)
            max_h = int((70 if bottom else 96) * logo_scale)
            mark.thumbnail((max_w, max_h), Image.Resampling.LANCZOS)
        if brand.get("logo_x") is not None and brand.get("logo_y") is not None:
            lx = max(0, min(w - mark.width, int(float(brand["logo_x"]) * w)))
            ly = max(0, min(h - mark.height, int(float(brand["logo_y"]) * h)))
            canvas.paste(mark, (lx, ly), mark)
        else:
            right = position.endswith("right")
            canvas.paste(mark, (w - pad - mark.width if right else pad, h - 80 if bottom else 42), mark)
            if not bottom and not right:
                name_x = pad + 120

    def paint(*args, **kwargs):
        _text(
            *args, **kwargs, canvas=canvas,
            effect=brand.get("text_effect", "none"),
            effect_color=brand.get("effect_color", "#000000"),
        )

    # Business name header
    paint(draw, brand.get("business_name", "Your business"),
          (name_x, 65, w - name_x - pad - 100, 62), fg,
          brand.get("detail_font") or style, 32, bold=True, max_lines=1)

    scale = max(0.65, min(1.25, float(brand.get("text_scale", 1))))

    # Title
    paint(draw, copy.get("title", ""), title, fg,
          brand.get("title_font") or style,
          int((78 if template != "center" else 66) * scale),
          int(30 * min(scale, 1)), True, template == "center", 4)

    # Description
    paint(draw, copy.get("description", ""), desc, fg,
          brand.get("body_font") or style,
          int(34 * scale), int(22 * min(scale, 1)), False, template == "center", 4)

    # CTA button
    cta_text = copy.get("cta", "")
    if cta_text:
        cx, cy, cw, ch = cta
        draw.rounded_rectangle((cx, cy, cx + cw, cy + ch), radius=ch // 2, fill=accent)
        c = accent.lstrip("#")
        r, g, b = [int(c[i:i + 2], 16) for i in (0, 2, 4)]
        cta_color = "#151515" if 0.299 * r + 0.587 * g + 0.114 * b > 155 else "#FFFFFF"
        paint(draw, cta_text, (cx + 22, cy + 16, cw - 44, ch - 22),
              cta_color, brand.get("detail_font") or style, 26, 18, True, True, 1)

    # Footer / Extra text
    footer_text = copy.get("extra_text") or brand.get("footer", "")
    paint(draw, footer_text, (pad + 120, footer_y, w - 2 * (pad + 120), 45), fg,
          brand.get("detail_font") or style, 22, 16, False, True, 1)

    canvas = _composite_image_layers(canvas, brand.get("image_layers", []))
    out = io.BytesIO()
    canvas.save(out, "PNG", optimize=True)
    return out.getvalue()

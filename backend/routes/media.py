"""Public media URLs. TikTok only pulls photos from a domain verified in its developer portal and
refuses redirects, so images are streamed from this service rather than redirected to storage."""
import re
from fastapi import APIRouter, HTTPException
from fastapi.responses import Response
from auth import supabase
from routes.publish import STORAGE_BUCKET

router = APIRouter(prefix="/api/media", tags=["Media"])

# Unguessable 128-bit names are the access control: only URLs we handed to TikTok resolve.
_NAME = re.compile(r"^[0-9a-f]{32}\.jpg$")


@router.api_route("/tiktok/{name}", methods=["GET", "HEAD"])
def tiktok_image(name: str):
    if not _NAME.match(name):
        raise HTTPException(404, "Not found")
    if not supabase:
        raise HTTPException(503, "Storage is not configured")
    try:
        data = supabase.storage.from_(STORAGE_BUCKET).download(f"tiktok/{name}")
    except Exception:
        raise HTTPException(404, "Not found")
    return Response(
        content=data,
        media_type="image/jpeg",
        headers={"Cache-Control": "public, max-age=3600"},
    )

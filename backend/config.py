"""Application configuration loaded from environment variables."""
import os
from urllib.parse import urlparse
from dotenv import load_dotenv

load_dotenv()

# Supabase (strip any trailing slash or accidental path from SUPABASE_URL)
_raw_supa_url = os.getenv("SUPABASE_URL", "").strip().rstrip("/")
_parsed_supa = urlparse(_raw_supa_url)
SUPABASE_URL = (
    f"{_parsed_supa.scheme}://{_parsed_supa.netloc}"
    if _parsed_supa.scheme and _parsed_supa.netloc
    else _raw_supa_url
)
SUPABASE_KEY = os.getenv("SUPABASE_KEY", "").strip()
SUPABASE_SERVICE_KEY = os.getenv("SUPABASE_SERVICE_KEY", "").strip()
DATABASE_URL = os.getenv("DATABASE_URL", "").strip()

# AI
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
GROQ_MODEL = os.getenv("GROQ_MODEL", "openai/gpt-oss-120b")
FREE_DAILY_AI_LIMIT = int(os.getenv("FREE_DAILY_AI_LIMIT", "1"))

# Social Media - Meta
META_APP_ID = os.getenv("META_APP_ID", "")
META_APP_SECRET = os.getenv("META_APP_SECRET", "")
META_REDIRECT_URI = os.getenv("META_REDIRECT_URI", "")
META_GRAPH_VERSION = os.getenv("META_GRAPH_VERSION", "v21.0")

# Social Media - X (Twitter)
TWITTER_CLIENT_ID = os.getenv("TWITTER_CLIENT_ID", "")
TWITTER_CLIENT_SECRET = os.getenv("TWITTER_CLIENT_SECRET", "")
TWITTER_REDIRECT_URI = os.getenv("TWITTER_REDIRECT_URI", "")

# Social Media - LinkedIn (member profile posting)
LINKEDIN_CLIENT_ID = os.getenv("LINKEDIN_CLIENT_ID", "").strip()
LINKEDIN_CLIENT_SECRET = os.getenv("LINKEDIN_CLIENT_SECRET", "").strip()
LINKEDIN_REDIRECT_URI = os.getenv("LINKEDIN_REDIRECT_URI", "").strip()
# LinkedIn versions its REST API by month (YYYYMM); old versions are retired after ~12 months.
LINKEDIN_API_VERSION = os.getenv("LINKEDIN_API_VERSION", "202611").strip()

# Social Media - TikTok (Content Posting API, Direct Post of photos)
TIKTOK_CLIENT_KEY = os.getenv("TIKTOK_CLIENT_KEY", "").strip()
TIKTOK_CLIENT_SECRET = os.getenv("TIKTOK_CLIENT_SECRET", "").strip()
TIKTOK_REDIRECT_URI = os.getenv("TIKTOK_REDIRECT_URI", "").strip()
# TikTok only pulls photos from a domain/URL prefix verified in the TikTok developer portal
# (not run.app or supabase.co). Point a domain you own at this service and put it here,
# e.g. https://postkit.pakfutball.com
TIKTOK_MEDIA_BASE_URL = os.getenv("TIKTOK_MEDIA_BASE_URL", "").strip().rstrip("/")
# Until TikTok approves the app (audit), every post must be private. Set to "true" after approval.
TIKTOK_AUDITED = os.getenv("TIKTOK_AUDITED", "false").strip().lower() in ("1", "true", "yes")

# Stock Photos
PEXELS_API_KEY = os.getenv("PEXELS_API_KEY", "")

# Image Generation
FONT_DIR = os.getenv("FONT_DIR", "/usr/share/fonts/truetype/dejavu")

# Server
HOST = os.getenv("HOST", "0.0.0.0")
PORT = int(os.getenv("PORT", "8000"))
CORS_ORIGINS = os.getenv("CORS_ORIGINS", "*").split(",")

# Contact address shown on the public Terms / Privacy pages (set this in Cloud Run).
SUPPORT_EMAIL = os.getenv("SUPPORT_EMAIL", "").strip()

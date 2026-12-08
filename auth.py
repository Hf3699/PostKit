"""Supabase JWT authentication for FastAPI."""
from fastapi import HTTPException, Header
from supabase import create_client
from config import SUPABASE_URL, SUPABASE_SERVICE_KEY

supabase = (
    create_client(SUPABASE_URL, SUPABASE_SERVICE_KEY)
    if SUPABASE_URL and SUPABASE_SERVICE_KEY
    else None
)


async def get_current_user(authorization: str = Header(None)) -> dict:
    """Verify Supabase JWT and return user info."""
    if not authorization:
        raise HTTPException(401, "Authorization header required")
    token = authorization.replace("Bearer ", "").strip()
    if not token:
        raise HTTPException(401, "Token required")
    if not supabase:
        raise HTTPException(503, "Auth service not configured")
    try:
        user_response = supabase.auth.get_user(token)
        user = user_response.user
        if not user:
            raise HTTPException(401, "Invalid or expired token")
        return {
            "id": user.id,
            "email": user.email,
            "full_name": (user.user_metadata or {}).get("full_name", ""),
            "avatar_url": (user.user_metadata or {}).get("avatar_url", ""),
        }
    except HTTPException:
        raise
    except Exception as exc:
        print(f"[AUTH] Token verification failed: {type(exc).__name__}: {exc}")
        raise HTTPException(401, f"Invalid or expired token: {exc}")

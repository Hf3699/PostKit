"""Database connection using SQLAlchemy + Supabase Postgres."""
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker, Session
from config import DATABASE_URL

engine = (
    create_engine(DATABASE_URL, pool_size=5, max_overflow=10, pool_pre_ping=True)
    if DATABASE_URL
    else None
)
SessionLocal = (
    sessionmaker(bind=engine, autocommit=False, autoflush=False) if engine else None
)


def run_migrations() -> None:
    """Apply additive compatibility columns once at service startup."""
    if engine is None:
        return
    with engine.begin() as connection:
        connection.execute(text(
            "ALTER TABLE profiles ADD COLUMN IF NOT EXISTS onboarding_skipped BOOLEAN DEFAULT FALSE"
        ))
        connection.execute(text(
            "ALTER TABLE user_templates ADD COLUMN IF NOT EXISTS design_data JSONB DEFAULT '{}'"
        ))
        connection.execute(text(
            "ALTER TABLE user_templates ADD COLUMN IF NOT EXISTS preview_image TEXT"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_by_platform JSONB DEFAULT '{}'"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_errors JSONB DEFAULT '{}'"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS comments_count_by_platform JSONB DEFAULT '{}'"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS comments_errors JSONB DEFAULT '{}'"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS latest_comments_cache JSONB DEFAULT '[]'"
        ))
        connection.execute(text(
            "ALTER TABLE posts ADD COLUMN IF NOT EXISTS image_base64 TEXT"
        ))
        connection.execute(text(
            "ALTER TABLE social_accounts ADD COLUMN IF NOT EXISTS metrics_access_token TEXT"
        ))
        connection.execute(text(
            "ALTER TABLE social_accounts ADD COLUMN IF NOT EXISTS token_expires_at TIMESTAMPTZ"
        ))
        # TikTok access tokens last 24h and are renewed with the refresh token, so the
        # access-token expiry is tracked separately (token_expires_at = refresh-token expiry).
        connection.execute(text(
            "ALTER TABLE social_accounts ADD COLUMN IF NOT EXISTS access_token_expires_at TIMESTAMPTZ"
        ))


def get_db() -> Session:
    """FastAPI dependency that yields a database session."""
    if not SessionLocal:
        from fastapi import HTTPException

        raise HTTPException(503, "Database not configured")
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

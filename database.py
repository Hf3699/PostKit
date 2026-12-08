"""Database connection using SQLAlchemy + Supabase Postgres."""
from sqlalchemy import create_engine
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

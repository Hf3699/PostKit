# Social Marketing App — Python Backend

AI-powered social media marketing backend with:
- 🤖 AI caption generation (Groq / Llama 3.3)
- 🖼️ Template-based branded image generation (Pillow — 5 templates)
- 📱 Multi-platform publishing (Facebook, Instagram, X)
- 🔐 Supabase auth (JWT verification)
- 🎨 Brand settings management
- 📷 Pexels stock photo search

## Quick Start

```bash
# 1. Create virtual environment
python -m venv venv
source venv/bin/activate

# 2. Install dependencies
pip install -r requirements.txt

# 3. Configure environment
cp .env.example .env
# Edit .env with your Supabase, Groq, and social media credentials

# 4. Set up database
# Copy init_db.sql contents → paste into Supabase SQL Editor → Run

# 5. Run the server
python main.py
# Server starts at http://localhost:8000
# API docs at http://localhost:8000/docs
```

## API Endpoints

| Endpoint | Method | Description |
|---|---|---|
| `/api/design/templates` | GET | List available image templates |
| `/api/design/generate-caption` | POST | AI-generate caption from brief |
| `/api/design/generate-image` | POST | Generate preview image |
| `/api/design/render` | POST | Render final image with photo + brand |
| `/api/design/stock` | GET | Search Pexels stock photos |
| `/api/social/accounts` | GET | List connected accounts |
| `/api/social/meta/auth-url` | GET | Get Meta OAuth URL |
| `/api/social/meta/connect` | POST | Connect Facebook/Instagram |
| `/api/social/twitter/auth-url` | GET | Get X OAuth URL |
| `/api/social/twitter/connect` | POST | Connect X account |
| `/api/publish/` | POST | Publish to selected accounts |
| `/api/publish/history` | GET | Get publishing history |
| `/api/brand/` | GET/PUT | Get/save brand settings |

## Deployment (Railway)

1. Push to GitHub
2. Connect repo to [Railway](https://railway.app)
3. Set environment variables from `.env.example`
4. Railway auto-detects the Dockerfile and deploys

## Architecture

Extracted from BusinessGPT marketing module — zero company dependencies.
Uses Supabase Postgres directly via SQLAlchemy.
Flutter app authenticates via Supabase Auth and sends JWT to this backend.

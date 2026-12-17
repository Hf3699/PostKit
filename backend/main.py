"""
Social Marketing App — FastAPI Backend
AI-powered social media marketing: caption generation, template images,
multi-platform publishing, inbox comments, scheduling & daily AI quota.
"""
from contextlib import asynccontextmanager
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.gzip import GZipMiddleware
from config import CORS_ORIGINS, HOST, PORT
from database import run_migrations
from routes import design, social, publish, brand, user, assistant, inbox, templates, posts, media, legal

@asynccontextmanager
async def lifespan(_app: FastAPI):
    run_migrations()
    yield


app = FastAPI(
    title="Social Marketing API",
    description="AI-powered social media marketing — caption generation, template-based images, multi-platform publishing",
    version="1.1.0",
    lifespan=lifespan,
)
app.add_middleware(GZipMiddleware, minimum_size=1000)

app.add_middleware(
    CORSMiddleware,
    allow_origins=CORS_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Register route modules
app.include_router(user.router)
app.include_router(assistant.router)
app.include_router(design.router)
app.include_router(social.router)
app.include_router(publish.router)
app.include_router(brand.router)
app.include_router(inbox.router)
app.include_router(templates.router)
app.include_router(posts.router)
app.include_router(media.router)
app.include_router(legal.router)


@app.get("/")
def root(request: Request):
    # Browsers (and platform app reviewers) get the public landing page; API clients keep the JSON status.
    if "text/html" in request.headers.get("accept", ""):
        return legal.landing_page()
    return {"status": "ok", "app": "Social Marketing API", "version": "1.1.0"}


@app.get("/health")
def health():
    return {"status": "healthy"}


if __name__ == "__main__":
    import uvicorn
    uvicorn.run("main:app", host=HOST, port=PORT, reload=True)

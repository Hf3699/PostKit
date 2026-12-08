"""
Social Marketing App — FastAPI Backend
AI-powered social media marketing: caption generation, template images,
multi-platform publishing, inbox comments, scheduling & daily AI quota.
"""
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from config import CORS_ORIGINS, HOST, PORT
from routes import design, social, publish, brand, user, assistant, inbox, templates, posts

app = FastAPI(
    title="Social Marketing API",
    description="AI-powered social media marketing — caption generation, template-based images, multi-platform publishing",
    version="1.1.0",
)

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


@app.get("/")
def root():
    return {"status": "ok", "app": "Social Marketing API", "version": "1.1.0"}


@app.get("/health")
def health():
    return {"status": "healthy"}


if __name__ == "__main__":
    import uvicorn
    uvicorn.run("main:app", host=HOST, port=PORT, reload=True)

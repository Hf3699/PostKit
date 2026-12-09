"""
Facebook Page + Instagram Business publishing via Meta Graph API.
Extracted from BusinessGPT meta_service.py — standalone, no ORM dependencies.

Required env vars: META_APP_ID, META_APP_SECRET, META_REDIRECT_URI, META_GRAPH_VERSION
"""
import requests
from urllib.parse import urlparse
from config import META_APP_ID, META_APP_SECRET, META_REDIRECT_URI, META_GRAPH_VERSION

GRAPH_BASE = f"https://graph.facebook.com/{META_GRAPH_VERSION}"

SCOPES = [
    "pages_show_list",
    "business_management",
    "pages_read_engagement",
    "pages_read_user_content",
    "pages_manage_posts",
    "pages_manage_engagement",
    "instagram_basic",
    "instagram_manage_comments",
    "instagram_content_publish",
]


def get_oauth_url(state: str) -> str:
    """Generate Meta OAuth URL for user authorization."""
    scope_str = ",".join(SCOPES)
    return (
        f"https://www.facebook.com/{META_GRAPH_VERSION}/dialog/oauth"
        f"?client_id={META_APP_ID}&redirect_uri={META_REDIRECT_URI}"
        f"&state={state}&scope={scope_str}"
    )


def exchange_code_for_token(code: str) -> str:
    """Exchange OAuth code for a short-lived user token."""
    resp = requests.get(f"{GRAPH_BASE}/oauth/access_token", params={
        "client_id": META_APP_ID,
        "client_secret": META_APP_SECRET,
        "redirect_uri": META_REDIRECT_URI,
        "code": code,
    })
    resp.raise_for_status()
    return resp.json()["access_token"]


def get_long_lived_token(short_lived_token: str) -> str:
    """Exchange for a ~60 day user token. Page tokens derived from this don't expire."""
    resp = requests.get(f"{GRAPH_BASE}/oauth/access_token", params={
        "grant_type": "fb_exchange_token",
        "client_id": META_APP_ID,
        "client_secret": META_APP_SECRET,
        "fb_exchange_token": short_lived_token,
    })
    resp.raise_for_status()
    return resp.json()["access_token"]


def list_pages(user_token: str) -> list[dict]:
    """List pages this user administers with their Page access tokens."""
    params = {"access_token": user_token, "limit": 100}
    pages, seen = [], set()
    while True:
        resp = requests.get(f"{GRAPH_BASE}/me/accounts", params=params, timeout=30)
        resp.raise_for_status()
        payload = resp.json()
        pages.extend(payload.get("data", []))
        paging = payload.get("paging", {})
        cursor = paging.get("cursors", {}).get("after")
        if not paging.get("next") or not cursor or cursor in seen:
            return pages
        seen.add(cursor)
        params["after"] = cursor


def get_linked_instagram_id(page_id: str, page_token: str) -> str | None:
    """Get the Instagram Business Account ID linked to a Facebook Page."""
    resp = requests.get(f"{GRAPH_BASE}/{page_id}", params={
        "fields": "instagram_business_account",
        "access_token": page_token,
    }, timeout=30)
    resp.raise_for_status()
    ig = resp.json().get("instagram_business_account")
    return ig["id"] if ig else None


def _graph_json(response):
    """Parse Graph API response, raising on errors."""
    try:
        payload = response.json()
    except ValueError:
        raise ValueError(f"Meta returned HTTP {response.status_code}")
    if not response.ok or payload.get("error"):
        error = payload.get("error", {})
        message = str(error.get("message", "Request failed"))
        raise ValueError(f"Meta error {error.get('code', response.status_code)}: {message}")
    return payload


def publish_to_page(page_id: str, page_token: str, message: str,
                    image_bytes: bytes | None = None) -> str:
    """Publish a post (text or photo) to a Facebook Page. Returns post ID."""
    if image_bytes:
        resp = requests.post(
            f"{GRAPH_BASE}/{page_id}/photos",
            data={"caption": message, "access_token": page_token},
            files={"source": ("post.png", image_bytes, "image/png")},
            timeout=60,
        )
    else:
        resp = requests.post(
            f"{GRAPH_BASE}/{page_id}/feed",
            data={"message": message, "access_token": page_token},
            timeout=30,
        )
    payload = _graph_json(resp)
    return payload.get("post_id") or payload["id"]


def publish_to_instagram(ig_account_id: str, page_token: str,
                         caption: str, image_url: str) -> str:
    """Publish a photo to Instagram (requires a publicly accessible image URL)."""
    if urlparse(image_url).scheme not in ("https", "http"):
        raise ValueError("Instagram requires a publicly accessible image URL")

    container = requests.post(f"{GRAPH_BASE}/{ig_account_id}/media", data={
        "image_url": image_url,
        "caption": caption,
        "access_token": page_token,
    }, timeout=30)
    creation_id = _graph_json(container)["id"]

    publish = requests.post(f"{GRAPH_BASE}/{ig_account_id}/media_publish", data={
        "creation_id": creation_id,
        "access_token": page_token,
    }, timeout=30)
    return _graph_json(publish)["id"]


def fetch_comments(post_id: str, page_token: str, platform: str) -> list[dict]:
    """Fetch comments on a post."""
    fields = "id,from,message,created_time" if platform == "facebook" else "id,username,text,timestamp"
    params = {"fields": fields, "access_token": page_token, "limit": 100}
    comments = []
    seen = set()
    while True:
        payload = _graph_json(requests.get(
            f"{GRAPH_BASE}/{post_id}/comments", params=params, timeout=30
        ))
        comments.extend(payload.get("data", []))
        paging = payload.get("paging", {})
        cursor = paging.get("cursors", {}).get("after")
        if not paging.get("next") or not cursor or cursor in seen:
            break
        seen.add(cursor)
        params["after"] = cursor
    return comments


def reply_to_comment(comment_id: str, page_token: str,
                     reply_text: str, platform: str) -> str:
    """Reply to a comment on Facebook or Instagram."""
    endpoint = "comments" if platform == "facebook" else "replies"
    resp = requests.post(f"{GRAPH_BASE}/{comment_id}/{endpoint}", data={
        "message": reply_text, "access_token": page_token,
    }, timeout=30)
    return _graph_json(resp)["id"]

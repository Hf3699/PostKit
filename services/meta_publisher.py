"""
Facebook Page + Instagram Business publishing via Meta Graph API.
Extracted from BusinessGPT meta_service.py — standalone, no ORM dependencies.

Required env vars: META_APP_ID, META_APP_SECRET, META_REDIRECT_URI, META_GRAPH_VERSION
"""
import requests
import logging
from urllib.parse import urlparse
from config import META_APP_ID, META_APP_SECRET, META_REDIRECT_URI, META_GRAPH_VERSION

GRAPH_BASE = f"https://graph.facebook.com/{META_GRAPH_VERSION}"
logger = logging.getLogger(__name__)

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
        f"&state={state}&scope={scope_str}&auth_type=rerequest"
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


def _graph_list(path: str, user_token: str, fields: str = "id,name,access_token,tasks") -> list[dict]:
    params = {"access_token": user_token, "fields": fields, "limit": 100}
    items, seen = [], set()
    while True:
        resp = requests.get(f"{GRAPH_BASE}/{path}", params=params, timeout=30)
        payload = _graph_json(resp)
        items.extend(payload.get("data", []))
        paging = payload.get("paging", {})
        cursor = paging.get("cursors", {}).get("after")
        if not paging.get("next") or not cursor or cursor in seen:
            return items
        seen.add(cursor)
        params["after"] = cursor


def list_pages(user_token: str) -> list[dict]:
    """List Pages available directly or through the user's business portfolios."""
    pages = _graph_list("me/accounts", user_token)
    page_ids = {str(page["id"]) for page in pages}

    try:
        businesses = _graph_list("me/businesses", user_token, fields="id")
    except Exception as e:
        logger.warning("Meta business Page lookup unavailable (%s)", type(e).__name__)
        return pages

    for business in businesses:
        for edge in ("owned_pages", "client_pages"):
            try:
                business_pages = _graph_list(
                    f"{business['id']}/{edge}", user_token,
                )
                for page in business_pages:
                    page_id = str(page.get("id", ""))
                    if page_id and page_id not in page_ids:
                        if not page.get("access_token"):
                            token_data = _graph_json(requests.get(
                                f"{GRAPH_BASE}/{page_id}",
                                params={"fields": "id,name,access_token", "access_token": user_token},
                                timeout=30,
                            ))
                            page.update(token_data)
                        if page.get("access_token"):
                            pages.append(page)
                            page_ids.add(page_id)
            except Exception as e:
                logger.warning(
                    "Meta %s lookup failed for business %s (%s)",
                    edge, business.get("id"), type(e).__name__,
                )
    return pages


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
        logger.warning("Meta Graph API error response status=%s payload=%s", response.status_code, payload)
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
    if image_bytes:
        if not payload.get("post_id"):
            raise ValueError("Meta did not return the Facebook Page post ID")
        return payload["post_id"]
    return payload["id"]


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


def fetch_post_metrics(post_id: str, access_token: str, platform: str) -> dict:
    """Read publish metrics using the token required by the platform's Graph API."""
    if platform == "facebook":
        response = requests.get(
            f"{GRAPH_BASE}/{post_id}",
            params={
                "fields": "likes.summary(true),comments.limit(3).order(reverse_chronological).summary(true){id,from,message,created_time}",
                "access_token": access_token,
            },
            timeout=30,
        )
        payload = _graph_json(response)
        logger.info("Meta Facebook metrics post=%s response=%s", post_id, payload)
        likes = payload.get("likes", {}).get("summary", {}).get("total_count")
        comments_edge = payload.get("comments", {})
        comments = [
            {
                "id": item.get("id"),
                "author": (item.get("from") or {}).get("name") or "User",
                "text": item.get("message", ""),
                "platform": platform,
                "created_at": item.get("created_time"),
            }
            for item in comments_edge.get("data", [])
        ]
        return {
            "likes": likes,
            "comments": comments_edge.get("summary", {}).get("total_count"),
            "latest_comments": comments,
        }

    if platform == "instagram":
        response = requests.get(
            f"{GRAPH_BASE}/{post_id}",
            params={
                "fields": "like_count,comments_count",
                "access_token": access_token,
            },
            timeout=30,
        )
        payload = _graph_json(response)
        comments_response = requests.get(
            f"{GRAPH_BASE}/{post_id}/comments",
            params={
                "fields": "id,username,text,timestamp",
                "limit": 3,
                "access_token": access_token,
            },
            timeout=30,
        )
        comments_payload = _graph_json(comments_response)
        logger.info(
            "Meta Instagram metrics media=%s response=%s comments=%s",
            post_id,
            payload,
            comments_payload,
        )
        return {
            "likes": payload.get("like_count"),
            "comments": payload.get("comments_count"),
            "latest_comments": [
                {
                    "id": item.get("id"),
                    "author": item.get("username") or "User",
                    "text": item.get("text", ""),
                    "platform": platform,
                    "created_at": item.get("timestamp"),
                }
                for item in comments_payload.get("data", [])
            ],
        }

    raise ValueError(f"Unsupported Meta platform: {platform}")


def reply_to_comment(comment_id: str, page_token: str,
                     reply_text: str, platform: str) -> str:
    """Reply to a comment on Facebook or Instagram."""
    endpoint = "comments" if platform == "facebook" else "replies"
    resp = requests.post(f"{GRAPH_BASE}/{comment_id}/{endpoint}", data={
        "message": reply_text, "access_token": page_token,
    }, timeout=30)
    return _graph_json(resp)["id"]

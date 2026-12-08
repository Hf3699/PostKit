"""
X (Twitter) API v2 publishing via OAuth 2.0 PKCE.
Extracted from BusinessGPT twitter_service.py — standalone.

Required env vars: TWITTER_CLIENT_ID, TWITTER_CLIENT_SECRET, TWITTER_REDIRECT_URI
"""
import base64
import hashlib
import secrets
import requests
from config import TWITTER_CLIENT_ID, TWITTER_CLIENT_SECRET, TWITTER_REDIRECT_URI

SCOPES = "tweet.read tweet.write users.read offline.access"

# In-memory PKCE store — use Redis/DB in production for multi-instance safety
_pkce_store: dict[str, str] = {}


def get_oauth_url(state: str) -> str:
    """Generate X OAuth 2.0 authorization URL with PKCE."""
    code_verifier = secrets.token_urlsafe(64)[:128]
    code_challenge = base64.urlsafe_b64encode(
        hashlib.sha256(code_verifier.encode()).digest()
    ).decode().rstrip("=")
    _pkce_store[state] = code_verifier

    return (
        "https://twitter.com/i/oauth2/authorize"
        f"?response_type=code&client_id={TWITTER_CLIENT_ID}&redirect_uri={TWITTER_REDIRECT_URI}"
        f"&scope={SCOPES.replace(' ', '%20')}&state={state}"
        f"&code_challenge={code_challenge}&code_challenge_method=S256"
    )


def exchange_code_for_token(code: str, state: str) -> dict:
    """Exchange OAuth code for access + refresh tokens."""
    code_verifier = _pkce_store.pop(state, None)
    if not code_verifier:
        raise ValueError("Invalid or expired state parameter")
    resp = requests.post(
        "https://api.twitter.com/2/oauth2/token",
        data={
            "grant_type": "authorization_code",
            "code": code,
            "client_id": TWITTER_CLIENT_ID,
            "redirect_uri": TWITTER_REDIRECT_URI,
            "code_verifier": code_verifier,
        },
        auth=(TWITTER_CLIENT_ID, TWITTER_CLIENT_SECRET),
    )
    resp.raise_for_status()
    return resp.json()


def refresh_access_token(refresh_token: str) -> dict:
    """Refresh an expired access token."""
    resp = requests.post(
        "https://api.twitter.com/2/oauth2/token",
        data={
            "grant_type": "refresh_token",
            "refresh_token": refresh_token,
            "client_id": TWITTER_CLIENT_ID,
        },
        auth=(TWITTER_CLIENT_ID, TWITTER_CLIENT_SECRET),
    )
    resp.raise_for_status()
    return resp.json()


def get_me(access_token: str) -> dict:
    """Get the authenticated user's profile."""
    resp = requests.get(
        "https://api.twitter.com/2/users/me",
        headers={"Authorization": f"Bearer {access_token}"},
    )
    resp.raise_for_status()
    return resp.json()["data"]


def post_tweet(access_token: str, text: str) -> str:
    """Post a tweet, returns the tweet ID."""
    resp = requests.post(
        "https://api.twitter.com/2/tweets",
        headers={"Authorization": f"Bearer {access_token}"},
        json={"text": text},
    )
    resp.raise_for_status()
    return resp.json()["data"]["id"]


def reply_to_tweet(access_token: str, in_reply_to_tweet_id: str, text: str) -> str:
    """Reply to a tweet."""
    resp = requests.post(
        "https://api.twitter.com/2/tweets",
        headers={"Authorization": f"Bearer {access_token}"},
        json={"text": text, "reply": {"in_reply_to_tweet_id": in_reply_to_tweet_id}},
    )
    resp.raise_for_status()
    return resp.json()["data"]["id"]

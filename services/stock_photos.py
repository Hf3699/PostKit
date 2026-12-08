"""Pexels stock photo search and download."""
import requests
from config import PEXELS_API_KEY


def search(query: str, per_page: int = 8) -> list[dict]:
    """Search Pexels for stock photos. Returns empty list if not configured."""
    if not PEXELS_API_KEY:
        return []
    try:
        resp = requests.get(
            "https://api.pexels.com/v1/search",
            params={"query": query, "per_page": per_page, "orientation": "square"},
            headers={"Authorization": PEXELS_API_KEY},
            timeout=15,
        )
        if resp.status_code == 429:
            return []
        resp.raise_for_status()
        return [
            {
                "id": p["id"],
                "preview": p["src"]["medium"],
                "large": p["src"]["large2x"],
                "name": p.get("alt") or query,
                "photographer": p["photographer"],
                "source_url": p["url"],
            }
            for p in resp.json().get("photos", [])
        ]
    except requests.RequestException:
        return []


def download(photo_url: str) -> bytes | None:
    """Download a stock photo by URL. Returns None on failure."""
    try:
        with requests.get(photo_url, stream=True, timeout=20) as resp:
            if resp.status_code != 200:
                return None
            data = bytearray()
            for chunk in resp.iter_content(65536):
                data.extend(chunk)
                if len(data) > 10 * 1024 * 1024:
                    return None
            return bytes(data)
    except requests.RequestException:
        return None

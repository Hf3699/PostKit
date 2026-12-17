"""Public pages (landing, terms, privacy). Platform app reviews (TikTok, LinkedIn, Meta) require these URLs."""
import html
import re
from pathlib import Path
from fastapi import APIRouter, HTTPException
from fastapi.responses import HTMLResponse, PlainTextResponse
from config import SUPPORT_EMAIL

router = APIRouter(tags=["Legal"], include_in_schema=False)

APP = "PostKit"
UPDATED = "December 2026"

_STYLE = """
body{font-family:-apple-system,Segoe UI,Roboto,Helvetica,Arial,sans-serif;line-height:1.6;color:#1a1a1a;
background:#fff;margin:0}
main{max-width:720px;margin:0 auto;padding:32px 20px 64px}
h1{font-size:28px;margin:0 0 4px}h2{font-size:19px;margin-top:28px}
nav a{margin-right:16px;color:#0b5fff;text-decoration:none}
.muted{color:#666;font-size:14px}
@media (prefers-color-scheme: dark){body{background:#111;color:#eee}.muted{color:#aaa}nav a{color:#7aa7ff}}
"""


def _contact() -> str:
    if SUPPORT_EMAIL:
        e = html.escape(SUPPORT_EMAIL)
        return f'<a href="mailto:{e}">{e}</a>'
    return "the support contact listed in the app"


def _page(title: str, body: str) -> HTMLResponse:
    return HTMLResponse(f"""<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>{html.escape(title)} · {APP}</title>
<style>{_STYLE}</style></head><body><main>
<nav><a href="/">Home</a><a href="/terms">Terms of Service</a><a href="/privacy">Privacy Policy</a></nav>
{body}
</main></body></html>""")


def landing_page() -> HTMLResponse:
    return _page(APP, f"""
<h1>{APP}</h1>
<p>{APP} helps creators and small publishers write captions, design post images from templates, and publish them
to their own social accounts from one mobile app.</p>
<h2>What it does</h2>
<ul>
<li>Draft captions and post images (including free template-based images).</li>
<li>Connect your own Instagram, Facebook, LinkedIn and TikTok accounts using each platform's official login.</li>
<li>Review every post and choose its settings before anything is published.</li>
</ul>
<h2>How it works</h2>
<ol>
<li>Sign in to the {APP} app and connect your social accounts with each platform's official login.</li>
<li>Write a caption and pick or create an image.</li>
<li>Review the post, choose its settings, and confirm. Only then is it sent to the platform.</li>
</ol>
<h2>TikTok</h2>
<p>When you connect TikTok, {APP} uses TikTok's official Login Kit and Content Posting API. A post is only
sent after you choose who can view it, review the settings and confirm. {APP} never posts without your action.</p>
<p class="muted">Questions: {_contact()}</p>
<p class="muted"><a href="/terms">Terms of Service</a> · <a href="/privacy">Privacy Policy</a></p>""")


@router.get("/terms")
def terms():
    return _page("Terms of Service", f"""
<h1>Terms of Service</h1><p class="muted">Last updated {UPDATED}</p>
<p>These terms apply to your use of {APP}. By using the app you agree to them.</p>
<h2>The service</h2>
<p>{APP} lets you create posts and publish them to social media accounts that you connect. You stay in control:
posts are only published when you choose to publish them.</p>
<h2>Your accounts and content</h2>
<ul>
<li>You may only connect accounts you own or are authorised to manage.</li>
<li>You are responsible for the content you publish and for following the rules of each platform
(for example TikTok's Community Guidelines and Music Usage Confirmation, and Branded Content Policy
where you label paid or promotional content).</li>
<li>You keep ownership of your content. You give {APP} permission to process it and send it to the platforms
you choose, only to provide the service.</li>
</ul>
<h2>Third-party platforms</h2>
<p>Publishing depends on third-party platforms and their APIs. They can change or limit their services, and
{APP} cannot guarantee that a post will be accepted, shown, or visible to everyone.</p>
<h2>Acceptable use</h2>
<p>Do not use {APP} to publish unlawful, deceptive or infringing content, to spam, or to
get around platform rules or limits.</p>
<h2>Disconnecting and ending use</h2>
<p>You can disconnect any account in the app at any time, and you can also revoke {APP}'s access from the
platform's own settings (for TikTok: Settings and privacy, Security and permissions, Apps and services).
We may suspend access if these terms or a platform's rules are broken.</p>
<h2>Disclaimer</h2>
<p>The service is provided "as is" without warranties. To the extent the law allows, {APP} is not liable for
indirect or consequential losses.</p>
<h2>Contact</h2><p>{_contact()}</p>""")


@router.get("/privacy")
def privacy():
    return _page("Privacy Policy", f"""
<h1>Privacy Policy</h1><p class="muted">Last updated {UPDATED}</p>
<p>This policy explains what {APP} collects and how it is used.</p>
<h2>What we collect</h2>
<ul>
<li><b>Your {APP} account:</b> your email address and name, used to sign you in.</li>
<li><b>Connected social accounts:</b> when you connect TikTok, Instagram, Facebook or LinkedIn we receive the
account's ID and display name, and access tokens that let {APP} publish on your behalf.
For TikTok this is limited to the permissions you approve (basic profile and posting).</li>
<li><b>Content you create:</b> captions and images you choose to publish, and a record of publishing attempts
and their results.</li>
</ul>
<h2>How we use it</h2>
<ul>
<li>To show your connected account and let you publish posts you have reviewed and confirmed.</li>
<li>To send your post to the platform you chose. For TikTok, the image you post is converted to JPEG and
stored on our storage so TikTok can download it from our server.</li>
<li>We do not sell your data, use it for advertising, or share it with anyone other than the platforms you
choose to publish to and the infrastructure providers that host the service.</li>
</ul>
<h2>Access tokens</h2>
<p>Tokens are kept on our servers and used only to publish and to read your account's basic details.
Disconnecting an account in the app stops {APP} from using it. You can also revoke access in the platform's
own settings at any time.</p>
<h2>Retention and deletion</h2>
<p>You can ask us to delete your account and the data linked to it by contacting {_contact()}. We keep
publishing records only as long as needed to run the service.</p>
<h2>Children</h2><p>{APP} is not intended for children under 13 and we do not knowingly collect their data.</p>
<h2>Contact</h2><p>{_contact()}</p>""")


VERIFICATION_DIR = Path(__file__).resolve().parent.parent / "verification"
_SAFE_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._=-]{0,150}$")


@router.get("/{name}.txt")
def verification_file(name: str):
    """Serve platform ownership-verification files (e.g. TikTok's URL-prefix signature file)."""
    if not _SAFE_NAME.match(name) or ".." in name:
        raise HTTPException(404, "Not found")
    path = VERIFICATION_DIR / f"{name}.txt"
    if not path.is_file():
        raise HTTPException(404, "Not found")
    return PlainTextResponse(path.read_text(encoding="utf-8"))

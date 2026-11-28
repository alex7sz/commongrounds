"""Anti-scam helpers for charity accounts: hosts, look-alike detection, website ownership proof, rate limiting."""
import difflib
import http.client
import ipaddress
import re
import socket
import time
from collections import defaultdict, deque
from urllib.parse import urlparse

from fastapi import HTTPException, Request

PROOF_PATH = "/.well-known/common-ground.txt"

# Third-party donation platforms a charity may use instead of its own site.
DONATION_PLATFORMS = {"paypal.me", "paypal.com", "betterplace.org", "gofundme.com", "ko-fi.com", "buymeacoffee.com", "spenden.de"}


def host_of(url: str) -> str:
    return (urlparse(url.strip()).hostname or "").lower().removeprefix("www.")


def name_key(legal_name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", legal_name.lower())


def same_site(a: str, b: str) -> bool:
    return bool(a) and bool(b) and (a == b or a.endswith("." + b) or b.endswith("." + a))


def donation_host_ok(donation_host: str, website_host: str) -> bool:
    return same_site(donation_host, website_host) or any(
        donation_host == p or donation_host.endswith("." + p) for p in DONATION_PLATFORMS
    )


def _main_label(host: str) -> str:
    parts = host.split(".")
    return parts[-2] if len(parts) >= 2 else host


def looks_like(existing_host: str, existing_key: str, host: str, key: str) -> bool:
    """True for near-duplicates (typosquatting) of another charity; exact duplicates are caught by unique indexes."""
    if host != existing_host and difflib.SequenceMatcher(None, _main_label(host), _main_label(existing_host)).ratio() >= 0.85:
        return True
    return key != existing_key and difflib.SequenceMatcher(None, key, existing_key).ratio() >= 0.9


def fetch_proof(host: str) -> str:
    """Downloads the proof file from the charity's own site. HTTPS only, public IPs only, no redirects, tiny body."""
    try:
        infos = socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
    except OSError:
        return ""
    if not infos or not all(ipaddress.ip_address(i[4][0]).is_global for i in infos):
        return ""
    try:
        conn = http.client.HTTPSConnection(host, timeout=5)
        conn.request("GET", PROOF_PATH, headers={"User-Agent": "CommonGroundVerifier/1"})
        resp = conn.getresponse()
        return resp.read(2048).decode("utf-8", "ignore") if resp.status == 200 else ""
    except (OSError, http.client.HTTPException):
        return ""


_hits: dict[tuple[str, str], deque[float]] = defaultdict(deque)


def rate_limit(limit: int = 30, window: float = 60.0):
    """Per-IP, per-route sliding window (in memory, so per process; fine for one server)."""
    def check(request: Request) -> None:
        key = (request.client.host if request.client else "?", request.url.path)
        now, q = time.monotonic(), _hits[key]
        while q and now - q[0] > window:
            q.popleft()
        if len(q) >= limit:
            raise HTTPException(status_code=429, detail="Too many attempts. Try again in a minute.")
        q.append(now)
    return check

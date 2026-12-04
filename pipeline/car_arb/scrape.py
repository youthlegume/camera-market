"""Fetch pages through firecrawl-local, one at a time, with a same-day disk cache."""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys
import time
from datetime import date
from pathlib import Path

from .config import DATA

_last_fetch = 0.0


def _binary() -> str:
    found = shutil.which("firecrawl-local") or str(Path.home() / ".cargo/bin/firecrawl-local")
    if not Path(found).exists():
        sys.exit("firecrawl-local not found. Install it with: cargo install firecrawl-local --locked")
    return found


def cache_path(url: str, day: date) -> Path:
    slug = re.sub(r"[^a-z0-9]+", "-", url.lower().split("://", 1)[-1]).strip("-")[:150]
    return DATA / "raw" / day.isoformat() / f"{slug}.md"


def fetch_markdown(url: str, *, delay: float, refresh: bool = False, offline: bool = False) -> str | None:
    """Markdown for `url`, from today's cache when present. None on failure."""
    global _last_fetch
    path = cache_path(url, date.today())
    if path.exists() and not refresh:
        return path.read_text()
    if offline:
        return None

    wait = _last_fetch + delay - time.monotonic()
    if wait > 0:
        time.sleep(wait)
    _last_fetch = time.monotonic()

    try:
        proc = subprocess.run(
            [_binary(), "scrape", url, "--markdown", "--timeout", "45000"],
            capture_output=True,
            text=True,
            timeout=120,
            env={**os.environ, "NO_COLOR": "1"},
        )
    except subprocess.TimeoutExpired:
        print(f"  timeout: {url}", file=sys.stderr)
        return None
    if proc.returncode != 0 or not proc.stdout.strip():
        print(f"  failed ({proc.returncode}): {url}\n    {proc.stderr.strip()[:300]}", file=sys.stderr)
        return None
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(proc.stdout)
    return proc.stdout

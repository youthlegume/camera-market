"""Files under the site directory. History lives next to the published API so one git branch holds both."""
from __future__ import annotations

import json
import tomllib
from datetime import datetime, timezone
from pathlib import Path

PIPELINE = Path(__file__).resolve().parent.parent


def catalog() -> list[dict]:
    return tomllib.loads((PIPELINE / "catalog.toml").read_text())["model"]


def config() -> dict:
    return tomllib.loads((PIPELINE / "config.toml").read_text())


class Site:
    def __init__(self, root: Path):
        self.root = Path(root)

    def _read(self, rel: str, default):
        p = self.root / rel
        return json.loads(p.read_text()) if p.exists() else default

    def _write(self, rel: str, data, indent=None):
        p = self.root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        tmp = p.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=indent, separators=None if indent else (",", ":")))
        tmp.replace(p)

    def history(self, mid: str) -> list[dict]:
        return self._read(f"data/history/{mid}.json", {"sales": []})["sales"]

    def save_history(self, mid: str, sales: list[dict]):
        self._write(f"data/history/{mid}.json", {"sales": sales})

    def open_items(self, mid: str) -> list[dict]:
        return self._read(f"data/open/{mid}.json", {"items": []})["items"]

    def save_open(self, mid: str, items: list[dict]):
        self._write(f"data/open/{mid}.json", {"fetched": now_iso(), "items": items})

    def photos(self, mid: str) -> list[dict]:
        return self._read(f"data/photos/{mid}.json", {"photos": []})["photos"]

    def save_photos(self, mid: str, photos: list[dict]):
        self._write(f"data/photos/{mid}.json", {"fetched": now_iso(), "photos": photos})

    def social(self, mid: str) -> dict:
        return self._read(f"data/social/{mid}.json", {})

    def save_social(self, mid: str, rec: dict):
        self._write(f"data/social/{mid}.json", rec)

    def media(self) -> dict:
        return self._read("data/media.json", {})

    def save_media(self, media: dict):
        self._write("data/media.json", media, indent=1)

    def fx(self) -> dict:
        return self._read("data/fx.json", {})

    def save_fx(self, fx: dict):
        self._write("data/fx.json", fx, indent=1)

    def publish(self, rel: str, data):
        self._write(f"api/{rel}", data)


def now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()

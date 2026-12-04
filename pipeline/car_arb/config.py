from __future__ import annotations

import tomllib
from pathlib import Path

from .models import Trim, WatchModel

ROOT = Path(__file__).resolve().parent.parent  # pipeline/
DATA = ROOT.parent / "data"  # repo-level data/, gitignored


def load_config(path: Path = ROOT / "config.toml") -> dict:
    return tomllib.loads(path.read_text())


def load_watchlist(path: Path = ROOT / "watchlist.toml") -> list[WatchModel]:
    raw = tomllib.loads(path.read_text())
    out = []
    for m in raw.get("model", []):
        out.append(
            WatchModel(
                id=m["id"],
                name=m["name"],
                make=m["make"],
                model=m["model"],
                years=tuple(m["years"]),
                match=m.get("match", []),
                exclude=m.get("exclude", []),
                us_value=tuple(m["us_value"]),
                auto_factor=m.get("auto_factor", 0.85),
                sources=m.get("sources", []),
                slugs=m.get("slugs", {}),
                trims=[Trim(t["name"], t["match"], tuple(t["us_value"])) for t in m.get("trim", [])],
                notes=m.get("notes", ""),
            )
        )
    return out

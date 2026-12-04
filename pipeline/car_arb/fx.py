"""Exchange rates as units per USD, fetched once a day from frankfurter (ECB data, no key)."""

from __future__ import annotations

import json
import urllib.request
from datetime import date

from .config import DATA

URL = "https://api.frankfurter.dev/v1/latest?base=USD"


def rates(fallback: dict[str, float], offline: bool = False) -> dict[str, float]:
    path = DATA / "fx.json"
    if path.exists():
        cached = json.loads(path.read_text())
        if cached.get("date_fetched") == date.today().isoformat() or offline:
            return {"USD": 1.0, **cached["rates"]}
    if not offline:
        try:
            with urllib.request.urlopen(URL, timeout=15) as r:
                body = json.load(r)
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(json.dumps({"date_fetched": date.today().isoformat(), "rates": body["rates"]}))
            return {"USD": 1.0, **body["rates"]}
        except Exception as e:  # network down, API change: fall back, don't fail the run
            print(f"  fx lookup failed ({e}); using fallback rates")
    return {"USD": 1.0, **fallback}


def to_usd(amount: float, currency: str, table: dict[str, float]) -> float:
    return amount / table[currency]

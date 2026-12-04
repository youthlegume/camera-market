"""Source adapters: each builds search URLs and parses a search page's markdown into Listings.

An adapter is a module exposing:
    KEY: str, NAME: str, ORIGIN: str (country code the car ships from)
    search_urls(make: str, model: str, pages: int) -> list[str]
    parse(markdown: str) -> list[Listing]
"""

import re

from . import carfromjapan, nettiauto, tcv

ADAPTERS = {m.KEY: m for m in (tcv, carfromjapan, nettiauto)}


def num(s: str | None) -> int | None:
    """'US$11,561' / '158 000 km' / '10 299 €' -> int."""
    if not s:
        return None
    digits = re.sub(r"[^\d]", "", s)
    return int(digits) if digits else None


def transmission(s: str) -> str | None:
    s = s.lower()
    if re.search(r"\b(mt|manual|manuaali|[56]\s?-?speed|[56]mt)\b", s):
        return "manual"
    if re.search(r"\b(at|cvt|automatic|automaatti)\b", s):
        return "auto"
    return None

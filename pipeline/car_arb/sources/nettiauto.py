"""Nettiauto (Finland): dealer and private listings, prices in EUR including Finnish VAT and car tax."""

import re

from car_arb.models import Listing

KEY = "nettiauto"
NAME = "Nettiauto"
ORIGIN = "FI"

_CARD = re.compile(r"^\[([^\]]+)\]\((https://www\.nettiauto\.com/[^/]+/[^/]+/(\d+))\)\s*\n\s*\nPiilota kohde", re.M)


def search_urls(make: str, model: str, pages: int) -> list[str]:
    base = f"https://www.nettiauto.com/{make}/{model}"
    return [base if p == 1 else f"{base}?page={p}" for p in range(1, pages + 1)]


def parse(md: str) -> list[Listing]:
    from . import num, transmission

    cards = list(_CARD.finditer(md))
    out = []
    for i, c in enumerate(cards):
        chunk = md[c.end() : cards[i + 1].start() if i + 1 < len(cards) else len(md)]
        lines = [l.strip() for l in chunk.splitlines() if l.strip() and not l.strip().startswith(("[", "!"))]
        spec_i = next((j for j, l in enumerate(lines) if "●" in l), None)
        if spec_i is None:
            continue
        spec = [s.strip() for s in lines[spec_i].split("●")]
        price_line = next((l for l in lines[:spec_i] if l.endswith("€") and "/kk" not in l), None)
        variant = lines[spec_i - 1] if spec_i >= 1 and lines[spec_i - 1] != price_line else ""
        km = next((s for s in spec if s.endswith("km")), None)
        # Location is the "Town, Seller" line just before the contact link, after "Suosikki Vertaile".
        loc_i = next((j for j, l in enumerate(lines) if l == "Suosikki Vertaile"), None)
        location = lines[loc_i + 1].split(",")[0] if loc_i is not None and loc_i + 1 < len(lines) else None
        blurb = lines[spec_i + 1] if spec_i + 1 < len(lines) and lines[spec_i + 1] != "Suosikki Vertaile" else ""
        img = re.search(r"\((https://images\.nettiauto\.com/[^)\s]+)\)", chunk)
        year = num(spec[0]) if spec and re.fullmatch(r"\d{4}", spec[0]) else None
        price = num(price_line)

        out.append(
            Listing(
                source=KEY,
                external_id=c.group(3),
                url=c.group(2),
                title=f"{year or ''} {c.group(1)} {variant}".strip(),
                price=float(price) if price else None,
                currency="EUR",
                price_basis="local",
                year=year,
                mileage_km=num(km),
                transmission=transmission(" ".join(spec)),
                location=f"{location}, Finland" if location else "Finland",
                image_url=img.group(1) if img else None,
                text=f"{variant} {blurb}",
            )
        )
    return out

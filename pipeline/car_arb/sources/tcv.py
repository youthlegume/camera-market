"""TCV (tc-v.com): Japanese exporters' stock. Prices are FOB Japan in USD."""

import re

from car_arb.models import Listing

KEY = "tcv"
NAME = "TCV"
ORIGIN = "JP"

_LINK = re.compile(r"\[(\d{4})([^\]]*)\]\((https://www\.tc-v\.com/used_car/[^/]+/[^/]+/(\d+)/)\)")


def search_urls(make: str, model: str, pages: int) -> list[str]:
    base = f"https://www.tc-v.com/used_car/{make}/{model}/"
    return [base if p == 1 else f"{base}?pn={p}" for p in range(1, pages + 1)]


def _field(chunk: str, label: str) -> str | None:
    m = re.search(rf"^{re.escape(label)}\s*\n\s*\n?(.+)$", chunk, re.M)
    return m.group(1).strip() if m else None


def parse(md: str) -> list[Listing]:
    from . import num, transmission

    hits = list(_LINK.finditer(md))
    out: dict[str, Listing] = {}
    for i, m in enumerate(hits):
        ext_id = m.group(4)
        if ext_id in out:
            continue
        # The card repeats its link; the details follow the last repeat and run to the next car.
        last = max(j for j, h in enumerate(hits) if h.group(4) == ext_id and j >= i)
        nxt = next((h.start() for h in hits[last + 1 :] if h.group(4) != ext_id), len(md))
        chunk = md[hits[last].end() : nxt]
        lines = [ln.strip() for ln in chunk.splitlines() if ln.strip()]

        reg = _field(chunk, "Registration Year") or ""
        ym = re.match(r"(\d{4})(?:/(\d{1,2}))?", reg)
        price = num(_field(chunk, "FOB Price"))
        flags = " ".join(l for l in lines if l in {"AT", "MT", "CVT", "FAT", "IAT", "SAT", "Manual", "Automatic"})
        chassis = lines[0] if lines and re.match(r"^[A-Z0-9]{2,}-[\w*]+$", lines[0]) else None
        img = re.search(rf"!\[[^\]]*\]\((https://www\.tc-v\.com/cdn/[^)]*/{ext_id}/[^)]*)\)", md)
        title = f"{m.group(1)} {re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', m.group(2))}".strip()

        out[ext_id] = Listing(
            source=KEY,
            external_id=ext_id,
            url=m.group(3),
            title=title,
            price=float(price) if price else None,
            currency="USD",
            price_basis="fob",
            year=int(ym.group(1)) if ym else int(m.group(1)),
            month=int(ym.group(2)) if ym and ym.group(2) else None,
            mileage_km=num(_field(chunk, "Mileage")),
            engine_cc=num(_field(chunk, "Engine Capacity")),
            transmission=transmission(flags) if flags else None,
            chassis=chassis,
            location="Japan",
            image_url=img.group(1).split("?")[0] if img else None,
            text=" ".join(lines[:4]),
        )
    return list(out.values())

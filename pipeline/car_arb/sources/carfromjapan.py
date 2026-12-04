"""CarFromJapan: Japanese stock with a C&F price delivered to a US port (they pick the port)."""

import re

from car_arb.models import Listing

KEY = "carfromjapan"
NAME = "CarFromJapan"
ORIGIN = "JP"

_HEAD = re.compile(r"^### \[(\d{4}) ([^\]]+)\]\((https://carfromjapan\.com/[^)]*-([0-9a-f]{16,}))\)", re.M)


def search_urls(make: str, model: str, pages: int) -> list[str]:
    base = f"https://carfromjapan.com/cheap-used-{make}-{model}-for-sale"
    return [base if p == 1 else f"{base}?page={p}" for p in range(1, pages + 1)]


def parse(md: str) -> list[Listing]:
    from . import num, transmission

    heads = list(_HEAD.finditer(md))
    out = []
    for i, h in enumerate(heads):
        chunk = md[h.end() : heads[i + 1].start() if i + 1 < len(heads) else len(md)]
        prev = md[heads[i - 1].end() if i else 0 : h.start()]

        def grab(pat: str) -> str | None:
            m = re.search(pat, chunk)
            return m.group(1).strip() if m else None

        reg = grab(r"Registration year\s*(\d{4}\s*/\s*\w+)") or ""
        ym = re.match(r"(\d{4})\s*/\s*(\w+)", reg)
        month = None
        if ym:
            months = "jan feb mar apr may jun jul aug sep oct nov dec".split()
            mo = ym.group(2)[:3].lower()
            month = months.index(mo) + 1 if mo in months else None
        miles = grab(r"Mileage\s*([\d,]+\s*(?:miles|km))")
        mileage_km = num(miles)
        if miles and "mile" in miles and mileage_km is not None:
            mileage_km = round(mileage_km * 1.609)
        engine = grab(r"Engine\s*([\d.]+)\s*liters")
        total = num(grab(r"Total \(C&F\):\s*US\$\s*([\d,]+)"))
        car_price = num(grab(r"Car Price:\s*US\$\s*([\d,]+)"))
        imgs = re.findall(r"!\[[^\]]*\]\((https://static\.carfromjapan\.com/car_[^)]+)\)", prev)
        port = grab(r"Delivery:\s*\n\s*(.+)")

        out.append(
            Listing(
                source=KEY,
                external_id=h.group(4),
                url=h.group(3),
                title=f"{h.group(1)} {h.group(2).title()}",
                price=float(total or car_price) if (total or car_price) else None,
                currency="USD",
                price_basis="cif_us" if total else "fob",
                year=int(h.group(1)),
                month=month,
                mileage_km=mileage_km,
                engine_cc=round(float(engine) * 1000) if engine else None,
                transmission=transmission(grab(r"Transmission\s*(\w+)") or ""),
                chassis=grab(r"Model code\s*([\w-]+)"),
                location=f"Japan → {port}" if port else "Japan",
                image_url=imgs[-1] if imgs else None,
                text=h.group(2),
            )
        )
    return out

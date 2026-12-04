"""Match listings to watched models, estimate landed cost and US value, check import eligibility."""

from __future__ import annotations

import re
from datetime import date

from .fx import to_usd
from .models import Listing, WatchModel


def match_model(listing: Listing, models: list[WatchModel]) -> WatchModel | None:
    text = listing.haystack()
    for m in models:
        if listing.source not in m.sources:
            continue
        if not listing.year or not (m.years[0] <= listing.year <= m.years[1]):
            continue
        if m.match and not any(re.search(p, text, re.I) for p in m.match):
            continue
        if any(re.search(p, text, re.I) for p in m.exclude):
            continue
        return m
    return None


def eligibility(year: int | None, month: int | None, today: date, soon_months: int) -> dict:
    """US 25-year rule: a car is importable 25 years after its month of manufacture.

    Sites list first registration, which trails manufacture by a few months, so this is an
    estimate; an unknown month is taken as December to stay conservative.
    """
    if not year:
        return {"status": "unknown"}
    m = month or 12
    eligible_on = date(year + 25, m, 1)
    months_until = (eligible_on.year - today.year) * 12 + eligible_on.month - today.month
    if months_until <= 0:
        status = "eligible"
    elif months_until <= soon_months:
        status = "soon"
    else:
        status = "not_yet"
    return {
        "status": status,
        "eligible_on": eligible_on.isoformat(),
        "months_until": max(months_until, 0),
        "month_assumed": month is None,
    }


def landed_cost(listing: Listing, origin: str, cfg: dict, fx: dict[str, float]) -> tuple[float, list[dict]]:
    """Price at the source plus everything it takes to get the car to your door, in USD."""
    price_usd = to_usd(listing.price or 0, listing.currency, fx)
    o = cfg["origin"].get(origin, {})
    d = cfg["destination"]
    lines = [{"label": _price_label(listing.price_basis), "usd": round(price_usd)}]
    if listing.price_basis != "cif_us":
        lines.append({"label": "Inland to port", "usd": o.get("inland", 0)})
        lines.append({"label": "Ocean shipping", "usd": o.get("shipping", 0)})
        lines.append({"label": "Marine insurance", "usd": round(price_usd * o.get("insurance_pct", 0) / 100)})
    lines.append({"label": f"US duty ({d['duty_pct']}%)", "usd": round(price_usd * d["duty_pct"] / 100)})
    lines.append({"label": "Port, broker, EPA/DOT", "usd": d["port_and_broker"]})
    lines.append({"label": "Port to you", "usd": d["inland"]})
    lines = [l for l in lines if l["usd"]]
    return sum(l["usd"] for l in lines), lines


def _price_label(basis: str) -> str:
    return {"fob": "Price (FOB Japan)", "cif_us": "Price delivered to US port", "local": "Asking price"}[basis]


def trim_for(listing: Listing, model: WatchModel):
    text = listing.haystack()
    return next((t for t in model.trims if any(re.search(p, text, re.I) for p in t.match)), None)


def us_value(listing: Listing, model: WatchModel) -> tuple[float, tuple[int, int, int], str | None, list[str]]:
    """Typical US resale for this car, adjusted for gearbox and mileage.

    Returns (value, the low/typical/high band used, trim name or None, notes).
    """
    trim = trim_for(listing, model)
    band = trim.us_value if trim else model.us_value
    value = float(band[1])
    label = f"{model.name} {trim.name}" if trim else f"{model.name}, trim unknown" if model.trims else model.name
    notes = [f"Typical {label}: ${band[1]:,}"]
    if listing.transmission == "auto" and model.auto_factor != 1.0:
        value *= model.auto_factor
        notes.append(f"Automatic: x{model.auto_factor}")
    km = listing.mileage_km
    if km is not None and km > 150_000:
        value *= 0.9
        notes.append("Over 150,000 km: x0.9")
    elif km is not None and km < 60_000:
        value *= 1.08
        notes.append("Under 60,000 km: x1.08")
    return min(max(value, band[0]), band[2]), band, trim.name if trim else None, notes

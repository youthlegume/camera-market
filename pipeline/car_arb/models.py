from __future__ import annotations

import unicodedata
from dataclasses import dataclass, field


@dataclass
class Listing:
    """One car as a source's search page shows it, before scoring."""

    source: str  # adapter key, e.g. "tcv"
    external_id: str
    url: str
    title: str
    price: float | None  # in `currency`
    currency: str
    price_basis: str  # "fob" (at origin port), "cif_us" (delivered to a US port), "local" (on the street)
    year: int | None = None
    month: int | None = None
    mileage_km: int | None = None
    transmission: str | None = None  # "manual" | "auto"
    engine_cc: int | None = None
    chassis: str | None = None
    location: str | None = None
    image_url: str | None = None
    text: str = ""  # everything else the card says; model patterns match against this

    @property
    def id(self) -> str:
        return f"{self.source}:{self.external_id}"

    def haystack(self) -> str:
        # NFKC folds the full-width text Japanese sites use (ＳＺ, ＧＴ－Ｒ) into ASCII.
        return unicodedata.normalize("NFKC", " ".join(filter(None, [self.title, self.chassis, self.text])))


@dataclass
class Trim:
    name: str
    match: list[str]
    us_value: tuple[int, int, int]


@dataclass
class WatchModel:
    id: str
    name: str
    make: str
    model: str  # the source-side model slug, e.g. "skyline"
    years: tuple[int, int]
    match: list[str] = field(default_factory=list)
    exclude: list[str] = field(default_factory=list)
    us_value: tuple[int, int, int] = (0, 0, 0)  # low / typical / high, USD, manual gearbox
    auto_factor: float = 0.85
    sources: list[str] = field(default_factory=list)
    slugs: dict[str, str] = field(default_factory=dict)  # per-source model slug overrides
    trims: list[Trim] = field(default_factory=list)  # first match sets the value; none -> us_value
    notes: str = ""

    def slug(self, source: str) -> str:
        return self.slugs.get(source, self.model)

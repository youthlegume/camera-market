"""SQLite history: when each listing first appeared and how its price moved."""

from __future__ import annotations

import json
import sqlite3
from datetime import date, timedelta

from .config import DATA

SCHEMA = """
create table if not exists listings (
    id text primary key,
    source text not null,
    first_seen text not null,
    last_seen text not null,
    price_usd real,
    prev_price_usd real,
    entry text not null          -- the latest feed entry, as JSON
);
create table if not exists prices (
    id text not null,
    seen_on text not null,
    price_usd real,
    primary key (id, seen_on)
);
"""


def connect() -> sqlite3.Connection:
    DATA.mkdir(parents=True, exist_ok=True)
    db = sqlite3.connect(DATA / "car-arb.db")
    db.executescript(SCHEMA)
    return db


def upsert(db: sqlite3.Connection, entry: dict, today: date) -> dict:
    """Record today's sighting; returns the entry with first_seen, is_new and price_drop_usd set."""
    t = today.isoformat()
    row = db.execute("select first_seen, last_seen, price_usd from listings where id = ?", (entry["id"],)).fetchone()
    price = entry["price_usd"]
    if row is None:
        first_seen, prev = t, None
    else:
        first_seen = row[0]
        # Compare against the price from an earlier day, not a rerun earlier today.
        prev = row[2] if row[1] != t else db.execute(
            "select prev_price_usd from listings where id = ?", (entry["id"],)
        ).fetchone()[0]
    entry["first_seen"] = first_seen
    entry["is_new"] = first_seen == t
    drop = (prev - price) if prev and price and prev - price >= 50 else None
    entry["price_drop_usd"] = round(drop) if drop else None
    db.execute(
        """insert into listings (id, source, first_seen, last_seen, price_usd, prev_price_usd, entry)
           values (?, ?, ?, ?, ?, ?, ?)
           on conflict(id) do update set last_seen = excluded.last_seen, price_usd = excluded.price_usd,
             prev_price_usd = excluded.prev_price_usd, entry = excluded.entry""",
        (entry["id"], entry["source"], first_seen, t, price, prev, json.dumps(entry)),
    )
    db.execute("insert or replace into prices (id, seen_on, price_usd) values (?, ?, ?)", (entry["id"], t, price))
    return entry


def recent_entries(db: sqlite3.Connection, today: date, keep_days: int) -> list[dict]:
    """Entries seen today, plus ones a failed fetch may have missed in the last `keep_days`."""
    since = (today - timedelta(days=keep_days)).isoformat()
    rows = db.execute("select entry, last_seen from listings where last_seen >= ?", (since,)).fetchall()
    out = []
    for entry, last_seen in rows:
        e = json.loads(entry)
        e["last_seen"] = last_seen
        e["stale"] = last_seen != today.isoformat()
        if e["stale"]:
            e["is_new"] = False
            e["price_drop_usd"] = None
        out.append(e)
    return out

"""Run with: cd pipeline && uv run python -m unittest discover tests"""

import unittest
from datetime import date
from pathlib import Path

from car_arb import score
from car_arb.config import load_config, load_watchlist
from car_arb.models import Listing
from car_arb.sources import ADAPTERS

FIX = Path(__file__).parent / "fixtures"


class ParserTests(unittest.TestCase):
    def check(self, key: str, fixture: str, expect: int):
        listings = ADAPTERS[key].parse((FIX / fixture).read_text())
        self.assertEqual(len(listings), expect)
        self.assertEqual(len({l.id for l in listings}), expect, "duplicate ids")
        for l in listings:
            self.assertTrue(l.price and l.price > 500, l)
            self.assertTrue(l.year and 1960 < l.year <= date.today().year, l)
            self.assertTrue(l.url.startswith("https://"), l)
            self.assertTrue(l.image_url, l)
        return listings

    def test_tcv(self):
        first = self.check("tcv", "tcv_skyline.md", 25)[0]
        self.assertEqual((first.year, first.month, first.mileage_km, first.price), (2001, 7, 63200, 2486.0))
        self.assertEqual(first.transmission, "auto")

    def test_carfromjapan(self):
        first = self.check("carfromjapan", "carfromjapan_skyline.md", 25)[0]
        self.assertEqual(first.price_basis, "cif_us")
        self.assertEqual(first.chassis, "GF-HR34")
        self.assertEqual(first.mileage_km, round(25482 * 1.609))

    def test_nettiauto(self):
        first = self.check("nettiauto", "nettiauto_skyline.md", 17)[0]
        self.assertEqual((first.currency, first.price, first.year, first.mileage_km), ("EUR", 10299.0, 2008, 158000))


class ScoreTests(unittest.TestCase):
    def test_eligibility(self):
        today = date(2026, 12, 3)
        self.assertEqual(score.eligibility(2001, 11, today, 18)["status"], "eligible")
        self.assertEqual(score.eligibility(2002, 6, today, 18)["status"], "soon")
        self.assertEqual(score.eligibility(2002, 6, today, 18)["months_until"], 6)
        self.assertEqual(score.eligibility(2005, 1, today, 18)["status"], "not_yet")
        # Unknown month is treated as December.
        self.assertEqual(score.eligibility(2001, None, today, 18)["status"], "eligible")

    def test_trim_and_fullwidth(self):
        models = {m.id: m for m in load_watchlist()}
        supra = Listing("tcv", "1", "https://x", "1995 Toyota Supra", 40000, "USD", "fob", year=1995, chassis="JZA80-001", text="ＲＺ 6MT")
        self.assertIs(score.match_model(supra, list(models.values())), models["jza80"])
        self.assertEqual(score.trim_for(supra, models["jza80"]).name, "RZ")
        sz = Listing("tcv", "2", "https://x", "1995 Toyota Supra", 30000, "USD", "fob", year=1995, chassis="JZA80-001", text="ＳＺ")
        self.assertIsNone(score.trim_for(sz, models["jza80"]))

    def test_landed_cost_skips_shipping_when_delivered(self):
        cfg, fx = load_config(), {"USD": 1.0, "EUR": 0.9}
        fob = Listing("tcv", "1", "u", "t", 10000, "USD", "fob")
        cif = Listing("carfromjapan", "2", "u", "t", 10000, "USD", "cif_us")
        self.assertGreater(score.landed_cost(fob, "JP", cfg, fx)[0], score.landed_cost(cif, "JP", cfg, fx)[0] + 2000)


if __name__ == "__main__":
    unittest.main()

"""End-to-end tests. Run from the project root with:  python -m unittest -v

The pipeline is built once into a temporary directory, so the tests never
touch the real data/ or outputs/ folders.
"""
from __future__ import annotations

import hashlib
import sqlite3
import tempfile
import unittest
from pathlib import Path

import pandas as pd

from src.build_warehouse import build_warehouse
from src.generate_data import generate
from src.run_analysis import run_analysis


def _digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class PipelineTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls._tmp = tempfile.TemporaryDirectory()
        root = Path(cls._tmp.name)
        cls.raw_dir = root / "raw"
        cls.db_path = root / "warehouse.db"
        cls.raw = generate(cls.raw_dir)
        cls.wh = build_warehouse(cls.raw_dir, cls.db_path, root / "powerbi")
        cls.analysis = run_analysis(cls.db_path, root / "results", root / "charts", make_charts=False)
        cls.con = sqlite3.connect(cls.db_path)

    @classmethod
    def tearDownClass(cls):
        cls.con.close()
        cls._tmp.cleanup()

    def scalar(self, sql: str):
        return self.con.execute(sql).fetchone()[0]

    # --- data generation -------------------------------------------------
    def test_generation_is_reproducible(self):
        with tempfile.TemporaryDirectory() as other:
            generate(Path(other))
            for name in ["orders", "budget", "customers"]:
                self.assertEqual(_digest(self.raw_dir / f"{name}.csv"),
                                 _digest(Path(other) / f"{name}.csv"), name)

    def test_raw_data_contains_injected_noise(self):
        orders = self.raw["orders"]
        self.assertGreater(orders.duplicated(["order_id", "order_line"]).sum(), 0)
        self.assertGreater(orders["discount_pct"].isna().sum(), 0)

    # --- star schema -----------------------------------------------------
    def test_all_quality_checks_pass(self):
        self.assertTrue((self.wh["checks"]["failed_rows"] == 0).all())

    def test_duplicates_removed(self):
        distinct = len(self.raw["orders"].drop_duplicates(["order_id", "order_line"]))
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM fact_sales"), distinct)

    def test_fact_totals_match_raw_source(self):
        o = self.raw["orders"].drop_duplicates(["order_id", "order_line"])
        net = (o["quantity"] * o["unit_price"] * (1 - o["discount_pct"].fillna(0).astype(float))).sum()
        self.assertAlmostEqual(self.scalar("SELECT SUM(net_sales) FROM fact_sales"), net, delta=50)

    def test_dimensions_are_conformed(self):
        cats = {r[0] for r in self.con.execute("SELECT DISTINCT category FROM dim_product")}
        segs = {r[0] for r in self.con.execute("SELECT DISTINCT segment FROM dim_customer")}
        self.assertEqual(cats, {"Laptops", "Monitors", "Accessories", "Networking"})
        self.assertEqual(segs, {"Retail", "Wholesale", "E-commerce"})

    def test_dim_date_is_complete_years(self):
        first, last, n = self.con.execute(
            "SELECT MIN(full_date), MAX(full_date), COUNT(*) FROM dim_date").fetchone()
        self.assertTrue(first.endswith("-01-01") and last.endswith("-12-31"))
        expected = (pd.Timestamp(last) - pd.Timestamp(first)).days + 1
        self.assertEqual(n, expected)

    # --- analysis queries ------------------------------------------------
    def test_monthly_query_reconciles_to_fact(self):
        q01 = self.analysis["results"]["q01_monthly_sales_running_totals"]
        total = self.scalar("SELECT SUM(net_sales) FROM fact_sales")
        self.assertAlmostEqual(q01["net_sales"].sum(), total, delta=1)
        # YTD running total resets each year and ends at the annual total
        for _, d in q01.groupby("year"):
            self.assertAlmostEqual(d["ytd_net_sales"].iloc[-1], d["net_sales"].sum(), delta=1)
            self.assertAlmostEqual(d["ytd_net_sales"].iloc[0], d["net_sales"].iloc[0], delta=0.01)

    def test_budget_variance_arithmetic(self):
        q03 = self.analysis["results"]["q03_budget_vs_actual_monthly"]
        diff = (q03["actual_net_sales"] - q03["budget_net_sales"] - q03["variance"]).abs()
        self.assertLess(diff.max(), 0.02)
        budget_total = self.scalar("SELECT SUM(budget_net_sales) FROM fact_budget")
        self.assertAlmostEqual(q03["budget_net_sales"].sum(), budget_total, delta=1)

    def test_top_n_per_category(self):
        q05 = self.analysis["results"]["q05_top_products_per_category"]
        self.assertTrue((q05.groupby("category").size() <= 3).all())
        for _, d in q05.groupby("category"):
            self.assertTrue(d["net_sales"].is_monotonic_decreasing)

    def test_pareto_shares(self):
        q07 = self.analysis["results"]["q07_customer_pareto_abc"]
        self.assertAlmostEqual(q07["cumulative_share_pct"].iloc[-1], 100.0, delta=0.01)
        self.assertEqual(list(q07["abc_class"].drop_duplicates()), ["A", "B", "C"])


if __name__ == "__main__":
    unittest.main()

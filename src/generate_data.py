"""Generate seeded, reproducible synthetic sales & finance source data.

The output mimics extracts from an ERP / CRM / FP&A tool for a fictional
B2B + B2C electronics distributor:

    data/raw/regions.csv     8 sales territories in 4 regions
    data/raw/products.csv    39 products in 4 categories
    data/raw/customers.csv   420 customers in 3 segments
    data/raw/orders.csv      order lines, 2023-01-01 .. 2025-12-31
    data/raw/budget.csv      monthly budget by territory x category

Everything is synthetic. A small amount of "source system noise" is injected
on purpose (duplicate order lines, inconsistent casing / whitespace, blank
discounts) so the SQL load step and the Power Query steps have real cleaning
work to do. One business scenario is scripted (see WEST_SHOCK_*), so the
budget-vs-actual analysis has something to find.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
import pandas as pd

from src.config import END_DATE, RAW_DIR, SEED, START_DATE

REGIONS = [
    ("N-MET", "North Metro", "North"),
    ("N-PRV", "North Provincial", "North"),
    ("S-MET", "South Metro", "South"),
    ("S-PRV", "South Provincial", "South"),
    ("E-MET", "East Metro", "East"),
    ("E-PRV", "East Provincial", "East"),
    ("W-MET", "West Metro", "West"),
    ("W-PRV", "West Provincial", "West"),
]
TERRITORY_WEIGHTS = np.array([0.16, 0.09, 0.15, 0.10, 0.17, 0.08, 0.15, 0.10])

# mix = share of order lines in 2023; growth = yearly change in that share
CATEGORIES = {
    "Laptops": dict(subcats=["Ultrabook", "Business Laptop", "Gaming Laptop"],
                    price=(650, 1900), margin=(0.13, 0.21), qty=(1, 3), mix=0.18, growth=0.00),
    "Monitors": dict(subcats=["Office Monitor", "Gaming Monitor", "Pro Display"],
                     price=(140, 950), margin=(0.18, 0.28), qty=(1, 4), mix=0.22, growth=0.05),
    "Accessories": dict(subcats=["Keyboard", "Mouse", "Headset", "Dock"],
                        price=(15, 240), margin=(0.34, 0.50), qty=(1, 10), mix=0.42, growth=0.08),
    "Networking": dict(subcats=["Router", "Switch", "Access Point"],
                       price=(60, 700), margin=(0.24, 0.36), qty=(1, 5), mix=0.18, growth=0.18),
}
TIERS = ["Essential", "Plus", "Pro"]
TIER_POPULARITY = [0.45, 0.35, 0.20]
BRANDS = ["Aster", "Nimbus", "Voltra", "Kestrel"]

SEGMENTS = ["Retail", "Wholesale", "E-commerce"]
SEGMENT_SHARE = [0.45, 0.25, 0.30]
DISCOUNTS = {  # (options, probabilities)
    "Retail": ([0.00, 0.05, 0.10], [0.60, 0.30, 0.10]),
    "Wholesale": ([0.05, 0.10, 0.15, 0.20], [0.20, 0.35, 0.30, 0.15]),
    "E-commerce": ([0.00, 0.05, 0.10, 0.15], [0.40, 0.30, 0.20, 0.10]),
}

N_CUSTOMERS = 420
BASE_DAILY_ORDERS = 7.5
ORDER_GROWTH = 0.06            # yearly growth in order volume
PRICE_INFLATION = 0.03         # yearly list-price increase
COST_INFLATION = 0.025         # yearly standard-cost increase
SEASONALITY = np.array([0.85, 0.80, 0.95, 0.95, 1.00, 0.95,
                        0.95, 1.05, 1.05, 1.05, 1.25, 1.35])

# Scripted scenario: West region loses ~22% of order volume from Jul-2025
# (e.g. a lost distributor). The budget does not anticipate it.
WEST_SHOCK_START = "2025-07-01"
WEST_SHOCK_DROP = 0.22

ADJECTIVES = ["Blue", "Summit", "Bright", "Northern", "Silver", "Rapid", "Prime",
              "Golden", "Urban", "Coastal", "Atlas", "Crystal", "Evergreen", "Metro",
              "Pioneer", "Red", "Granite", "Harbor", "Vertex", "Lumen"]
NOUNS = ["Harbor", "Ridge", "Peak", "Valley", "Bridge", "Field", "Point", "River",
         "Stone", "Grove", "Gate", "Works", "Labs", "Systems", "Supply", "Digital",
         "Office", "Tech", "Retail", "Hub"]
SUFFIXES = ["Traders", "Ltd", "Co", "Group", "Solutions", "Stores"]


def build_regions() -> pd.DataFrame:
    return pd.DataFrame(REGIONS, columns=["region_code", "territory", "region"])


def build_products(rng: np.random.Generator) -> pd.DataFrame:
    rows, n = [], 1
    for category, spec in CATEGORIES.items():
        lo, hi = spec["price"]
        m_lo, m_hi = spec["margin"]
        for subcat in spec["subcats"]:
            for tier_idx, tier in enumerate(TIERS):
                brand = BRANDS[(n + tier_idx) % len(BRANDS)]
                position = (tier_idx + rng.uniform(0.15, 0.85)) / len(TIERS)
                price = max(round(lo + (hi - lo) * position) - 0.01, 9.99)
                margin = rng.uniform(m_lo, m_hi) + 0.02 * tier_idx
                rows.append({
                    "product_code": f"P{n:04d}",
                    "product_name": f"{brand} {subcat} {tier}",
                    "category": category,
                    "subcategory": subcat,
                    "brand": brand,
                    "list_price": round(price, 2),
                    "standard_cost": round(price * (1 - margin), 2),
                    "_popularity": TIER_POPULARITY[tier_idx],
                })
                n += 1
    return pd.DataFrame(rows)


def build_customers(rng: np.random.Generator, regions: pd.DataFrame) -> pd.DataFrame:
    names: list[str] = []
    seen: set[str] = set()
    while len(names) < N_CUSTOMERS:
        name = f"{rng.choice(ADJECTIVES)} {rng.choice(NOUNS)} {rng.choice(SUFFIXES)}"
        if name not in seen:
            seen.add(name)
            names.append(name)
    segment = rng.choice(SEGMENTS, size=N_CUSTOMERS, p=SEGMENT_SHARE)
    region_code = rng.choice(regions["region_code"], size=N_CUSTOMERS,
                             p=TERRITORY_WEIGHTS / TERRITORY_WEIGHTS.sum())
    size = rng.lognormal(0.0, 0.9, N_CUSTOMERS) * np.where(segment == "Wholesale", 2.5, 1.0)
    return pd.DataFrame({
        "customer_code": [f"C{i:05d}" for i in range(1, N_CUSTOMERS + 1)],
        "customer_name": names,
        "segment": segment,
        "region_code": region_code,
        "_size": size,
    })


def build_orders(rng: np.random.Generator, products: pd.DataFrame,
                 customers: pd.DataFrame) -> pd.DataFrame:
    dates = pd.date_range(START_DATE, END_DATE, freq="D")
    t_years = (dates - dates[0]).days.to_numpy() / 365.25
    weekday = np.where(dates.day_of_week >= 5, 0.55, 1.0)
    lam = BASE_DAILY_ORDERS * SEASONALITY[dates.month - 1] * weekday * (1 + ORDER_GROWTH) ** t_years
    order_dates = pd.DatetimeIndex(np.repeat(dates.to_numpy(), rng.poisson(lam)))

    cust_p = customers["_size"].to_numpy() / customers["_size"].sum()
    cust_idx = rng.choice(len(customers), size=len(order_dates), p=cust_p)

    # scripted West-region shock
    is_west = customers["region_code"].str.startswith("W-").to_numpy()[cust_idx]
    dropped = is_west & (order_dates >= WEST_SHOCK_START) & (rng.random(len(order_dates)) < WEST_SHOCK_DROP)
    order_dates, cust_idx = order_dates[~dropped], cust_idx[~dropped]

    n_orders = len(order_dates)
    ship_lag = rng.choice([1, 2, 3, 4, 5, 7], size=n_orders, p=[0.25, 0.30, 0.20, 0.12, 0.08, 0.05])
    n_lines = rng.choice([1, 2, 3, 4], size=n_orders, p=[0.45, 0.30, 0.15, 0.10])

    li = np.repeat(np.arange(n_orders), n_lines)  # order index for each line
    line_dates = order_dates[li]
    years = line_dates.year.to_numpy()

    # category per line (mix shifts by year), then product within category
    cats = list(CATEGORIES)
    cat_idx = np.empty(len(li), dtype=int)
    for y in np.unique(years):
        mask = years == y
        w = np.array([CATEGORIES[c]["mix"] * (1 + CATEGORIES[c]["growth"]) ** (y - 2023) for c in cats])
        cat_idx[mask] = rng.choice(len(cats), size=mask.sum(), p=w / w.sum())
    prod_idx = np.empty(len(li), dtype=int)
    for ci, c in enumerate(cats):
        mask = cat_idx == ci
        candidates = products.index[products["category"] == c].to_numpy()
        pw = products.loc[candidates, "_popularity"].to_numpy()
        prod_idx[mask] = rng.choice(candidates, size=mask.sum(), p=pw / pw.sum())

    seg = customers["segment"].to_numpy()[cust_idx][li]
    q_lo = np.array([CATEGORIES[c]["qty"][0] for c in cats])[cat_idx]
    q_hi = np.array([CATEGORIES[c]["qty"][1] for c in cats])[cat_idx]
    quantity = rng.integers(q_lo, q_hi + 1) * np.where(seg == "Wholesale", rng.integers(2, 5, len(li)), 1)

    discount = np.zeros(len(li))
    for s, (opts, p) in DISCOUNTS.items():
        mask = seg == s
        discount[mask] = rng.choice(opts, size=mask.sum(), p=p)
    promo = (line_dates.month == 11) & (seg != "Wholesale")  # November promotion
    discount = np.round(np.minimum(discount + np.where(promo, 0.05, 0.0), 0.25), 2)

    yrs = years - 2023
    lines = pd.DataFrame({
        "order_id": [f"SO-{i:06d}" for i in li + 1],
        "order_date": line_dates.strftime("%Y-%m-%d"),
        "ship_date": (line_dates + pd.to_timedelta(ship_lag[li], unit="D")).strftime("%Y-%m-%d"),
        "customer_code": customers["customer_code"].to_numpy()[cust_idx][li],
        "product_code": products["product_code"].to_numpy()[prod_idx],
        "quantity": quantity,
        "unit_price": np.round(products["list_price"].to_numpy()[prod_idx] * (1 + PRICE_INFLATION) ** yrs, 2),
        "unit_cost": np.round(products["standard_cost"].to_numpy()[prod_idx] * (1 + COST_INFLATION) ** yrs, 2),
        "discount_pct": discount,
    })
    lines.insert(1, "order_line", lines.groupby("order_id").cumcount() + 1)
    return lines


def build_budget(rng: np.random.Generator, orders: pd.DataFrame, products: pd.DataFrame,
                 customers: pd.DataFrame) -> pd.DataFrame:
    """Top-down budget: prior-year actuals x a growth target, phased by planned seasonality.

    For the first year (no prior-year actuals) the baseline assumes 10% underlying growth.
    """
    df = (orders.merge(products[["product_code", "category"]], on="product_code")
                .merge(customers[["customer_code", "region_code"]], on="customer_code"))
    df["year"] = df["order_date"].str[:4].astype(int)
    df["net"] = df["quantity"] * df["unit_price"] * (1 - df["discount_pct"])
    df["gm"] = df["net"] - df["quantity"] * df["unit_cost"]
    annual = df.groupby(["year", "region_code", "category"])["net"].sum()
    cat_gm = df.groupby(["year", "category"])[["gm", "net"]].sum()
    cat_gm_pct = (cat_gm["gm"] / cat_gm["net"]).round(3)

    years = sorted(df["year"].unique())
    rows = []
    for y in years:
        days = np.array([pd.Period(f"{y}-{m:02d}").days_in_month for m in range(1, 13)])
        phasing = SEASONALITY * days / (SEASONALITY * days).sum()
        for region_code in sorted(df["region_code"].unique()):
            target_growth = rng.uniform(1.06, 1.14)
            for category in CATEGORIES:
                if y - 1 in years:
                    base, plan_gm = annual[(y - 1, region_code, category)], cat_gm_pct[(y - 1, category)]
                else:
                    base, plan_gm = annual[(y, region_code, category)] / 1.10, cat_gm_pct[(y, category)]
                for m in range(12):
                    sales = base * target_growth * phasing[m]
                    rows.append({
                        "budget_month": f"{y}-{m + 1:02d}",
                        "region_code": region_code,
                        "category": category,
                        "budget_net_sales": round(sales, 2),
                        "budget_gross_margin": round(sales * plan_gm, 2),
                    })
    return pd.DataFrame(rows)


def add_source_noise(rng: np.random.Generator, orders: pd.DataFrame, products: pd.DataFrame,
                     customers: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame, pd.DataFrame]:
    """Inject realistic, *recoverable* data-quality issues."""
    orders = orders.copy()
    # blank discount where there was no discount (load rule: blank -> 0)
    zero = np.flatnonzero(orders["discount_pct"].to_numpy() == 0)
    orders["discount_pct"] = orders["discount_pct"].astype(object)
    orders.loc[rng.choice(zero, size=len(zero) // 50, replace=False), "discount_pct"] = None
    # ~0.4% duplicated order lines (e.g. re-sent by an integration job)
    dupes = orders.sample(frac=0.004, random_state=int(rng.integers(1_000_000)))
    orders = (pd.concat([orders, dupes]).sort_values(["order_id", "order_line"], kind="stable")
                .reset_index(drop=True))

    products = products.drop(columns="_popularity").copy()
    products.loc[products.index[::13], "category"] = products.loc[products.index[::13], "category"].map(
        lambda s: f" {s.lower()} ")
    customers = customers.drop(columns="_size").copy()
    messy = rng.random(len(customers)) < 0.05
    customers.loc[messy, "segment"] = customers.loc[messy, "segment"].map(lambda s: f"{s.upper()} ")
    return orders, products, customers


def generate(raw_dir: Path = RAW_DIR, seed: int = SEED) -> dict[str, pd.DataFrame]:
    """Generate all raw tables, write them as CSV to raw_dir and return them."""
    rng = np.random.default_rng(seed)
    regions = build_regions()
    products = build_products(rng)
    customers = build_customers(rng, regions)
    orders = build_orders(rng, products, customers)
    budget = build_budget(rng, orders, products, customers)
    orders_raw, products_raw, customers_raw = add_source_noise(rng, orders, products, customers)

    tables = {"regions": regions, "products": products_raw, "customers": customers_raw,
              "orders": orders_raw, "budget": budget}
    raw_dir.mkdir(parents=True, exist_ok=True)
    for name, df in tables.items():
        df.to_csv(raw_dir / f"{name}.csv", index=False)
    return tables


if __name__ == "__main__":
    out = generate()
    for k, v in out.items():
        print(f"{k:<10} {len(v):>7,} rows")

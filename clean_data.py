"""
clean_data.py - QuickKart Analytics: defensive cleaning pipeline for all 6 CSVs.

Reads raw CSVs from RAW_DIR, applies type coercion + whitespace stripping +
integrity assertions, verifies the GMV checksum survives cleaning, and writes
cleaned CSVs to CLEAN_DIR.

Usage:
    python clean_data.py

Output:
    cleaned/customers_clean.csv
    cleaned/sellers_clean.csv
    cleaned/products_clean.csv
    cleaned/orders_clean.csv
    cleaned/order_items_clean.csv
    cleaned/shipments_clean.csv
    cleaned/_cleaning_report.txt
"""
from pathlib import Path
import sys
import pandas as pd
import numpy as np

# ------------------------------------------------------------------ config
BASE_DIR  = Path(r"C:\Users\Hp\Desktop\quick_cart")
RAW_DIR   = BASE_DIR / "raw-data"
CLEAN_DIR = BASE_DIR / "cleaned"
EXPECTED_GMV = 2_784_007_580.00  # locked checksum from Day-2 reconciliation

EXPECTED_ROWS = {
    "customers":    25_000,
    "sellers":         400,
    "products":      3_000,
    "orders":      100_000,
    "order_items": 169_929,
    "shipments":    91_994,
}

ENUMS = {
    "customers.segment":         {"Budget", "Premium", "Value"},
    "products.category":         {"Books", "Electronics", "Fashion", "Grocery", "Home & Kitchen"},
    "orders.status":             {"Cancelled", "Delivered", "Returned", "Shipped"},
    "orders.payment_method":     {"COD", "Card", "NetBanking", "UPI", "Wallet"},
    "shipments.carrier":         {"BlueDart", "Delhivery", "Ekart", "InHouse"},
    "shipments.delivery_status": {"InTransit", "Late_1_2d", "Late_3_5d", "Late_5p", "Lost", "OnTime"},
}

# ------------------------------------------------------------------ helpers
report_lines: list[str] = []

def log(msg: str = "") -> None:
    print(msg)
    report_lines.append(msg)

def section(title: str) -> None:
    log("\n" + "=" * 78)
    log(title)
    log("=" * 78)

def strip_str_cols(df: pd.DataFrame) -> tuple[pd.DataFrame, int]:
    """Strip leading/trailing whitespace on every string column. Return (df, n_fixed)."""
    n_fixed = 0
    for col in df.select_dtypes(include=["object", "string"]).columns:
        original = df[col].astype("string")
        stripped = original.str.strip()
        n_fixed += (original != stripped).sum()
        df[col] = stripped
    return df, int(n_fixed)

def assert_enum(df: pd.DataFrame, col: str, allowed: set, label: str) -> None:
    bad = set(df[col].dropna().unique()) - allowed
    if bad:
        raise ValueError(f"{label}: unexpected values {bad}, allowed {allowed}")

def assert_no_orphans(child: pd.DataFrame, child_col: str,
                      parent_keys: pd.Series, label: str) -> None:
    orphans = (~child[child_col].isin(parent_keys)).sum()
    if orphans:
        raise ValueError(f"{label}: {orphans} orphan rows")

def assert_unique(df: pd.DataFrame, col: str, label: str) -> None:
    dups = df[col].duplicated().sum()
    if dups:
        raise ValueError(f"{label}: {dups} duplicate values in {col}")

# ------------------------------------------------------------------ cleaners
def clean_customers(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["customer_id"] = df["customer_id"].astype("string")
    df["signup_date"] = pd.to_datetime(df["signup_date"], errors="raise").dt.date
    df["city"]    = df["city"].astype("string")
    df["state"]   = df["state"].astype("string")
    df["segment"] = df["segment"].astype("string")
    assert_enum(df, "segment", ENUMS["customers.segment"], "customers.segment")
    assert_unique(df, "customer_id", "customers")
    log(f"  customers: whitespace fixes={n}, rows={len(df):,}")
    return df

def clean_sellers(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["seller_id"]    = df["seller_id"].astype("string")
    df["seller_name"]  = df["seller_name"].astype("string")
    df["primary_city"] = df["primary_city"].astype("string")
    df["rating"]       = df["rating"].astype("float64").round(2)
    if not df["rating"].between(1.0, 5.0).all():
        raise ValueError("sellers.rating out of [1.0, 5.0]")
    assert_unique(df, "seller_id", "sellers")
    log(f"  sellers: whitespace fixes={n}, rows={len(df):,}")
    return df

def clean_products(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["product_id"]  = df["product_id"].astype("string")
    df["category"]    = df["category"].astype("string")
    df["subcategory"] = df["subcategory"].astype("string")
    df["base_price"]  = df["base_price"].astype("float64").round(2)
    if (df["base_price"] <= 0).any():
        raise ValueError("products.base_price must be positive")
    assert_enum(df, "category", ENUMS["products.category"], "products.category")
    assert_unique(df, "product_id", "products")
    log(f"  products: whitespace fixes={n}, rows={len(df):,}")
    return df

def clean_orders(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["order_id"]               = df["order_id"].astype("string")
    df["customer_id"]            = df["customer_id"].astype("string")
    df["created_at"]             = pd.to_datetime(df["created_at"], errors="raise")
    df["status"]                 = df["status"].astype("string")
    df["payment_method"]         = df["payment_method"].astype("string")
    df["promised_delivery_date"] = pd.to_datetime(df["promised_delivery_date"], errors="raise").dt.date
    df["is_fast_delivery_eligible"] = df["is_fast_delivery_eligible"].astype(bool)

    assert_enum(df, "status",         ENUMS["orders.status"],         "orders.status")
    assert_enum(df, "payment_method", ENUMS["orders.payment_method"], "orders.payment_method")
    assert_unique(df, "order_id", "orders")

    bad_dates = (pd.to_datetime(df["promised_delivery_date"]) < df["created_at"].dt.normalize()).sum()
    if bad_dates:
        raise ValueError(f"orders: {bad_dates} rows have promised_delivery_date < created_at")
    log(f"  orders: whitespace fixes={n}, rows={len(df):,}")
    return df

def clean_order_items(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["order_item_id"]    = df["order_item_id"].astype("string")
    df["order_id"]         = df["order_id"].astype("string")
    df["product_id"]       = df["product_id"].astype("string")
    df["seller_id"]        = df["seller_id"].astype("string")
    df["quantity"]         = df["quantity"].astype("int32")
    df["unit_price"]       = df["unit_price"].astype("float64").round(2)
    df["discount_pct"]     = df["discount_pct"].astype("float64").round(4)
    df["platform_fee_pct"] = df["platform_fee_pct"].astype("float64").round(4)

    if (df["quantity"] <= 0).any():           raise ValueError("order_items.quantity must be > 0")
    if (df["unit_price"] <= 0).any():         raise ValueError("order_items.unit_price must be > 0")
    if not df["discount_pct"].between(0, 1).all():     raise ValueError("order_items.discount_pct out of [0,1]")
    if not df["platform_fee_pct"].between(0, 1).all(): raise ValueError("order_items.platform_fee_pct out of [0,1]")
    assert_unique(df, "order_item_id", "order_items")
    log(f"  order_items: whitespace fixes={n}, rows={len(df):,}")
    return df

def clean_shipments(df: pd.DataFrame) -> pd.DataFrame:
    df, n = strip_str_cols(df)
    df["shipment_id"]     = df["shipment_id"].astype("string")
    df["order_id"]        = df["order_id"].astype("string")
    df["carrier"]         = df["carrier"].astype("string")
    df["shipped_at"]      = pd.to_datetime(df["shipped_at"], errors="raise")
    df["delivered_at"]    = pd.to_datetime(df["delivered_at"], errors="coerce")  # legit nulls
    df["ship_from_city"]  = df["ship_from_city"].astype("string")
    df["ship_to_city"]    = df["ship_to_city"].astype("string")
    df["shipping_cost"]   = df["shipping_cost"].astype("float64").round(2)
    df["delivery_status"] = df["delivery_status"].astype("string")

    assert_enum(df, "carrier",         ENUMS["shipments.carrier"],         "shipments.carrier")
    assert_enum(df, "delivery_status", ENUMS["shipments.delivery_status"], "shipments.delivery_status")
    assert_unique(df, "shipment_id", "shipments")
    assert_unique(df, "order_id",    "shipments.order_id (1:1 invariant)")

    if (df["shipping_cost"] < 0).any():
        raise ValueError("shipments.shipping_cost must be >= 0")

    both = df.dropna(subset=["shipped_at", "delivered_at"])
    if (both["delivered_at"] < both["shipped_at"]).any():
        raise ValueError("shipments: delivered_at < shipped_at for some rows")

    null_delivered = df["delivered_at"].isna()
    null_status    = df.loc[null_delivered, "delivery_status"].unique()
    if not set(null_status).issubset({"InTransit", "Lost"}):
        raise ValueError(f"shipments: null delivered_at on non-InTransit/Lost rows: {set(null_status)}")
    log(f"  shipments: whitespace fixes={n}, rows={len(df):,}, "
        f"legit null delivered_at={int(null_delivered.sum())}")
    return df

# ------------------------------------------------------------------ pipeline
def main() -> int:
    section("QuickKart cleaning pipeline")
    log(f"RAW_DIR   = {RAW_DIR}")
    log(f"CLEAN_DIR = {CLEAN_DIR}")

    if not RAW_DIR.exists():
        log(f"ERROR: RAW_DIR not found: {RAW_DIR}")
        return 1
    CLEAN_DIR.mkdir(parents=True, exist_ok=True)

    section("Loading raw CSVs")
    raw = {name: pd.read_csv(RAW_DIR / f"{name}.csv") for name in EXPECTED_ROWS}
    for name, df in raw.items():
        expected = EXPECTED_ROWS[name]
        log(f"  {name}: {len(df):,} rows (expected {expected:,}) "
            f"{'OK' if len(df) == expected else 'MISMATCH'}")
        if len(df) != expected:
            log(f"ERROR: row count mismatch for {name}")
            return 1

    section("Cleaning each table")
    cleaned = {
        "customers":   clean_customers(raw["customers"]),
        "sellers":     clean_sellers(raw["sellers"]),
        "products":    clean_products(raw["products"]),
        "orders":      clean_orders(raw["orders"]),
        "order_items": clean_order_items(raw["order_items"]),
        "shipments":   clean_shipments(raw["shipments"]),
    }

    section("Cross-table referential integrity")
    assert_no_orphans(cleaned["orders"],      "customer_id", cleaned["customers"]["customer_id"], "orders -> customers")
    assert_no_orphans(cleaned["order_items"], "order_id",    cleaned["orders"]["order_id"],       "order_items -> orders")
    assert_no_orphans(cleaned["order_items"], "product_id",  cleaned["products"]["product_id"],   "order_items -> products")
    assert_no_orphans(cleaned["order_items"], "seller_id",   cleaned["sellers"]["seller_id"],     "order_items -> sellers")
    assert_no_orphans(cleaned["shipments"],   "order_id",    cleaned["orders"]["order_id"],       "shipments -> orders")
    log("  all FK checks passed (5/5)")

    section("GMV checksum reconciliation")
    delivered = cleaned["orders"].loc[cleaned["orders"]["status"] == "Delivered", "order_id"]
    items_delivered = cleaned["order_items"][cleaned["order_items"]["order_id"].isin(delivered)]
    gmv = (items_delivered["quantity"] * items_delivered["unit_price"]).sum()
    log(f"  GMV (gross, delivered) = Rs {gmv:,.2f}")
    log(f"  expected               = Rs {EXPECTED_GMV:,.2f}")
    if not np.isclose(gmv, EXPECTED_GMV, atol=0.01):
        log("ERROR: GMV checksum FAILED after cleaning")
        return 1
    log("  PASS - GMV reconciles to the rupee")

    section("Writing cleaned CSVs")
    for name, df in cleaned.items():
        path = CLEAN_DIR / f"{name}_clean.csv"
        df.to_csv(path, index=False, date_format="%Y-%m-%d %H:%M:%S")
        log(f"  wrote {path.name}  ({len(df):,} rows, {path.stat().st_size/1024:,.0f} KB)")

    section("Done")
    log(f"All 6 cleaned files in: {CLEAN_DIR}")

    (CLEAN_DIR / "_cleaning_report.txt").write_text("\n".join(report_lines), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())

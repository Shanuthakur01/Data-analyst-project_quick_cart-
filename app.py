"""
app.py - QuickKart Analytics Dashboard

Beautiful, interactive dashboard for the Head of Marketplace and Head of Logistics.
Reads cleaned CSVs produced by clean_data.py.

Run from: C:\\Users\\Hp\\Desktop\\quick_cart
Command:  streamlit run app.py
"""
from pathlib import Path
import pandas as pd
import numpy as np
import streamlit as st
import plotly.express as px
import plotly.graph_objects as go

# ========================================================== config
BASE_DIR  = Path(__file__).parent
CLEAN_DIR = BASE_DIR / "cleaned"

PRIMARY  = "#1e3a8a"
ACCENT   = "#b45309"
GOOD     = "#16a34a"
BAD      = "#dc2626"
NEUTRAL  = "#64748b"

CATEGORY_COLORS = {
    "Electronics":    "#1e3a8a",
    "Home & Kitchen": "#b45309",
    "Fashion":        "#0891b2",
    "Grocery":        "#16a34a",
    "Books":          "#7c3aed",
}

CARRIER_COLORS = {
    "InHouse":   GOOD,
    "BlueDart":  "#3b82f6",
    "Delhivery": BAD,
    "Ekart":     ACCENT,
}

EXPECTED_GMV = 2_784_007_580.00


# ========================================================== formatters
def inr_short(value: float) -> str:
    if value >= 1e7:
        return f"₹{value/1e7:,.2f} Cr"
    if value >= 1e5:
        return f"₹{value/1e5:,.2f} L"
    return f"₹{value:,.0f}"

def pct(value: float) -> str:
    return f"{value:.2f}%"

def num(value: int) -> str:
    return f"{value:,}"


# ========================================================== page setup
st.set_page_config(
    page_title="QuickKart Analytics",
    page_icon="📦",
    layout="wide",
    initial_sidebar_state="expanded",
)

st.markdown(
    """
<style>
.block-container { padding-top: 1.5rem; padding-bottom: 2rem; max-width: 1400px; }
h1 { color: #1e3a8a; font-weight: 700; margin-bottom: 0; }
h2, h3 { color: #1e3a8a; }
.subtitle { color: #64748b; font-size: 0.95rem; margin: 0.25rem 0 1rem; }
[data-testid="stMetric"] {
  background: #ffffff;
  border: 1px solid #e2e8f0;
  border-radius: 10px;
  padding: 14px 18px;
  box-shadow: 0 1px 3px rgba(0,0,0,0.04);
}
[data-testid="stMetricLabel"] { color: #64748b; font-size: 0.85rem; font-weight: 500; }
[data-testid="stMetricValue"] { color: #1e3a8a; font-weight: 700; }
[data-testid="stSidebar"] { background: #f8fafc; }
.finding-card {
  background: #f0fdf4;
  border-left: 4px solid #16a34a;
  padding: 16px 20px;
  border-radius: 6px;
  margin: 12px 0 18px;
}
.finding-card h3 { color: #15803d; margin: 0 0 6px; font-size: 1.05rem; }
.finding-card p  { margin: 0; color: #334155; font-size: 0.95rem; }
.contrarian {
  background: #fef3c7;
  border-left: 4px solid #b45309;
}
.contrarian h3 { color: #b45309; }
.recon-badge {
  display: inline-block; padding: 4px 10px; border-radius: 4px;
  background: #f0fdf4; color: #15803d; font-size: 0.8rem; font-weight: 600;
  border: 1px solid #bbf7d0;
}
.recon-bad { background: #fef2f2; color: #b91c1c; border-color: #fecaca; }
hr { margin: 1.5rem 0; }
</style>
""",
    unsafe_allow_html=True,
)


# ========================================================== data loading
@st.cache_data(show_spinner="Loading QuickKart data…")
def load_data() -> dict:
    if not CLEAN_DIR.exists():
        st.error(f"Cleaned data directory not found:\n  {CLEAN_DIR}\n\nRun `python clean_data.py` first.")
        st.stop()

    cust  = pd.read_csv(CLEAN_DIR / "customers_clean.csv",  parse_dates=["signup_date"])
    sell  = pd.read_csv(CLEAN_DIR / "sellers_clean.csv")
    prod  = pd.read_csv(CLEAN_DIR / "products_clean.csv")
    ord_  = pd.read_csv(CLEAN_DIR / "orders_clean.csv",     parse_dates=["created_at", "promised_delivery_date"])
    items = pd.read_csv(CLEAN_DIR / "order_items_clean.csv")
    ship  = pd.read_csv(CLEAN_DIR / "shipments_clean.csv",  parse_dates=["shipped_at", "delivered_at"])

    items["gross_value"] = items["quantity"] * items["unit_price"]

    # order-grain facts
    order_money = items.groupby("order_id", as_index=False).agg(
        gmv=("gross_value", "sum"),
        items_count=("quantity", "sum"),
    )
    orders = (
        ord_.merge(cust[["customer_id", "city", "state", "segment"]], on="customer_id", how="left")
            .merge(order_money, on="order_id", how="left")
            .merge(
                ship[["order_id", "carrier", "shipped_at", "delivered_at",
                      "ship_from_city", "ship_to_city", "delivery_status"]],
                on="order_id", how="left",
            )
    )
    orders["is_delayed"] = (
        orders["delivered_at"].notna()
        & (orders["delivered_at"] > pd.to_datetime(orders["promised_delivery_date"]))
    )
    orders["delay_days"] = (
        orders["delivered_at"] - pd.to_datetime(orders["promised_delivery_date"])
    ).dt.days
    orders["transit_days"] = (orders["delivered_at"] - orders["shipped_at"]).dt.days
    orders["month"] = orders["created_at"].dt.to_period("M").dt.to_timestamp()

    # item-grain facts (for category cuts)
    items_facts = (
        items.merge(prod[["product_id", "category", "subcategory"]], on="product_id", how="left")
             .merge(ord_[["order_id", "status", "created_at", "customer_id"]],
                    on="order_id", how="left")
             .merge(cust[["customer_id", "city", "segment"]], on="customer_id", how="left")
    )
    items_facts["month"] = items_facts["created_at"].dt.to_period("M").dt.to_timestamp()

    return {
        "customers":   cust,
        "sellers":     sell,
        "products":    prod,
        "orders":      orders,
        "items":       items_facts,
    }


@st.cache_data
def compute_cohort(orders: pd.DataFrame) -> pd.DataFrame:
    """For each customer, label first delivered order on-time/delayed, then
    flag whether they placed another delivered order within 90 days."""
    d = orders[orders["status"] == "Delivered"].dropna(subset=["delivered_at"]).copy()
    d = d.sort_values(["customer_id", "created_at"])
    first = d.groupby("customer_id", as_index=False).first()
    first["first_cohort"] = np.where(first["is_delayed"], "Delayed", "On-Time")
    first["window_end"]   = first["created_at"] + pd.Timedelta(days=90)

    later = d.merge(
        first[["customer_id", "created_at", "window_end"]]
             .rename(columns={"created_at": "first_at"}),
        on="customer_id", how="inner",
    )
    later = later[(later["created_at"] > later["first_at"])
                  & (later["created_at"] <= later["window_end"])]
    repeaters = set(later["customer_id"].unique())
    first["repeated_90d"] = first["customer_id"].isin(repeaters)
    return first


data    = load_data()
orders  = data["orders"]
items   = data["items"]


# ========================================================== sidebar filters
with st.sidebar:
    st.markdown("### 🔍 Filters")

    min_d = orders["created_at"].min().date()
    max_d = orders["created_at"].max().date()
    date_range = st.date_input("Date range", value=(min_d, max_d),
                               min_value=min_d, max_value=max_d)

    cities     = sorted(orders["city"].dropna().unique())
    carriers   = sorted(orders["carrier"].dropna().unique())
    categories = sorted(items["category"].dropna().unique())
    segments   = sorted(orders["segment"].dropna().unique())

    sel_cities     = st.multiselect("Cities",     cities,     default=[])
    sel_carriers   = st.multiselect("Carriers",   carriers,   default=[])
    sel_categories = st.multiselect("Categories", categories, default=[])
    sel_segments   = st.multiselect("Segments",   segments,   default=[])

    st.markdown("---")
    st.caption("KPIs use **Delivered orders only**.")
    st.caption("Hover any chart for details · drag to zoom.")


# ========================================================== apply filters
def apply_filters(df: pd.DataFrame) -> pd.DataFrame:
    out = df
    if isinstance(date_range, tuple) and len(date_range) == 2:
        out = out[(out["created_at"].dt.date >= date_range[0])
                  & (out["created_at"].dt.date <= date_range[1])]
    if sel_cities    and "city" in out.columns:    out = out[out["city"].isin(sel_cities)]
    if sel_carriers  and "carrier" in out.columns: out = out[out["carrier"].isin(sel_carriers)]
    if sel_segments  and "segment" in out.columns: out = out[out["segment"].isin(sel_segments)]
    return out


orders_f = apply_filters(orders)
items_f  = apply_filters(items)
if sel_categories:
    items_f  = items_f[items_f["category"].isin(sel_categories)]
    valid    = set(items_f["order_id"].unique())
    orders_f = orders_f[orders_f["order_id"].isin(valid)]

orders_d = orders_f[orders_f["status"] == "Delivered"]
items_d  = items_f[items_f["status"] == "Delivered"]


# ========================================================== header
st.title("📦 QuickKart Analytics")
st.markdown(
    '<p class="subtitle">Marketplace &amp; Logistics intelligence · 18 months of activity</p>',
    unsafe_allow_html=True,
)


# ========================================================== KPI strip
gmv         = items_d["gross_value"].sum()
n_orders    = orders_d["order_id"].nunique()
n_customers = orders_d["customer_id"].nunique()

owd = orders_d.dropna(subset=["delivered_at"])
ontime_pct        = (1 - owd["is_delayed"].mean()) * 100 if len(owd) else 0
avg_transit_days  = owd["transit_days"].mean() if len(owd) else 0

k1, k2, k3, k4, k5 = st.columns(5)
k1.metric("Total GMV",          inr_short(gmv))
k2.metric("Delivered Orders",   num(n_orders))
k3.metric("Unique Customers",   num(n_customers))
k4.metric("On-Time Rate",       pct(ontime_pct))
k5.metric("Avg Delivery Days",  f"{avg_transit_days:.1f}")

# reconciliation badge (only meaningful with no filters)
no_filters = (
    not sel_cities and not sel_carriers and not sel_categories and not sel_segments
    and isinstance(date_range, tuple) and date_range[0] == min_d and date_range[1] == max_d
)
if no_filters:
    ok = np.isclose(gmv, EXPECTED_GMV, atol=0.01)
    badge_class = "recon-badge" if ok else "recon-badge recon-bad"
    icon = "✓" if ok else "✗"
    st.markdown(
        f'<div style="text-align:right; margin-top:8px;">'
        f'<span class="{badge_class}">GMV reconciles {icon} ₹{EXPECTED_GMV:,.0f}</span>'
        f"</div>",
        unsafe_allow_html=True,
    )

st.markdown("")


# ========================================================== tabs
tab_m, tab_l, tab_c = st.tabs(["📊  Marketplace", "🚚  Logistics", "👥  Customer Cohort"])


# ---------------------------------------------------------- MARKETPLACE
with tab_m:
    c1, c2 = st.columns([2, 1])

    with c1:
        st.subheader("Monthly GMV Trend")
        monthly = items_d.groupby("month", as_index=False)["gross_value"].sum()
        fig = px.area(monthly, x="month", y="gross_value",
                      labels={"month": "", "gross_value": "GMV (₹)"})
        fig.update_traces(line_color=PRIMARY, fillcolor="rgba(30, 58, 138, 0.15)")
        fig.update_layout(height=340, margin=dict(t=10, l=0, r=0, b=0),
                          hovermode="x unified", plot_bgcolor="white")
        fig.update_yaxes(gridcolor="#e2e8f0", zeroline=False, tickformat=",.0s")
        fig.update_xaxes(gridcolor="#f1f5f9")
        st.plotly_chart(fig, use_container_width=True)

    with c2:
        st.subheader("Category Mix")
        cat_mix = items_d.groupby("category", as_index=False)["gross_value"].sum()
        cat_mix = cat_mix.sort_values("gross_value", ascending=False)
        fig = px.pie(cat_mix, values="gross_value", names="category", hole=0.55,
                     color="category", color_discrete_map=CATEGORY_COLORS)
        fig.update_traces(textposition="outside", textinfo="percent+label")
        fig.update_layout(height=340, margin=dict(t=10, l=0, r=0, b=0),
                          showlegend=False)
        st.plotly_chart(fig, use_container_width=True)

    st.markdown("")
    c3, c4 = st.columns(2)

    with c3:
        st.subheader("Top 10 Cities by GMV")
        city_gmv = items_d.groupby("city", as_index=False)["gross_value"].sum()
        city_gmv = city_gmv.sort_values("gross_value", ascending=True).tail(10)
        fig = px.bar(city_gmv, x="gross_value", y="city", orientation="h",
                     labels={"gross_value": "GMV (₹)", "city": ""})
        fig.update_traces(marker_color=PRIMARY)
        fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                          plot_bgcolor="white")
        fig.update_xaxes(gridcolor="#e2e8f0", tickformat=",.0s")
        st.plotly_chart(fig, use_container_width=True)

    with c4:
        st.subheader("Top 10 Sellers by GMV")
        sellers = data["sellers"]
        sellers_gmv = (items_d.groupby("seller_id", as_index=False)["gross_value"].sum()
                              .merge(sellers[["seller_id", "seller_name"]], on="seller_id"))
        sellers_gmv = sellers_gmv.sort_values("gross_value", ascending=True).tail(10)
        fig = px.bar(sellers_gmv, x="gross_value", y="seller_name", orientation="h",
                     labels={"gross_value": "GMV (₹)", "seller_name": ""})
        fig.update_traces(marker_color=ACCENT)
        fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                          plot_bgcolor="white")
        fig.update_xaxes(gridcolor="#e2e8f0", tickformat=",.0s")
        st.plotly_chart(fig, use_container_width=True)


# ---------------------------------------------------------- LOGISTICS
with tab_l:
    c1, c2 = st.columns(2)

    with c1:
        st.subheader("Delay Rate by Carrier")
        carrier_stats = (owd.groupby("carrier", as_index=False)
                            .agg(orders=("order_id", "nunique"),
                                 delay_rate=("is_delayed", "mean")))
        carrier_stats["delay_pct"] = carrier_stats["delay_rate"] * 100
        carrier_stats = carrier_stats.sort_values("delay_pct")
        fig = px.bar(carrier_stats, x="carrier", y="delay_pct",
                     text=carrier_stats["delay_pct"].round(1).astype(str) + "%",
                     color="carrier", color_discrete_map=CARRIER_COLORS,
                     labels={"delay_pct": "Delay rate (%)", "carrier": ""})
        fig.update_traces(textposition="outside")
        fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                          showlegend=False, plot_bgcolor="white")
        fig.update_yaxes(gridcolor="#e2e8f0", range=[0, max(carrier_stats["delay_pct"]) * 1.2])
        st.plotly_chart(fig, use_container_width=True)

    with c2:
        st.subheader("Delivery Status Mix")
        status_mix = (orders_d.dropna(subset=["delivery_status"])
                              .groupby("delivery_status", as_index=False)
                              .agg(count=("order_id", "nunique")))
        status_order = ["OnTime", "Late_1_2d", "Late_3_5d", "Late_5p", "InTransit", "Lost"]
        status_colors = {
            "OnTime": GOOD, "Late_1_2d": "#fbbf24", "Late_3_5d": "#f97316",
            "Late_5p": BAD, "InTransit": NEUTRAL, "Lost": "#1f2937",
        }
        status_mix["delivery_status"] = pd.Categorical(
            status_mix["delivery_status"], categories=status_order, ordered=True
        )
        status_mix = status_mix.sort_values("delivery_status")
        fig = px.pie(status_mix, values="count", names="delivery_status", hole=0.55,
                     color="delivery_status", color_discrete_map=status_colors)
        fig.update_traces(textposition="outside", textinfo="percent+label")
        fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                          showlegend=False)
        st.plotly_chart(fig, use_container_width=True)

    st.markdown("")
    c3, c4 = st.columns([3, 2])

    with c3:
        st.subheader("Worst 10 Delivery Lanes")
        st.caption("Origin → Destination, ranked by delay rate (min 100 shipments)")
        lanes = (owd.groupby(["ship_from_city", "ship_to_city"], as_index=False)
                    .agg(orders=("order_id", "nunique"),
                         delay_rate=("is_delayed", "mean"),
                         avg_days_late=("delay_days", "mean")))
        lanes = lanes[lanes["orders"] >= 100].copy()
        lanes["delay_rate"] = (lanes["delay_rate"] * 100).round(1)
        lanes["avg_days_late"] = lanes["avg_days_late"].round(1)
        lanes = lanes.sort_values("delay_rate", ascending=False).head(10)
        lanes.columns = ["From", "To", "Orders", "Delay %", "Avg days late"]
        st.dataframe(
            lanes.style.background_gradient(subset=["Delay %"], cmap="Reds")
                       .format({"Delay %": "{:.1f}%", "Avg days late": "{:.1f}"}),
            use_container_width=True, hide_index=True,
        )

    with c4:
        st.subheader("Days Late Distribution")
        late_only = owd[owd["is_delayed"]]
        if len(late_only):
            fig = px.histogram(late_only, x="delay_days", nbins=20,
                               labels={"delay_days": "Days late", "count": "Orders"})
            fig.update_traces(marker_color=BAD)
            fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                              plot_bgcolor="white", bargap=0.05)
            fig.update_yaxes(gridcolor="#e2e8f0")
            st.plotly_chart(fig, use_container_width=True)
        else:
            st.info("No delayed deliveries in the current selection.")


# ---------------------------------------------------------- COHORT
with tab_c:
    cohort = compute_cohort(orders_f)

    if len(cohort) == 0:
        st.info("No customers in the current selection.")
    else:
        agg = (cohort.groupby("first_cohort", as_index=False)
                     .agg(customers=("customer_id", "nunique"),
                          repeated=("repeated_90d", "sum")))
        agg["repeat_pct"] = (agg["repeated"] / agg["customers"]) * 100

        ontime_row  = agg[agg["first_cohort"] == "On-Time"]
        delayed_row = agg[agg["first_cohort"] == "Delayed"]
        ontime_pct_c  = float(ontime_row["repeat_pct"].iloc[0])  if len(ontime_row)  else 0
        delayed_pct_c = float(delayed_row["repeat_pct"].iloc[0]) if len(delayed_row) else 0
        gap = ontime_pct_c - delayed_pct_c

        card_class = "finding-card contrarian" if abs(gap) < 5 else "finding-card"
        verdict = (
            "Delivery delay does NOT measurably hurt repeat purchase"
            if abs(gap) < 5
            else "Delivery delay materially reduces repeat purchase"
        )
        st.markdown(
            f'<div class="{card_class}"><h3>Headline finding</h3>'
            f"<p><b>{verdict}.</b> Customers whose first delivered order arrived "
            f"on time repeat at <b>{ontime_pct_c:.2f}%</b>; those whose first order "
            f"was delayed repeat at <b>{delayed_pct_c:.2f}%</b> — a "
            f"<b>{abs(gap):.2f} percentage-point</b> "
            f"{'gap (within noise)' if abs(gap) < 5 else 'gap'}.</p></div>",
            unsafe_allow_html=True,
        )

        c1, c2 = st.columns([1, 1])

        with c1:
            st.subheader("90-day Repeat Rate by First-Order Experience")
            agg_plot = agg.sort_values("first_cohort", ascending=False)
            fig = px.bar(agg_plot, x="first_cohort", y="repeat_pct",
                         text=agg_plot["repeat_pct"].round(2).astype(str) + "%",
                         color="first_cohort",
                         color_discrete_map={"On-Time": GOOD, "Delayed": BAD},
                         labels={"first_cohort": "First-order experience",
                                 "repeat_pct": "90-day repeat rate (%)"})
            fig.update_traces(textposition="outside")
            fig.update_layout(height=380, margin=dict(t=10, l=0, r=0, b=0),
                              showlegend=False, plot_bgcolor="white")
            fig.update_yaxes(gridcolor="#e2e8f0", range=[0, max(agg["repeat_pct"]) * 1.2])
            st.plotly_chart(fig, use_container_width=True)

        with c2:
            st.subheader("Cohort Breakdown")
            display = agg[["first_cohort", "customers", "repeated", "repeat_pct"]].copy()
            display.columns = ["First-order cohort", "Customers", "Repeated in 90d", "Repeat %"]
            display = display.sort_values("First-order cohort", ascending=False)
            st.dataframe(
                display.style.format({
                    "Customers":         "{:,}",
                    "Repeated in 90d":   "{:,}",
                    "Repeat %":          "{:.2f}%",
                }),
                use_container_width=True, hide_index=True,
            )
            st.markdown("")
            st.caption(
                "**Method:** Each customer is labelled by whether their first delivered "
                "order was on-time or delayed. The repeat metric checks whether any "
                "additional delivered order followed within 90 days."
            )


# ========================================================== footer
st.markdown("<hr>", unsafe_allow_html=True)
st.caption(
    f"QuickKart Analytics · Day-5 deliverable · "
    f"data range {orders['created_at'].min():%b %Y} – {orders['created_at'].max():%b %Y} · "
    f"all KPIs reactive to sidebar filters"
)

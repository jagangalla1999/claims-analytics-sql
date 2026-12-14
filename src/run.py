"""Build the warehouse, run data-quality checks, run KPI queries, draw charts.

    python src/generate_data.py
    python src/run.py
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

import duckdb
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]
DATA, SQL, REPORTS = ROOT / "data", ROOT / "sql", ROOT / "reports"


def named_queries(text: str) -> dict[str, str]:
    parts = re.split(r"^-- name: (\w+)\s*$", text, flags=re.M)
    return {parts[i]: parts[i + 1].strip().rstrip(";") for i in range(1, len(parts), 2)}


def main() -> int:
    REPORTS.mkdir(exist_ok=True)
    con = duckdb.connect(str(ROOT / "claims.duckdb"))
    for t in ("members", "providers", "claims"):
        con.execute(f"CREATE OR REPLACE TABLE raw_{t} AS SELECT * FROM read_csv_auto('{DATA / (t + '.csv')}')")
    con.execute((SQL / "01_model.sql").read_text())

    dq = con.execute((SQL / "02_data_quality.sql").read_text()).fetchall()
    print("Data quality")
    for name, failed in dq:
        print(f"  {'PASS' if failed == 0 else 'FAIL'}  {name}: {failed}")
    if any(f for _, f in dq):
        print("Data-quality checks failed; stopping.")
        return 1

    results = {}
    for name, q in named_queries((SQL / "03_kpis.sql").read_text()).items():
        df = con.execute(q).df()
        df.to_csv(REPORTS / f"{name}.csv", index=False)
        results[name] = df
        print(f"\n== {name}\n{df.head(12).to_string(index=False)}")

    fig, ax = plt.subplots(1, 2, figsize=(11, 3.6))
    p = results["pmpm_by_month"]
    ax[0].plot(p["month_start"], p["pmpm"], marker="o", color="#2a6fdb", label="PMPM")
    ax[0].plot(p["month_start"], p["pmpm_3mo_avg"], color="#9aa4b2", ls="--", label="3-mo avg")
    ax[0].set_title("Paid per member per month ($)")
    ax[0].legend(frameon=False)
    e = results["er_visits_per_1000"]
    ax[1].bar(e["month_start"].astype(str).str[5:7], e["er_per_1000"], color="#e07a3f")
    ax[1].set_title("ER visits per 1,000 member months")
    for a in ax:
        a.spines[["top", "right"]].set_visible(False)
        a.tick_params(axis="x", labelrotation=45)
    fig.tight_layout()
    fig.savefig(REPORTS / "kpi_charts.png", dpi=150)
    print(f"\nCharts saved to {REPORTS / 'kpi_charts.png'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

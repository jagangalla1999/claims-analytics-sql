# Medicaid Claims Analytics in SQL

**A small claims data warehouse with a star schema, data-quality gates and KPI queries. It answers the questions health-plan leadership actually asks.** All data is synthetic.

![KPI charts](reports/kpi_charts.png)

## The business questions

| Question | Query | What the data shows |
|---|---|---|
| What are we paying per member, and is it trending? | `pmpm_by_month` | PMPM with a 3-month rolling average (window functions) |
| Which plans cost the most? | `pmpm_by_plan` | PMPM by eligibility group, using member-months as the denominator |
| Is ER use seasonal? | `er_visits_per_1000` | ER visits per 1,000 member-months jump about 70% in Dec–Feb |
| Which providers have a denial problem? | `denial_outliers` | One provider denied at **5.9× the network rate**, which is worth a provider-relations call |
| Why are claims denied? | `denial_reasons` | Denial mix by reason |
| How fast are claims paid? | `payment_lag` | Average and P90 lag, and % paid within 30 days (the basis for IBNR estimates) |
| How concentrated is spend? | `top_cost_members` | Spend share of the top 1% of members (NTILE) |

## Model

```
dim_member ─┐
dim_provider ┼── fact_claim          fact_member_month (PMPM denominator)
dim_date ────┘
```

- `sql/01_model.sql` builds the typed star schema, plus a **member-month** fact: one row per member per eligible month. This is the correct denominator for PMPM and utilization-per-1,000 metrics.
- `sql/02_data_quality.sql` runs seven checks that **stop the build** if any fail:
  - orphan member or provider keys
  - duplicate claim IDs
  - paid > allowed
  - paid before service
  - service outside eligibility
  - denial with no reason
- `sql/03_kpis.sql` holds the named KPI queries. Each one is written to `reports/<name>.csv`.

## Run it

```bash
pip install duckdb pandas matplotlib
python src/generate_data.py      # 20k members, about 140k claims (synthetic)
python src/run.py                # build warehouse -> DQ gate -> KPIs -> charts
```

## Background

I built Power BI reporting on Medicaid eligibility and program data for a state health program: **18 reports used by 40+ program leaders, at 99.5% accuracy against source**. This repo shows the same thinking in portable SQL: define the metric correctly, gate on data quality, then visualize.

**Stack:** SQL (DuckDB) · window functions · star schema · Python · matplotlib

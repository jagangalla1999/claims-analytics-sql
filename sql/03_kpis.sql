-- name: pmpm_by_month
-- Paid per member per month, with a 3-month rolling average.
WITH paid AS (
  SELECT date_trunc('month', service_date)::DATE AS month_start, SUM(paid_amount) AS paid
  FROM fact_claim GROUP BY 1
), mm AS (
  SELECT month_start, COUNT(*) AS member_months FROM fact_member_month GROUP BY 1
)
SELECT mm.month_start,
       mm.member_months,
       ROUND(p.paid, 2)                                   AS paid,
       ROUND(p.paid / mm.member_months, 2)                AS pmpm,
       ROUND(AVG(p.paid / mm.member_months) OVER (
             ORDER BY mm.month_start ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS pmpm_3mo_avg
FROM mm JOIN paid p USING (month_start)
WHERE mm.month_start < DATE '2026-01-01'
ORDER BY 1;

-- name: pmpm_by_plan
SELECT mm.plan,
       COUNT(*)                                        AS member_months,
       ROUND(SUM(c.paid) / COUNT(*), 2)                AS pmpm
FROM fact_member_month mm
LEFT JOIN (
  SELECT member_id, date_trunc('month', service_date)::DATE AS month_start, SUM(paid_amount) AS paid
  FROM fact_claim GROUP BY 1, 2
) c USING (member_id, month_start)
WHERE mm.month_start < DATE '2026-01-01'
GROUP BY 1 ORDER BY pmpm DESC;

-- name: er_visits_per_1000
-- ER utilization per 1,000 member months: shows the winter spike.
SELECT mm.month_start,
       ROUND(1000.0 * COALESCE(er.visits, 0) / mm.member_months, 1) AS er_per_1000
FROM (SELECT month_start, COUNT(*) AS member_months FROM fact_member_month GROUP BY 1) mm
LEFT JOIN (
  SELECT date_trunc('month', service_date)::DATE AS month_start, COUNT(*) AS visits
  FROM fact_claim WHERE service_category = 'Emergency Room' GROUP BY 1
) er USING (month_start)
WHERE mm.month_start < DATE '2026-01-01'
ORDER BY 1;

-- name: denial_outliers
-- Providers whose denial rate is far above the network rate (min 50 claims).
WITH p AS (
  SELECT provider_id, COUNT(*) AS claims,
         AVG(CASE WHEN claim_status = 'DENIED' THEN 1 ELSE 0 END) AS denial_rate
  FROM fact_claim GROUP BY 1 HAVING COUNT(*) >= 50
), net AS (SELECT AVG(CASE WHEN claim_status='DENIED' THEN 1 ELSE 0 END) AS rate FROM fact_claim)
SELECT p.provider_id, d.provider_type, p.claims,
       ROUND(100 * p.denial_rate, 1)   AS denial_pct,
       ROUND(100 * net.rate, 1)        AS network_pct,
       ROUND(p.denial_rate / net.rate, 1) AS times_network
FROM p CROSS JOIN net JOIN dim_provider d USING (provider_id)
WHERE p.denial_rate > 2 * net.rate
ORDER BY denial_pct DESC;

-- name: denial_reasons
SELECT denial_reason, COUNT(*) AS claims,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_denials
FROM fact_claim WHERE claim_status = 'DENIED'
GROUP BY 1 ORDER BY claims DESC;

-- name: payment_lag
-- How long claims take to pay, and how complete a month is after N days (IBNR view).
SELECT service_category,
       ROUND(AVG(lag_days), 1)                               AS avg_lag_days,
       quantile_cont(lag_days, 0.9)                          AS p90_lag_days,
       ROUND(100 * AVG(CASE WHEN lag_days <= 30 THEN 1 ELSE 0 END), 1) AS pct_paid_within_30d
FROM fact_claim WHERE claim_status = 'PAID'
GROUP BY 1 ORDER BY avg_lag_days DESC;

-- name: top_cost_members
-- Top 1% of members by paid amount and their share of total spend.
WITH m AS (
  SELECT member_id, SUM(paid_amount) AS paid,
         NTILE(100) OVER (ORDER BY SUM(paid_amount) DESC) AS pctile
  FROM fact_claim GROUP BY 1
)
SELECT COUNT(*)                                    AS members_in_top_1pct,
       ROUND(SUM(paid), 0)                         AS paid_top_1pct,
       ROUND(100 * SUM(paid) / (SELECT SUM(paid_amount) FROM fact_claim), 1) AS pct_of_total_spend
FROM m WHERE pctile = 1;

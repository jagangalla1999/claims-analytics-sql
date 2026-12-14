-- Star schema: one fact table (claims) and conformed dimensions.
-- Raw CSVs land as raw_* tables first (loaded by src/run.py).

CREATE OR REPLACE TABLE dim_member AS
SELECT member_id, plan, county, age_band,
       CAST(eligibility_start AS DATE) AS eligibility_start,
       CAST(eligibility_end   AS DATE) AS eligibility_end
FROM raw_members;

CREATE OR REPLACE TABLE dim_provider AS
SELECT provider_id, provider_type, county FROM raw_providers;

CREATE OR REPLACE TABLE dim_date AS
SELECT d::DATE                         AS date_key,
       date_trunc('month', d)::DATE    AS month_start,
       EXTRACT(year FROM d)            AS year,
       EXTRACT(quarter FROM d)         AS quarter,
       strftime(d, '%b')               AS month_name
FROM range(DATE '2025-01-01', DATE '2026-12-31', INTERVAL 1 DAY) t(d);

CREATE OR REPLACE TABLE fact_claim AS
SELECT claim_id, member_id, provider_id, service_category,
       CAST(service_date AS DATE) AS service_date,
       CAST(paid_date    AS DATE) AS paid_date,
       billed_amount, allowed_amount, paid_amount,
       claim_status, denial_reason,
       date_diff('day', CAST(service_date AS DATE), CAST(paid_date AS DATE)) AS lag_days
FROM raw_claims;

-- Member months: one row per member per month of eligibility (the PMPM denominator).
CREATE OR REPLACE TABLE fact_member_month AS
SELECT m.member_id, m.plan, m.county, dd.month_start
FROM dim_member m
JOIN (SELECT DISTINCT month_start FROM dim_date) dd
  ON dd.month_start BETWEEN date_trunc('month', m.eligibility_start) AND m.eligibility_end;

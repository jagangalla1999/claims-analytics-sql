-- Data-quality checks. Each returns ONE row: check_name, failed_rows.
-- run.py fails the build if any check returns failed_rows > 0.

SELECT 'claims with unknown member' AS check_name, COUNT(*) AS failed_rows
FROM fact_claim c LEFT JOIN dim_member m USING (member_id) WHERE m.member_id IS NULL
UNION ALL
SELECT 'claims with unknown provider', COUNT(*)
FROM fact_claim c LEFT JOIN dim_provider p USING (provider_id) WHERE p.provider_id IS NULL
UNION ALL
SELECT 'duplicate claim ids', COUNT(*) - COUNT(DISTINCT claim_id) FROM fact_claim
UNION ALL
SELECT 'paid more than allowed', COUNT(*) FROM fact_claim WHERE paid_amount > allowed_amount
UNION ALL
SELECT 'paid before service', COUNT(*) FROM fact_claim WHERE paid_date < service_date
UNION ALL
SELECT 'service outside eligibility', COUNT(*)
FROM fact_claim c JOIN dim_member m USING (member_id)
WHERE c.service_date NOT BETWEEN m.eligibility_start AND m.eligibility_end
UNION ALL
SELECT 'denied without reason', COUNT(*) FROM fact_claim WHERE claim_status = 'DENIED' AND denial_reason IS NULL;

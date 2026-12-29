-- Example query. Title: "What was our fraud rate in July 2026?"
SELECT txn_month, cohort_maturity, MEASURE(gross_fraud_bps) AS fraud_rate_bps
FROM fraud_lab.cards.card_fraud_metrics
WHERE txn_month = DATE'2026-07-01'
GROUP BY ALL;

-- Example query. Title: "Which merchant categories have the worst fraud rate?"
SELECT merchant_category, MEASURE(gross_fraud_bps) AS fraud_rate_bps
FROM fraud_lab.cards.card_fraud_metrics
WHERE cohort_maturity = 'Mature'
GROUP BY ALL
ORDER BY fraud_rate_bps DESC;

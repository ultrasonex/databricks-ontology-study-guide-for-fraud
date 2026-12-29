SELECT txn_month,
       cohort_maturity,
       ROUND(MEASURE(gross_fraud_bps), 1) AS gross_bps,
       ROUND(MEASURE(net_fraud_bps), 1)   AS net_bps
FROM fraud_lab.cards.card_fraud_metrics
GROUP BY ALL
ORDER BY txn_month, cohort_maturity;

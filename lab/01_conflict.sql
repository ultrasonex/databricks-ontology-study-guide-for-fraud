-- One question, four defensible answers: "What was our fraud rate in July 2026?"
WITH j AS (
  SELECT t.*, f.case_status, f.fraud_type, f.recovered_usd,
         f.case_status = 'CONFIRMED' AND f.fraud_type <> 'FIRST_PARTY' AS official_fraud
  FROM fraud_lab.cards.card_txn t
  LEFT JOIN fraud_lab.cards.fraud_case f USING (txn_id)
)
SELECT 'Ops dashboard: cases reported in July / July authorizations' AS team_definition,
  ROUND(10000 * (SELECT COUNT(*) FROM fraud_lab.cards.fraud_case
                 WHERE reported_date BETWEEN '2026-07-01' AND '2026-07-31')
              / (SELECT COUNT(*) FROM fraud_lab.cards.card_txn
                 WHERE txn_date BETWEEN '2026-07-01' AND '2026-07-31'), 1) AS answer_bps
UNION ALL
SELECT 'Disputes notebook: every case, by value',
  ROUND(10000 * SUM(CASE WHEN case_status IS NOT NULL THEN amount_usd END)
              / SUM(CASE WHEN is_settled THEN amount_usd END), 1)
FROM j WHERE txn_date BETWEEN '2026-07-01' AND '2026-07-31'
UNION ALL
SELECT 'Risk policy: confirmed third-party, gross',
  ROUND(10000 * SUM(CASE WHEN official_fraud THEN amount_usd END)
              / SUM(CASE WHEN is_settled THEN amount_usd END), 1)
FROM j WHERE txn_date BETWEEN '2026-07-01' AND '2026-07-31'
UNION ALL
SELECT 'Finance: confirmed third-party, net of recoveries',
  ROUND(10000 * SUM(CASE WHEN official_fraud THEN amount_usd - recovered_usd END)
              / SUM(CASE WHEN is_settled THEN amount_usd END), 1)
FROM j WHERE txn_date BETWEEN '2026-07-01' AND '2026-07-31';

-- Vouch for the governed metric
SET TAG ON TABLE fraud_lab.cards.card_fraud_metrics
  `system.certification_status` = `certified`;

-- Let the analysts use the metric without opening case-level data
GRANT USE CATALOG ON CATALOG fraud_lab TO `fraud_analysts`;
GRANT USE SCHEMA  ON SCHEMA  fraud_lab.cards TO `fraud_analysts`;
GRANT SELECT ON TABLE fraud_lab.cards.card_fraud_metrics TO `fraud_analysts`;

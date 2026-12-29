COMMENT ON TABLE fraud_lab.cards.card_txn IS
  'One row per card authorization, approved or declined. Only is_settled rows are card spend.';
COMMENT ON TABLE fraud_lab.cards.fraud_case IS
  'At most one case per transaction. A case is an allegation until case_status = CONFIRMED.';
ALTER TABLE fraud_lab.cards.card_txn ALTER COLUMN txn_date
  COMMENT 'Date the card was used. The official date basis for fraud rates.';
ALTER TABLE fraud_lab.cards.card_txn ALTER COLUMN is_settled
  COMMENT 'TRUE when the transaction posted. FALSE for declines and authorizations that expired or were reversed.';
ALTER TABLE fraud_lab.cards.fraud_case ALTER COLUMN reported_date
  COMMENT 'Date the case was opened, up to 118 days after the transaction. Use for workload, never for fraud rates.';
ALTER TABLE fraud_lab.cards.fraud_case ALTER COLUMN fraud_type
  COMMENT 'CNP_FRAUD, ACCOUNT_TAKEOVER and LOST_STOLEN are third-party fraud. FIRST_PARTY means the cardholder made the purchase and is excluded from the fraud rate.';
ALTER TABLE fraud_lab.cards.fraud_case ALTER COLUMN recovered_usd
  COMMENT 'US dollars won back through chargeback or merchant credit.';

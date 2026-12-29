-- 1. The parent tag. SQL is fine here because there is no slash in the key.
CREATE GOVERNED TAG fraud_risk
  DESCRIPTION 'Fraud loss, disputes, scams and account takeover';

-- 2. Create the domain and subdomain on the Discover page (steps above).
--    That is what creates the tag fraud_risk/card_fraud.

-- 3. Put the curated asset in the subdomain.
SET TAG ON TABLE fraud_lab.cards.card_fraud_metrics `fraud_risk/card_fraud`;

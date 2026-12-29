CREATE CATALOG IF NOT EXISTS fraud_lab;
CREATE SCHEMA IF NOT EXISTS fraud_lab.cards;

-- 240 merchants in five categories
CREATE OR REPLACE TABLE fraud_lab.cards.merchant AS
SELECT
  CAST(id + 1 AS INT) AS merchant_id,
  concat('Merchant ', lpad(CAST(id + 1 AS STRING), 3, '0')) AS merchant_name,
  CASE pmod(id, 5)
    WHEN 0 THEN 'Digital goods' WHEN 1 THEN 'Travel'
    WHEN 2 THEN 'Electronics'   WHEN 3 THEN 'Grocery'
    ELSE 'Fuel' END AS merchant_category
FROM range(240);

-- 1,000,000 authorizations, 1 June to 30 November 2026
CREATE OR REPLACE TABLE fraud_lab.cards.card_txn AS
WITH draw AS (
  SELECT id,
    pmod(xxhash64(id, 1), 183)              AS d_day,
    pmod(xxhash64(id, 2), 240)              AS d_merchant,
    pmod(xxhash64(id, 3), 100)              AS d_channel,
    pmod(xxhash64(id, 4), 10000) / 10000.0D AS d_amount,
    pmod(xxhash64(id, 5), 100)              AS d_auth,
    pmod(xxhash64(id, 6), 60000)            AS d_account
  FROM range(1000000)
)
SELECT
  id + 1                                              AS txn_id,
  date_add(DATE'2026-06-01', CAST(d_day AS INT))      AS txn_date,
  CAST(d_account + 1 AS INT)                          AS account_id,
  CAST(d_merchant + 1 AS INT)                         AS merchant_id,
  CASE WHEN pmod(d_merchant, 5) IN (0, 1) AND d_channel < 85 THEN 'CNP'
       WHEN pmod(d_merchant, 5) = 2 AND d_channel < 55 THEN 'CNP'
       WHEN pmod(d_merchant, 5) IN (3, 4) AND d_channel < 10 THEN 'CNP'
       ELSE 'CP' END                                  AS channel,
  CAST(4 + 520 * d_amount * d_amount * d_amount AS DECIMAL(12,2)) AS amount_usd,
  CASE WHEN d_auth < 6 THEN 'DECLINED' ELSE 'APPROVED' END        AS auth_status,
  d_auth >= 8                                         AS is_settled
FROM draw;

-- At most one case per transaction. Only cases reported by the
-- 30 November 2026 snapshot exist, exactly as in a live warehouse.
CREATE OR REPLACE TABLE fraud_lab.cards.fraud_case AS
WITH draw AS (
  SELECT t.txn_id, t.txn_date, t.amount_usd,
    pmod(xxhash64(t.txn_id, 11), 100000) AS d_fraud,
    pmod(xxhash64(t.txn_id, 12), 100)    AS d_type,
    pmod(xxhash64(t.txn_id, 13), 100)    AS d_status,
    pmod(xxhash64(t.txn_id, 14), 1000)   AS d_lag,
    pmod(xxhash64(t.txn_id, 15), 100)    AS d_recovery,
    CASE WHEN t.channel = 'CP' THEN 45
         WHEN pmod(t.merchant_id - 1, 5) = 0 THEN 620
         WHEN pmod(t.merchant_id - 1, 5) = 1 THEN 330
         WHEN pmod(t.merchant_id - 1, 5) = 2 THEN 480
         ELSE 160 END
      * CASE WHEN t.amount_usd > 150 THEN 2 ELSE 1 END AS fraud_per_100k,
    t.channel
  FROM fraud_lab.cards.card_txn t
  WHERE t.is_settled
), reported AS (
  SELECT *, date_add(txn_date, CAST(1 + (d_lag * d_lag * 118) DIV 1000000 AS INT)) AS reported_date
  FROM draw WHERE d_fraud < fraud_per_100k
)
SELECT
  concat('FC-', lpad(CAST(txn_id AS STRING), 7, '0')) AS case_id,
  txn_id, reported_date,
  CASE WHEN d_type < 28 THEN 'FIRST_PARTY'
       WHEN channel = 'CP' THEN 'LOST_STOLEN'
       WHEN d_type < 48 THEN 'ACCOUNT_TAKEOVER'
       ELSE 'CNP_FRAUD' END AS fraud_type,
  CASE WHEN d_status < 82 THEN 'CONFIRMED'
       WHEN d_status < 93 THEN 'CLEARED' ELSE 'OPEN' END AS case_status,
  CAST(CASE WHEN d_status >= 82 THEN 0
            WHEN d_recovery < 38 THEN amount_usd
            WHEN d_recovery < 50 THEN amount_usd / 2
            ELSE 0 END AS DECIMAL(12,2)) AS recovered_usd
FROM reported
WHERE reported_date <= DATE'2026-11-30';

-- Databricks notebook source
-- MAGIC %md
-- MAGIC # Fraud ontology lab
-- MAGIC Companion to the Databricks ontology guide. Run cell by cell: some steps need clicks in the Discover page, so **don't use Run all**. All data is synthetic.
-- MAGIC Use a SQL warehouse or Runtime 18.1+ for the SQL. The Python cell needs notebook compute.

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 3. Create the lab data
-- MAGIC Expect 2,249 rows in fraud_case, of which 1,324 are confirmed third-party.

-- COMMAND ----------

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

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 4. Reproduce the argument
-- MAGIC Expect 18.1, 40.3, 23.5 and 13.9 bps.

-- COMMAND ----------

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

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 5. Describe the columns

-- COMMAND ----------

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

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 6. Metric view
-- MAGIC Expect gross 24.7 (June), 23.5 (July), falling to 6.6 (November, still developing).

-- COMMAND ----------

CREATE OR REPLACE VIEW fraud_lab.cards.card_fraud_metrics
WITH METRICS LANGUAGE YAML AS
$$
version: 1.1
comment: "Governed card fraud KPIs. Dated by transaction date, not report date."
source: fraud_lab.cards.card_txn

joins:
  - name: fraud
    source: fraud_lab.cards.fraud_case
    'on': source.txn_id = fraud.txn_id
    rely:
      at_most_one_match: true
  - name: merchant
    source: fraud_lab.cards.merchant
    'on': source.merchant_id = merchant.merchant_id
    rely:
      at_most_one_match: true

fields:
  - name: txn_month
    expr: CAST(DATE_TRUNC('MONTH', source.txn_date) AS DATE)
    display_name: 'Transaction month'
    comment: 'Month the card was used. Never the month the fraud was reported.'
  - name: channel
    expr: source.channel
    display_name: 'Channel'
    comment: 'CNP = card not present, CP = card present'
  - name: merchant_category
    expr: merchant.merchant_category
    display_name: 'Merchant category'
    synonyms: ['MCC group', 'vertical']
  - name: cohort_maturity
    expr: CASE WHEN LAST_DAY(source.txn_date) <= DATE'2026-08-02' THEN 'Mature' ELSE 'Still developing' END
    display_name: 'Cohort maturity'
    comment: 'Mature = the whole month was at least 120 days old at the 30 Nov 2026 snapshot'

measures:
  - name: settled_volume
    expr: SUM(source.amount_usd) FILTER (WHERE source.is_settled)
    display_name: 'Settled volume'
    synonyms: ['sales volume', 'card spend']
  - name: gross_fraud_loss
    expr: SUM(source.amount_usd) FILTER (WHERE fraud.case_status = 'CONFIRMED' AND fraud.fraud_type <> 'FIRST_PARTY')
    display_name: 'Gross fraud loss'
    comment: 'Confirmed third-party fraud, before recoveries'
  - name: recovered_amount
    expr: SUM(fraud.recovered_usd) FILTER (WHERE fraud.case_status = 'CONFIRMED' AND fraud.fraud_type <> 'FIRST_PARTY')
    display_name: 'Recovered amount'
  - name: net_fraud_loss
    expr: MEASURE(gross_fraud_loss) - MEASURE(recovered_amount)
    display_name: 'Net fraud loss'
  - name: gross_fraud_bps
    expr: 10000 * MEASURE(gross_fraud_loss) / NULLIF(MEASURE(settled_volume), 0)
    display_name: 'Fraud rate (gross, bps)'
    comment: 'The official answer to an unqualified fraud rate question'
    synonyms: ['fraud rate', 'fraud bps', 'fraud-to-sales ratio']
  - name: net_fraud_bps
    expr: 10000 * MEASURE(net_fraud_loss) / NULLIF(MEASURE(settled_volume), 0)
    display_name: 'Net fraud loss rate (bps)'
    synonyms: ['net loss rate', 'fraud losses after recoveries']
$$;

-- COMMAND ----------

SELECT txn_month,
       cohort_maturity,
       ROUND(MEASURE(gross_fraud_bps), 1) AS gross_bps,
       ROUND(MEASURE(net_fraud_bps), 1)   AS net_bps
FROM fraud_lab.cards.card_fraud_metrics
GROUP BY ALL
ORDER BY txn_month, cohort_maturity;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 7. Domain
-- MAGIC Run the first statement, create the domain and subdomain in Discover, then run the next cell.

-- COMMAND ----------

-- 1. The parent tag. SQL is fine here because there is no slash in the key.
CREATE GOVERNED TAG fraud_risk
  DESCRIPTION 'Fraud loss, disputes, scams and account takeover';

-- COMMAND ----------

-- 3. Put the curated asset in the subdomain.
SET TAG ON TABLE fraud_lab.cards.card_fraud_metrics `fraud_risk/card_fraud`;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 8. Pages
-- MAGIC Restrict Manage Pages on the domain first. This creates drafts, not published Pages. Run it once: a second run creates duplicate drafts.

-- COMMAND ----------

-- MAGIC %python
-- MAGIC from databricks.sdk import WorkspaceClient
-- MAGIC w = WorkspaceClient()
-- MAGIC
-- MAGIC domains = w.api_client.do("GET", "/api/2.0/domains")["domains"]
-- MAGIC card_fraud = next(d["name"] for d in domains if d["tag_key"] == "fraud_risk/card_fraud")
-- MAGIC
-- MAGIC pages = [
-- MAGIC   {"display_name": "Fraud rate",
-- MAGIC    "synonyms": ["fraud bps", "gross fraud rate", "fraud-to-sales ratio"],
-- MAGIC    "description": "Confirmed third-party fraud as basis points of settled card volume, by transaction date.",
-- MAGIC    "body": """## Definition
-- MAGIC Confirmed third-party fraud loss divided by settled card volume, times 10,000. Unit: basis points.
-- MAGIC
-- MAGIC ## Rules
-- MAGIC - Date basis is the transaction date, never the report date.
-- MAGIC - Count a case only when its status is CONFIRMED.
-- MAGIC - Exclude FIRST_PARTY cases. They are a credit and disputes problem.
-- MAGIC - Use value, not number of transactions.
-- MAGIC - Report it gross. If someone asks for losses after recoveries, use Net fraud loss rate.
-- MAGIC
-- MAGIC ## Where to get it
-- MAGIC Measure `gross_fraud_bps` in `fraud_lab.cards.card_fraud_metrics`. Do not recompute it from raw tables.
-- MAGIC
-- MAGIC ## Before you compare months
-- MAGIC Check Fraud cohort maturity. Any month under 120 days old will still rise."""},
-- MAGIC   {"display_name": "Net fraud loss rate",
-- MAGIC    "synonyms": ["net fraud bps", "fraud losses after recoveries"],
-- MAGIC    "description": "Fraud rate after chargeback wins and merchant credits. The Finance view.",
-- MAGIC    "body": """## Definition
-- MAGIC (Gross fraud loss minus recovered amount) divided by settled volume, times 10,000.
-- MAGIC
-- MAGIC ## Where to get it
-- MAGIC Measure `net_fraud_bps` in `fraud_lab.cards.card_fraud_metrics`.
-- MAGIC
-- MAGIC ## Not the same as
-- MAGIC Fraud rate. An unqualified "fraud rate" always means gross."""},
-- MAGIC   {"display_name": "Fraud cohort maturity",
-- MAGIC    "synonyms": ["fraud lag", "loss development", "reporting lag"],
-- MAGIC    "description": "How long a month needs before its fraud rate can be trusted.",
-- MAGIC    "body": """## Rule
-- MAGIC A month is mature 120 days after its last day. In our data cases arrive 1 to 118 days after the transaction.
-- MAGIC
-- MAGIC ## How to use it
-- MAGIC Never call a month-on-month fall an improvement unless both months are mature. State the maturity of every month you quote.
-- MAGIC
-- MAGIC ## Where to get it
-- MAGIC Field `cohort_maturity` in `fraud_lab.cards.card_fraud_metrics`."""},
-- MAGIC   {"display_name": "First-party fraud",
-- MAGIC    "synonyms": ["friendly fraud", "FPF"],
-- MAGIC    "description": "The genuine cardholder made the purchase and disputes it. Excluded from the fraud rate.",
-- MAGIC    "body": """## Definition
-- MAGIC Cases with fraud_type = FIRST_PARTY.
-- MAGIC
-- MAGIC ## Treatment
-- MAGIC Excluded from Fraud rate and Net fraud loss rate. Report separately to Disputes."""},
-- MAGIC ]
-- MAGIC
-- MAGIC for p in pages:  # no "state" given, so every page is created as a DRAFT
-- MAGIC     made = w.api_client.do("POST", "/api/2.0/knowledge/pages", body={"domain": card_fraud, **p})
-- MAGIC     print(made["name"], made["display_name"])

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 9. Trust and access
-- MAGIC The group fraud_analysts must exist.

-- COMMAND ----------

-- Vouch for the governed metric
SET TAG ON TABLE fraud_lab.cards.card_fraud_metrics
  `system.certification_status` = `certified`;

-- Let the analysts use the metric without opening case-level data
GRANT USE CATALOG ON CATALOG fraud_lab TO `fraud_analysts`;
GRANT USE SCHEMA  ON SCHEMA  fraud_lab.cards TO `fraud_analysts`;
GRANT SELECT ON TABLE fraud_lab.cards.card_fraud_metrics TO `fraud_analysts`;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 10. Example queries for the Genie Agent

-- COMMAND ----------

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

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Step 12. Audit Page changes
-- MAGIC Needs access to system.access.

-- COMMAND ----------

-- Who changed a definition in the last 30 days?
SELECT event_time, user_identity.email, action_name,
       request_params['name'] AS page_name, request_params['lifecycle_state'] AS state
FROM system.access.audit
WHERE service_name = 'pages'
  AND action_name IN ('createPage', 'updatePage', 'deletePage')
  AND event_date >= current_date() - INTERVAL 30 DAYS
ORDER BY event_time DESC;

-- COMMAND ----------

-- MAGIC %md
-- MAGIC ## Clean up
-- MAGIC Uncomment to remove the lab data. Delete the domain and its Pages from Discover, Manage Domains.

-- COMMAND ----------

-- DROP CATALOG fraud_lab CASCADE;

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

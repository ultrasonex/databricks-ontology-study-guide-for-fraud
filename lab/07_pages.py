from databricks.sdk import WorkspaceClient
w = WorkspaceClient()

domains = w.api_client.do("GET", "/api/2.0/domains")["domains"]
card_fraud = next(d["name"] for d in domains if d["tag_key"] == "fraud_risk/card_fraud")

pages = [
  {"display_name": "Fraud rate",
   "synonyms": ["fraud bps", "gross fraud rate", "fraud-to-sales ratio"],
   "description": "Confirmed third-party fraud as basis points of settled card volume, by transaction date.",
   "body": """## Definition
Confirmed third-party fraud loss divided by settled card volume, times 10,000. Unit: basis points.

## Rules
- Date basis is the transaction date, never the report date.
- Count a case only when its status is CONFIRMED.
- Exclude FIRST_PARTY cases. They are a credit and disputes problem.
- Use value, not number of transactions.
- Report it gross. If someone asks for losses after recoveries, use Net fraud loss rate.

## Where to get it
Measure `gross_fraud_bps` in `fraud_lab.cards.card_fraud_metrics`. Do not recompute it from raw tables.

## Before you compare months
Check Fraud cohort maturity. Any month under 120 days old will still rise."""},
  {"display_name": "Net fraud loss rate",
   "synonyms": ["net fraud bps", "fraud losses after recoveries"],
   "description": "Fraud rate after chargeback wins and merchant credits. The Finance view.",
   "body": """## Definition
(Gross fraud loss minus recovered amount) divided by settled volume, times 10,000.

## Where to get it
Measure `net_fraud_bps` in `fraud_lab.cards.card_fraud_metrics`.

## Not the same as
Fraud rate. An unqualified "fraud rate" always means gross."""},
  {"display_name": "Fraud cohort maturity",
   "synonyms": ["fraud lag", "loss development", "reporting lag"],
   "description": "How long a month needs before its fraud rate can be trusted.",
   "body": """## Rule
A month is mature 120 days after its last day. In our data cases arrive 1 to 118 days after the transaction.

## How to use it
Never call a month-on-month fall an improvement unless both months are mature. State the maturity of every month you quote.

## Where to get it
Field `cohort_maturity` in `fraud_lab.cards.card_fraud_metrics`."""},
  {"display_name": "First-party fraud",
   "synonyms": ["friendly fraud", "FPF"],
   "description": "The genuine cardholder made the purchase and disputes it. Excluded from the fraud rate.",
   "body": """## Definition
Cases with fraud_type = FIRST_PARTY.

## Treatment
Excluded from Fraud rate and Net fraud loss rate. Report separately to Disputes."""},
]

for p in pages:  # no "state" given, so every page is created as a DRAFT
    made = w.api_client.do("POST", "/api/2.0/knowledge/pages", body={"domain": card_fraud, **p})
    print(made["name"], made["display_name"])

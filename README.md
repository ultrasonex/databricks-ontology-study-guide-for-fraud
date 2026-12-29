# databricks-ontology-study-guide-for-fraud

An interactive guide to Databricks Unity Ontology (also called Genie Ontology), taught through one card-fraud question: "What was our fraud rate in July 2026?" Four teams answer it four ways, and the ontology settles which answer an AI agent should give.

You need basic SQL and Unity Catalog knowledge. All data is synthetic.

## Use it

- **Read the guide:** download `index.html` and open it in a browser.
- **Do the lab:** import `fraud_ontology_lab.sql` into a Databricks workspace as a notebook. Run it cell by cell alongside the guide, not with Run all, because some steps need clicks in the Discover page.

## What's here

| Path | Purpose |
|---|---|
| `index.html` | The guide (generated) |
| `fraud_ontology_lab.sql` | The lab notebook (generated) |
| `page/src.html` | Source of the guide |
| `lab/` | SQL and Python used by both the guide and the notebook |
| `build.py` | Regenerates the two generated files |
| `tests/check_lab.py` | Runs the lab on open-source Spark and checks the quoted numbers |

Edit `page/src.html` or `lab/`, then run `python build.py`.

## What has been tested

The tables, conflict query, column comments and every measure formula run on open-source Spark 4.3. The complete version 1.1 metric view and guide steps 7 to 12 (domains, Pages, certification, Genie) follow the Databricks on AWS docs dated 23 December 2026, but have not been run in a workspace.

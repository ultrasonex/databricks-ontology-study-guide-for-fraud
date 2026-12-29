"""Run the lab SQL on open-source Spark and check the numbers the guide quotes.

    pip install "pyspark>=4.3" pyyaml && python tests/check_lab.py

Open-source Spark lacks metric view spec 1.1, joins and composed measures, so
each measure formula is expanded and run over a pre-joined view instead.
Domains, Pages, certification and Genie need a real Databricks workspace.
"""
import re
import tempfile
from pathlib import Path

import yaml
from pyspark.sql import SparkSession

LAB = Path(__file__).parents[1] / "lab"
spark = (SparkSession.builder.master("local[4]")
         .config("spark.ui.enabled", "false")
         .config("spark.sql.shuffle.partitions", 8)
         .config("spark.sql.warehouse.dir", tempfile.mkdtemp())
         .getOrCreate())
spark.sparkContext.setLogLevel("ERROR")


def read(name):
    return (LAB / name).read_text().replace("fraud_lab.", "spark_catalog.")


def statements(name):
    text = re.sub(r"(?m)^\s*--.*$", "", read(name))
    return [s.strip() for s in text.split(";") if s.strip()]


spark.sql("CREATE SCHEMA cards")
for q in statements("02_data.sql"):
    if q.startswith("CREATE OR REPLACE TABLE"):
        spark.sql(re.sub(r"CREATE OR REPLACE TABLE (\S+)", r"CREATE TABLE \1 USING parquet", q))
for q in statements("03_comments.sql"):
    spark.sql(q)

cases = spark.sql("""SELECT COUNT(*), COUNT_IF(case_status = 'CONFIRMED' AND fraud_type <> 'FIRST_PARTY'),
                     COUNT(DISTINCT txn_id) FROM cards.fraud_case""").first()
assert tuple(cases) == (2249, 1324, 2249), cases

answers = [float(r.answer_bps) for r in spark.sql(statements("01_conflict.sql")[0]).collect()]
assert answers == [18.1, 40.3, 23.5, 13.9], answers

spec = yaml.safe_load(read("04_metric_view.sql").split("$$")[1])
measures = {}
for m in spec["measures"]:
    measures[m["name"]] = re.sub(r"MEASURE\((\w+)\)", lambda x: f"({measures[x[1]]})", m["expr"])
flat = lambda e: re.sub(r"\b(source|fraud|merchant)\.", "", e)
view = {"version": 0.1, "source": "spark_catalog.cards.flat",
        "dimensions": [{"name": f["name"], "expr": flat(f["expr"])} for f in spec["fields"]],
        "measures": [{"name": n, "expr": flat(e)} for n, e in measures.items()]}
spark.sql("""CREATE VIEW cards.flat AS SELECT * FROM cards.card_txn
             LEFT JOIN cards.fraud_case USING (txn_id) LEFT JOIN cards.merchant USING (merchant_id)""")
spark.sql("CREATE VIEW cards.card_fraud_metrics WITH METRICS LANGUAGE YAML AS $$\n"
          + yaml.safe_dump(view, sort_keys=False) + "$$")

months = [(float(r.gross_bps), float(r.net_bps)) for r in spark.sql(statements("05_check.sql")[0]).collect()]
assert months == [(24.7, 13.3), (23.5, 13.9), (24.2, 13.2), (18.9, 10.5), (14.3, 8.9), (6.6, 4.0)], months

july, category = statements("09_agent.sql")
assert round(float(spark.sql(july).first().fraud_rate_bps), 1) == 23.5
ranked = [(r.merchant_category, round(float(r.fraud_rate_bps), 1)) for r in spark.sql(category).collect()]
assert ranked == [("Digital goods", 49.0), ("Electronics", 31.8), ("Travel", 28.2), ("Fuel", 7.2), ("Grocery", 4.5)], ranked

print("All lab numbers match the guide.")

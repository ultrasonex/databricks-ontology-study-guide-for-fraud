"""Build index.html and the Databricks notebook from page/src.html and lab/."""
import html
import re
from pathlib import Path

ROOT = Path(__file__).parent
LAB = ROOT / "lab"
LANG = {"sql": "SQL", "py": "Python", "sh": "Terminal"}


def read(name):
    return (LAB / name).read_text().rstrip()


def code_block(m):
    name = m[1]
    code = html.escape(read(name), quote=False)
    return (f'<div class="code"><span>{LANG[name.split(".")[-1]]}</span>'
            f'<button>Copy</button><pre tabindex="0">{code}</pre></div>')


def magic(text):
    return "\n".join("-- MAGIC " + x if x else "-- MAGIC" for x in text.split("\n"))


def notebook():
    md = lambda text: magic("%md\n" + text)
    tag, _, rest = (LAB / "06_domain.sql").read_text().partition("-- 2.")
    apply_tag = rest[rest.index("-- 3."):].rstrip()
    cells = [
        md("# Fraud ontology lab\nCompanion to the Databricks ontology guide. Run cell by cell: some steps need clicks in the Discover page, so **don't use Run all**. All data is synthetic.\nUse a SQL warehouse or Runtime 18.1+ for the SQL. The Python cell needs notebook compute."),
        md("## Step 3. Create the lab data\nExpect 2,249 rows in fraud_case, of which 1,324 are confirmed third-party."), read("02_data.sql"),
        md("## Step 4. Reproduce the argument\nExpect 18.1, 40.3, 23.5 and 13.9 bps."), read("01_conflict.sql"),
        md("## Step 5. Describe the columns"), read("03_comments.sql"),
        md("## Step 6. Metric view\nExpect gross 24.7 (June), 23.5 (July), falling to 6.6 (November, still developing)."), read("04_metric_view.sql"), read("05_check.sql"),
        md("## Step 7. Domain\nRun the first statement, create the domain and subdomain in Discover, then run the next cell."), tag.rstrip(), apply_tag,
        md("## Step 8. Pages\nRestrict Manage Pages on the domain first. This creates drafts, not published Pages. Run it once: a second run creates duplicate drafts."), magic("%python\n" + read("07_pages.py")),
        md("## Step 9. Trust and access\nThe group fraud_analysts must exist."), read("08_trust.sql"),
        md("## Step 10. Example queries for the Genie Agent"), read("09_agent.sql"),
        md("## Step 12. Audit Page changes\nNeeds access to system.access."), read("11_audit.sql"),
        md("## Clean up\nUncomment to remove the lab data. Delete the domain and its Pages from Discover, Manage Domains."), "-- DROP CATALOG fraud_lab CASCADE;",
    ]
    return "-- Databricks notebook source\n" + "\n\n-- COMMAND ----------\n\n".join(cells) + "\n"


page = (ROOT / "page" / "src.html").read_text()
(ROOT / "index.html").write_text(re.sub(r"\{\{(.+?)\}\}", code_block, page))
(ROOT / "fraud_ontology_lab.sql").write_text(notebook())

"""Merges lab/i18n/src/*.py into lab/i18n/strings.csv and checks it.

Each source file defines S = {"KEY": [ru, en, uk, es, pt_BR, de, fr, tr, pl, zh_CN, ja, ko]} and may define
DYNAMIC = ["KEY", ...] for keys built at run time (tr("X_" + id)), so their presence is checked too.
Run: python3 tools/gen_i18n.py   (from the lab folder or anywhere)
"""
import csv, glob, os, re, runpy, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGS = ["ru", "en", "uk", "es", "pt_BR", "de", "fr", "tr", "pl", "zh_CN", "ja", "ko"]

table, origin, dynamic, errors = {}, {}, set(), []
for path in sorted(glob.glob(os.path.join(ROOT, "i18n", "src", "*.py"))):
    name = os.path.basename(path)
    ns = runpy.run_path(path)
    for k, v in ns.get("S", {}).items():
        if k in table and not (name.startswith("i18n_v") and origin[k].startswith("i18n_v")):
            errors.append("duplicate key %s in %s and %s" % (k, origin[k], name))
        if len(v) != len(LANGS):
            errors.append("%s:%s has %d columns, needs %d" % (name, k, len(v), len(LANGS)))
            continue
        table[k] = v
        origin[k] = name
    dynamic |= set(ns.get("DYNAMIC", []))

for k, v in table.items():
    ref = sorted(re.findall(r"\{\w+\}", v[1]))
    for i, s in enumerate(v):
        if not s.strip():
            errors.append("%s/%s is empty" % (k, LANGS[i]))
        got = sorted(re.findall(r"\{\w+\}", s))
        if got != ref:
            errors.append("%s/%s placeholders %s != %s" % (k, LANGS[i], got, ref))

used = set(dynamic)
for dp, _, files in os.walk(os.path.join(ROOT, "scripts")):
    for f in files:
        if f.endswith(".gd"):
            txt = open(os.path.join(dp, f), encoding="utf-8").read()
            used |= set(re.findall(r'(?<![\w.])(?:tr|translate)\("([A-Z0-9_]+)"\)', txt))
            used |= set(re.findall(r'TranslationServer\.translate\("([A-Z0-9_]+)"\)', txt))
missing = sorted(k for k in used if k not in table)

with open(os.path.join(ROOT, "i18n", "strings.csv"), "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["keys"] + LANGS)
    for k in sorted(table):
        w.writerow([k] + table[k])

for e in errors[:40]:
    print("ERROR", e)
if missing:
    print("MISSING (%d):" % len(missing), " ".join(missing[:80]))
print("%d keys x %d languages%s" % (len(table), len(LANGS), "" if not (errors or missing) else " (with problems)"))
sys.exit(1 if errors or missing else 0)

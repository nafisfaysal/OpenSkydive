"""Convert the synthetic Swift test's SAMPLE lines to a CSV and print medians."""
import csv
import json
from pathlib import Path
import statistics
import sys

fields = "path i ok plan target passes dispatch change observe ocr perform verify total exact".split()
if len(sys.argv) != 3:
    sys.exit("Usage: python3 scripts/summarize-latency.py test.log output.csv")
rows = []
for line in Path(sys.argv[1]).read_text().splitlines():
    _, marker, sample = line.partition("SAMPLE ")
    if marker:
        rows.append(json.loads(sample))
if not rows:
    sys.exit("No samples. Check the Swift test log.")
for path in {row["path"] for row in rows}:
    numbers = sorted(r["i"] for r in rows if r["path"] == path and r["i"] > 0)
    if not numbers or numbers != list(range(1, numbers[-1] + 1)):
        sys.exit(f"Missing or repeated {path} samples. Check the Swift test log.")
with open(sys.argv[2], "w", newline="") as out:
    table = csv.DictWriter(out, fieldnames=fields, lineterminator="\n")
    table.writeheader()
    table.writerows(rows)

for name in sorted({r["path"] for r in rows}):
    all_runs = [r for r in rows if r["path"] == name and r["i"] > 0]
    good = [r for r in all_runs if r["ok"]]
    print(f"{name} warm, {len(good)}/{len(all_runs)} correct. Median ms (passes and exact are counts)")
    for f in fields[3:]:
        data = [r[f] for r in good if f in r]
        if data:
            print(f"  {f} {statistics.median(data):.2f} [{min(data):.2f}, {max(data):.2f}]")
if not all(row["ok"] for row in rows):
    sys.exit("Failures recorded. Inspect individual trials.")

# Compare trials with the same index to account for machine load during a run.
for stem in ("qwen", "ocr-polite"):
    off = {r["i"]: r for r in rows if r["path"] == f"{stem}-dexter" and r["i"] > 0}
    on = {r["i"]: r for r in rows if r["path"] == f"{stem}-adaptive" and r["i"] > 0}
    if not on:
        continue  # Older logs contain the original paths only.
    if off.keys() != on.keys():
        sys.exit(f"Unpaired {stem} trials. Check the Swift test log.")
    saved = [off[i]["change"] - on[i]["change"] for i in off]
    print(f"{stem} warm pairs, {len(saved)} trials. Median reduction to first change {statistics.median(saved):.2f} ms")

"""Old vs new Osprey on the standard regression datasets: identifications, run-level detections,
task times and memory, from each run's output.blib and osprey.log.

usage: python -I compare_ids.py [dataset ...]      (default: every dataset with both runs)
"""
import json
import os
import re
import sqlite3
import sys
from pathlib import Path

# The A/B work folder (README.md): $OSPREY_AB_ROOT, else the current directory.
ROOT = Path(os.environ.get("OSPREY_AB_ROOT") or Path.cwd())
DATASETS = ["Stellar", "StellarLibDecoy", "StellarGenDecoyEntrap", "Astral"]
LOG_LINE = re.compile(r"^\[[^\]]+\]\t(\d+)\t(\d+)\t(.*)$")


def blib_stats(path):
    con = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    prec = {(s, z) for s, z in con.execute("SELECT peptideModSeq, precursorCharge FROM RefSpectra")}
    pairs, detected = con.execute("SELECT COUNT(*), SUM(score <= 0.01) FROM RetentionTimes").fetchone()
    det = set(con.execute(
        "SELECT r.peptideModSeq, r.precursorCharge, t.SpectrumSourceID FROM RetentionTimes t "
        "JOIN RefSpectra r ON r.id = t.RefSpectraID WHERE t.score <= 0.01"))
    width = con.execute("SELECT AVG(endTime - startTime) FROM RetentionTimes").fetchone()[0]
    con.close()
    return prec, {s for s, _ in prec}, pairs, detected, det, width


def log_stats(path):
    out = {"tasks": {}, "peak_managed_mb": 0, "peak_private_mb": 0}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        m = LOG_LINE.match(line)
        if not m:
            continue
        out["peak_managed_mb"] = max(out["peak_managed_mb"], int(m.group(1)))
        out["peak_private_mb"] = max(out["peak_private_mb"], int(m.group(2)))
        text = m.group(3)
        t = re.search(r"\[TASK\] (\w+):done \(([\d.]+)s\)", text)
        if t:
            out["tasks"][t.group(1)] = float(t.group(2))
        g = re.search(r"Protein groups passing FDR: (\d+)", text)
        if g:
            out["protein_groups"] = int(g.group(1))
        g = re.search(r"([\d,]+) kept peaks widened .* across ([\d,]+) files", text)
        if g:
            out["widened"] = int(g.group(1).replace(",", ""))
        g = re.search(r"Raised ([\d,]+) of ([\d,]+) experiment-level", text)
        if g:
            out["raised"] = int(g.group(1).replace(",", ""))
        if "FDP" in text or "entrapment" in text.lower():
            out.setdefault("fdp_lines", []).append(text.strip())
    return out


def pct(a, b):
    return f"{100.0 * (b - a) / a:+.2f}%" if a else "n/a"


def main():
    names = sys.argv[1:] or [d for d in DATASETS if (ROOT / "runs" / d / "new" / "output.blib").exists()]
    summary = {}
    for ds in names:
        r = {}
        for b in ("old", "new"):
            d = ROOT / "runs" / ds / b
            prec, pep, pairs, detected, det, width = blib_stats(d / "output.blib")
            r[b] = dict(prec=prec, pep=pep, pairs=pairs, detected=detected, det=det, width=width, **log_stats(d / "osprey.log"))
        o, n = r["old"], r["new"]
        print(f"\n=== {ds}")
        print(f"  {'':34}{'old':>12}{'new':>12}{'change':>10}")
        for label, a, b in [
            ("precursors (1% FDR)", len(o["prec"]), len(n["prec"])),
            ("peptides (1% FDR)", len(o["pep"]), len(n["pep"])),
            ("protein groups (1% FDR)", o.get("protein_groups", 0), n.get("protein_groups", 0)),
            ("run-level detections (q <= 0.01)", o["detected"], n["detected"]),
        ]:
            print(f"  {label:34}{a:>12,}{b:>12,}{pct(a, b):>10}")
        print(f"  {'mean blib window (min)':34}{o['width']:>12.3f}{n['width']:>12.3f}")
        print(f"  precursors: {len(o['prec'] & n['prec']):,} shared, {len(o['prec'] - n['prec']):,} old only, "
              f"{len(n['prec'] - o['prec']):,} new only")
        print(f"  peptides:   {len(o['pep'] & n['pep']):,} shared, {len(o['pep'] - n['pep']):,} old only, "
              f"{len(n['pep'] - o['pep']):,} new only")
        print(f"  run-level detections: {len(o['det'] - n['det']):,} lost, {len(n['det'] - o['det']):,} gained")
        print(f"  kept peaks widened (new): {n.get('widened', 0):,}; experiment q raised to best run q: "
              f"old {o.get('raised', 0):,}, new {n.get('raised', 0):,}")
        for t in ("PerFileScoring", "FirstPassFDR", "PerFileRescoring", "SecondPassFDR"):
            a, b = o["tasks"].get(t), n["tasks"].get(t)
            if a is not None and b is not None:
                print(f"  {t + ' (s)':34}{a:>12.1f}{b:>12.1f}{pct(a, b):>10}")
        print(f"  {'peak managed heap (MB)':34}{o['peak_managed_mb']:>12,}{n['peak_managed_mb']:>12,}")
        print(f"  {'peak private bytes (MB)':34}{o['peak_private_mb']:>12,}{n['peak_private_mb']:>12,}")
        for b in ("old", "new"):
            for line in r[b].get("fdp_lines", [])[-6:]:
                print(f"  [{b}] {line[:200]}")
        summary[ds] = {b: {k: (len(v) if isinstance(v, set) else v) for k, v in r[b].items()} for b in ("old", "new")}
    (ROOT / "compare_ids.json").write_text(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()

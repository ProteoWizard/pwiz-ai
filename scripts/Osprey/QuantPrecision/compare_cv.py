"""Old vs new width method on the standard HeLa datasets: CVs over the three replicate injections.
  1. PRISM's summary (median CV over the Reference samples, peptide and protein, raw and corrected) from
     each qc_report.html.
  2. Raw precursor CVs (sum of MS2 fragment areas) on the precursors both documents share, split by how
     many of the three runs Osprey detected the precursor in (DetectionQValue <= 0.01, old document).
usage: python -I compare_cv.py <Stellar|Astral>"""
import csv
import html
import math
import os
import re
import statistics as st
import sys
from collections import defaultdict
from pathlib import Path

# The A/B work folder (README.md): $OSPREY_AB_ROOT, else the current directory.
ROOT = Path(os.environ.get("OSPREY_AB_ROOT") or Path.cwd())
csv.field_size_limit(10_000_000)


def prism_summary(out_dir):
    t = (out_dir / "qc_report.html").read_text(encoding="utf-8")
    i = t.find("Summary Metrics")
    txt = html.unescape(re.sub(r"<[^>]+>", "|", t[i:i + 6000]))
    txt = re.sub(r"\|\s*(\|\s*)+", "|", txt)
    res = {}
    for level in ("Peptide", "Protein"):
        seg = txt[txt.find(f"{level}-Level CV"):][:400]
        m = re.search(r"Reference\|\s*([\d.]+)%\|\s*([\d.]+)%", seg)
        if m:
            res[level] = (float(m.group(1)), float(m.group(2)))
    return res


def read(report):
    d, q = defaultdict(lambda: defaultdict(float)), defaultdict(dict)
    with open(report, newline="", encoding="utf-8-sig") as f:
        rd = csv.reader(f)
        h = next(rd)
        i = {c: h.index(c) for c in h}
        cols = [i[c] for c in ("PeptideModifiedSequenceUnimodIds", "PrecursorCharge", "FragmentIon", "Area",
                               "ReplicateName", "DetectionQValue")]
        for row in rd:
            seq, z, ion, area, rep, qv = (row[c] for c in cols)
            if ion.startswith("precursor"):
                continue
            key = f"{seq}/{z}"
            try:
                a = float(area)
            except ValueError:
                a = 0.0
            d[key][rep] += a if a == a else 0.0
            if rep not in q[key]:
                try:
                    q[key][rep] = float(qv)
                except ValueError:
                    q[key][rep] = math.nan
    return d, q


def cv(v):
    v = [x for x in v if x == x]
    if len(v) < 3:
        return math.nan
    m = st.mean(v)
    return st.stdev(v) / m * 100 if m > 0 else math.nan


def med(v):
    v = [x for x in v if x == x]
    return st.median(v) if v else math.nan


def main():
    ds = sys.argv[1]
    S = ROOT / "skyline" / ds
    print(f"=== {ds}: PRISM median CV % over the 3 replicate injections (raw -> corrected)")
    for v in ("old", "new"):
        s = prism_summary(S / f"PRISM-{v}")
        print(f"  {v:<4} peptide {s['Peptide'][0]:.1f} -> {s['Peptide'][1]:.1f}   "
              f"protein {s['Protein'][0]:.1f} -> {s['Protein'][1]:.1f}")
    old, q = read(S / "reports" / "old.csv")
    new, _ = read(S / "reports" / "new.csv")
    reps = sorted({r for v in old.values() for r in v})
    shared = sorted(set(old) & set(new))
    ndet = {k: sum(1 for r in reps if q[k].get(r, math.nan) <= 0.01) for k in shared}
    print(f"\n  Raw precursor CV % (sum of MS2 fragment areas), {len(shared):,} shared precursors, {len(reps)} runs")
    print(f"    {'':<28}{'n':>8}{'old':>8}{'new':>8}{'new<=old':>10}")
    for lab, pred in [("all shared", lambda k: True), ("detected in all 3", lambda k: ndet[k] == 3),
                      ("detected in 1-2", lambda k: 1 <= ndet[k] <= 2), ("detected in 0", lambda k: ndet[k] == 0)]:
        ks = [k for k in shared if pred(k)]
        co = [cv([old[k].get(r, 0.0) for r in reps]) for k in ks]
        cn = [cv([new[k].get(r, 0.0) for r in reps]) for k in ks]
        better = [b <= a for a, b in zip(co, cn) if a == a and b == b]
        frac = f"{100 * sum(better) / len(better):.0f}%" if better else "-"
        print(f"    {lab:<28}{len(ks):>8,}{med(co):>8.1f}{med(cn):>8.1f}{frac:>10}")
    ratio = [sum(new[k].values()) / sum(old[k].values()) for k in shared if sum(old[k].values()) > 0]
    print(f"\n  Total area new/old per precursor: median {med(ratio):.3f}")


if __name__ == "__main__":
    main()

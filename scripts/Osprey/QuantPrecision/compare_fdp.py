"""Entrapment FDP, old vs new width method, from Osprey's --model-diagnostics JSON (the in-process
FDRBench-matching calibration curves). For each pass and scope: combined and paired FDP at reported
q = 1%, accepted targets there, and targets accepted where the combined FDP first passes 1% (true 1% FDP).
usage: python -I compare_fdp.py [dataset ...]"""
import json
import os
import sys
from pathlib import Path

# The A/B work folder (README.md): $OSPREY_AB_ROOT, else the current directory.
ROOT = Path(os.environ.get("OSPREY_AB_ROOT") or Path.cwd())


def at_q(v, q=0.01):
    i = max((k for k, x in enumerate(v["q"]) if x <= q), default=None)
    return None if i is None else (v["combined"][i], v["paired"][i], v["nTargetAccepted"][i])


def at_true(v, f=0.01):
    ok = [v["nTargetAccepted"][k] for k, c in enumerate(v["combined"]) if c is not None and c <= f]
    return max(ok) if ok else 0


def main():
    for ds in sys.argv[1:] or ["StellarLibDecoy", "StellarGenDecoyEntrap"]:
        print(f"=== {ds}")
        print(f"  {'pass':<5}{'scope':<12}{'build':<6}{'combined FDP':>14}{'paired FDP':>12}"
              f"{'targets @q1%':>14}{'targets @FDP1%':>16}")
        for p in ("1st", "2nd"):
            rows = {}
            for b in ("old", "new"):
                d = json.loads((ROOT / "runs" / ds / b / f"output.{p}-pass.model-diagnostics.json").read_text())
                for v in d.get("fdpViews") or []:
                    rows.setdefault(v["scope"], {})[b] = v
            for scope, bv in rows.items():
                for b in ("old", "new"):
                    v = bv.get(b)
                    if not v:
                        continue
                    c, pr, n = at_q(v)
                    pr_s = "-" if pr is None else f"{100 * pr:.2f}%"
                    print(f"  {p:<5}{scope:<12}{b:<6}{100 * c:>13.2f}%{pr_s:>12}{n:>14,}{at_true(v):>16,}")


if __name__ == "__main__":
    main()

"""2026-12-25: shared-half entrapment acceptance by host-protein coverage bin, absolute (per 10k placed), at each tool's cut.

  python coverage_bins.py <out.tsv> <arm peptide FASTA> <split-sized assign.tsv> <reference> <name>=<list> [...]

The peptide FASTA (target_entrapment_peptides.fasta of the arm) gives each peptide's protein; assign.tsv of the
split-sized library gives the entrapment set (the same in every arm). An entrapment peptide whose protein also holds
targets is shared-half, else own-half.

Bins come from <reference>'s coverage (real target peptides at q <= 1% over n_P), one reference for every list, so
the same proteins sit in the same bin for every tool. Binning by a list's own coverage is circular (a reported false
target raises its protein's coverage), so the reference must be independent of the lists. Per bin: shared-half
entrapment peptides placed and accepted. Beside it: the own-only entrapment acceptance rate (what classic entrapment
sees), and the whole-list own-half, shared-half and weighted FDP estimates.

A list or reference is  osprey:<run dir>  (fdrbench.pass2, q <= 1%)  or  tsv:<file>  (a `peptide` column, one row
per reported precursor at the tool's cut, decoys removed, best first), for any other tool.

usage example (SEA-AD, split-sized, bins from Osprey boost off at 82 runs):
  python coverage_bins.py out.tsv <seaad-split-sized>/peptides/target_entrapment_peptides.fasta
      <lib>/target+decoy+entrapment-20260817-split-sized/assign.tsv osprey:<82-run boost-off run dir>
      "Osprey off=osprey:<1-file run dir>" "Radiant=tsv:radiant-A01_005.tsv"
"""
import collections
import os
import sys

import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import split_calibration as sc  # noqa: E402

BINS = [-0.001, 0.0, 0.1, 0.3, 1.0]
LABELS = ['0', '0-0.1', '0.1-0.3', '0.3+']

out, F, A, ref_spec = sys.argv[1:5]
arm = os.path.basename(os.path.dirname(os.path.dirname(os.path.abspath(F))))
ent = set(pd.read_csv(A, sep='\t', usecols=['sequence']).sequence)
acc_of = {}
for line in open(F):
    if line.startswith('>'):
        acc = line[1:].split('|')[1]
    else:
        acc_of.setdefault(line.strip(), acc)
targets = {p: a for p, a in acc_of.items() if p not in ent}
nP = collections.Counter(targets.values())
host = {p: acc_of[p] for p in ent if p in acc_of}
shared = {p for p, h in host.items() if nP[h]}
n_t, n_sh = len(targets), len(shared)
n_own = len(host) - n_sh
r = n_sh / (n_t + n_own)


def weighted_curve(peps):
    """Monotone weighted shared-half FDP of every prefix (as matched_fdp.py)."""
    dP, cP, seen = collections.Counter(), collections.Counter(), set()
    e = ck = 0
    X = 0.0
    w = np.empty(len(peps))
    for i, p in enumerate(peps):
        if p not in ent:
            if p not in seen:
                seen.add(p)
                P = targets[p]
                dP[P] += 1
                X += cP[P] / nP[P]
        else:
            e += 1
            if p in shared:
                P = host[p]
                cP[P] += 1
                ck += 1
                X += dP[P] / nP[P]
        w[i] = (e + (ck - X) / r) / (i + 1)
    return np.minimum.accumulate(w[::-1])[::-1]


def load(spec):
    """Peptide sequence per reported target-side precursor (targets + entrapment), in rank order."""
    kind, _, rest = spec.partition(':')
    if kind == 'osprey':
        t = sc.osprey_table(sc.fdrbench_path(rest, 2), {})
        t = t[t.peptide.isin(acc_of)]
        return t.loc[t.q_value <= 0.01, 'peptide'].to_numpy()
    if kind == 'tsv':
        # Any tool: a TSV with a `peptide` column (stripped sequence), one row per reported precursor at the cut,
        # decoys removed, best first. Write it from the tool's report for the file being compared.
        t = pd.read_csv(rest, sep='	', usecols=['peptide'])
        return t.peptide[t.peptide.isin(acc_of)].to_numpy()
    raise SystemExit(f'unknown list kind {kind!r} (osprey: or tsv:)')

ref = load(ref_spec)
dref = collections.Counter(targets[p] for p in set(ref) if p not in ent)
cov = {P: min(dref[P] / n, 1) for P, n in nP.items()}
pbin = pd.Series(pd.cut(pd.Series(cov), BINS, labels=LABELS))
placed = collections.Counter(pbin[host[p]] for p in shared)
rows = []
for spec in sys.argv[5:]:
    name, _, src = spec.partition('=')
    peps = load(src)
    N = len(peps)
    hit = set(peps)
    acc = collections.Counter(pbin[host[p]] for p in shared if p in hit)
    e_own = sum(1 for p in peps if p in ent and p not in shared)
    e_sh = sum(1 for p in peps if p in shared)
    own_placed = sum(1 for p in host if p not in shared)
    own_acc = len({p for p in hit if p in ent and p not in shared})
    own = e_own * (1 + (n_t + n_sh) / n_own) / N if n_own else float('nan')
    sh = e_sh * (1 + (n_t + n_own) / n_sh) / N
    wt = weighted_curve(peps)[-1] if N else float('nan')
    for b in LABELS:
        rows.append(dict(arm=arm, list=name, precursors=N, own_half=own, shared_half=sh, weighted_end=wt,
                         own_rate_per_10k=1e4 * own_acc / own_placed if own_placed else float('nan'),
                         bin=b, placed=placed[b], accepted=acc[b], rate_per_10k=1e4 * acc[b] / placed[b]))
    print(f'{name:30s} N {N:6,d}  own {own:6.2%} shared {sh:6.2%} | per 10k placed: own-only '
          f'{rows[-1]["own_rate_per_10k"]:5.2f}  ' +
          '  '.join(f'{b}: {1e4 * acc[b] / placed[b]:5.2f}' for b in LABELS), flush=True)
pd.DataFrame(rows).to_csv(out, sep='	', index=False)

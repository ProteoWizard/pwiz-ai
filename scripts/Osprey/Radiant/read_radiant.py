"""Precursors and entrapment FDP from a Radiant + Fulcrum report (DIA-NN-style parquet), labelled by sequence
from the Osprey library's pairing manifest (target = real, p_target = entrapment).

Reports, at each q cutoff, experiment-wide (Global.Precursor.Q.Value, unique precursors) and per run (Q.Value):
real T, entrapment E and the combined FDP E(1 + 1/r)/(T + E), r = library entrapment/real peptides.

usage: python read_radiant.py <results dir (holds fulcrum-results)> <osprey library dir> [r, default 1.0]
"""
import os
import sys

import pandas as pd

res, lib = sys.argv[1], sys.argv[2]
r = float(sys.argv[3]) if len(sys.argv) > 3 else 1.0
t = pd.read_parquet(os.path.join(res, 'fulcrum-results'))
man = pd.read_csv(os.path.join(lib, 'osprey_library_db_pairing.tsv'), sep='\t', dtype=str,
                  usecols=['sequence', 'peptide_type'])
kinds = man.groupby('sequence').peptide_type.agg(set)
kind = kinds.map(lambda s: 'real' if 'target' in s else ('entrapment' if 'p_target' in s else 'other'))
t = t[~t.Decoy].copy()
t['seq'] = t['Modified.Sequence'].str.replace(r'[\[\(][^\]\)]*[\]\)]', '', regex=True)
t['kind'] = t.seq.map(kind).fillna('unmapped')
t['prec'] = t['Modified.Sequence'] + '/' + t['Precursor.Charge'].astype(str)
print(f'rows {len(t):,} (targets only); labels {t.kind.value_counts().to_dict()}; '
      f'max global q {t["Global.Precursor.Q.Value"].max():.4f}')


def fdp(d):
    real, ent = int((d.kind == 'real').sum()), int((d.kind == 'entrapment').sum())
    return real, ent, ent * (1 + 1 / r) / max(real + ent, 1)


for q in (0.001, 0.005, 0.01, 0.02, 0.05):
    real, ent, f = fdp(t[t['Global.Precursor.Q.Value'] <= q].drop_duplicates('prec'))
    print(f'global q <= {q:<5}: precursors {real + ent:>8,}  real {real:>8,}  entrapment {ent:>6,}  FDP {f:.4f}')
per = [fdp(d) for _, d in t[t['Q.Value'] <= 0.01].groupby('Run')]
if per:
    print(f'per run, own q <= 0.01: {len(per)} runs, mean precursors {sum(a + b for a, b, _ in per) / len(per):,.0f}, '
          f'mean FDP {sum(f for *_, f in per) / len(per):.4f}')

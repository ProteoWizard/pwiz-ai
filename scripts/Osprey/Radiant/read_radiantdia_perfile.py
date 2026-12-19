"""Per-file entrapment FDP from RadiantDIA's own q-values, before Fulcrum.

Each <name>.radiantDIA (Parquet) holds the file's candidates with the q-values RadiantDIA computed for that
file alone (PrecursorQValue over the best candidate per precursor). Fulcrum's Q.Value is a ranking pooled
over every file in the run, so this is the only truly per-run reading. Reports, per file at q <= 1%, real T
and entrapment E split by placement (assign.tsv), and the combined FDP E (1 + 1/r) / (T + E) with r = 1.

usage: python read_radiantdia_perfile.py <results dir (holds radiant-results)> <osprey library dir> [--tsv out.tsv]
"""
import glob
import os
import sys

import pandas as pd

res, lib = sys.argv[1], sys.argv[2]
STRIP = r'[\[\(][^\]\)]*[\]\)]'
man = pd.read_csv(os.path.join(lib, 'osprey_library_db_pairing.tsv'), sep='\t', dtype=str,
                  usecols=['sequence', 'peptide_type'])
kinds = man.groupby('sequence').peptide_type.agg(set)
real = set(kinds.index[kinds.map(lambda s: 'target' in s)])
a = pd.read_csv(os.path.join(lib, 'assign.tsv'), sep='\t', dtype=str, usecols=['sequence', 'on_target'])
on_target = dict(zip(a.sequence, a.on_target == '1'))
rows = []
for path in sorted(glob.glob(os.path.join(res, 'radiant-results', '*.radiantDIA'))):
    t = pd.read_parquet(path, columns=['PeptideStringWithMods', 'Charge', 'IsDecoy', 'PrecursorQValue',
                                       'IsBestPrecursorCandidate'])
    t = t[(t.IsDecoy == 0) & (t.IsBestPrecursorCandidate == 1) & (t.PrecursorQValue <= 0.01)]
    seq = t.PeptideStringWithMods.str.replace(STRIP, '', regex=True).str.strip('_')
    is_real = seq.isin(real)
    on = seq.map(on_target)
    T, own, ont = int(is_real.sum()), int((~is_real & (on == False)).sum()), int((~is_real & (on == True)).sum())  # noqa: E712
    other = len(t) - T - own - ont
    rows.append((os.path.basename(path).replace('.raw.radiantDIA', ''), T, own, ont, other, 2.0 * (own + ont) / max(T + own + ont, 1)))
d = pd.DataFrame(rows, columns=['file', 'real', 'entrap_own', 'entrap_on_target', 'unlabelled', 'combined_fdp'])
if '--tsv' in sys.argv:
    d.to_csv(sys.argv[sys.argv.index('--tsv') + 1], sep='\t', index=False, lineterminator='\n')
print(f'{len(d)} files, RadiantDIA PrecursorQValue <= 1%, best candidate per precursor')
print(f'  real per file: median {int(d.real.median()):,}  min {d.real.min():,}  max {d.real.max():,}')
print(f'  entrapment own / on target, summed: {d.entrap_own.sum():,} / {d.entrap_on_target.sum():,}; unlabelled {d.unlabelled.sum():,}')
print(f'  combined FDP per file: median {d.combined_fdp.median():.4f}  min {d.combined_fdp.min():.4f}  max {d.combined_fdp.max():.4f}')
print(f'  pooled over files: {2.0 * (d.entrap_own.sum() + d.entrap_on_target.sum()) / (d.real.sum() + d.entrap_own.sum() + d.entrap_on_target.sum()):.4f}')

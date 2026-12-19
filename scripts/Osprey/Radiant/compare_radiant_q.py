"""Whether two Fulcrum reports of the same search give a precursor the same q-values.

Two reports made from the same .radiantDIA files with different FASTAs differ only in protein grouping.
If the precursor q-values carried protein information they would move; this prints how far they do, how
many rows cross 1%, and how the row sets differ (Fulcrum writes a row only where its protein group passes
the threshold in that run).

usage: python compare_radiant_q.py <results dir A> <results dir B>
"""
import os
import sys

import pandas as pd

cols = ['Run', 'Modified.Sequence', 'Precursor.Charge', 'Decoy', 'Q.Value', 'Global.Precursor.Q.Value', 'ClassifierScore']
key = ['Run', 'Modified.Sequence', 'Precursor.Charge', 'Decoy']
a, b = (pd.read_parquet(os.path.join(d, 'fulcrum-results'), columns=cols) for d in sys.argv[1:3])
m = a.merge(b, on=key, how='outer', suffixes=('_a', '_b'), indicator=True)
both = m[m._merge == 'both']
print(f'rows A {len(a):,}  B {len(b):,}  shared {len(both):,}  only A {(m._merge == "left_only").sum():,}  '
      f'only B {(m._merge == "right_only").sum():,}')
for c in ('ClassifierScore', 'Q.Value', 'Global.Precursor.Q.Value'):
    d = (both[c + '_a'] - both[c + '_b']).abs()
    cross = ((both[c + '_a'] <= 0.01) != (both[c + '_b'] <= 0.01)).sum() if 'Q.Value' in c else 0
    print(f'{c:<26} identical {(d == 0).mean():8.4%}  max |diff| {d.max():.3g}  rows crossing 1% {cross:,}')
for side, name in (('left_only', 'only A'), ('right_only', 'only B')):
    x = m[m._merge == side]
    q = x['Q.Value_a'].fillna(x['Q.Value_b'])
    print(f'{name}: {len(x):,} rows, {int((~x.Decoy & (q <= 0.01)).sum()):,} of them targets with Q.Value <= 1%')

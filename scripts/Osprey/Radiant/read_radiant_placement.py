"""Entrapment FDP by protein placement from a Radiant + Fulcrum report, on a split entrapment library.

The estimators are the ones Osprey's model diagnostics report (ModelDiagnosticsData.BuildFdpView), so the
three tools can be read side by side. With T real and E entrapment precursors accepted, E = E_own + E_on
(entrapment on proteins of its own / on target proteins, from the library's assign.tsv), and library ratios
r = entrapment/real, r_own, r_on (precursors):
  combined           E (1 + 1/r) / (T + E)
  own half           E_own (1 + r) / r_own / (T + E)
  target half        E_on  (1 + r) / r_on  / (T + E)
  coverage-weighted  (E + W / r_on) / (T + E),  W = sum over E_on hits of 1 - accepted/library real
                     precursors of the hit's host protein (accepted at global q <= 0.01)
A search with no protein-aware step gives the same value for both halves; a protein-aware one raises the
target half above the own half.

usage: python read_radiant_placement.py <results dir (holds fulcrum-results), a DIA-NN report.parquet,
               or an alphaDIA output dir (holds precursors.parquet)>
           <osprey library dir>
           <converted lib dir (holds precursors.parquet)> [q column, default Global.Precursor.Q.Value]
A DIA-NN report made from the same peptides and placement reads the same way (its Global.Q.Value).
alphaDIA reports no experiment-wide precursor q-value: its report is every precursor-run pair at run q and
protein-group q within fdr.fdr. Here its "experiment-wide" q of a precursor is the lowest run q it has, so
"q <= 0.01" is the set of unique precursors the report lists.
"""
import os
import sys

import pandas as pd

res, lib, conv = sys.argv[1], sys.argv[2], sys.argv[3]
qcol = sys.argv[4] if len(sys.argv) > 4 else 'Global.Precursor.Q.Value'
STRIP = r'[\[\(][^\]\)]*[\]\)]'

man = pd.read_csv(os.path.join(lib, 'osprey_library_db_pairing.tsv'), sep='\t', dtype=str,
                  usecols=['sequence', 'peptide_type'])
kinds = man.groupby('sequence').peptide_type.agg(set)
real = set(kinds.index[kinds.map(lambda s: 'target' in s)])
assign = pd.read_csv(os.path.join(lib, 'assign.tsv'), sep='\t', dtype=str)
on_target = dict(zip(assign.sequence, assign.on_target == '1'))
host = dict(zip(assign.sequence, assign.new_acc))

# Library precursors: ratios, and real precursors per protein for the coverage weight.
lp = pd.read_parquet(os.path.join(conv, 'precursors.parquet'))
lp['real'] = lp.StrippedPeptide.isin(real)
lp['on'] = lp.StrippedPeptide.map(on_target)
n_real = int(lp.real.sum())
n_own = int((~lp.real & (lp.on == False)).sum())  # noqa: E712
n_on = int((~lp.real & (lp.on == True)).sum())  # noqa: E712
r, r_own, r_on = (n_own + n_on) / n_real, n_own / n_real, n_on / n_real
prot = lp[lp.real].assign(p=lp.ProteinId.str.replace(r'_pep\d+', '', regex=True).str.split(';')).explode('p')
lib_by_protein = prot.groupby('p').size()
pep_protein = prot.drop_duplicates('StrippedPeptide').set_index('StrippedPeptide').p
print(f'library precursors: real {n_real:,}, entrapment own {n_own:,}, on target {n_on:,}; '
      f'r {r:.4f}, r_own {r_own:.4f}, r_on {r_on:.4f}')

if os.path.isfile(res):  # a DIA-NN report.parquet: same columns, its global precursor q is Global.Q.Value
    t = pd.read_parquet(res, columns=['Run', 'Modified.Sequence', 'Precursor.Charge', 'Q.Value',
                                      'Global.Q.Value', 'Global.PG.Q.Value'])
    t = t.rename(columns={'Global.Q.Value': 'Global.Precursor.Q.Value'})
elif os.path.exists(os.path.join(res, 'precursors.parquet')):  # alphaDIA
    t = pd.read_parquet(os.path.join(res, 'precursors.parquet'),
                        columns=['raw.name', 'precursor.sequence', 'precursor.mods', 'precursor.mod_sites',
                                 'precursor.charge', 'precursor.decoy', 'precursor.qval', 'pg.qval'])
    t = t[t['precursor.decoy'] == 0]
    t = pd.DataFrame({'Run': t['raw.name'],
                      'Modified.Sequence': t['precursor.sequence'] + '|' + t['precursor.mods'] + '|' +
                                           t['precursor.mod_sites'],
                      'Precursor.Charge': t['precursor.charge'], 'Q.Value': t['precursor.qval'],
                      'Global.PG.Q.Value': t['pg.qval']})
    t['Global.Precursor.Q.Value'] = t.groupby(['Modified.Sequence', 'Precursor.Charge'])['Q.Value'].transform('min')
else:
    t = pd.read_parquet(os.path.join(res, 'fulcrum-results'),
                        columns=['Run', 'Modified.Sequence', 'Precursor.Charge', 'Decoy', 'Q.Value',
                                 'Global.Precursor.Q.Value', 'Global.PG.Q.Value'])
    t = t[~t.Decoy].copy()
t['seq'] = t['Modified.Sequence'].str.split('|').str[0].str.replace(STRIP, '', regex=True)
t['prec'] = t['Modified.Sequence'] + '/' + t['Precursor.Charge'].astype(str)
t['real'] = t.seq.isin(real)
t['on'] = t.seq.map(on_target)
unmapped = int((~t.real & t.on.isna()).sum())
print(f'report rows {len(t):,} targets in {t.Run.nunique()} runs; rows neither real nor in assign.tsv {unmapped:,}; '
      f'q column {qcol}')

# Real precursors accepted at 1% experiment-wide, per protein, for the coverage weight.
acc = t[t.real & (t['Global.Precursor.Q.Value'] <= 0.01)].drop_duplicates('prec')
acc_by_protein = acc.seq.map(pep_protein).value_counts()


def weight(seqs):
    h = seqs.map(host)
    n = h.map(lib_by_protein)
    d = h.map(acc_by_protein).fillna(0)
    return (1.0 - (d.clip(upper=n) / n)).where(n > 0, 1.0)


def row(d, label):
    T = int(d.real.sum())
    own = int((~d.real & (d.on == False)).sum())  # noqa: E712
    ons = d[~d.real & (d.on == True)]  # noqa: E712
    on = len(ons)
    E, den = own + on, max(T + own + on, 1)
    W = float(weight(ons.seq).sum()) if on else 0.0
    print(f'{label:<18} T {T:>9,}  E_own {own:>6,}  E_on {on:>6,}  combined {E * (1 + 1 / r) / den:7.4f}  '
          f'own half {own * (1 + r) / r_own / den:7.4f}  target half {on * (1 + r) / r_on / den:7.4f}  '
          f'weighted {(E + W / r_on) / den:7.4f}  mean weight {W / on if on else float("nan"):.3f}')


print('\nexperiment-wide (unique precursors):')
for q in (0.001, 0.005, 0.01, 0.02, 0.05):
    row(t[t[qcol] <= q].drop_duplicates('prec'), f'q <= {q}')
print('\nper run (precursor-run pairs pooled over runs, own Q.Value):')
for q in (0.001, 0.005, 0.01, 0.02, 0.05):
    row(t[t['Q.Value'] <= q], f'run q <= {q}')
print('\nprotein-group-filtered, experiment-wide (also Global.PG.Q.Value <= 0.01):')
for q in (0.005, 0.01, 0.02, 0.05):
    row(t[(t[qcol] <= q) & (t['Global.PG.Q.Value'] <= 0.01)].drop_duplicates('prec'), f'q <= {q}, PG 1%')

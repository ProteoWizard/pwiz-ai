"""Entrapment FDP by protein placement from an EncyclopeDIA .elib, on a split entrapment library.

Same estimators as Radiant/read_radiant_placement.py (see its header), counted in PEPTIDES rather than
precursors: EncyclopeDIA keeps the best-scoring precursor of each peptide, so its report has one row per
modified peptide. The library ratios r, r_own, r_on are therefore peptide ratios too.

The elib's peptidescores table holds only peptides at or under -percolatorThreshold (default 0.01), so no
threshold above that can be read. For an experiment.elib written by -libexport -a true, the q-values are
the experiment-wide ones; for a per-file .mzML.elib they are that file's.

usage: python read_encyclopedia_placement.py <.elib> <osprey library dir> <converted lib dir (precursors.parquet)>
"""
import os
import sqlite3
import sys

import pandas as pd

elib, lib, conv = sys.argv[1], sys.argv[2], sys.argv[3]

man = pd.read_csv(os.path.join(lib, 'osprey_library_db_pairing.tsv'), sep='\t', dtype=str,
                  usecols=['sequence', 'peptide_type'])
kinds = man.groupby('sequence').peptide_type.agg(set)
real = set(kinds.index[kinds.map(lambda s: 'target' in s)])
assign = pd.read_csv(os.path.join(lib, 'assign.tsv'), sep='\t', dtype=str)
on_target = dict(zip(assign.sequence, assign.on_target == '1'))
host = dict(zip(assign.sequence, assign.new_acc))

# Library peptides (modified sequences): ratios, and real peptides per protein for the coverage weight.
lp = pd.read_parquet(os.path.join(conv, 'precursors.parquet'), columns=['ModifiedPeptide', 'StrippedPeptide', 'ProteinId'])
lp = lp.drop_duplicates('ModifiedPeptide')
lp['real'] = lp.StrippedPeptide.isin(real)
lp['on'] = lp.StrippedPeptide.map(on_target)
n_real = int(lp.real.sum())
n_own = int((~lp.real & (lp.on == False)).sum())  # noqa: E712
n_on = int((~lp.real & (lp.on == True)).sum())  # noqa: E712
r, r_own, r_on = (n_own + n_on) / n_real, n_own / n_real, n_on / n_real
prot = lp[lp.real].assign(p=lp.ProteinId.str.replace(r'_pep\d+', '', regex=True).str.split(';')).explode('p')
lib_by_protein = prot.groupby('p').size()
pep_protein = prot.drop_duplicates('StrippedPeptide').set_index('StrippedPeptide').p
print(f'library peptides: real {n_real:,}, entrapment own {n_own:,}, on target {n_on:,}; '
      f'r {r:.4f}, r_own {r_own:.4f}, r_on {r_on:.4f}')

con = sqlite3.connect(elib)
ps = pd.read_sql('select PeptideModSeq, PeptideSeq, SourceFile, QValue, IsDecoy from peptidescores', con)
decoys = int((ps.IsDecoy == 1).sum())
t = ps[ps.IsDecoy == 0].groupby(['PeptideModSeq', 'PeptideSeq'], as_index=False).QValue.min()
entries = pd.read_sql('select PeptideModSeq, SourceFile from entries', con)
n_quant = pd.read_sql('select count(distinct PeptideModSeq) n from peptidequants', con).n[0]
pg = pd.read_sql('select ProteinAccession, QValue, IsDecoy from proteinscores', con)
p2p = pd.read_sql('select PeptideSeq, ProteinAccession from peptidetoprotein where isDecoy = 0', con)
ok = set(a for accs in pg[(pg.IsDecoy == 0) & (pg.QValue <= 0.01)].ProteinAccession for a in accs.split(';'))
passing = set(p2p[p2p.ProteinAccession.isin(ok)].PeptideSeq)
t['seq'] = t.PeptideSeq
t['real'] = t.seq.isin(real)
t['on'] = t.seq.map(on_target)
t['pg'] = t.seq.isin(passing)
unmapped = int((~t.real & t.on.isna()).sum())
print(f'{os.path.basename(elib)}: target peptides {len(t):,}, decoy peptides {decoys:,}, entries '
      f'{entries.PeptideModSeq.nunique():,} from {entries.SourceFile.nunique()} source file(s), quantified '
      f'{n_quant:,}; proteins at q 0.01: {int(((pg.IsDecoy == 0) & (pg.QValue <= 0.01)).sum()):,} target, '
      f'{int(((pg.IsDecoy == 1) & (pg.QValue <= 0.01)).sum()):,} decoy; neither real nor in assign.tsv {unmapped:,}')

acc = t[t.real & (t.QValue <= 0.01)]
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


print('\npeptides at peptide q:')
for q in (0.001, 0.005, 0.01):
    row(t[t.QValue <= q], f'q <= {q}')
print('\nalso on a protein at protein q <= 0.01:')
for q in (0.001, 0.005, 0.01):
    row(t[(t.QValue <= q) & t.pg], f'q <= {q}, PG 1%')

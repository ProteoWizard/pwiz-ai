"""A protein-level FASTA for Fulcrum's protein inference, from a converted library's precursors.parquet.

Fulcrum (Proffer) maps each reported peptide to proteins by substring search of the FASTA and ignores the
library's protein column, so the FASTA alone decides the protein grouping. Carafe's peptide FASTA has one
entry per peptide under a per-peptide accession (sp|Q1XH10_pep00001|SKDA1_HUMAN), which makes every peptide
its own protein. This writes one entry per real accession: the protein's library peptides joined with X,
which the substring search does not match across. A peptide with several accessions (a;b) goes to each.

  standard   every entrapment peptide stays on its own entrapment protein (accession with _pepNNNNN stripped)
  split      entrapment peptides take the protein in the Osprey library's assign.tsv (new_acc): half on
             target proteins, half on their own
  random     the split grouping with the accessions shuffled over peptides (seed 1): real group sizes,
             no relation between a peptide and its protein. A protein-blind control.

usage: python make_protein_fasta.py <converted lib dir (precursors.parquet)> <out.fasta> standard
       python make_protein_fasta.py <converted lib dir> <out.fasta> split|random <osprey library dir (assign.tsv)>
"""
import os
import sys
from collections import defaultdict

import pandas as pd

conv, out, mode = sys.argv[1], sys.argv[2], sys.argv[3]
p = pd.read_parquet(os.path.join(conv, 'precursors.parquet')).drop_duplicates('StrippedPeptide')
acc = p.ProteinId.str.replace(r'_pep\d+', '', regex=True)
if mode in ('split', 'random'):
    a = pd.read_csv(os.path.join(sys.argv[4], 'assign.tsv'), sep='\t', dtype=str, usecols=['sequence', 'new_acc'])
    acc = p.StrippedPeptide.map(dict(zip(a.sequence, a.new_acc))).fillna(acc)
if mode == 'random':
    acc = pd.Series(acc.sample(frac=1, random_state=1).values, index=acc.index)
proteins = defaultdict(list)
for seq, accs in zip(p.StrippedPeptide, acc):
    for one in accs.split(';'):
        proteins[one].append(seq)
with open(out, 'w', newline='\n') as f:
    for one in sorted(proteins):
        f.write(f'>{one}\n{"X".join(sorted(proteins[one]))}\n')
ent = sum(1 for k in proteins if '_p_target' in k)
print(f'{mode}: {len(proteins):,} proteins ({len(proteins) - ent:,} target, {ent:,} entrapment) from {len(p):,} peptides -> {out}')

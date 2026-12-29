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
             no relation between a peptide and its protein. A protein-blind control. Superseded by random-fam:
             it splits missed-cleavage forms (AK, BR, AKBR) over three proteins, and the substring search
             then finds AK on AKBR's protein too, linking random proteins that share nothing.
  random-fam random, with missed-cleavage families moved as units (2026-12-28)
  single-fam one protein per missed-cleavage family, the per-peptide control without substring links
             (the converted library's database.fasta, one entry per peptide, has the same defect)

usage: python make_protein_fasta.py <converted lib dir (precursors.parquet)> <out.fasta> standard
       python make_protein_fasta.py <converted lib dir> <out.fasta> split|random|random-fam <osprey library dir (assign.tsv)>
       python make_protein_fasta.py <converted lib dir> <out.fasta> single-fam
"""
import os
import sys
from collections import defaultdict

import numpy as np
import pandas as pd


def families(seqs):
    """Union-find over library peptides: a peptide joins every library peptide that is a contiguous run of
    its pieces (the sequence cut after every K/R). Returns lists of members, each in first-appearance order."""
    seqset = set(seqs)
    parent = {s: s for s in seqs}

    def find(s):
        while parent[s] != s:
            parent[s] = parent[parent[s]]
            s = parent[s]
        return s
    for s in seqs:
        cuts = [0] + [i + 1 for i, c in enumerate(s[:-1]) if c in 'KR'] + [len(s)]
        for i in range(len(cuts) - 1):
            for j in range(i + 1, len(cuts)):
                sub = s[cuts[i]:cuts[j]]
                if sub != s and sub in seqset:
                    ra, rb = find(s), find(sub)
                    if ra != rb:
                        parent[rb] = ra
    groups = defaultdict(list)
    for s in seqs:
        groups[find(s)].append(s)
    return list(groups.values())   # groups in order of their root's first appearance, members in file order


conv, out, mode = sys.argv[1], sys.argv[2], sys.argv[3]
p = pd.read_parquet(os.path.join(conv, 'precursors.parquet')).drop_duplicates('StrippedPeptide')
acc = p.ProteinId.str.replace(r'_pep\d+', '', regex=True)
if mode in ('split', 'random'):
    a = pd.read_csv(os.path.join(sys.argv[4], 'assign.tsv'), sep='\t', dtype=str, usecols=['sequence', 'new_acc'])
    acc = p.StrippedPeptide.map(dict(zip(a.sequence, a.new_acc))).fillna(acc)
if mode == 'random':
    acc = pd.Series(acc.sample(frac=1, random_state=1).values, index=acc.index)
proteins = defaultdict(list)
if mode in ('random-fam', 'single-fam'):
    # Missed-cleavage families (2026-12-28): a peptide and every library peptide that is a run of its tryptic
    # pieces (cut after every K/R) move together, so the substring search cannot find a family member on a
    # protein its family is not on. random-fam permutes the split grouping over families (seed 1);
    # single-fam makes each family one protein, named for its first member's accession.
    if mode == 'random-fam':
        a = pd.read_csv(os.path.join(sys.argv[4], 'assign.tsv'), sep='\t', dtype=str, usecols=['sequence', 'new_acc'])
        acc = p.StrippedPeptide.map(dict(zip(a.sequence, a.new_acc))).fillna(acc)
    fams = families(list(p.StrippedPeptide))
    # single-fam keeps the per-peptide accession (_pepNNNNN), so each family is its own protein
    home = dict(zip(p.StrippedPeptide, acc if mode == 'random-fam' else p.ProteinId))
    homes = [home[f[0]] for f in fams]
    if mode == 'random-fam':
        homes = [homes[i] for i in np.random.default_rng(1).permutation(len(fams))]
    else:
        homes = [h.split(';')[0] for h in homes]
    for fam, accs in zip(fams, homes):
        for one in accs.split(';'):
            proteins[one].extend(fam)
    print(f'{len(p):,} peptides in {len(fams):,} families')
else:
    for seq, accs in zip(p.StrippedPeptide, acc):
        for one in accs.split(';'):
            proteins[one].append(seq)
with open(out, 'w', newline='\n') as f:
    for one in sorted(proteins):
        f.write(f'>{one}\n{"X".join(sorted(proteins[one]))}\n')
ent = sum(1 for k in proteins if '_p_target' in k)
print(f'{mode}: {len(proteins):,} proteins ({len(proteins) - ent:,} target, {ent:,} entrapment) from {len(p):,} peptides -> {out}')

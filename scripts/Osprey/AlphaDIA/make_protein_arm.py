"""A copy of an alphaDIA quant folder whose per-file results carry another protein assignment.

alphaDIA's search has no protein input: the proteins and genes columns of each quant/<run>/psm.parquet come
from the library, and only the output step (protein inference, protein FDR) reads them. So a protein arm is
this copy plus an output-only rerun (Run-AlphaDia.ps1 -ReuseQuantFrom <copy>), minutes instead of a search.
The assignment is made per peptide sequence and given to the decoy of the same elution group.

  standard    every entrapment peptide on its own entrapment protein (the converted library's accession with
              _pepNNNNN stripped); real peptides unchanged. The standard 1:1 entrapment reading.
  random      the library's own assignment shuffled over peptides (seed 1): real group sizes, no relation
              between a peptide and its protein. A protein-blind control.
  perpeptide  every peptide its own protein. A protein-blind control.

psm.parquet is rewritten; every other file is hard-linked.

usage: python make_protein_arm.py <run dir (speclib.hdf, quant/)> <out quant dir> standard|random|perpeptide
           <converted lib dir (precursors.parquet)>
"""
import os
import sys

import pandas as pd
from alphabase.io.hdf import HDF_File

run_dir, out, mode, conv = sys.argv[1:5]
lib = HDF_File(os.path.join(run_dir, 'speclib.hdf'), read_only=True).library.precursor_df.values
lib = lib[['sequence', 'decoy', 'elution_group_idx', 'proteins']]
targets = lib[lib.decoy == 0].drop_duplicates('elution_group_idx')
by_seq = targets.drop_duplicates('sequence').set_index('sequence').proteins.astype(str)
if mode == 'standard':
    p = pd.read_parquet(os.path.join(conv, 'precursors.parquet'), columns=['StrippedPeptide', 'ProteinId'])
    p = p.drop_duplicates('StrippedPeptide')
    own = p[p.ProteinId.str.contains('_p_target')]
    own = pd.Series(own.ProteinId.str.replace(r'_pep\d+', '', regex=True).values, index=own.StrippedPeptide.values)
    new = by_seq.copy()
    hit = new.index.intersection(own.index)
    new.loc[hit] = own.loc[hit]
elif mode == 'random':
    new = pd.Series(by_seq.sample(frac=1, random_state=1).values, index=by_seq.index)
elif mode == 'perpeptide':
    new = pd.Series('pep_' + by_seq.index, index=by_seq.index)
else:
    sys.exit('mode must be standard, random or perpeptide')
by_group = pd.Series(targets.sequence.map(new).values, index=targets.elution_group_idx.values)
print(f'{mode}: {len(new):,} peptides, {(new != by_seq).sum():,} reassigned, {new.nunique():,} proteins')

quant = os.path.join(run_dir, 'quant')
runs = sorted(d for d in os.listdir(quant) if os.path.exists(os.path.join(quant, d, 'psm.parquet')))
for run in runs:
    src, dst = os.path.join(quant, run), os.path.join(out, run)
    os.makedirs(dst, exist_ok=True)
    for name in os.listdir(src):
        s, d = os.path.join(src, name), os.path.join(dst, name)
        if os.path.isdir(s) or os.path.exists(d):
            continue
        if name == 'psm.parquet':
            df = pd.read_parquet(s)
            prot = df.elution_group_idx.map(by_group)
            if prot.isna().any():
                sys.exit(f'{run}: {prot.isna().sum()} rows with no library elution group')
            df['proteins'] = prot.values
            df['genes'] = prot.values
            df.to_parquet(d, index=False)
        else:
            os.link(s, d)
print(f'wrote {len(runs)} runs -> {out}')

"""An Osprey/Carafe library variant as a Radiant DIA library (targets + entrapment only).

Radiant generates its own mutated decoys from every target, and counts library decoys as decoys too,
so the library's decoys are dropped to run Radiant as its authors do. The only other change is the
protein column name: Radiant reads ProteinGroup/ProteinId/..., not DIA-NN's ProteinID
(FileReadersLib/src/FragLibTsvReader.h). Rows stay in library order, so each precursor stays contiguous.

usage: python convert_library.py <osprey library dir> <output dir>
"""
import os
import sys

import pandas as pd

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(dst, exist_ok=True)
out = os.path.join(dst, 'library.tsv')
kept = dropped = 0
peps = set()
first = True
for c in pd.read_csv(os.path.join(src, 'carafe_spectral_library.tsv'), sep='\t', dtype=str, chunksize=2_000_000,
                     keep_default_na=False):
    # Carafe/Osprey libraries mark decoys by a 'decoy_' accession prefix, not the Decoy column (all 0)
    keep = (c.Decoy == '0') & ~c.ProteinID.str.startswith('decoy_')
    peps.update(c.StrippedPeptide[keep].unique())
    kept += int(keep.sum())
    dropped += int((~keep).sum())
    c[keep].rename(columns={'ProteinID': 'ProteinId'}).to_csv(out, sep='\t', index=False, header=first,
                                                              mode='w' if first else 'a', lineterminator='\n')
    first = False
if not os.path.exists(os.path.join(dst, 'database.fasta')):
    os.link(os.path.join(src, 'osprey_library_db_peptides.fasta'), os.path.join(dst, 'database.fasta'))
with open(os.path.join(dst, 'PROVENANCE.txt'), 'w') as f:
    f.write(f'{src}: library decoys dropped (Radiant makes its own), ProteinID renamed ProteinId; '
            f'fragment rows kept {kept:,}, dropped {dropped:,} (convert_library.py, 2026-12-18)\n')
man = pd.read_csv(os.path.join(src, 'osprey_library_db_pairing.tsv'), sep='\t', dtype=str,
                  usecols=['sequence', 'peptide_type'])
want = set(man.sequence[man.peptide_type.isin(['target', 'p_target'])])
print(f'kept {kept:,} fragment rows, dropped {dropped:,} decoy rows -> {out}')
print(f'peptides kept {len(peps):,}; manifest target+p_target {len(want):,}; kept but not target/p_target {len(peps - want):,}')

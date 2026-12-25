"""A copy of an EncyclopeDIA .dlib with another protein grouping, for the protein-blind controls.

Only the peptidetoprotein table changes; spectra and peptides are those of the source library. The grouping is
read from a FASTA written for the other tools, so every tool sees the same proteins:
  Radiant/make_protein_fasta.py ... random     the split accessions shuffled over peptides (peptides joined with X)
  the converted library's database.fasta       one protein per peptide (decoy_ entries are skipped)
Also writes <out>.fasta with the entries used, to pass as -f.

usage: python make_dlib_grouping.py <source.dlib> <out.dlib> <grouping.fasta>
"""
import shutil
import sqlite3
import sys
from collections import defaultdict

src, out, fasta = sys.argv[1:4]
accs = defaultdict(set)
acc = None
with open(fasta, encoding='utf-8') as f:
    for line in f:
        line = line.strip()
        if line.startswith('>'):
            acc = None if line.startswith('>decoy') else line[1:].split()[0]
        elif acc and line:
            for pep in line.split('X'):
                accs[pep].add(acc)

shutil.copyfile(src, out)
con = sqlite3.connect(out)
peps = [r[0] for r in con.execute('select distinct PeptideSeq from entries')]
missing = [p for p in peps if p not in accs]
if missing:
    sys.exit(f'{len(missing):,} of {len(peps):,} library peptides are not in {fasta}, e.g. {missing[:3]}')
con.execute('delete from peptidetoprotein')
con.executemany('insert into peptidetoprotein (PeptideSeq, isDecoy, ProteinAccession) values (?, 0, ?)',
                ((p, a) for p in peps for a in sorted(accs[p])))
con.commit()
n, npep, nacc = con.execute('select count(*), count(distinct PeptideSeq), count(distinct ProteinAccession) '
                            'from peptidetoprotein').fetchone()
con.execute('vacuum')
con.close()

used = defaultdict(list)
for p in peps:
    for a in accs[p]:
        used[a].append(p)
with open(out + '.fasta', 'w', newline='\n') as w:
    for a in sorted(used):
        w.write(f'>{a}\n{"X".join(sorted(used[a]))}\n')
print(f'{out}: {n:,} rows, {npep:,} peptides on {nacc:,} proteins; FASTA {out}.fasta')

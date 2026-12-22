"""An EncyclopeDIA .dlib from a decoy-free DIA-NN-style library TSV (the one AlphaDIA/make_library.py writes).

EncyclopeDIA makes its own decoys, so the input must hold targets and entrapment only. Its converter
(-convert -prositCSVToLibrary) wants a LibraryIntensity column and Spectronaut modification names
([Carbamidomethyl (C)]; it silently drops peptides written with [UniMod:4]), and it assigns proteins by
substring search of a FASTA, dropping every entry it cannot place. This rewrites the TSV, converts it with a
FASTA that holds every library peptide (Radiant/make_protein_fasta.py), and then replaces the peptidetoprotein
table with the library's own ProteinId column, so the protein grouping is exactly the library's.

The jar was built for Java 8; on newer Java it needs -Dcom.sun.xml.bind.v2.bytecode.ClassTailor.noOptimize=true.

usage: python make_dlib.py <library.tsv> <out.dlib> <proteins.fasta> <java.exe> <encyclopedia jar> [Xmx, default 64g]
"""
import os
import sqlite3
import subprocess
import sys

src, out, fasta, java, jar = sys.argv[1:6]
xmx = sys.argv[6] if len(sys.argv) > 6 else '64g'
MODS = {'[UniMod:4]': '[Carbamidomethyl (C)]', '[UniMod:35]': '[Oxidation (M)]', '[UniMod:1]': '[Acetyl (Protein N-term)]'}

tmp = os.path.splitext(out)[0] + '.encyclopedia.tsv'
prot = {}  # stripped peptide -> set of accessions
unknown = set()
with open(src, encoding='utf-8') as f, open(tmp, 'w', encoding='utf-8', newline='\n') as w:
    head = f.readline().rstrip('\n').split('\t')
    im, isq, ip = head.index('ModifiedPeptide'), head.index('StrippedPeptide'), head.index('ProteinId')
    w.write('\t'.join('LibraryIntensity' if h == 'RelativeIntensity' else h for h in head) + '\n')
    last = None
    for line in f:
        c = line.rstrip('\n').split('\t')
        m = c[im]
        if '[' in m:
            for k, v in MODS.items():
                m = m.replace(k, v)
            if 'UniMod' in m:
                unknown.add(c[im])
            c[im] = m
            line = '\t'.join(c) + '\n'
        w.write(line)
        if c[isq] != last:
            last = c[isq]
            prot.setdefault(last, set()).update(c[ip].split(';'))
if unknown:
    sys.exit('unmapped modifications, e.g. %s' % sorted(unknown)[:5])
print('%d peptides in %s' % (len(prot), tmp), flush=True)

if os.path.exists(out):
    os.remove(out)
subprocess.check_call([java, '-Xmx' + xmx, '-Dcom.sun.xml.bind.v2.bytecode.ClassTailor.noOptimize=true', '-jar', jar,
                       '-convert', '-prositcsvtolibrary', '-i', tmp, '-f', fasta, '-o', out])

c = sqlite3.connect(out)
n, npep = c.execute('select count(*), count(distinct PeptideSeq) from entries').fetchone()
missing = [r[0] for r in c.execute('select distinct PeptideSeq from entries') if r[0] not in prot]
if missing or npep != len(prot):
    sys.exit('dlib has %d peptides, library %d; %d dlib peptides not in the library TSV' % (npep, len(prot), len(missing)))
c.execute('delete from peptidetoprotein')
c.executemany('insert into peptidetoprotein (PeptideSeq, isDecoy, ProteinAccession) values (?, 0, ?)',
              ((p, a) for p, accs in prot.items() for a in sorted(accs)))
c.commit()
print('%d entries, %d peptides (library %d), %d peptide-protein rows' % (
    n, npep, len(prot), c.execute('select count(*) from peptidetoprotein').fetchone()[0]))
c.close()
os.remove(tmp)

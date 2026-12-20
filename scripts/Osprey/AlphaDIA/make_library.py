"""A Radiant-converted library (Radiant/convert_library.py --protein-level) as an alphaDIA library.

alphaDIA reads a long-format TSV through alphabase's LibraryReaderBase. Two changes, nothing else:
  * the fragment m/z column is named ProductMz there, not FragmentMz;
  * alphaDIA requires a genes column. Genes is added as a copy of ProteinId, so grouping by proteins (the
    default fdr.group_level) or by genes gives the same groups.
Library decoys are already dropped by the Radiant converter; alphaDIA generates its own.

usage: python make_library.py <radiant library.tsv> <alphadia library.tsv> [max rows, for a test sample]
"""
import sys

src, dst = sys.argv[1], sys.argv[2]
max_rows = int(sys.argv[3]) if len(sys.argv) > 3 else None
with open(src, 'rb') as fin, open(dst, 'wb', buffering=64 * 1024 * 1024) as fout:
    header = fin.readline().decode().rstrip('\r\n').split('\t')
    if 'FragmentMz' not in header or 'ProteinId' not in header:
        sys.exit('no FragmentMz / ProteinId column in ' + src)
    header[header.index('FragmentMz')] = 'ProductMz'
    protein = header.index('ProteinId')
    fout.write(('\t'.join(header) + '\tGenes\n').encode())
    rows = 0
    for line in fin:
        if max_rows is not None and rows >= max_rows:
            break
        line = line.rstrip(b'\r\n')
        fout.write(line + b'\t' + line.split(b'\t')[protein] + b'\n')
        rows += 1
print(f'wrote {dst}: {rows:,} fragment rows')

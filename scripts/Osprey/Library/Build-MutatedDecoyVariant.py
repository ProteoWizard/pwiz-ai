#!/usr/bin/env python3
"""
Build-MutatedDecoyVariant.py

Replace every library decoy of a Carafe entrapment library with a mutated copy of its paired target, the decoy
construction DIA-NN and Radiant DIA use: the 2nd and the penultimate residue are mutated, and everything else is
copied from the target (retention time, precursor m/z, fragment ion list and relative intensities). Only the
fragment m/z move: every b ion by dN/z and every y ion by dC/z, where dN and dC are the mass changes of the two
mutated residues. Entrapment pairs (p_target -> p_decoy) are treated exactly like real ones.

Implemented from the description of DIA-NN 1.7.12 `generate_decoy` (src/diann.cpp, about line 3590, source
CC BY 4.0, (c) Vadim Demichev), credited here; no DIA-NN or Radiant code is copied:
  mutation map (AAs "GAVLIFMPWSCTYHKRQEND" -> "LLLVVLLLLTSSSSLLNDQE"):
      G A V F M P W K R -> L     L I -> V     S -> T     C Y H -> S     T -> S
      Q -> N     N -> Q     E -> D     D -> E
  positions, skipping modified residues as DIA-NN does (m = len - 2):
      N side: 1, else min(2, m + 1), else 0, else 1
      C side: m, else max(0, m - 1), else m + 1, else m
  every b ion shifts by dN/z and every y ion by dC/z (b1 and y1 included, as in DIA-NN); the precursor m/z is
  left at the target's.

Input: a library directory in the Carafe entrapment layout (see Build-EntrapmentVariant.py):
    carafe_spectral_library.tsv, osprey_library_db_pairing.tsv, osprey_library_db_peptides.fasta
Rows are classed by ProteinID: decoy iff it starts with "decoy_" (the Decoy column is 0 on every row).

Dropped, with counts in PROVENANCE.txt:
  - a target-side peptide whose mutated sequence equals a target-side sequence or another pair's decoy (the
    manifest is keyed by sequence, so a repeated sequence would mis-pair);
  - a peptide whose only mutable residue at a side is modified (DIA-NN's last fallback mutates it anyway).
A dropped peptide loses its target precursors as well as its decoy, so no target is left without a competitor.

usage: python Build-MutatedDecoyVariant.py <source library dir> <output dir> [--swap]

--swap builds a composition-preserving variant instead: the 2nd and penultimate residues are exchanged rather
than mutated, so the precursor m/z is exact and only the b and y ions that hold one of the two residues move.
Equal residues, or a swapped sequence already taken, fall back to the mutation above.
"""
import collections
import datetime
import hashlib
import os
import re
import subprocess
import sys

MONO = {'G': 57.02146, 'A': 71.03711, 'S': 87.03203, 'P': 97.05276, 'V': 99.06841, 'T': 101.04768,
        'C': 103.00919, 'L': 113.08406, 'I': 113.08406, 'N': 114.04293, 'D': 115.02694, 'Q': 128.05858,
        'K': 128.09496, 'E': 129.04259, 'M': 131.04049, 'H': 137.05891, 'F': 147.06841, 'R': 156.10111,
        'Y': 163.06333, 'W': 186.07931}
MUTATE = dict(zip('GAVLIFMPWSCTYHKRQEND', 'LLLVVLLLLTSSSSLLNDQE'))
LIB, PAIR, FASTA = 'carafe_spectral_library.tsv', 'osprey_library_db_pairing.tsv', 'osprey_library_db_peptides.fasta'
TOKEN = re.compile(r'([A-Z])((?:\[[^]]*\])*)')


def parse(modseq):
    """'_AC[UniMod:4]K_' -> (['A', 'C', 'K'], ['', '[UniMod:4]', ''], n-term text, c-term text)."""
    s = modseq.strip('_')
    nterm = ''
    if s.startswith('['):
        k = s.index(']') + 1
        nterm, s = s[:k], s[k:]
    aas, mods = [], []
    pos = 0
    for m in TOKEN.finditer(s):
        if m.start() != pos:
            raise ValueError(f'cannot parse modified sequence {modseq!r}')
        aas.append(m.group(1))
        mods.append(m.group(2))
        pos = m.end()
    return aas, mods, nterm, s[pos:]


def positions(mods):
    """DIA-NN's mutated positions (N side, C side), or None when a chosen residue is modified."""
    st = [bool(x) for x in mods]
    m = len(st) - 2
    if m < 0:
        return None
    if not st[1]:
        n = 1
    elif not st[min(2, m + 1)]:
        n = min(2, m + 1)
    elif not st[0]:
        n = 0
    else:
        return None
    if not st[m]:
        c = m
    elif not st[max(0, m - 1)]:
        c = max(0, m - 1)
    elif not st[m + 1]:
        c = m + 1
    else:
        return None
    return n, c


def mutate(modseq):
    """(decoy modified sequence, decoy stripped sequence, dN, dC), or None when DIA-NN would mutate a modified
    residue."""
    aas, mods, nterm, cterm = parse(modseq)
    pc = positions(mods)
    if pc is None:
        return None
    n, c = pc
    dN = MONO[MUTATE[aas[n]]] - MONO[aas[n]]
    dC = MONO[MUTATE[aas[c]]] - MONO[aas[c]]
    new = list(aas)
    new[n] = MUTATE[aas[n]]
    new[c] = MUTATE[aas[c]]
    body = ''.join(a + x for a, x in zip(new, mods))
    return f'_{nterm}{body}{cterm}_', ''.join(new), dN, dC


def swap(modseq):
    """Composition-preserving decoy: exchange the residues at the two positions DIA-NN 1.7.12 mutates, which keeps
    the precursor m/z exact. Returns
    (decoy modified sequence, decoy stripped sequence, n, c, d) with d = mass(residue at c) - mass(residue at n),
    or None when the two residues are the same (the caller falls back to mutation) or a chosen
    residue is modified."""
    aas, mods, nterm, cterm = parse(modseq)
    pc = positions(mods)
    if pc is None:
        return None
    n, c = pc
    if n >= c or aas[n] == aas[c] or MONO[aas[n]] == MONO[aas[c]]:
        return None
    new = list(aas)
    new[n], new[c] = aas[c], aas[n]
    body = ''.join(a + x for a, x in zip(new, mods))
    return f'_{nterm}{body}{cterm}_', ''.join(new), n, c, MONO[aas[c]] - MONO[aas[n]]


def swap_shift(ion_type, k, length, n, c, d):
    """Mass shift of fragment ion b_k or y_k under a swap of positions n < c by d: b_k holds residues 0..k-1 and
    moves when it holds n but not c; y_k holds residues length-k..length-1 and moves (by -d) when it holds c but
    not n."""
    if ion_type == 'b':
        return d if n < k <= c else 0.0
    return -d if length - c <= k < length - n else 0.0


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for b in iter(lambda: f.read(1 << 24), b''):
            h.update(b)
    return h.hexdigest()


SWAP = False


def main():
    global SWAP
    args = [a for a in sys.argv[1:] if a != '--swap']
    SWAP = len(args) != len(sys.argv) - 1
    src, out = args[:2]
    os.makedirs(out, exist_ok=True)
    prov = os.path.join(out, 'PROVENANCE.txt')
    if os.path.exists(prov):
        os.remove(prov)

    # Manifest: target-side sequences and their (kind, pair index, proteins)
    rows = []
    with open(os.path.join(src, PAIR), encoding='utf-8') as f:
        header = f.readline().rstrip('\n').split('\t')
        for line in f:
            rows.append(line.rstrip('\n').split('\t'))
    col = {h: i for i, h in enumerate(header)}
    side = {}
    for r in rows:
        if r[col['peptide_type']] in ('target', 'p_target'):
            side[r[col['sequence']]] = r
    print(f'manifest: {len(rows):,} rows, {len(side):,} target-side sequences', flush=True)

    # Library: stream precursor blocks, emit each target-side block and its mutated decoy; skip library decoys
    decoy_of = {}          # target-side stripped -> decoy stripped
    owner = {}             # decoy stripped -> target-side stripped
    dropped = set()        # target-side stripped dropped
    why = collections.Counter()
    n_tblocks = n_dblocks = n_skipped_decoy_blocks = 0
    seen_keys = set()

    def block_key(a):
        return a[0], a[3], a[5]

    tmp = os.path.join(out, LIB + '.tmp')
    with open(os.path.join(src, LIB), encoding='utf-8') as f, open(tmp, 'w', encoding='utf-8', newline='') as o:
        lh = f.readline()
        o.write(lh)
        h = lh.rstrip('\n').split('\t')
        iMod, iStr, iCh, iProt, iFmz, iType, iFch, iFnum = (h.index(x) for x in (
            'ModifiedPeptide', 'StrippedPeptide', 'PrecursorCharge', 'ProteinID', 'FragmentMz', 'FragmentType',
            'FragmentCharge', 'FragmentNumber'))
        block, key = [], None

        def flush():
            nonlocal n_tblocks, n_dblocks, n_skipped_decoy_blocks
            if not block:
                return
            a0 = block[0]
            if key in seen_keys:
                raise SystemExit(f'library precursor {key} is not contiguous; this builder needs grouped rows')
            seen_keys.add(key)
            if a0[iProt].startswith('decoy_'):
                n_skipped_decoy_blocks += 1
                return
            seq = a0[iStr]
            if seq not in side:
                raise SystemExit(f'target-side library sequence {seq} is not in the manifest')
            if seq in dropped:
                return
            sw = swap(a0[iMod]) if SWAP else None
            if sw is not None and (sw[1] in side or sw[1] in owner) and decoy_of.get(seq) != sw[1]:
                sw = None          # swapped sequence taken: fall back to mutation
            if sw is not None:
                dmod, dseq, sn, sc, sd = sw
                dN = dC = None
            else:
                mu = mutate(a0[iMod])
                if mu is None:
                    dropped.add(seq)
                    why['modified residue at a mutated position'] += 1
                    return
                dmod, dseq, dN, dC = mu
            prev = decoy_of.get(seq)
            if prev is not None and prev != dseq:
                raise SystemExit(f'{seq}: modforms give different decoys ({prev}, {dseq})')
            if prev is None:
                if dseq in side:
                    dropped.add(seq)
                    why['mutated sequence is a target-side sequence'] += 1
                    return
                if dseq in owner:
                    dropped.add(seq)
                    why["mutated sequence is another pair's decoy"] += 1
                    return
                decoy_of[seq] = dseq
                owner[dseq] = seq
                if SWAP:
                    why['swapped' if dN is None else 'mutated (swap not possible)'] += 1
            for a in block:
                o.write('\t'.join(a) + '\n')
            n_tblocks += 1
            for a in block:
                d = list(a)
                d[iMod], d[iStr], d[iProt] = dmod, dseq, 'decoy_' + a[iProt]
                z = max(int(a[iFch]), 1)
                if dN is None:
                    shift = swap_shift(a[iType], int(a[iFnum]), len(seq), sn, sc, sd)
                else:
                    shift = dC if a[iType] == 'y' else dN
                d[iFmz] = f'{float(a[iFmz]) + shift / z:.5f}'
                o.write('\t'.join(d) + '\n')
            n_dblocks += 1

        for line in f:
            a = line.rstrip('\n').split('\t')
            k = block_key(a)
            if k != key:
                flush()
                block, key = [], k
            if a[iType] not in ('b', 'y'):
                raise SystemExit(f'fragment type {a[iType]!r} is not b or y')
            block.append(a)
            if n_tblocks and n_tblocks % 500000 == 0 and len(block) == 1:
                print(f'  {n_tblocks:,} target-side precursors', flush=True)
        flush()

    # A target-side precursor written before its peptide was dropped (a later modform/charge hit the drop
    # rule) cannot happen: the decoy sequence, and so every drop decision, is fixed by the peptide's first
    # precursor. Check it, then publish.
    late = [s for s in dropped if s in decoy_of]
    if late:
        os.remove(tmp)
        raise SystemExit(f'{len(late)} peptides were dropped after some of their precursors were written')
    os.replace(tmp, os.path.join(out, LIB))
    print(f'library: {n_tblocks:,} target-side precursors kept with a mutated decoy each; '
          f'{n_skipped_decoy_blocks:,} Carafe decoy precursors removed; {len(dropped):,} peptides dropped {dict(why)}',
          flush=True)

    # Manifest: target-side rows of kept peptides, and a decoy row per kept peptide with the mutated sequence
    dkind = {'target': 'decoy', 'p_target': 'p_decoy'}
    with open(os.path.join(out, PAIR), 'w', encoding='utf-8', newline='') as o:
        o.write('\t'.join(header) + '\n')
        for seq, r in side.items():
            if seq not in decoy_of:
                continue
            o.write('\t'.join(r) + '\n')
            d = list(r)
            d[col['sequence']] = decoy_of[seq]
            d[col['decoy']] = 'Yes'
            d[col['peptide_type']] = dkind[r[col['peptide_type']]]
            d[col['proteins']] = ';'.join('decoy_' + p for p in r[col['proteins']].split(';'))
            o.write('\t'.join(d) + '\n')

    # FASTA: target-side records of kept peptides, each followed by its mutated decoy
    n_fa = 0
    with open(os.path.join(src, FASTA), encoding='utf-8') as f, \
            open(os.path.join(out, FASTA), 'w', encoding='utf-8', newline='') as o:
        hdr = None
        for line in f:
            if line.startswith('>'):
                hdr = line.rstrip('\n')
                continue
            seq = line.strip()
            if hdr.startswith('>decoy_') or seq not in decoy_of:
                continue
            o.write(f'{hdr}\n{seq}\n>decoy_{hdr[1:]}\n{decoy_of[seq]}\n')
            n_fa += 1

    try:
        rev = subprocess.run(['git', '-C', os.path.dirname(os.path.abspath(__file__)), 'rev-parse', 'HEAD'],
                             capture_output=True, text=True).stdout.strip()
    except OSError:
        rev = ''
    with open(prov, 'w', encoding='utf-8', newline='\n') as o:
        o.write(f'built: {datetime.datetime.now().isoformat(timespec="seconds")}\n')
        o.write(f'tool: ai/scripts/Osprey/Library/Build-MutatedDecoyVariant.py @ {rev}\n')
        o.write(f'source: {os.path.abspath(src)}\n')
        for name in (LIB, PAIR, FASTA):
            p = os.path.join(src, name)
            o.write(f'source {name}: {os.path.getsize(p)} bytes\n')
        if SWAP:
            o.write('construction: --swap: the '
                    '2nd and penultimate residues exchanged, composition and precursor m/z kept, only the b/y ions '
                    'holding one of the two moved; DIA-NN 1.7.12 mutation where the two residues are equal or the '
                    'swapped sequence is taken; RT, precursor m/z and fragment intensities copied from the target\n')
        else:
            o.write('construction: DIA-NN 1.7.12 generate_decoy mutation of the 2nd and penultimate residue; RT, '
                    'precursor m/z and fragment intensities copied from the target; b ions + dN/z, y ions + dC/z\n')
        o.write(f'target-side precursors kept: {n_tblocks}\n')
        o.write(f'mutated decoy precursors written: {n_dblocks}\n')
        o.write(f'Carafe decoy precursors removed: {n_skipped_decoy_blocks}\n')
        o.write(f'target-side peptides kept: {len(decoy_of)}\n')
        o.write(f'target-side peptides dropped: {len(dropped)}\n')
        for k, v in why.items():
            o.write(f'  {k}: {v}\n')
        o.write(f'FASTA target-side records kept: {n_fa}\n')
        o.write(f'output {PAIR} sha256: {sha256(os.path.join(out, PAIR))}\n')
    print(open(prov).read())


if __name__ == '__main__':
    main()

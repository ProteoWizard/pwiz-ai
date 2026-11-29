#!/usr/bin/env python3
"""
Build-ProteinShuffledEntrapment.py

Derive a PROTEIN-SHUFFLED entrapment variant of an Osprey library in the Carafe
entrapment layout: every entrapment peptide's protein is reassigned at random
among ALL target + entrapment proteins, so about half the entrapment lands on
target proteins. Targets keep their proteins, and every decoy carries its paired
peptide's (possibly moved) protein, as the library's own construction rule does.
Spectra, sequences and target-decoy pairs are unchanged.

Searched next to the unshuffled library, any difference in a result is caused
by protein information alone. The standard design puts every entrapment peptide
on its own entrapment protein, which never becomes "detected", so it cannot see
FDR inflation from protein-aware scoring; the shuffled arm can. See
pwiz_tools/Osprey/docs/protein-shuffled-entrapment.md (the audit design is
Brendan MacLean's, 2026-11-01).

Osprey takes proteins from the pairing manifest in --decoys-in-library mode, so
only the manifest is rewritten. The spectral library, its .blib and the peptide
FASTA are hard-linked (or copied with --copy) into the output directory.

-------------------------------------------------------------------------
Input directory (the Carafe entrapment library drop):

    carafe_spectral_library.tsv        spectral library (linked)
    carafe_spectral_library.tsv.blib   derived library (linked when present)
    osprey_library_db_pairing.tsv      pairing manifest (rewritten)
    osprey_library_db_peptides.fasta   peptide FASTA (linked when present)

Manifest columns: sequence, decoy, proteins, peptide_type, peptide_pair_index.
peptide_type is target, p_target (entrapment), decoy or p_decoy (decoy of an
entrapment peptide). A p_decoy and its p_target share peptide_pair_index.

-------------------------------------------------------------------------
Assignment rule:

    pool   = sorted distinct accessions of every target and p_target row
    each p_target sequence that is not also a target sequence draws ONE
             accession uniformly from pool (numpy default_rng(seed))
    p_decoy proteins = "decoy_" + its pair's new accession

The default seed 20261101 reproduces the SEA-AD audit library
(1,391,232 entrapment peptides over 41,274 accessions; 696,316 on a target
protein).

Outputs in --out-dir: the rewritten osprey_library_db_pairing.tsv, the linked
library files, and assign.tsv (sequence, new_acc, on_target, orig_proteins),
the per-peptide truth an analysis needs to split entrapment hits by where they
landed.

-------------------------------------------------------------------------
Split mode (--in-targets <fraction>):

A SPLIT variant moves only a chosen fraction of the entrapment peptides, and
moves them onto TARGET proteins only; the rest keep their own entrapment
proteins untouched. The subset is rng.choice(n, size=round(fraction * n),
replace=False) over the entrapment peptides in manifest order, and each chosen
peptide then draws ONE accession uniformly from the distinct accessions of the
target rows, with the same rng (numpy default_rng(seed)), so the result is
deterministic. assign.tsv still lists EVERY entrapment peptide: moved ones
carry on_target 1 and their new accession, unmoved ones on_target 0 and
new_acc = their original proteins. p_decoy rows follow their pair as above.
With --in-targets 0.5 on a 1:1 library about half the entrapment is on a
target protein, as in the full shuffle, but the other half is unchanged
rather than redistributed among entrapment proteins.

usage:
    python Build-ProteinShuffledEntrapment.py --library-dir <dir> --out-dir <dir>
        [--seed 20261101] [--copy] [--in-targets <fraction> [--size-weighted] [--own-matched]]

--own-matched (split mode) repacks the unmoved half: instead of staying on their twins, each of
which keeps a random half of its peptides (a half-size proteome), the unmoved peptides are shuffled and
cut into new entrapment proteins whose sizes are drawn from the per-protein peptide counts of the target
proteins WITH the moved peptides, about a third as many proteins. Both halves then sit on proteins of the
same size distribution and differ only in whether the protein is present. Packing uses its own rng
(seed + 1), so the moved half is identical to the library built without it. New accessions are
sp|E<n>_p_target|ENTRAP<n>_p_target.

--size-weighted draws each moved peptide's target accession in proportion to that
accession's target peptides (uniform under-reads protein boosts: on SEA-AD, targets
land on detected proteins 38.7% vs uniformly moved entrapment 31.3%). The SEA-AD
size-weighted split (target+decoy+entrapment-20260817-split-sized) is
--in-targets 0.5 --size-weighted with the default seed, from the r=1.0 drop; the matched-own variant
(target+decoy+entrapment-20260817-split-matched) adds --own-matched.
"""
import argparse
import os
import shutil
import sys

import numpy as np
import pandas as pd

MANIFEST = 'osprey_library_db_pairing.tsv'
LINKED = ('carafe_spectral_library.tsv', 'carafe_spectral_library.tsv.blib',
          'osprey_library_db_peptides.fasta')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[1])
    ap.add_argument('--library-dir', required=True)
    ap.add_argument('--out-dir', required=True)
    ap.add_argument('--seed', type=int, default=20261101)
    ap.add_argument('--copy', action='store_true', help='copy library files instead of hard-linking')
    ap.add_argument('--in-targets', type=float, default=None, metavar='FRACTION',
                    help='split mode: move only this fraction of the entrapment peptides, onto target proteins only')
    ap.add_argument('--size-weighted', action='store_true',
                    help='split mode: draw each target accession in proportion to its target peptides, not uniformly')
    ap.add_argument('--own-matched', action='store_true',
                    help='split mode: repack the unmoved half into proteins sized like the targets with the moved half')
    a = ap.parse_args()
    if a.in_targets is not None and not 0.0 <= a.in_targets <= 1.0:
        sys.exit('--in-targets must be a fraction in [0, 1]')
    if a.size_weighted and a.in_targets is None:
        sys.exit('--size-weighted needs --in-targets')
    if a.own_matched and a.in_targets is None:
        sys.exit('--own-matched needs --in-targets')

    src = os.path.join(a.library_dir, MANIFEST)
    if not os.path.isfile(src):
        sys.exit(f'No pairing manifest: {src}')
    if os.path.abspath(a.out_dir) == os.path.abspath(a.library_dir):
        sys.exit('--out-dir must differ from --library-dir')
    os.makedirs(a.out_dir, exist_ok=True)

    man = pd.read_csv(src, sep='\t', dtype=str, keep_default_na=False)
    pool = sorted(set(man[man.peptide_type.isin(['target', 'p_target'])].proteins.str.split(';').explode()))
    n_target_acc = sum('_p_target' not in x for x in pool)
    print(f'pool {len(pool)} accessions: {n_target_acc} target, {len(pool) - n_target_acc} entrapment')

    target_seqs = set(man.sequence[man.peptide_type == 'target'])
    entrap = man[(man.peptide_type == 'p_target') & ~man.sequence.isin(target_seqs)].drop_duplicates('sequence')
    if entrap.empty:
        sys.exit('No entrapment (p_target) rows in the manifest - nothing to shuffle')
    rng = np.random.default_rng(a.seed)
    if a.in_targets is None:
        draw = rng.integers(0, len(pool), len(entrap))
        assign = dict(zip(entrap.sequence, (pool[i] for i in draw)))
    else:
        target_pool = sorted(set(man[man.peptide_type == 'target'].proteins.str.split(';').explode()))
        n = len(entrap)
        chosen = rng.choice(n, size=round(a.in_targets * n), replace=False)
        if a.size_weighted:
            # Draw a target accession in proportion to its target peptides, as a false target would land
            tp = man[man.peptide_type == 'target'][['sequence', 'proteins']].drop_duplicates('sequence')
            cnt = tp.proteins.str.split(';').explode().value_counts()
            w = np.array([cnt.get(acc, 0) for acc in target_pool], dtype=float)
            w /= w.sum()
            draw = rng.choice(len(target_pool), size=len(chosen), p=w)
            print(f'size-weighted draw: median accession weight {np.median(w):.2e}, max {w.max():.2e}')
        else:
            draw = rng.integers(0, len(target_pool), len(chosen))
        seqs = entrap.sequence.to_numpy()
        assign = dict(zip(seqs[chosen], (target_pool[i] for i in draw)))
        print(f'split mode: --in-targets {a.in_targets}, target accession pool {len(target_pool)}')
        if a.own_matched:
            # Sizes from the target proteins once the moved half is on them
            tp = man[man.peptide_type == 'target'][['sequence', 'proteins']].drop_duplicates('sequence')
            size = tp.proteins.str.split(';').explode().value_counts().to_dict()
            for acc in assign.values():
                size[acc] = size.get(acc, 0) + 1
            sizes = np.array([size[acc] for acc in target_pool if size.get(acc, 0) > 0])
            rng_own = np.random.default_rng(a.seed + 1)
            unmoved = np.setdiff1d(np.arange(n), chosen)
            unmoved = unmoved[rng_own.permutation(len(unmoved))]
            start, k = 0, 0
            while start < len(unmoved):
                k += 1
                take = int(min(rng_own.choice(sizes), len(unmoved) - start))
                acc = f'sp|E{k:05d}_p_target|ENTRAP{k:05d}_p_target'
                for i in unmoved[start:start + take]:
                    assign[seqs[i]] = acc
                start += take
            print(f'own matched: {len(unmoved)} unmoved peptides packed into {k} proteins '
                  f'({k / len(target_pool):.1%} of the target accessions), median size {np.median(sizes):.0f}')

    with open(os.path.join(a.out_dir, 'assign.tsv'), 'w', newline='\n') as f:
        f.write('sequence\tnew_acc\ton_target\torig_proteins\n')
        for seq, prot in zip(entrap.sequence, entrap.proteins):
            acc = assign.get(seq, prot)
            f.write(f'{seq}\t{acc}\t{int("_p_target" not in acc)}\t{prot}\n')
    on_target = sum('_p_target' not in x for x in assign.values())
    if a.own_matched:
        print(f'entrapment peptides total {len(entrap)}, placed on a target protein {on_target}, '
              f'repacked {len(assign) - on_target}')
    if a.own_matched:
        pass
    elif a.in_targets is None:
        print(f'entrapment peptides reassigned {len(assign)}, now on a target protein {on_target}')
    else:
        print(f'entrapment peptides total {len(entrap)}, placed on a target protein {on_target}, unchanged {len(entrap) - len(assign)}')

    out = man.copy()
    is_entrap = out.peptide_type == 'p_target'
    new_acc = out.sequence.map(assign)
    sel = is_entrap & new_acc.notna()
    out.loc[sel, 'proteins'] = new_acc[sel]
    acc_by_pair = dict(zip(out.peptide_pair_index[sel], new_acc[sel]))
    is_pdecoy = out.peptide_type == 'p_decoy'
    decoy_acc = out.peptide_pair_index.map(acc_by_pair)
    seld = is_pdecoy & decoy_acc.notna()
    out.loc[seld, 'proteins'] = 'decoy_' + decoy_acc[seld]
    print(f'manifest rows rewritten: p_target {int(sel.sum())}, p_decoy {int(seld.sum())}')
    out.to_csv(os.path.join(a.out_dir, MANIFEST), sep='\t', index=False, lineterminator='\n')

    for name in LINKED:
        s = os.path.join(a.library_dir, name)
        d = os.path.join(a.out_dir, name)
        if not os.path.isfile(s) or os.path.exists(d):
            continue
        if a.copy:
            shutil.copy2(s, d)
        else:
            os.link(s, d)
    print('done:', a.out_dir)


if __name__ == '__main__':
    main()

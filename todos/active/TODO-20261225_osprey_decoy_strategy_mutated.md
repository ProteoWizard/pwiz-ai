# Osprey: measure three decoy constructions on one search, including DIA-NN/Radiant mutated decoys

## Branch Information
- **Branch**: none (research runs; a code branch only if mutated decoys earn a place in `DecoyGenerator`)
- **Base**: `master`
- **Status**: Active - building arm C's library; runs on MACS2 (idle; UW8 kept for its Radiant work)
- **Created**: 2026-12-25
- **Module**: `osprey`

## Why now

Radiant DIA's precursor q-values run optimistic with no protein evidence: q 1% measures 1.3-1.6% under
every protein-blind grouping, and 1.50-2.02% on each file's own q (82 SEA-AD files, split-sized library;
`TODO-20261215_osprey_protein_boost_fdr_diagnostics.md`, 2026-12-19 entries). Its linear stage already
reads 1.3-1.6% on 5 files, so the excess starts before the neural net. What Radiant shares with DIA-NN,
and with neither of Osprey's two decoy modes, is how it builds decoys: it mutates the 2nd and
penultimate residues of each target and keeps everything else.

Osprey has measured the other two constructions before
(`todos/completed/2026/07/TODO-20260725_osprey_gendecoy_salvage_or_deadend.md`):
- Carafe-predicted library decoys: 0.92% at q 1%, Pass 1, 82 SEA-AD files.
- Generated decoys (reverse, C-term fixed, same-ion intensities, the target's RT and precursor m/z):
  2.12% at q 1% on the same files, after the b/y swap fix (11.81% on Stellar before it).
- The mechanism found then was within-pair correlation. A generated decoy's features correlate with
  its own target's far more than a Carafe decoy's do, on every feature: 1.3-2.4x for the
  peak-shape and intensity features, 19x for `abs_rt_deviation`, which is 0.13 against 0.007.
  Correlated pairs bend the null's shape, so q comes out optimistic while the ranking stays good
  (generated decoys gave 19% more IDs at true 1% FDP).

Those numbers predate four months of scoring changes. In particular they were measured with the
21-feature linear SVM; Osprey now scores with about 70 features and GBDT, and generated decoys have not
been run since. A stronger nonlinear classifier could exploit within-pair correlation more, or less, so
the July gap (0.92% vs 2.12%) cannot be assumed to hold. All three constructions need to be measured
again on the current build.

**Hypothesis, to test:** mutated decoys are the most target-like construction of the three. Each one
keeps its target's RT, its precursor neighbourhood and its whole intensity pattern. Only the fragment
m/z moves, and only on the ions that contain a mutated residue. So by the July mechanism they should
read at least as optimistic as generated decoys, near Radiant's 1.5-1.7%. If they instead come out
calibrated in Osprey, then Radiant's excess comes from its own scoring (per-file training, the LDA
stage), not from its decoys.

## Runs (SEA-AD, 82 files, protein boost off, current master snapshot)

Boost off, so that protein evidence plays no part and the plain combined FDP measures the decoys alone.
Use the standard r = 1.0 library family (the one the July test used). Use one Osprey exe for all three
arms, snapshotted under `_bin`.

| Arm | Library | Runner |
|---|---|---|
| A. Carafe-predicted | `target+decoy+entrapment-20260817` | `Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0 -ProteinBoost off` |
| B. Osprey generated | `target+entrapment-r1.0-20260817-gendecoy` (exists) | `-DecoyMode gendecoy -Ratio 1.0 -ProteinBoost off` |
| C. Mutated (DIA-NN/Radiant) | new variant `target+decoy+entrapment-20260817-mutated`, built as below | `-DecoyMode libdecoy -LibraryDir <variant> -ProteinBoost off` |

- Read each with the usual audit: FDP at q 0.5%, 1% and 2%, Pass 1 and Pass 2, the paired decoy-win
  coin and tilt, IDs at reported q 1%, and IDs at measured FDP 1%.
- Repeat the within-pair feature correlation (July's `pair_correlation.py`, pairing on `entry_id & 0x7FFFFFFF`)
  for all three arms. It is the mechanism check.
- Optional arm D: mutated sequences with Carafe-predicted decoy spectra and RT. This keeps the mutation
  and drops the copying, and would show which of the two carries the effect.
- Each run takes about 2.5 h on MACS2-class hardware. Run on UW8 so the times are clean.
- Later, if useful: TDP-43 163 files for arm C.

## Building arm C's library (offline; no Osprey code change)

Write `ai/scripts/Osprey/Library/Build-MutatedDecoyVariant.py` beside `Build-EntrapmentVariant.py`.
For every library decoy precursor, replace it with a mutated copy of its paired target precursor, for
entrapment pairs (`p_target`/`p_decoy`) as well as real ones:

- Positions: mutate residue index 1 (the 2nd) and index len-2 (the penultimate). If a position carries
  a modification, move to the adjacent unmodified residue, as DIA-NN does.
- Map (DIA-NN 1.7.12 `src/diann.cpp` `generate_decoy`, about line 3590; the same table is in Radiant
  `ChemLib/src/AminoAcids.cpp`):

  | From | To |
  |---|---|
  | G, A, V, F, M, P, W, K, R | L |
  | L, I | V |
  | S, C, Y, H | S, with S itself going to T |
  | T | S |
  | Q | N |
  | N | Q |
  | E | D |
  | D | E |

  Check the S/C/Y/H row against the source before building: a residue may not map to itself.
- Masses: ΔN = mass(new residue at index 1) - mass(old); ΔC = the same at len-2.
  - b_k contains index 1 when k >= 2, so it shifts by ΔN/z.
  - y_k contains index len-2 when k >= 2, so it shifts by ΔC/z.
  - b1 and y1 do not move.
  - The precursor m/z shifts by (ΔN + ΔC)/z.
- Copy the target's RT and relative intensities unchanged; that copying is the construction under test.
- Pairing manifest: decoy rows take the mutated sequence. Keep the `decoy_` accession prefix, because the
  library marks decoys only by that prefix (its `Decoy` column is 0 on every row).
- Drop any pair whose mutated sequence equals a target or entrapment sequence. Radiant logged about
  4,400 such collisions on the split-sized library. Write the count to `PROVENANCE.txt`.
- Re-use the existing target and entrapment rows by hard link where the format allows. Write a new
  pairing manifest and FASTA, and do not copy the `.blib`, so Osprey rebuilds it.
- Licence: DIA-NN 1.7.12 source is CC BY 4.0, so implement from the description and credit it in the
  script header. Do not copy Radiant code (Commons Clause with a grant-back clause).

## Done when
- Arms A-C (and D if run) are tabulated in the protein-boost diagnostics TODO and here, with the
  correlation table.
- A decision is recorded: whether a `mutate` mode in `DecoyGenerator.cs` is worth a branch.
- The answer goes to the deck's other-tools section: whether Radiant's optimism is explained by its
  decoys.

## Progress Log

### 2026-12-25 - Arm C library builder written and checked; arms queued on MACS2

`ai/scripts/Osprey/Library/Build-MutatedDecoyVariant.py` builds `target+decoy+entrapment-20260817-mutated` from the
canonical library (streamed, no Carafe). Checked against DIA-NN 1.7.12 `src/diann.cpp` (`AAs` / `MutateAAto` at
line 1369, `generate_decoy` at 3590). Two points where the source differs from the plan above, followed as DIA-NN
does it:
- **The precursor m/z is not changed.** `decoy = target` and only fragment m/z move, so a DIA-NN decoy sits at its
  target's precursor m/z (and RT), not at (dN + dC)/z away.
- **Every b ion shifts by dN/z and every y ion by dC/z, b1 and y1 included.** So a DIA-NN decoy's fragments are not
  the fragments of any one peptide: a long ion holding both mutated residues gets one shift. On a 400k-row library
  slice, 155,346 decoy fragments match the mutated sequence's theoretical m/z (< 5 ppm) and all 41,642 others are
  exactly the ions this rule predicts (script check, `ai/.tmp/sessions/20261121-tdp43/mutated-test`). Target
  fragments all match theory.
- The S/C/Y/H row resolves as S -> T and C, Y, H -> S; no residue maps to itself.
- Mutated positions skip modified residues as DIA-NN does (only C[UniMod:4] occurs; fixed, so every modform of a
  peptide gives the same decoy sequence, which the builder asserts).
- The manifest is keyed by sequence, so a target-side peptide whose mutated sequence equals a target-side sequence
  or another pair's decoy is dropped with its targets (no target left without a competitor). Counts go to
  `PROVENANCE.txt`; the slice dropped 1.7% (poly-A-rich start of an alphabetical library).

Runs (chain `ai/.tmp/sessions/20261121-tdp43/Start-DecoyArms.ps1`, log `chain-decoy-arms.log` beside it): SEA-AD 82
files, `--protein-boost off`, master a030342683 snapshot `_bin/master-a030342683`, model diagnostics on (pass-1 FDP),
scores parquet kept for the pair correlation. Run on MACS2 (idle) rather than UW8, which keeps its Radiant work; FDP
does not depend on the machine.

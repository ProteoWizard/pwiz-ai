# Osprey: measure three decoy constructions on one search, including DIA-NN/Radiant mutated decoys

## Branch Information
- **Branch**: none (research runs; a code branch only if mutated decoys earn a place in `DecoyGenerator`)
- **Base**: `master`
- **Status**: Completed - copying the target's spectrum and RT adds a flat optimism; the sequence edit decides the tail; predicted swaps equal predicted reversals; a `swap` mode in `DecoyGenerator` is the recommended follow-up, no `mutate` mode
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

### 2026-12-25 - Arms A-C read: mutated decoys are the most optimistic and rank worst

All three arms finished (A 08:34, B 12:40, C 16:46, exit 0). Run folders
`D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-{libdecoy,gendecoy}-r1.0-defaultdecoyarm-{carafe,generated,mutated}-off-a030342683`.
Combined FDP 2E/(T+E) (r = 1) on `fdrbench.pass{1,2}.tsv` at Osprey's experiment-level q, pass 2 (pass 1 within 0.01%):

| Arm | q 0.5% | q 1% | q 2% | precursors at q 1% | precursors at FDP 1% |
|---|---|---|---|---|---|
| A Carafe-predicted | 0.36% | **0.83%** | 1.87% | 86,254 | **87,235** |
| B Osprey generated | 1.34% | **2.34%** | 4.23% | 93,621 | 84,947 |
| C mutated (DIA-NN 1.7.12) | 2.23% | **3.57%** | 5.90% | 95,358 | 79,521 |

- The hypothesis holds: the most target-like construction is the most optimistic, and here (unlike July) the copied
  constructions also rank worse - C keeps 8.8% fewer than A at measured FDP 1%, B 2.6% fewer. GBDT with ~70
  features did not close B's July gap (2.12% then, 2.34% now).
- **Per file the mutated arm matches Radiant.** At each file's own pass-1 q 1% (9 files, every 10th):
  A 0.72% median (0.60-0.90%), B 1.83% (1.71-1.94%), C **1.99% (1.65-6.67%)**; Radiant reads 1.96% median
  (1.56-6.04%) per file on the same cohort (`TODO-20261215_osprey_protein_boost_fdr_diagnostics.md`). So Osprey with
  Radiant's decoy construction reproduces Radiant's calibration almost exactly: Radiant's optimism is explained by
  its decoys, not its scoring. The experiment-level 3.57% is larger because a best-of-82-runs score sits deeper in
  the tail, where the decoy deficit grows (below).
- DIA-NN 2.7 on the same entrapment design reads 0.6-0.75% at its q 1% on 1-3 files
  (`TODO-20261030_osprey_scoring_library.md`), so DIA-NN 2.7 is not using this construction as built here.

Mechanism (one file, A01_005, pass-1 features and scores; scripts and logs in `ai/.tmp/sessions/20261121-tdp43/`,
`decoyarm_*.py` / `decoyarm-*.log`):
- **Nothing in the bulk gives the decoys away.** Feature by feature, entrapment peptides vs the decoys of entrapment
  peptides: AUC 0.47-0.54 on all 70 features and the score in every arm (`decoyarm-feature-auc.tsv`). An adversarial
  GBDT on all features reaches AUC 0.538 / 0.558 / 0.559 (A / B / C), and 0.537 / 0.536 / 0.529 on library and
  context features alone (`decoyarm-adversary.log`): the copied arms carry only ~0.02-0.03 AUC of data-feature
  signature beyond what A has.
- **The deficit is in the tail and grows with depth.** Entrapment / decoys-of-entrapment above the decoy score
  quantile (`out.1st-pass.model-diagnostics.json`, all 82 files): top 1% A 0.93, B 1.58, C 1.80; top 0.1% A 0.85,
  B 1.87, C 2.69. The model-diagnostics win fraction (decoy beats its own entrapment partner) is 0.50 in every
  score bin for A, and falls to 0.30 (B) and 0.08-0.13 (C) at the top.
- **Not an anagram artefact of the shuffled entrapment.** Splitting by whether the entrapment's parent target (same
  `peptide_pair_index`) is detected in the file: 94% of entrapment has an undetected parent, and the excess is there
  (top 0.1%: A 0.98, B 1.73, C 1.62; `decoyarm-parent.log`). Parent-detected, same-apex pairs are under 1% and
  do not carry it.
- Working hypothesis (not yet tested): chance high scores come largely from candidates whose fragment ladder
  partly coincides with a real co-eluting peptide. A decoy whose every b and y ion is shifted (C) almost never
  does; a reversed sequence with its own predicted spectrum (A) does as often as entrapment does.

Arm D queued (`Start-DecoyArmSwap.ps1`, same log): `Build-MutatedDecoyVariant.py --swap`, which exchanges the 2nd
and penultimate residues instead of mutating them (composition and precursor m/z kept; only the ions holding one
of the two move; mutation fallback when the residues are equal), RT and intensities still copied. If it reads near
A, sequence construction (ion-ladder overlap) is the lever and copying is not; if near B, copying is. Swap shifts
checked against recomputed fragment masses on 173,825 rows, 0 mismatches.

### 2026-12-25 - Arm D read: swapping the 2nd and penultimate residues removes most of the tail deficit

Arm D finished 23:41 (exit 0, 3 h 59 min). Run folder
`D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultdecoyarm-swap-off-a030342683`.
Library build: 2,072,783 target-side peptides swapped, 189,633 mutated where a swap was not possible, 692 dropped
(`PROVENANCE.txt` in `target+decoy+entrapment-20260817-swap`). Same readout as A-C (pass 2; pass 1 within 0.01%,
`ai/.tmp/sessions/20261121-tdp43/arm-fdp-abcd.log`):

| Arm | q 0.5% | q 1% | q 2% | precursors at q 1% | precursors at FDP 1% |
|---|---|---|---|---|---|
| A Carafe-predicted | 0.36% | **0.83%** | 1.87% | 86,254 | **87,235** |
| B Osprey generated (reversed) | 1.34% | 2.34% | 4.23% | 93,621 | 84,947 |
| C mutated | 2.23% | 3.57% | 5.90% | 95,358 | 79,521 |
| D swapped | 0.69% | **1.36%** | 2.80% | 89,858 | **86,848** |

- Per file at run q 1% (9 files, `decoyarm-perfile-abcd.log`): D median 1.11% (1.04-1.26%), against A 0.72%,
  B 1.83%, C 1.99%. The bad-file outliers of C (6.67%) are gone.
- At measured FDP 1% D keeps 0.4% fewer precursors than A, and 2.2% more than B and 9.2% more than C.
- Tail ratio entrapment / decoys-of-entrapment (`decoyarm-diag-abcd.log`, all 82 files): D top 1% 1.26, top 0.1%
  1.32 (A 0.93 / 0.85, B 1.58 / 1.87, C 1.80 / 2.69). The deficit no longer grows with depth.
- Win fraction (decoy beats its own entrapment partner) by score bin: D 0.45-0.47 flat, with no collapse at the
  top (C fell to 0.08, B to 0.30). A is 0.50 throughout.

Reading against the arm D rule: the result splits the deficit into two parts.
- **The tail collapse is sequence construction.** Same copied RT and intensities as C, a different sequence edit,
  and the top-score collapse disappears. Supports the ion-ladder hypothesis: a swap leaves the b and y ions outside
  the two positions in place, so the decoy coincides with co-eluting signal about as often as entrapment does.
- **A flat bulk offset remains in every copied arm** (win fraction 0.44-0.47 in B, C and D vs 0.50 in A,
  experiment-level 1.36% vs 0.83% at q 1%). Hypothesis, not yet tested: it comes from copying the target's RT and
  intensities, which A does not do. The test is an arm E: swapped sequences with Carafe-predicted spectra and RT.

Decision for `DecoyGenerator.cs`: a `swap` mode is worth a branch as the best option without prediction (better
than the current reversal on both calibration and yield), but it is still optimistic at q 1%, so predicted decoys
stay the calibrated choice. Arm E decides whether a swap with predicted spectra beats predicted reversals.

### 2026-12-26 - Arm E-rev read: a new prediction basis keeps A's calibration and adds 5% detections

Arm E re-predicts every precursor in one basis so that only the decoy sequences differ between its two runs. The
canonical library's fine-tuned Carafe models are not on MACS2, so a model was fine-tuned on SEA-AD A01_005 with
Osprey's own chain (`--fasta --training-input`, PredictTrainingLibrary through TrainModel, 67 min on the CPU) and
`--task PredictLibrary` predicted 9,263,526 precursors (51 min, CPU, 72 threads; 934 not predicted and left out).
E-rev = canonical targets, entrapment and reversed decoys; E-swap = the same target side with arm D's swapped
decoys. Scripts and logs: `ai/.tmp/sessions/20261121-tdp43/arm-e/` (`Start-ArmE-Tune.ps1`, `arm_e_precursors.py`,
`arm_e_assemble.py`, `Start-ArmE-Runs.ps1`, `chain-arm-e.log`). E-rev ran 06:03-09:53 (3h50m); E-swap is running.

| Arm (pass 2, 82 files) | FDP at q 0.5% | q 1% | q 2% | Precursors at q 1% | Precursors at FDP 1% |
|---|---|---|---|---|---|
| A Carafe-predicted, canonical models | 0.36% | 0.83% | 1.87% | 86,254 | 87,235 |
| E-rev, Carafe-predicted, SEA-AD fine-tuned model | 0.38% | **0.85%** | 1.88% | 90,324 | **91,656** |

- Calibration is unchanged by the basis: tail ratio top 1% 0.96, top 0.1% 0.83 (A 0.93 / 0.85); win fraction 0.50
  in every bin, as in A (`decoyarm-diag-abcde.log`). Per file at run q 1%: median 0.80% (0.64-0.86%) against A 0.72%
  (`decoyarm-perfile-abcde.log`; that script now reads all 9 kept files of the trimmed arms).
- Detections are not: +5.1% at measured FDP 1% (91,656 vs 87,235). A model fine-tuned on a file of the same
  dataset predicts SEA-AD better than the canonical library's models. Side finding for library generation, not for
  decoys; it means E-swap is compared with E-rev, never with A or D.

### 2026-12-26 - Arm E-swap read, and the decision: copying spectra causes the offset; predicted swaps equal predicted reversals

E-swap (arm D's swapped decoy sequences, predicted by the same SEA-AD-tuned model as E-rev) ran 09:53-14:18 (exit 0,
4h25m). Run folders `D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultdecoyarm-armErev-off-a030342683`
and `...-armEswap-off-a030342683`. Readouts in `ai/.tmp/sessions/20261121-tdp43/` (`arm-fdp-abcdef.log`,
`decoyarm-diag-abcdef.log`, `decoyarm-perfile-abcdef.log`; pass 1 within 0.01% of pass 2):

| Arm (pass 2, 82 files) | FDP at q 0.5% | q 1% | q 2% | Precursors at q 1% | Precursors at FDP 1% |
|---|---|---|---|---|---|
| D swapped, copied RT and intensities | 0.69% | 1.36% | 2.80% | 89,858 | 86,848 |
| E-rev, predicted reversed decoys | 0.38% | 0.85% | 1.88% | 90,324 | 91,656 |
| E-swap, predicted swapped decoys | 0.40% | **0.86%** | 1.96% | 91,211 | **92,021** |

- **The flat offset in the copied arms is the copying.** The same swapped sequences go from 1.36% (D) to 0.86%
  (E-swap) at q 1% when their spectra and RT are predicted instead of copied from the target; the win fraction goes
  from 0.45-0.47 to 0.49-0.51 in every bin with more than 1,000 pairs. E-rev vs A showed the prediction basis does
  not move calibration, so the change is the copying, not the basis. This confirms the hypothesis in the arm D entry.
- **Predicted swaps and predicted reversals are equivalent.** E-swap vs E-rev: +0.4% precursors at measured FDP 1%
  (92,021 vs 91,656), FDP at q 1% 0.86% vs 0.85%, per file at run q 1% median 0.82% (0.66-0.92%) vs 0.80%
  (0.64-0.86%). Tail ratio entrapment / decoys-of-entrapment: top 1% 0.97 vs 0.96, top 0.1% 0.94 vs 0.83; both are
  conservative at the extreme tail, as A is. The top two score bins (under 400 pairs) rise to 0.55-0.67 in all three
  predicted arms (A, E-rev, E-swap) alike.
- Putting the arms together, decoy calibration has two independent parts: the **sequence edit** decides the extreme
  tail (mutation collapses it, reversal with copied spectra weakens it, a swap keeps it), and **copying the target's
  spectrum and RT** adds a flat optimism of about 0.5 points at q 1% whatever the edit.

Decision:
- **Predicted decoys stay the calibrated choice.** Reversal or swap makes no material difference once predicted;
  no change to how Carafe or CarafeSharp builds library decoys is warranted.
- **`DecoyGenerator.cs`: a `swap` mode is worth a branch** as the replacement for reversal when the library has no
  decoys. Against the current reversal (arm B) it cuts FDP at q 1% from 2.34% to 1.36% and gives 2.2% more precursors
  at measured FDP 1%. It remains optimistic (about 1.4% at q 1%) because the spectra are copied; that residual needs
  prediction, which generated decoys by definition lack. Not started here; it needs its own issue and a branch with
  the regression legs (`StellarGenDecoyEntrap` is the leg that guards `DecoyGenerator` against true FDP).
- **No `mutate` mode.** Mutated decoys (arm C) are the worst on every measure: 3.57% at q 1% and 9.2% fewer
  precursors than A at measured FDP 1%.
- **For the deck's other-tools section:** Radiant's precursor optimism is explained by its decoy construction
  (Osprey with Radiant's mutated decoys reads 1.99% median per file against Radiant's 1.96%, arms A-C entry), and the
  mechanism is the mutation's shift of every b and y ion plus copied spectra.
- Side finding moved to its own TODO: the SEA-AD-tuned model adds about 5% detections at unchanged calibration
  (`TODO-20261226_osprey_cohort_tuned_library.md`).

Intermediates of E-rev and E-swap trimmed to every 10th file's `scores.parquet` (as arms A-D), keeping the blib,
fdrbench tables, calibration json and the experiment-level outputs; D: back to 1.3 TB free.

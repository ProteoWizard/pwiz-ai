# Osprey: diagnostics a user needs to check FDR under protein boosting

## Branch Information
- **Branch**: none at present. Scope 1 and 2 shipped on `Skyline/work/20261215_osprey_model_tab_per_run`
  with the Model tab fix (`TODO-20261215_osprey_model_tab_per_run.md`), merged as a3a3da21c9
  ([#5162](https://github.com/ProteoWizard/pwiz/pull/5162), 2026-12-18)
- **Base**: `master`
- **Status**: In progress - scope 1 and 2 merged; scope 3-7 not started and need a new branch
- **Module**: `osprey`
- **GitHub Issue**: (pending)

## Goal

A user who searches with a protein boost (Osprey's `protein-best` default, a `bonus` weight,
or another tool's equivalent) should be able to check the boost's FDR calibration from
Osprey's own outputs. Today they can't. The protocol worked out in the protein-boost
analysis is run from about 40 session scripts in
`ai/.tmp/sessions/20261121-tdp43` (the paths below are relative to that folder). That
protocol needs a split entrapment library, a per-half estimate with each half blind to the
other, a coverage-weighted estimate, false proteins against false peptides, and the cost of
protein q. This TODO moves the parts a user needs into the library build and
`--model-diagnostics`. Everything else stays as research scripts.

The analyses and their numbers are in the protein-boost presentation deck. This TODO
records only what the code has to do.

## What exists on master (5d9eedd4c6)

- **Library build:**
  - `--entrapment [r]` builds entrapment on proteins of its own, with the FDRBench pairing
    manifest.
  - `--entrapment-in-targets r` adds entrapment placed on real target proteins.
  - **Gap:** each in-target peptide gets a host protein drawn uniformly over the library's
    proteins (`EntrapmentFastaBuilder.AssignEntrapmentProteins`). That is the
    "random-protein" placement, not size or absence placement.
- **`--model-diagnostics`:**
  - The FDP view (`ModelDiagnosticsData.FdpView`) already splits accepted entrapment into
    on-target-protein and own-protein counts (`EntrapmentPlacement`, `HasPlacementSplit`).
  - **Gap:** each half's `Combined*` is `(1 + 1/r_half)·n_half / (n_t + n_half)`. That leaves
    the other half out of the list. On random subsets of one boost-off search this estimator
    reads 0.46–0.63% against 0.83% for the whole set: it is biased low, and the bias depends
    on the half's size.
- **Protein entrapment view:** this counts entrapment-only protein groups. By design it
  ignores entrapment placed on target proteins.
- **`--fdrbench`:** writes the input FDRBench reads. FDRBench itself knows nothing of
  halves or weighting.

## Scope

### 1. Per-half FDP blind to the other half (estimator B)
- [x] Replace the per-half `Combined*` in `FdpView` with estimator B:
  `E_s (1 + (N_T + N_E − n_s) / n_s) / (T + E)`, where `n_s` is the half's library
  entrapment count and `N_T` / `N_E` are the library's target and entrapment counts.
  The other half stays in the list and in the unknown pool.
- [x] Unit test (`ModelDiagnosticsDataTest.TestFdpViewHalfEstimators`): every k-th entrapment
  precursor as the half, averaged over the k offsets, equals the whole set's estimate exactly,
  at fractions 0.1, 0.2 and 0.5.
  - Reference: `random_subset_fdp.py`, `halves_fdp.py` (not on BRENDANX-UW25; written from
    the formula).
- [x] Report card: the own-half value (the lower reading, what a standard library sees) and
  the shared-half value (the upper reading), side by side at q 1%.
  - The note flags the shared half when it is over 1%. Series are named by label.
  - In ratio form the estimator is `n_half (1 + r) / r_half / (T + E)`.

### 2. Coverage-weighted estimate
- [x] A shared-half hit on protein P counts `(1 − d_P/n_P)/r` false targets instead of `1/r`.
  - **As written, to be confirmed against `reweight_fdp.py`:** `r` is the shared half's own
    ratio; `E` is all accepted entrapment (both halves, counted as observed); `n_P` and `d_P`
    are counted in **precursors**, not peptides, because the FDP view is per precursor and the
    entrapment hits are precursors; `d_P` is taken at q 1% on the view's own q axis (run or
    experiment); a precursor listing several proteins is held by the first accession.
  - `d_P`: P's real target peptides the same run reports at q 1%.
  - `n_P`: P's library target peptides.
  - Weighted FDP = `(E + Σ_hits (1 − d_P/n_P)/r) / (T + E)`.
  - All inputs come from the one run, so it needs no second search.
- [x] Show it beside the plain shared-half value as the best estimate, with a note that
  `d_P` undercounts present peptides, so the correction is if anything too small.
- [x] Unit tests: a two-protein fixture in `TestFdpViewHalfEstimators`, and on the subset
  split library in `SubsetPipelineTest.AssertPlacementSplit`.
- [ ] Compare with `reweight_fdp.py` / `scale_weighted.py` on one run (scripts are on the
  machine the analysis was done on).
- The weighted value is in the diagnostics JSON (`fdpViews[].coverageWeighted`, with
  `coverageWeightOnTargetProteins`), so external pipelines can read it without the HTML.

### 3. Entrapment placement in the library build
- [ ] A placement mode for in-target entrapment:
  - `uniform`: today's behaviour, kept as the random-protein control.
  - `size`: hosts drawn in proportion to `n_P`. This is the deck's shared half.
  - `absence`: hosts drawn in proportion to `A_P = n_P − d_P`, given a present set from a
    prior search.
- [ ] Decide whether `absence` belongs in the product, or only in
  `scripts/Osprey/Library/Build-EntrapmentVariant.py`.
  - Argument for the product: it is the direct test of the weighted estimate.
  - Argument against: it needs a prior search's results as input.
  - Reference: `build_absent_placed.py`.
- [ ] Own-half proteins at real protein sizes (the deck's "matched" construction), not one
  entrapment protein per target.
  - The reduced and matched constructions agree within 0.07 points for every arm except
    compact, so this is about plausibility, not accuracy. Low priority.

### 4. Controls that size the boost
- [ ] Build options for the two protein-blind libraries: single-peptide proteins, and random
  protein groups (real group sizes, shuffled accessions).
  - A boost's gain is read against these; random groups should gain nothing.
  - `scripts/Osprey/Library/Build-PerPeptideProteins.py` and `Build-ShuffledProteins.py`
    exist; decide whether they stay scripts.
- [ ] Diagnostics need not compare two searches. Instead, document the procedure:
  - run with the boost off, or on a control library;
  - compare peptides kept at shared-half FDP 1%.

### 5. Where the errors land
- [ ] False proteins: entrapment-only protein groups with a precursor at q 1%, with and
  without the tool's protein q.
- [ ] False peptides: entrapment precursors on real proteins at q 1%, with and without
  protein q.
- [ ] One-peptide real proteins kept, with and without protein q (the cost of protein q).
  - References: `false_proteins_protq.py`, `protq_single.py`.
- [ ] Response curve: real targets and on-target entrapment reported, binned by the protein's
  other reported peptides (0, 1, 2–3, 4–7, 8+).
  - Read either against a control library, or within one run against the boost-off
    expectation.
  - Undecided whether this belongs in the report or stays a research plot.
  - Reference: `boost_response_protq.py`.

### 6. Other tools
- [ ] Put each tool below through the same regimen: one search on the split-sized library, then
  the reading with real protein evidence (split, standard) and with it removed (random protein
  assignment, one protein per peptide), plus a perfviz record of the run.
  - Order per tool: the 82 SEA-AD files first (first visibility, and proof the tool runs), then
    the 163 TDP-43 files (validation), then possibly the 446 CHS files as a third datapoint.
  - Done: Osprey, DIA-NN 2.7.0, Radiant DIA 3.0.0 + Fulcrum (SEA-AD and TDP-43; recipe in
    `ai/scripts/Osprey/Radiant/README.md`). Radiant on CHS is a candidate third datapoint, and a
    Radiant rerun on UW25 is planned for a performance comparison on one machine.
  - Candidates, none installed or tried yet, in suggested order. Licence, input formats and
    protein handling are from memory and must be checked against each tool's current documentation
    before a run:
    1. alphaDIA (Mann lab, open source): library search on Thermo raw, neural-net scoring,
       protein-group FDR.
    2. EncyclopeDIA (Searle lab, open source): library search on mzML, Percolator, peptide then
       protein FDR. SEA-AD mzML is already local.
    3. FragPipe, MSFragger-DIA with DIA-NN quantification (free for academic use): a database
       search, so entrapment enters through the FASTA; ProteinProphet protein step.
    4. MaxDIA in MaxQuant (free): library search with its own protein-group FDR.
    5. Spectronaut (Biognosys, commercial): the most used commercial tool; needs a licence.
    6. CHIMERYS (MSAID, commercial) and PEAKS (commercial): only if a licence is available.
    7. OpenSWATH with PyProphet (open source): explicit peptide and protein contexts, a useful
       reference for a tool with a separate protein step and no boost.
  - For each, record which of the two patterns it shows: protein information raising precursor
    acceptance (Osprey, DIA-NN), or optimistic precursor q-values brought back by a protein q
    filter (Radiant).
- [ ] The estimators in 1, 2 and 5 need only a library, its pairing manifest and a tool's
  reported q.
  - Package them as a standalone reader, either a `--task` over a tool's report or a
    script, so any DIA tool's output can be checked the same way.
  - Alternatively, propose them for FDRBench.
- [ ] Per-tool settings sheet for each external tool measured: version, edition and every
  option.
  - DIA-NN has a command-line flag that turns protein boosting off, described as critical
    for classical entrapment studies: `--no-refine-q` ("do not use protein information when
    calculating precursor q-values", DIA-NN README; refine-q added in 2.3.0). On the standard
    SEA-AD library it changed nothing (2.6.1 and 2.7: identical counts); untested on the split
    library. The sheet must record whether it was set.
- [ ] The 82-file SEA-AD pair is the worked example of why the standard design fails with
  protein boosting on: the same search reads 0.08% on the standard library (41 hits, all on
  entrapment proteins a boost cannot reach) and 0.81% coverage-weighted on the split library
  (301 hits on target proteins, 11 on own). The standard method (Wen et al., Nat. Methods
  2025) under-reads by about ten times here.

### 7. Documentation
- [ ] `pwiz_tools/Osprey/docs/protein-shuffled-entrapment.md`: add the placement modes, both
  estimators and the weighted estimate, with the derivations from the deck's method and
  weighting slides.
- [ ] `fractional-entrapment.md`: say why the per-half estimator must keep the other half in
  the list.

## Not in scope
- Changing the boost itself, or which boost is the default.
- Shuffled versus foreign-species entrapment; that is covered in `fractional-entrapment.md`.

## Open questions
- Which estimator is primary in the report: shared-half plain, weighted, or both?
  - This is also one of the questions the presentation asks the audience.
- Should a library build with entrapment default to a split (own plus in-target)?
  - Splitting would let every user see a boost's shared half without a special build.

## Runs for the diagnostics review (2026-12-15)

Two full 82-file SEA-AD runs, one after the other, started 2026-12-15 16:59 on snapshot
`D:\test\osprey-runs\_bin\modeltab3` (master 5d9eedd4c6 plus the Model tab work, before the
estimator change), script `ai/.tmp/sessions/20261129-tdp43-uw8/run-seaad-diag.ps1`:

- Standard library (`target+decoy+entrapment-20260817`):
  `D:\test\osprey-runs\sea-ad\runs\mdiag\seaad-82files-libdecoy-r1.0-default-mdiag-std`
- Split library (`target+decoy+entrapment-20260817-split-sized-master`):
  `D:\test\osprey-runs\sea-ad\runs\mdiag\seaad-82files-libdecoy-r1.0-default-mdiag-split`

The split run's report will carry the old per-half estimator; its diagnostics are to be
written again with the new build once it finishes (`-Task ModelDiagnostics -LinkFrom`).
**Two-file check of the new estimators** (snapshot `_bin\pboost1`, split library, 8 threads, 23.6 min):
`...\mdiag\seaad-2files-libdecoy-r1.0-default-pboost1-splitm`, card rendered to
`ai/.tmp/sessions/20261129-tdp43-uw8/fdr-split2-exp.png`, numbers from `split-read.py` beside it.
Library: 771,279 of 1,543,715 entrapment peptides on a target protein (r 0.499 and 0.500).

| At q 1% | targets | entrapment (on target / own) | combined | own half | target half | weighted | mean weight |
|---|---|---|---|---|---|---|---|
| Pass 1 experiment-wide | 74,020 | 225 / 9 | 0.63% | 0.05% | 1.21% | 0.84% | 0.87 |
| Pass 1 per-run | 76,728 | 344 / 26 | 0.96% | 0.13% | 1.79% | 1.25% | 0.86 |
| Pass 2 experiment-wide | 73,980 | 225 / 9 | 0.63% | 0.05% | 1.21% | 0.84% | 0.87 |
| Pass 2 per-run | 76,206 | 316 / 23 | 0.89% | 0.12% | 1.65% | 1.16% | 0.86 |

**A stale derived library misreads a split library without any message.** The first attempt
(`...-pboost1-split`) used `lib\target+decoy+entrapment-20260817-split-sized`, whose
`carafe_spectral_library.tsv.blib` (2026-11-08) flags 1,544,873 `DecoyPairs` rows as entrapment
where `...-split-sized-master` (2026-11-09) flags 3,087,492. The in-target half was read as
targets: exit 0, entrapment ratio 0.33, no placement split. Use `-split-sized-master`. Whether
Osprey should detect a `.blib` that disagrees with its manifest is undecided.

## Progress Log

### 2026-12-15 - Drafted
Draft from the protein-boost analysis, before the absence-placed TDP-43 result (expected
the same day). Master was surveyed at 5d9eedd4c6. Session scripts:
`ai/.tmp/sessions/20261121-tdp43`.

### 2026-12-15 - Scope 1 and 2 written
Moved from backlog. Per-half estimator B and the coverage-weighted estimate are in
`ModelDiagnosticsData.BuildFdpView`; host proteins are recorded by
`ModelDiagnosticsReport.RecordHostProteins` only for a library with entrapment on target
proteins; the placement card shows lower reading, upper reading and weighted estimate.
Gate: 679/679 tests, inspection clean. Not yet seen on real split data at scale.

### 2026-12-15 - Absence placement on TDP-43 (163 runs)
The test compared two shared-only libraries at entrapment ratio 0.2: one with entrapment
placed by protein size, and one with the same entrapment placed in proportion to absent
peptides. The figures are plain FDP at q 1%, size-placed → absence-placed:
- protein-best: 1.52% → 1.07% (177 → 124 entrapment hits; real targets 69,509 vs 69,332).
- bonus 6: 0.88% → 0.94% (98 → 105 hits).
- Boost off ignores protein labels, so it was not re-run.

The finding matches SEA-AD (82 runs: protein-best 1.28% → 0.89%, bonus 6 1.08% → 0.89%):
- Placement accounts for most of protein-best's excess. 1.07% is within counting noise
  of 1% (124 hits, about ±0.1 points).
- It falls below the split library's weighted estimate for TDP-43 (1.13%), as it did on
  SEA-AD, so the weighted estimate is if anything conservative.

This supports item 2 (the weighted estimate) and the size and absence modes in item 3.

Master 5d9eedd4c6 was checked against the measuring build on SEA-AD protein-best and
bonus 6 runs, and its FDRBench output was byte-identical.

Log: `ai/.tmp/sessions/20261121-tdp43/chain-shared-seeds.log`.

### 2026-12-16 - Both 82-file SEA-AD diagnostics runs

Both runs under `D:\test\osprey-runs\sea-ad\runs\mdiag\`, 30 threads, exit 0, about 6 h each
(`ai/.tmp/sessions/20261129-tdp43-uw8/seaad-diag.out`).

Standard library (`seaad-82files-libdecoy-r1.0-default-mdiag-std`), at q 1%:

| View | Targets | Entrapment | Combined | Paired |
|---|---|---|---|---|
| Pass 1 experiment-wide | 102,494 | 41 | 0.08% | 0.08% |
| Pass 1 per-run | 143,856 | 2,533 | 3.46% | 3.19% |
| Pass 2 experiment-wide | 102,426 | 41 | 0.08% | 0.08% |
| Pass 2 per-run | 141,049 | 2,159 | 3.02% | 2.79% |

Split library (`-split-sized-master`), from `seaad-82files-libdecoy-r1.0-default-mdiag-split-pboost1-fdr`
(the `-mdiag-split` search linked, first-pass FDR onward repeated with the estimator build,
snapshot `_bin\pboost1`, 1 h 10 min; counts match the original run exactly), at q 1%:

| View | Targets | Entrapment on target / own proteins | Combined | Own half | Target half | Weighted | Mean weight |
|---|---|---|---|---|---|---|---|
| Pass 1 experiment-wide | 97,351 | 301 / 11 | 0.64% | 0.05% | 1.23% | 0.81% | 0.80 |
| Pass 1 per-run | 133,926 | 7,164 / 616 | 10.98% | 1.74% | 20.24% | 13.29% | 0.77 |
| Pass 2 experiment-wide | 97,309 | 300 / 11 | 0.64% | 0.05% | 1.23% | 0.81% | 0.80 |
| Pass 2 per-run | 131,866 | 6,451 / 541 | 10.07% | 1.56% | 18.60% | 12.21% | 0.77 |

- Model tab: 82 per-run models, none on the single-feature fallback, summary view rendered
  and read. FDR calibration and the placement card rendered and read for the first pass
  at experiment-wide scope (`ai/.tmp/sessions/20261129-tdp43-uw8/fdr82-*.png`, `model82-std-all.png`).
- `--task ModelDiagnostics` re-renders the HTML from the per-pass JSON files and does not
  recompute the FDP views, so a new estimator needs the FDR stages repeated. Its log line
  names the linked source run's folder, though it wrote into the new one.
- The 82-file weighted estimate (0.81%) is close to the two-file one (0.84%).
- Reading of the per-run rows: per-run q-values are not expected to add up to an
  experiment-wide FDR. False detections are random and accumulate with each added run
  while true detections repeat, so the union's FDP rises with run count; experiment-wide
  q exists to control that. The run-level views are kept to check this expectation, and
  these numbers hold it: per-run 3.0-3.5% (standard) and 10-13% (split) against
  experiment-wide 0.08% and 0.64-0.81%.

### 2026-12-17 - Boost-off control, 82-file SEA-AD, both libraries

`--protein-boost off` on the estimator build (snapshot `_bin\pboost1`), runs
`seaad-82files-libdecoy-r1.0-default-mdiag-split-boostoff` and `...-mdiag-std-boostoff` under
`D:\test\osprey-runs\sea-ad\runs\mdiag\` (`ai/.tmp/sessions/20261129-tdp43-uw8/seaad-boostoff.out`).
At q 1%, experiment-wide, first pass:

| Run | Targets | Entrapment on target / own proteins | Combined | Own half | Target half | Weighted |
|---|---|---|---|---|---|---|
| Split, boost off | 86,223 | 173 / 187 | 0.83% | 0.86% | 0.80% | 0.80% |
| Standard, boost off | 86,223 | 360 (all own) | 0.83% | | | |
| Split, boost on | 97,351 | 301 / 11 | 0.64% | 0.05% | 1.23% | 0.81% |
| Standard, boost on | 102,494 | 41 (all own) | 0.08% | | | |

- With the boost off the two libraries give identical counts in every view (both passes, both
  scopes): they hold the same peptides and differ only in protein assignment, which nothing
  reads when the boost is off.
- With the boost off the two halves agree (ratio 0.93, 173 against 187 hits), so the per-half
  estimators are unbiased when there is no protein step, and the standard design is valid.
- With the boost on, the halves split 27 to 1 and the standard library reads 0.08%. The
  coverage-weighted estimate is 0.81%, level with the boost-off 0.80 to 0.83%: on this
  reading the boost adds 11,128 targets (12.9%) at an unchanged FDP.
- Per-run scope, boost off: 12.5% combined (first pass), 11.6% (second), halves agreeing.
- Each arm took about 6 h, not the 70 min of a linked FDR rerun: the scoring was linked but
  ran again (PerFileScoring 4 h 41 min), so the boost setting is part of what scoring's
  outputs are checked against.
- Placement card rendered and read at experiment-wide scope, first pass
  (`ai/.tmp/sessions/20261129-tdp43-uw8/fdr82-splitoff-exp.png`).

### 2026-12-17 - Absence placement on five SEA-AD seeds and TDP-43 (research chain)

This repeats the absence test on all five SEA-AD seeds (82 runs, shared-only library at r 0.2), on master
5d9eedd4c6. Seeds 2-5 are new; seed 1 was run before. The tables give plain FDP at q 1%, placed by protein size →
placed in proportion to absent peptides.

SEA-AD, mean of five seeds:

| Design | Placed by size | Placed by absence |
|---|---|---|
| protein-best | 1.20% | 0.96% |
| bonus 6 | 1.05% | 1.00% |
| boost off | 1.05% | 1.05% |

TDP-43, 163 runs:

| Design | Placed by size | Placed by absence |
|---|---|---|
| protein-best | 1.52% | 1.07% |
| bonus 6 | 0.88% | 0.94% |
| boost off | 0.94% | 0.94% |

- protein-best fell on every seed, by 0.14-0.39 points.
- bonus 6 moved within counting noise, in both directions.
- Boost off does not read protein labels, so placement cannot change its search. It was run once and holds for
  both placements.

Weighted estimate with own-run coverage (`reweight-filter.tsv`), SEA-AD seed means:

| Design | Weighted | Compared with absence placement |
|---|---|---|
| protein-best | 0.96% | equal |
| bonus 6 | 0.90% | 0.10 points lower |
| boost off | 0.98% | 0.07 points below its own plain value |

The weighted estimate is lower than plain even with no boost, because weighting also removes detected peptides
from the pool of possible false targets. The boost-off rows above show the same thing (weighted 0.80% against
combined 0.83%). So:
- the seed-1 reading "weighted is if anything conservative" does not hold;
- a report should read each design against boost off within one estimator;
- by both estimators, neither boost exceeds boost off once entrapment is placed by absence.

Logs: `ai/.tmp/sessions/20261121-tdp43/chain-shared-seeds.log` (on MACS2).

### 2026-12-18 - Scope 1 and 2 merged

PR #5162 merged as a3a3da21c9 with the per-half and coverage-weighted estimators. Code review changed the
placement card: it no longer says the coverage-weighted estimate lies between the two halves or labels it
the best estimate, since with the boost off it reads at or slightly under both (0.80% against 0.86% and
0.80% on SEA-AD). Scope 3-7 remain.

### 2026-12-18 - Radiant DIA as a third tool: recipe and a 3-file test

Radiant DIA (Seer; [seerbio/radiant](https://github.com/seerbio/radiant), preprint bioRxiv
2026.04.29.721743) scores each precursor with a per-file LDA and then a neural net, with no protein
features. The cross-run FDR is done in the separate Fulcrum pipeline: blocking mix-max precursor
q-values from the classifier score. Protein inference (Proffer) and quantification run after the
q-values are set. Hypothesis, to confirm on 82 files: its precursor q-values carry no protein
information, which makes it a no-boost reference from an outside group alongside Osprey and DIA-NN.
Licence: Apache 2.0 with the Commons Clause and a grant-back. Benchmarking is fine; do not copy
its code into Osprey.

**3-file SEA-AD test (MACS2, 16 threads, TDP-43 chain running alongside, so no timing value).**
Split-sized library (r = 1.00: 1,131,437 entrapment against 1,131,671 real peptides held):

| | Precursors at 1% | Real | Entrapment | FDP |
|---|---|---|---|---|
| Per run, own q (mean of 3) | 56,744 | 56,538 | 205 | 0.73% |
| 3 runs, Fulcrum global q | 69,901 | 69,418 | 483 | 1.38% |

The 3-run global figure is not comparable with anything until the 82-file run.
About 14 min and 32 GB peak RSS per file, then about 20 min of Fulcrum (63 min in all).
Output: `D:\Users\brendanx\test\radiant\smoke3\` on MACS2.

**Recipe for the 82-file run (planned on UW8, so the run time is meaningful on an otherwise idle machine).**
Scripts in `ai/scripts/Osprey/Radiant/`.
1. Linux, or WSL2 Ubuntu on Windows. Docker Desktop with Windows containers cannot run the image.
   Install Docker's Linux engine:
   `sudo apt-get install -y docker.io`. Then `sudo docker pull seerbio/radiant-fulcrum:latest`.
   MACS2 tested `sha256:249f0e9b72b161ea6fd252c88bdfe4ea5d6aff55a7873f312bf0d2e9d6973589` (built
   2026-10-29): Radiant 3.0.0 plus Fulcrum. `run_radiant.sh` logs the digest it used.
   - Radiant's `.deb` targets Ubuntu 22.04 (libre2-9, libthrift-0.16), so it does not install on 24.04.
     The image avoids that.
   - Add the user to the `docker` group, or run the script with sudo.
2. Library: `python convert_library.py <lib dir> <out dir>`, on the split-sized variant
   (`lib\astral\target+decoy+entrapment-20260817-split-sized`; it needs `carafe_spectral_library.tsv`,
   `osprey_library_db_pairing.tsv` and `osprey_library_db_peptides.fasta`).
   - The converter drops library decoys, because Radiant makes its own mutated decoys and would also
     count ours. This library marks decoys only by a `decoy_` accession prefix: the `Decoy` column is
     0 on every row.
   - It renames `ProteinID` to `ProteinId`, the name Radiant reads.
   - The rest of the library is read as it is: `Tr_recalibrated`, `_PEP[UniMod:4]TIDE_`.
   - Expect 45,182,636 fragment rows kept and 45,147,500 dropped (a 6 GB `library.tsv`), and the check
     line `kept but not target/p_target 0`.
3. Search: `bash run_radiant.sh <raw dir> <converted lib dir> <out dir> 0.05`.
   - It searches every `.raw` in the folder with the image's own example config (all threads, no MBR).
     Thermo `.raw` is read directly; no mzML is needed. The raw folder is mounted read-only.
   - Fulcrum threshold 0.05 so the report holds enough rows for an FDP curve. It only filters the
     output; the default 0.01 leaves nothing above 1%.
   - Timing: START and EXIT stamps are in `<out>/run.log`. Per file, `results/radiant-results/*.log`
     records "PSMing done in N mSec" and "Peak:Current RSS".
   - Log machine load before and during the run (`Get-CpuByUser.ps1`, or `top -b -n1` in Linux).
   - Estimated 6-8 h at 82 files on a full machine. That is extrapolated from the 3-file test, not
     measured.
4. Readout: `python read_radiant.py <out>/results <osprey lib dir>`. It reports experiment-wide
   (global q, unique precursors) and per-run real, entrapment and combined FDP at
   q 0.1%, 0.5%, 1%, 2% and 5%, labelled by sequence from the pairing manifest.

### 2026-12-18/19 - Radiant on UW8: setup, a library defect, and the 3-file protein test

Night session on UW8; timeline in `ai/.tmp/night-session-budget-20261218.md`. Scripts in
`ai/scripts/Osprey/Radiant/` (85a7cf41 and later).

**Setup.** WSL2 Ubuntu 26.04, `docker.io` 29.1.3, image digest as MACS2's. WSL memory raised to 112 GB
(`C:\Users\brendanx\.wslconfig`). `run_radiant.sh` mounted the library over the image's `/lib`, which
failed at once here ("exec /usr/bin/sh: no such file or directory"); it now mounts at `/library`. It also
writes `run.perf.log` in the format `perfviz.py` reads (container anonymous memory in both columns,
`[DISK]` and `[FILES]` each minute, `[TASK]` Search / Fulcrum).

**The library as converted has one protein per peptide.** Carafe's TSV names every peptide's protein
with a `_pepNNNNN` infix, its FASTA has one entry per peptide, and the split placement is only in
`assign.tsv` (the TSV keeps every entrapment peptide on its own `_p_target` protein). Fulcrum takes
proteins from the FASTA by substring search and ignores the library's protein column (source read by a
subagent, and confirmed by changing only the FASTA). So the 3-file test above and the 82-file run as
launched group nothing: they measure the precursor list with no effective protein step.
The fix needs no new search: `run_fulcrum_only.sh` re-runs Fulcrum on the finished `.radiantDIA` files
(`[overrides.search] reuse_existing = true`) with a protein FASTA from `make_protein_fasta.py`
(`standard`: entrapment on its own proteins; `split`: placed by `assign.tsv`).

**3 files (SEA-AD 0001-0003, UW8), experiment-wide q 1%, same search, three protein groupings:**

| FASTA | Targets | Entrapment own / on target | Combined | Own half | Target half | Coverage-weighted |
|---|---|---|---|---|---|---|
| Per peptide (as MACS2 ran) | 71,077 | 338 / 307 | 1.80% | 1.88% | 1.71% | 1.72% |
| Proteins, standard placement | 70,206 | 74 / 70 | 0.41% | - | - | - |
| Proteins, split placement | 70,268 | 51 / 175 | 0.64% | 0.29% | 0.99% | 0.78% |

Reports: `D:\test\osprey-runs\sea-ad\radiant\smoke3`, `smoke3-fulcrum-standard`, `smoke3-fulcrum-split`
(`results\fulcrum-results`). Read with `read_radiant_placement.py`. In the standard row the two
entrapment counts are the `assign.tsv` labels of peptides that all sit on their own proteins there.

- **Radiant's precursor q-values carry no protein information.** Between the three groupings
  `ClassifierScore` is identical, `Q.Value` differs by at most 1e-15, and `Global.Precursor.Q.Value` by at
  most 1.2e-4 (3 rows cross 1%); `compare_radiant_q.py`. The classifier's features (public source,
  `DiscriminantScoretron.cpp`) hold nothing protein-level. Nothing is boosted.
- **Its report is protein-filtered.** Fulcrum writes a precursor row only where the row's protein group
  passes the PG q threshold in that run (`fulcrum/output/combined.py`). That removes entrapment on its
  own proteins (338 to 51) far more than targets (71,077 to 70,268), so the standard placement under-reads
  here too: 0.41% against 0.78-0.99% on the split placement. A filter can only remove, so unlike a boost
  it adds no targets.
- With no protein step the precursor list reads 1.8% at q 1% on 3 files. 82 files will say whether
  that holds.
- `Q.Value` is one PSM ranking pooled over all files in the run, not a per-run q (subagent source read).
- Run with `--fdr-thresh 0.05`, so the PG filter here is 5%. At the default 1% (approximated by also
  requiring `Global.PG.Q.Value <= 0.01`): split 69,281 targets, 13 / 140, target half 0.81%, weighted 0.59%;
  standard 69,266 targets, 24 / 26, combined 0.14%.

**DIA-NN 2.7.0 on the same 82 files and split peptides, same reader** (`U:\data\MacCoss\Osprey\sea-ad\
diann-split-sized-82-raw-uw8\report.parquet`, Global.Q.Value 1%, unique precursors; ratios taken from the
Radiant library's precursor table, r_own 0.500, r_on 0.500): 99,189 targets, 151 own / 240 on target,
own half 0.61%, target half 0.96%, coverage-weighted 0.83%. Also requiring Global.PG.Q.Value 1%: 98,575
targets, 25 / 167, own half 0.10%, target half 0.68%.

**Per-file profile (`radiant_perf.py`)**: library read 147 s (read again for every file), raw read 24 s
from local disk and about 120 s from the lab share, calibration 5 s, scoring 69 s, classifier 30 s; peak
RSS 29.5 GB, back under 1 GB between files. The 82-file run reads raw from `U:\data\MacCoss\Osprey\sea-ad\raw`
because D: has 437 GB free against 484 GB of raw.

82-file run started 2026-12-18 22:50: `D:\test\osprey-runs\sea-ad\radiant\run82-split-sized`. The Fulcrum
tests above ran alongside its files 3-9 or so, so those files' times are disturbed.

### 2026-12-19 - Radiant, 82 SEA-AD files on UW8: results

Run `D:\test\osprey-runs\sea-ad\radiant\run82-split-sized` (exit 0; `run.log`, `run.perf.log`, `perfile.tsv`,
`perfile-fdp.tsv`, plot `run82-perf.png`). Fulcrum reruns on the same `.radiantDIA` files with protein
FASTAs: `run82-fulcrum-split`, `run82-fulcrum-standard` (exit 0, 6.3 min each, peak 20.5 GB). All at
`--fdr-thresh 0.05`. Timeline `ai/.tmp/night-session-budget-20261218.md`.

**Entrapment, experiment-wide q 1% (unique precursors, `read_radiant_placement.py`):**

| Tool / protein grouping | Targets | Entrapment own / on target | Combined | Own half | Target half | Coverage-weighted |
|---|---|---|---|---|---|---|
| Radiant, per peptide (no protein step) | 83,514 | 330 / 361 | 1.64% | 1.57% | 1.72% | 1.64% |
| Radiant, proteins, standard placement | 83,832 | 97 / 137 | 0.56% | - | - | - |
| Radiant, proteins, split placement | 83,884 | 56 / 242 | 0.71% | 0.27% | 1.15% | 0.88% |
| DIA-NN 2.7.0, split placement | 99,189 | 151 / 240 | 0.79% | 0.61% | 0.96% | 0.83% |

(In the standard row the own / on-target counts are `assign.tsv` labels of peptides that all sit on their
own proteins. Osprey on these files and peptides: 96,641 at q 1%, FDP 0.99%, TODO-20261030 other-machines.)

- **No protein boost, at 82 files.** Between the three groupings `ClassifierScore` is identical on all
  4.38 M shared rows, `Q.Value` differs by at most 2.2e-5 (7 rows cross 1%) and `Global.Precursor.Q.Value` by
  at most 9.4e-5 (none cross); `compare_radiant_q.py`. The target count barely moves (83,514 to 83,884).
- **The report is protein-filtered, and the filter is what the split placement detects.** Entrapment on its
  own proteins falls 330 to 56; entrapment on target proteins 361 to 242. The halves separate fourfold
  (0.27% vs 1.15%), as they do for DIA-NN (0.61% vs 0.96%). The standard placement reads 0.56% for a list
  whose target half reads 1.15%: it under-reads by about half. Smaller than the DIA-NN standard-library
  case (0.08%) because here only a filter acts, at PG q 5%.
- **Radiant's precursor list is not controlled at 1% on this library.** With no protein step it reads
  1.64% experiment-wide, and each file's own `PrecursorQValue` 1% reads 1.50-2.02% (median 1.73%, 82 of 82
  files, halves equal: 17,191 own / 17,486 on target; `read_radiantdia_perfile.py`). Shuffled entrapment
  over-reads, but Osprey (0.99%) and DIA-NN (0.83%) are read on the same peptides. The LDA score alone
  gives 1.3-1.6% on 5 files, so the gap starts before the neural net. Cause not determined; decoys are made
  by mutating the 2nd and penultimate residues.
- **Fewer identifications:** 83.9k targets against DIA-NN 99.2k and Osprey 96.6k, at a higher FDP.
- Also requiring Global.PG.Q.Value 1% (the tool's default threshold): split 82,420 targets, 11 / 184,
  target half 0.89%, weighted 0.63%; standard 82,711 targets, 34 / 51, combined 0.21%.
- Per-run pooled `Q.Value` 1% (a single ranking over all files, not a per-run q): split 3,910,579 pairs,
  target half 0.56%.

**Performance (UW8, 32 threads, raw read from the lab share, library on local disk):**

| | Radiant + Fulcrum | Osprey (TODO-20261030) | DIA-NN 2.7.0 (same TODO) |
|---|---|---|---|
| Wall, 82 files | 8 h 31 m | 7 h 27 m | 9 h 49 m |
| Per file | 6.1 min search | 5.45 min | 7.18 min |
| Peak memory | 34.7 GB | - | - |

- Search 8 h 20 m, Fulcrum 10.6 min (peak 22.4 GB). Results 3.5 GB (`.radiantDIA` 3.1 GB, report 0.4 GB).
- Per file, median: library read 146 s, raw read 106 s, calibration 6 s, scoring 69 s, classifier 26 s;
  355 s total. The library (6 GB TSV) is read again for every file: 3.4 h of the 8.2 h, 42%. Raw read
  over the network is 2.45 h (24 s per file from local disk on the 3-file test, which would save about
  1.9 h). Search work proper (calibrate, score, classify) is 2.3 h, 1.7 min per file.
- Memory is a sawtooth: each file climbs to 22-35 GB (median peak 29.3 GB) and returns under 1 GB, no drift.
- The Osprey and DIA-NN walls were taken with raw on local disk, so the comparison favours them by the
  network read. Files 3-9 overlapped the 3-file Fulcrum tests (one library read took 272 s).

**Not determined:** why the precursor list reads 1.6-1.7%; the source of Fulcrum's run-to-run differences
in `Global.Precursor.Q.Value` (up to 1e-4 between identical inputs); results at the default
`--fdr-thresh 0.01` as an actual run rather than a filter on the 5% output.

**At the tool's default `--fdr-thresh 0.01`** (actual Fulcrum reruns, `run82-fulcrum-split-fdr01`,
`run82-fulcrum-standard-fdr01`; this is what a user gets, and it settles the item above):

| Protein FASTA | Targets | Entrapment own / on target | Combined | Own half | Target half | Coverage-weighted |
|---|---|---|---|---|---|---|
| Standard placement | 83,349 | 51 / 63 | 0.27% | - | - | - |
| Split placement | 83,360 | 42 / 201 | 0.58% | 0.20% | 0.96% | 0.72% |

The standard design reads 0.27% for a report whose target half reads 0.96%: an under-read of 3.5 times.
The halves separate nearly fivefold. Targets drop only 0.6% against the 5% run.

**Protein-blind controls, same 82-file search, default threshold, precursor q 1%** (Fulcrum reruns
`run82-fulcrum-random-fdr01`, `run82-fulcrum-perpeptide-fdr01`; `make_protein_fasta.py random` shuffles the
split placement's accessions over peptides, seed 1, real group sizes):

| Protein FASTA | Targets | Entrapment own / on target | Combined | Own half | Target half | Coverage-weighted |
|---|---|---|---|---|---|---|
| Real proteins, split placement | 83,360 | 42 / 201 | 0.58% | 0.20% | 0.96% | 0.72% |
| Random groups | 80,417 | 298 / 323 | 1.53% | 1.47% | 1.60% | 1.53% |
| Single-peptide proteins | 79,148 | 236 / 275 | 1.28% | 1.18% | 1.38% | 1.30% |

- Random groups gain nothing: FDP 1.53% (against 1.64% with almost no protein cut), halves equal, and
  3,500 fewer targets than the 5% run. The fall to 0.72% therefore comes from real protein evidence.
- Single-peptide proteins lose 4,700 targets for a small FDP gain (1.64% to 1.30%).
- The protein step is a filter: the same search and proteins give 83,884 targets at PG 5% and 83,360 at
  PG 1%, and precursor q-values do not move. Its value shows at equal measured FDP: without it, reaching
  0.96% needs reported q 0.5% (77,997 targets) against 83,360 with it, about 7%.
- For scale, Osprey with `--protein-boost off` on these files: 86,223 at 0.80% (table above).

### 2026-12-19 - Radiant: summary for review, and next runs

**Reading of the 82-file SEA-AD results above (discussed with Brendan, 2026-12-19):**

- Radiant shows two separate things. (1) Its precursor q-values are optimistic with no protein evidence:
  q 1% measures 1.3-1.6% under every protein-blind assignment and 1.50-2.02% on each file's own q-values.
  (2) Its report applies a protein q cut that brings the list back to 0.72% coverage-weighted (0.96% target
  half) while keeping the count (83,514 to 83,360).
- The mechanism is removal only: no precursor q-value changes between protein assignments, and the count
  only falls as the protein threshold tightens (83,884 at PG 5%, 83,360 at PG 1%). The gain appears at
  equal measured FDP (about 7%, 83,360 against 77,997).
- It is the reverse route from Osprey: Osprey accepts at an honest rate and the boost adds identifications
  (86,223 to 97,351, rate unchanged); Radiant over-accepts and the protein cut removes. In an entrapment
  study the two look alike: own-protein entrapment vanishes and the standard design under-reads (Radiant
  0.27% against a target half of 0.96%).
- Controls behave as a real protein effect predicts: random groups lose 3.7% of targets and keep the rate
  (1.53%); single-peptide proteins lose 5.2% (1.30%).
- Against the "Measuring Protein Boosting" deck (Readout 4, protein q): Radiant belongs with the designs
  that rely on the protein cut, and more so, since its precursor error rate depends on it. Radiant false
  peptides on real proteins: 361 before the cut, 201 after. Its false proteins and one-peptide real
  proteins are not counted yet. The deck's columns are the reduced and matched libraries; this run used
  split-sized, so the counts are not yet comparable.
- Whether the optimistic precursor q-values are intended is not known. Untested candidates: the decoy
  construction (two-residue mutation) and shuffled entrapment over-reading; a natural-entrapment library
  would separate them.

**Recipe corrections for anyone repeating this:** the Carafe TSV and FASTA give one protein per peptide,
and Fulcrum takes proteins from the FASTA only. Search once with `run_radiant.sh`, then
`make_protein_fasta.py <converted lib> <out.fasta> standard|split|random` and
`run_fulcrum_only.sh <searched out dir> <fasta> <new out dir> 0.01` (6 min at 82 files). Read with
`read_radiant_placement.py`, `compare_radiant_q.py`, `read_radiantdia_perfile.py`, `radiant_perf.py`.

**TDP-43 (163 files) started 2026-12-19 on UW8:** `D:\test\osprey-runs\tdp43-plasma-ev\radiant\run163-split-sized`,
raw from `U:\data\MacCoss\Osprey\tdp43-plasma-ev\raw` (the `-bad` file excluded with `RADIANT_EXCLUDE`),
same converted split-sized library, `--fdr-thresh 0.05`. Planned after it: Fulcrum reruns at 0.01 with
split, standard, random and single-peptide FASTAs.

### 2026-12-20 - Radiant, 163 TDP-43 files on UW8: results

Search finished 2026-12-19 23:16 (exit 0, 163 `.radiantDIA`); the four Fulcrum-only reruns finished 23:43.
Everything is under `D:/test/osprey-runs/tdp43-plasma-ev/radiant/`; each result folder has a
`readout-placement.txt`, and the base run also has `readout-perf.txt`, `readout-perfviz.txt`,
`readout-perfile-fdp.txt`, `perfile.tsv`, `perfile-fdp.tsv` and `run163-perf.png`.

**Entrapment, experiment-wide precursor q 1%** (same split-sized library and placement as SEA-AD):

| Protein assignment (Fulcrum threshold) | Targets | E own / on target | Combined | Own half | Target half | Weighted |
|---|---|---|---|---|---|---|
| split (0.01, the default) | 58,367 | 29 / 120 | 0.51% | 0.20% | 0.82% | 0.63% |
| standard (0.01) | 58,354 | 44 / 45 | 0.30% | 0.30% | 0.31% | 0.30% |
| random groups (0.01) | 55,427 | 235 / 240 | 1.70% | 1.68% | 1.72% | 1.69% |
| one protein per peptide (0.01) | 56,607 | 170 / 173 | 1.20% | 1.19% | 1.22% | 1.19% |
| split, base run (0.05) | 58,862 | 253 / 254 | 1.71% | 1.70% | 1.71% | 1.68% |
| DIA-NN 2.7.0 split-matched, no PG cut | 67,774 | 143 / 199 | 1.00% | 0.84% | 1.17% | 1.03% |
| DIA-NN 2.7.0 split-matched, PG q 1% | 67,259 | 16 / 109 | 0.37% | 0.09% | 0.65% | 0.46% |

* Same pattern as SEA-AD: with real protein evidence the rate reads 0.63% weighted (target half 0.82%);
  with random groups or one protein per peptide it is 1.2-1.7% and 3-5% of targets are lost. The standard
  design reads 0.30%, about half the split reading.
* q-values do not move with the grouping: `ClassifierScore` identical on all shared rows, `Q.Value` max
  difference 1.0e-5, `Global.Precursor.Q.Value` max difference 8.4e-5, no row crosses 1%
  (`readout-q-split-vs-random.txt`, `readout-q-split-vs-perpeptide.txt`). Only row membership changes.
* Per file at Radiant's own q 1% (no protein step): FDP median 1.96%, range 1.56-6.04%, pooled 1.99%;
  median 21,443 real precursors per file (6,037-55,788).
* The DIA-NN split-matched report has no precursor outside the split-sized placement, so the two libraries
  can be read with the same `assign.tsv`. DIA-NN reports 16% more targets than Radiant on this cohort.
* The Fulcrum threshold is not a plain post-filter on one report. Filtering the 0.05 base report at
  `Global.PG.Q.Value` <= 1% leaves 39,009 targets, while the 0.01 rerun reports 58,367: protein q-values are
  computed from the precursors that pass the threshold, so they differ between the two runs
  (`readout-pgq-check.txt`). Read a threshold from a run made at that threshold. On this cohort the 0.05
  run gets no rate improvement from its protein step (1.71%), unlike SEA-AD (0.88% weighted).

**Performance** (raw read from the lab share): wall 14 h 25 m; per file median 307 s (library 144, raw 90,
calibrate 7, score 50, classify 13). Re-reading the library for every file is 6.55 h, 47% of the search;
raw read 4.11 h. Peak RSS per file median 23.2 GB, max 29.7 GB, returning to 0.4 GB between files. Fulcrum
8.9 min, peak 21.7 GB. Results 3.5 GB. Fulcrum-only reruns 6-8 min each.

### 2026-12-19 - D:\test cleanup on UW8

Deleted with the developer's confirmation (log `ai/.tmp/sessions/20261129-tdp43-uw8/clean-dtest.log`): all
`.spectra.bin` caches for CHS, TDP-43 and SEA-AD; `sea-ad\runs` except `mdiag`; the Osprey transfer/GBDT
runs and profiles in `sea-ad\runs-uw8`; the gated, ungated, r0.1-r0.5 and old gendecoy SEA-AD libraries;
`ioarms`, `io-raw`, `io-cache`, `io-mzml`, `dotmemory`, `chs-seer\rawread`; and all of `aha-plasma-ev`
(caches only, raw is on Panorama). D: went from 419 GB to 4,006 GB free. Kept: the Arabidopsis libraries,
the `20260817` family, `target+decoy`, `target+decoy+entrapment`, raw and mzML, DIA-NN and Radiant runs.
Runs on these cohorts now read raw or mzML, or rebuild caches.

### 2026-12-20 - Absence placement on TDP-43, seeds 1-3 (MACS2)

Seed 3's five arms finished 2026-12-20 10:27 (about 23.6 h per seed); seed 4 started 10:28, expected about
Monday 10:00, seed 5 about Tuesday 09:45. Shared-only r 0.2, 163 runs, FDP at q 1% (plain placed by size,
weighted own1, plain placed by absence; boost off's absence value is its plain value):

| Arm | Seed 1 | Seed 2 | Seed 3 | Mean, 95% CI (t, 2 df) |
|---|---|---|---|---|
| Best, by size | 1.52 | 1.21 | 1.18 | 1.31 +- 0.47 |
| Best, weighted | 1.18 | 0.92 | 0.91 | 1.00 +- 0.38 |
| Best, by absence | 1.07 | 0.96 | 1.01 | 1.01 +- 0.14 |
| Bonus 6, by size | 0.88 | 0.97 | 1.04 | 0.96 +- 0.20 |
| Bonus 6, weighted | 0.78 | 0.85 | 0.92 | 0.85 +- 0.18 |
| Bonus 6, by absence | 0.94 | 0.89 | 0.88 | 0.90 +- 0.09 |
| Off, by size | 0.94 | 0.94 | 0.89 | 0.93 +- 0.07 |
| Off, weighted | 0.91 | 0.88 | 0.85 | 0.88 +- 0.07 |

- Seed 1's best by size (1.52%) is high against seeds 2-3 (1.21, 1.18); the weighted and absence means agree
  (1.00 against 1.01), where seed 1 alone read 1.18 against 1.07.
- SEA-AD for comparison: the first three seeds gave per-arm SDs of 0.03-0.09 points, all five 0.03-0.08; the
  last two seeds narrowed the interval through n and t, not the spread.
- Data `ai/.tmp/sessions/20261121-tdp43/tdp43-seeds.tsv` (`tdp43_seeds.py`, log `tdp43-seeds.log`); seed 1
  reproduces the earlier single-draw values. Deck slide absent-test now shows TDP-43 as a 3-seed mean.

### 2026-12-20 - alphaDIA 2.8.0, 82 SEA-AD files on UW8: results

Run as shipped (default config, CPU torch) on the split-sized library, raw files read from the lab share.
Scripts: `ai/scripts/Osprey/AlphaDIA/` (`make_library.py`, `Run-AlphaDia.ps1`); readout
`ai/scripts/Osprey/Radiant/read_radiant_placement.py`. Output: `D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized`
(`readout-placement.txt`, `readout-perfile-partial.txt`, `readout-union-partial.txt`, `run82-perf.png`).

**What alphaDIA reports.** It has no experiment-wide precursor q-value. Each file gets its own precursor q
(neural net, per file); the final report is every precursor-run pair at run q 1% on a protein group that passes
protein q 1%.

**Entrapment (weighted = coverage-weighted, as elsewhere here):**

| Reading | Real targets | E own / shared | own half | shared half | weighted |
|---|---|---|---|---|---|
| Per file, run q 1%, before the protein filter (58 files, median) | 59,431 | 322 / 322 | 2.19% | 2.21% | 2.16% |
| Final report, precursor-run pairs pooled | 4,322,344 | 1,009 / 10,586 | 0.09% | 0.98% | 0.67% |
| Final report, unique precursors | 126,058 | 98 / 6,008 | 0.30% | 18.20% | 11.96% |
| Final report, unique, best run q <= 0.001 | 96,478 | 37 / 435 | 0.15% | 1.80% | 1.22% |

* Per file, run q 1% measures 1.8-2.8% in every file, own and shared halves equal: the per-file score carries
  no protein information and is optimistic by about 2x (Radiant per file: 1.5-2.0%).
* The protein filter removes nearly all entrapment on entrapment-only proteins (98 left) and leaves the
  entrapment on real proteins, so the list of unique precursors in the report is about 12% false (weighted),
  while a standard 1:1 library would read 0.30%: a 60-fold under-read on the shared half.
* The pooled per-run reading (0.67%) is the per-run rate after the filter, not an experiment rate; the
  accumulation over 82 files is what the unique-precursor row shows.
* Before the protein filter (63 files), unique precursors seen at run q 1% in any run: 142,323 at 30%; in
  10 or more runs: 75,718 at 0.75%; in 5 or more: 87,851 at 2.0%.

**Performance (UW8, 32 threads, 128 GB):** 7h 39m total; library load 15.7 min (40-43 GB); search 7h 13m,
4.4 min/file at the start rising to about 5.9; output step 10.9 min. Memory is O(files): the floor between
files rises 8 -> 25 GB (about 200 MB/file), per-file peaks 38 -> 56 GB, and the output step peaks at 91.2 GB
(the overall peak). Disk 4.7 GB. 258 reporting gaps over 30 s (max 228 s in library load). Straight-line
projection: 163 files would not fit in 64 GB; 446 files would be at the 128 GB limit before the output step.

Not done: protein-assignment reruns (standard, random, one protein per peptide) through `reuse_quant`;
TDP-43; the cause of the memory growth.

### 2026-12-20 - alphaDIA two-step workflow (step 2 on 82 SEA-AD files): the experiment-level rate does not improve

alphaDIA's intended multi-file workflow has two steps (`general.mbr_step_enabled`, off by default). Step 1
("library") is the search reported above; its output step writes `speclib.mbr.hdf`, the precursors at 1%
precursor and protein q with their decoys (264,821 precursors, 132,425 targets here). Step 2 ("mbr",
`constants/multistep.yaml`) searches every raw file again against that library with
`fdr.inference_strategy: library`, `search.target_num_candidates: 5` and the MS1/MS2 tolerances taken from
step 1's `stat.tsv` (5 / 10 ppm), and takes protein q-values from the library. It plays the role of Osprey's
reconciliation pass, but it is a full re-search of a reduced library, not a rescore, and precursor q stays
per file. Step 2 was run standalone with those settings (not through the switch); the log confirms "Taking
the protein q-values from the MBR library".

Out dir `D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized-mbr` (`readout-placement.txt`,
`readout-perfile.txt`, `perfile.tsv`, `run82-mbr-perf.png`).

| Reading at q 1% | Step 1 | Step 2 |
|---|---|---|
| Unique precursors | 126,058 | 125,900 |
| Entrapment own / shared half | 98 / 6,008 | 97 / 5,965 |
| Own-half FDP | 0.30% | 0.29% |
| Shared-half FDP | 18.2% | 18.1% |
| Weighted FDP | 12.0% | 11.9% |
| Precursor-run pairs | 4,322,344 | 6,907,228 |
| Pairs, weighted FDP | 0.67% | 3.66% |
| Per file, median precursors | 59,431 (before protein filter) | 87,568 |
| Per file, weighted FDP | 2.16% | 3.81% (range 3.3-4.4%, all 82 files over 1%) |

* Step 2 reports nearly the whole step-1 library (125,900 + 6,062 entrapment of 132,425 targets), so the
  experiment-level list is fixed by step 1's library filter; step 2 only fills precursors in across runs
  (34 -> 55 runs per precursor on average).
* The excess is all in the shared half: per file 5.5% shared against 0.16% own. Entrapment precursors that
  share a protein with real peptides entered through the step-1 protein filter and are then found in most
  runs by step 2. Shared-half entrapment pairs rose from 10,586 to 96,777.

**Performance:** about 2h 18m wall in three process segments; 90 s/file; output step 8.2 min, peak 67.5 GB
(search peaks 34-38 GB). Two-step total about 9h 55m. The floor between files again rises within a process
(about 7 -> 10 GB over 72 files) and resets on restart.

**Stability:** step 2 exited twice with a native access violation (-1073741819) right after loading a raw
file, at "Converting DIA data for alphadia-search-rs" (file 73, then file 82; file 73 passed on the retry;
memory under 13 GB). Resumed with `general.reuse_quant: true` and `general.fail_fast: false` (alphaDIA
refuses to mix reused and new files with fail_fast on). Logs `search.part1.log`, `search.part2.log`.

Not done: a single-process run with `mbr_step_enabled` for a continuous perf record; the protein-assignment
reruns, which need step 1 repeated per arm because the library carries step 1's protein q-values.

**Halves, for the decks (SEA-AD 82 runs, q 1%; own / shared / weighted):** per file before the protein
filter 2.19% / 2.21% / 2.16% (median of 58 files, 59,431 targets); first-search report per precursor-run
pair 0.09% / 0.98% / 0.67%; first-search unique 0.30% / 18.2% / 12.0%; two-step unique 0.29% / 18.1% /
11.9%; two-step per file 0.16% / 5.5% / 3.8%; first search at best run q 0.1%: 96,478 at 0.15% / 1.80% /
1.22%. The halves agree before the protein filter and split after it. These are on the "alphadia" slide
added to the Other tools section of the Measuring Protein Boosting deck, and (weighted only, with time and
memory) on the "other-tools" slide of the performance deck. A stitched two-step perf plot is
`run82-split-sized-mbr\twostep-stitched-perf.png` (9h 56m, peak 91 GB). The single-process two-step run
started 18:25 into `D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized-twostep`.

**Queued (alphaDIA protein arms, SEA-AD):** alphaDIA's search has no protein input; the proteins column of
each `quant/<run>/psm.parquet` comes from the library and only the output step reads it. So an arm is a
copy of the first search's quant folder with that column rewritten (`scripts/Osprey/AlphaDIA/make_protein_arm.py`,
arms standard / random / perpeptide) plus an output-only rerun (`Run-AlphaDia.ps1 -ReuseQuantFrom`), about
25 minutes each, no new search. The standard arm is the direct check of the blind-spot prediction: the
standard 1:1 reading of the same search should be near the 0.30% own half while the split library reads
18%. Arms are built under `D:\test\osprey-runs\sea-ad\alphadia\arm-<name>\quant`; the reruns wait for the
single-process two-step run because each output step peaks near 91 GB.

**alphaDIA with a post-hoc experiment-wide q (SEA-AD 82 runs, first search, no protein step):** each
precursor takes its best `proba` over runs and q is decoys over targets down that list, from the per-file
`psm.parquet` (which hold targets and decoys to run q 1%). The halves agree at every cut, so the scores
are protein-blind, and q runs about 2.5 times optimistic: q 0.1% 72,407 at 0.23%; q 0.2% 78,092 at 0.45%;
q 0.5% 87,215 at 1.24%; q 1% 93,799 at 2.45% (own 2.41%, shared 2.50%). At a measured FDP of 1% that is
about 84,000 precursors, near Osprey with the boost off (86,250). alphaDIA is Apache-2.0 (MannLabs/alphadia
and alphadia-search-rs), so its code can be read and changed; not pursued further for now.
`run82-split-sized\readout-expq.txt`.

**The same post-hoc experiment q with alphaDIA's own protein filter** (keep only precursors in its final
report, protein group q 1%; real precursors, own half / shared half): q 0.2% 77,686 at 0.17% / 0.41%;
q 0.5% 85,963 at 0.16% / 0.68%; q 1% 91,672 at 0.16% / 1.18%; q 2% 97,271 at 0.15% / 2.03%; no q cut
126,058 at 0.30% / 18.2% (the shipped report). With an experiment-wide q in front of it the protein filter
behaves like Radiant's: it removes false matches on entrapment-only proteins (own half 2.4% -> 0.16% at
q 1%) and halves the shared half (2.5% -> 1.2%), for a loss of about 2,100 real precursors. The standard
reading under-reads by about 7 times instead of 60. Coverage-weighted: q 0.5% 0.52%, q 1% 0.84%, q 2% 1.41% with the protein filter; 1.22% and 2.40% at q 0.5% and 1% without it. The q 1% + protein row (91,672 at 0.84%) is the alphaDIA row on the performance deck's detection slides, marked as a re-estimate, and both readings are on the "alphadia-expq" slide of the boosting deck.

### 2026-12-21 - alphaDIA two-step in one process (`general.mbr_step_enabled`), 82 SEA-AD files

`D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized-twostep` (step 1 output under `library\`;
`readout-placement.txt` in both; `run82-twostep-perf.png`). 18:50 Dec 20 to 05:32 Dec 21 after one restart
25 minutes in (native access violation on file 3 of the first search; two files reused).

* **Detections match the standalone reconstruction of step 2.** Final report: 125,870 unique real
  precursors, entrapment 122 / 6,013, own 0.37%, shared 18.2%, weighted 12.0% (standalone: 125,900, 97 /
  5,965, 11.9%). Step 1 of this run: 125,962, 124 / 6,058, 12.1%. Log has "Taking the protein q-values
  from the MBR library" and tolerances 5 / 10 ppm taken from step 1.
* **Performance differs from the stitched standalone figures.** Total 10h 41m, peak 89.4 GB. Load 16:20;
  search 7h 18m; output 10:54 (89 GB); step 2 search 2h 44m; step 2 output 11:18 (89 GB). In one process
  step 2 starts from the roughly 30 GB the first search leaves held, so its per-file peaks are 56-60 GB
  (34-38 GB standalone), it takes 36 minutes longer, and its output step peaks at 89 GB (67.5 GB
  standalone). The stitched plot understated step 2 memory.
* **Crashes:** three native access violations in about 250 file loads across both steps, each passing on
  retry. Not specific to step 2.

Running next: the standard / random / perpeptide output reruns, then alphaDIA two-step on TDP-43.

### 2026-12-21 - alphaDIA protein arms on SEA-AD (output-only reruns of the first search)

`D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized-standard`, `-random`, `-perpeptide`
(`readout-placement.txt` as shipped, `readout-expq.txt` with the post-hoc experiment q). About 25 minutes
each for standard and random, 67 minutes for perpeptide (52 in the output step).

| Arm | As shipped: targets, FDP | Experiment q 1% + arm's protein q 1%: targets, own / shared / weighted |
|---|---|---|
| Real proteins (split assignment) | 126,058, own 0.30% / shared 18.2% | 91,672, 0.16% / 1.18% / 0.84% |
| Standard (entrapment on own proteins) | 126,056, combined 1.10% | 91,729, combined 0.28% |
| Random groups | 139,729, 31% | 92,495, 2.22% / 2.28% / 2.19% |
| One protein per peptide | 97,124, 2.2% | 91,081, 1.67% / 1.84% / 1.75% |
| No protein cut | - | 93,799, 2.41% / 2.50% / 2.40% (combined 2.45%) |

* **Standard 1:1 reading.** It reads the shipped report at 1.10% (698 entrapment) where the split library
  reads 18.2% shared half, 17 times lower; and the experiment-q row at 0.28% against 1.18%, 4.2 times lower
  (Radiant: 3.5). The earlier expectation of about 0.30% for the shipped report, taken from the split
  library's own half, was wrong: probably whole entrapment proteins pass the protein filter more often than
  the half-size ones of the split library. Not checked further.
* **Protein-blind arms.** With random groups or one protein per peptide the halves agree and stay at
  1.7-2.3%, near the no-protein-cut level, so the gain to about 1% comes from real protein evidence. Targets
  kept relative to one-peptide proteins: real +0.6%, random +1.6%.
* The halves in the standard, random and perpeptide rows are labelled by the split assignment; for the
  standard arm only the combined figure is meaningful.

Chart on the "alphadia-chart" slide of the boosting deck (generator `alphadia_chart_gen.py` in the session
folder). alphaDIA two-step on TDP-43 (163 files) started 07:36 into
`D:\test\osprey-runs\tdp43-plasma-ev\alphadia\run163-split-sized-twostep`.

### 2026-12-21 - Absence placement on TDP-43, seed 4 (MACS2)

Seed 4's five arms finished 2026-12-21 16:17; seed 5 started 16:17, expected about Tuesday 16:30. Seed 4's
first three arms ran 4 h 58 m, 6 h 40 m and 8 h 1 m (seed 3: 4.6-4.8 h each) while another user's llama-server
held about 7.7 cores and 26 GB on MACS2; after it stopped (about 06:00 Monday) the two absence arms ran 5 h 10 m
and 4 h 57 m. FDP at q 1%, same columns as the seeds 1-3 entry:

| Arm | Seed 1 | Seed 2 | Seed 3 | Seed 4 | Mean, 95% CI (t, 3 df) |
|---|---|---|---|---|---|
| Best, by size | 1.52 | 1.21 | 1.18 | 1.15 | 1.27 +- 0.28 |
| Best, weighted | 1.18 | 0.92 | 0.91 | 0.90 | 0.97 +- 0.21 |
| Best, by absence | 1.07 | 0.96 | 1.01 | 1.08 | 1.03 +- 0.09 |
| Bonus 6, by size | 0.88 | 0.97 | 1.04 | 0.87 | 0.94 +- 0.13 |
| Bonus 6, weighted | 0.78 | 0.85 | 0.92 | 0.78 | 0.83 +- 0.11 |
| Bonus 6, by absence | 0.94 | 0.89 | 0.88 | 0.90 | 0.90 +- 0.05 |
| Off, by size | 0.94 | 0.94 | 0.89 | 0.79 | 0.89 +- 0.12 |
| Off, weighted | 0.91 | 0.88 | 0.85 | 0.77 | 0.85 +- 0.09 |

* Seed 4 puts best by size at 1.15%, with seeds 2 and 3 (1.18-1.21); seed 1 (1.52%, n1128d build) remains the
  one outlier. Best by absence stays within 0.12 across the four seeds.
* Seed 4 boost off (0.79%, 81 hits) is the lowest off value so far; counting noise at that size is about +-0.09.
* Weighted against absence (means): best 0.06 low, bonus 6 0.07 low, off 0.04 low.

Absence-test slide updated (deck version 254). Data: tdp43-seeds.tsv from tdp43_seeds.py (SEEDS="1 2 3 4"),
chart absent_chart_gen.py, all in ai/.tmp/sessions/20261121-tdp43.

### 2026-12-21 - Proposed refinement: entrapment scaled against the absent-target pool (hypothesis)

Exchangeability framing (no distributional assumptions): the combined estimate (E + E/r)/(T + E) assumes an
entrapment peptide is as likely to be falsely reported as a random target, with r = n_entrapment / N_T. That holds
exactly only if no target is present; a present target, when reported, is a true discovery, so the pool entrapment
must be exchangeable with is the absent targets. N_T - D (D = real targets at q 1%) is an observable upper bound on
that pool, so substituting it keeps the estimate conservative (strictly, N_T - D(1 - q) allows for the ~1% of D
that is false). Two scales of the same assumption:

* Whole library: D/N_T is 5-6% on TDP-43 and ~9% on SEA-AD, so N_T inflates FDP by about that share (~0.07 points
  at 1%). Small and conservative; in a standard DIA search, where 10% or less of the library is detected, it is
  usually safe to ignore.
* Per protein: coverage d_P/n_P reaches ~0.9 on well-detected proteins. Under a protein boost, acceptance depends
  on protein context, and size placement puts entrapment where few targets are absent, breaking exchangeability.
  Absence placement restores it in the experiment; the weighted estimate ((n_P - d_P)/n_P per hit) does it in the
  arithmetic, i.e. the same N_T - D substitution made per protein.

Check (inline computation, not yet saved to a script): with both plain estimates scaled against N_T - D, weighted
minus absence-placed FDP at q 1% becomes, SEA-AD / TDP-43: off 0.00 / 0.00, bonus 6 -0.03 / -0.03, best +0.07 /
0.00 (before: -0.07 / -0.04, -0.10 / -0.07, 0.00 / -0.06). Boost off agrees per-protein vs whole-library (0.979 vs
0.977 SEA-AD, 0.853 vs 0.851 TDP-43), as expected with no protein dependence. Corrected references: best placed by
absence 0.89% SEA-AD, 0.98% TDP-43; best placed by size 1.12% and 1.20%. SEA-AD absence arms used the size run's D
(only rounded absence values are stored). Hypothesis to test where the library is mostly detected (sample-specific
libraries): there the whole-library term would no longer be small. Not yet on a slide; needs checking against the
FDRBench paper's justification for N_T.

Seed 1 best placed by size (1.52%, n1128d) rerun on master queued after seed 5 (Start-Tdp43Seed1BestRerun.ps1);
master and n1128d produced byte-identical SEA-AD FDRBench output on 2026-12-15, so it is expected to reproduce.
### 2026-12-22 - alphaDIA two-step on TDP-43 (163 files, UW8)

`D:/test/osprey-runs/tdp43-plasma-ev/alphadia/run163-split-sized-twostep` (`readout-placement.txt`,
`library/readout-placement.txt`, `library/readout-expq.txt`, `run163-twostep-perf.png`). One process, no
crash or restart, 07:36 Dec 21 to 10:57 Dec 22.

**Performance.** 27h 21m, peak 118.7 GB private bytes on the 128 GB machine. Load 15m 53s, first search
21h 03m, output 15m 27s (peak 115.4 GB), second search 5h 32m, output 15m 01s (peak 118.7 GB). Between-file
level rose from about 10 to 50 GB in the first search (about 225 MB per file); search peaks 38 to 78 GB,
then 78 to 87 GB in the second search. First-search files took 6 to 7 minutes for 17 hours, then 15 to 20
minutes for the last 20 or so (log gaps to 315 s, 60 GB free on the machine, cause not determined). Disk 8.0 GB.

**Detections (unique real precursors; own / shared / weighted).**

| Reading | Targets | FDP |
|---|---|---|
| First search, as shipped | 94,514 | 12.6% / 31.1% / 24.3% |
| Two-step, as shipped | 93,411 | 12.2% / 29.9% / 23.5% |
| Post-hoc experiment q 1%, no protein filter | 70,722 | 15.5% / 15.5% / 15.1% |
| Post-hoc experiment q 1% + protein q 1% | 67,893 | 7.9% / 10.4% / 9.4% |
| Post-hoc experiment q 0.1% + protein q 1% | 51,171 | 2.0% / 2.0% / 1.9% |

* Run-level pairs: first search 3,871,047 at 1.9% weighted; two-step 5,960,041 at 5.6%.
* **The post-hoc experiment q that read 0.84% on SEA-AD does not hold here.** Best score per precursor over
  163 runs against decoys reads 15% at q 1% with both halves equal, so this is not the protein blind spot:
  entrapment precursors outscore decoys about 15 times more often than the decoy count predicts. Cause not
  investigated (candidates: per-file classifier scores not comparable across runs, decoys kept only to run
  q 1%, more runs to take a best score over). The own half also reads 12.6% in the shipped report.
* Performance deck: time and memory entered (summary grid, memory-scaling card, plot slide). The TDP-43
  detection row now shows 67,893 at 9.4% (post-hoc experiment q 1% + protein filter), marked as not
  comparable, per the decision to use the best consistent numbers as they are.

### 2026-12-22 - EncyclopeDIA 4.9.19 set up; one SEA-AD file; 82-file run started (UW8)

Next tool after alphaDIA (MSFragger-DIA deferred: FASTA search, so it needs its own entrapment design, and
a licence registration). Scripts: `ai/scripts/Osprey/EncyclopeDIA/` (`make_dlib.py`, `Run-EncyclopeDia.ps1`,
`read_encyclopedia_placement.py`). Tools under `D:\test\osprey-runs\_tools\encyclopedia` (jar + portable
Temurin JDK 21).

* Setup findings: the jar targets Java 8; on Java 21 it needs
  `-Dcom.sun.xml.bind.v2.bytecode.ClassTailor.noOptimize=true`. The library converter drops `(UniMod:4)`
  peptides without a message and fails on `[UniMod:4]`; `[Carbamidomethyl (C)]` works. It drops every entry
  it cannot place in the FASTA and derives proteins by substring match, so `make_dlib.py` converts against
  the split protein FASTA and then rewrites `peptidetoprotein` from the library's own assignment. The search
  keeps that table (checked in the output elib).
* Library: `D:\test\osprey-runs\sea-ad\encyclopedia\lib-split-sized\library.dlib`, 3,089,390 entries,
  2,263,108 peptides.
* One file (`D:\test\osprey-runs\sea-ad\encyclopedia\smoke1`, defaults + `-frag HCD`): 2h 11m, of which
  2h 00m is the first scoring pass (about 43 s per 3 m/z isolation window, ~167 windows); peak 42.8 GB
  private bytes with `-Xmx100g`. CPU-bound (30.5 of 32 cores busy). `-rtWindowInMin 3` did not change the
  per-window time. At this rate 82 files take about 7.5 days and 163 about 15.
* The unit is the peptide: one precursor per modified peptide is reported. The elib stores only peptides
  at q <= 0.01, so no higher threshold can be read.
* One-file entrapment reading (`smoke1\readout-placement.txt`, peptide ratios): at peptide q 1%, 44,296
  real peptides, own 12.6% / shared 12.8% / weighted 12.5%; q 0.1% reads 2.1%. With its protein q 1% as a
  filter: 41,770 at own 2.9% / shared 6.1% / weighted 5.1%. Percolator saw 1.88 M targets and 1.18 M decoys
  and warned that mix-max is not well behaved with unequal counts. This is one file's own q, not an
  experiment-wide reading.
* 82-file run started 2026-12-22 14:48 into `D:\test\osprey-runs\sea-ad\encyclopedia\run82-split-sized`
  (resumable per file; `-ExportOnly` makes the experiment elib from whatever files are done).

### 2026-12-23 - EncyclopeDIA 4.9.19: local performance changes and the HCD decoy finding (UW8)

Local clone `C:\proj\encyclopedia` (tag `encyclopedia-4.9.19`), built by compiling changed sources against the
released jar; nothing pushed anywhere. Scripts and commit messages: `ai\.tmp\sessions\20261129-tdp43-uw8\enc-patch`.

* **82-file run stopped** after 8 files on the released jar (about 2h 08m each; SSD made no difference; 30.5 of
  32 cores busy, drives idle). Released jar profile: 72% of samples in XCorr, 15% in `MassTolerance.getIndicies`.
* **Version.** 4.9.19 (Dec 2024) is the newest posted download; master is 6.12.15 with a new ScribeTwo engine and
  needs registry credentials to build, so it was not tried.
* **Bit-identical changes, branch `perf/xcorr-4.9.19`** (features and Percolator output byte-identical to the
  released jar, file 005): XCorr on arrays 131.3 -> 28.8 min; merged fragment index per isolation window -> 25.6
  min; moving median by block move (identical on the small slice; 25.5 min search on a second file). About 6 min
  per file are fixed costs outside the scoring pass.
* Found on the way: 1-13 of ~974 spectra per window have unsorted m/z in the converted `.dia`; the RT fit varies
  between two runs of the same jar (PEP differs in the 6th digit); `-libexport` searches every mzML in the folder.
* **RT window, branch `perf/rt-prepass`** (`-rtWindowInMin 3` plus a first pass on every 10th window): 17.7 min;
  real peptides 44,296 -> 45,030 and weighted entrapment FDP 12.5% -> 9.1% at peptide q 1%
  (`...\encyclopedia\full\patch3-rt3-stride10\readout-placement.txt`).
* **Why the FDP is high: HCD decoys lose their b ions.** Entries are scored on b and y ions
  (`FragmentationModel.getPrimaryIonObjects(HCD, .., forQuant=true)`), but `LibraryEntry.getEntryFromNewSequence`
  moves only the y series for HCD; the decoy's b peaks stay at the target's masses and are dropped. Entrapment
  passes the q 1% score threshold at 8x the decoy rate per candidate (2,996 entrapment v. 472 decoys); the
  coin-flip of entrapment v. decoys on `numPeaksWithGoodCorrelation` runs 40% -> 98%, tracking the real targets,
  while `xCorrLib` and the primary score hold near 50% (`...\encyclopedia\smoke1\fdp-coinflip.png`,
  `fdp-hist-*.png`, `fdp-diag*.txt`). Also: 1.18M decoy rows v. 1.88M target rows, not scaled by Percolator (x1.6).
  The search uses plain reversal; `PeptideUtils.getSmartDecoy` is not called on the library path.
* **Fix, branch `fix/hcd-decoy-b-ions`** (move b and y): on the small library slice, peptide q 1% goes from
  3,130 real / 129 entrapment (weighted 8.4%) to 3,069 / 20 (1.5%). Full-file confirmation running.

### 2026-12-23/24 - EncyclopeDIA: decoy fix on full files, 46-file run, and a build of master (UW8)

Correction to the entry above: master does **not** need registry credentials. `jchronologer`, `JavaPot` and
`MSRawJava` are public GitHub repositories (Apache-2.0); they are simply not on Maven Central.

* **Full-file decoy fix (4.9.19 + five local changes, `-frag HCD`, generated decoys), file 005:** 28 min and
  per-file FDP 1.4%, against 2h 11m and 12.5% for the released jar. The fifth change is a second decoy commit
  that moves the fragment charge states that are scored.
* **82-file run of that jar** (`D:\test\osprey-runs\sea-ad\encyclopedia\run82-decoyfix`), stopped by decision at
  46 files with no failures; it is not the version anyone would run. Clean timing through file 41: 20h 16m,
  30.6 min per file with conversion, about 42 h projected; peak 39.4 GB, floor about 2 GB with no drift
  (`perfviz-41files.png`); 4.6 GB written per file.
* **Per-run comparison over the same 46 files** (medians, each tool at run q 1%, FDP = 2E/(T+E);
  `ai\.tmp\sessions\20261129-tdp43-uw8\enc-patch\perrun_compare.tsv`): EncyclopeDIA 40,877 real peptides at
  1.48%; DIA-NN 2.7.0 74,893 peptides (82,595 precursors) at 0.33%; Osprey after reconciliation 61,268
  precursors at 0.59%. EncyclopeDIA is 55% of DIA-NN in peptides (47-65% by file). Two slides were added to the
  performance deck.
* **Scope of the decoy defect.** It is specific to `-frag HCD` and to versions after 2.12.30. EncyclopeDIA's
  default is CID (b and y), where decoys move both series. In 2.12.30 HCD scoring used y only, so its y-only
  decoys were consistent. Skyline pins 2.12.30 with CID (`EncyclopeDiaHelpers.cs`), so the Skyline wizard is not
  affected by this defect; its speed and calibration were not measured. The remaining CID gap is fragment
  charge states only (decoys add +2 for precursor charge >2; scoring adds more), with no measured effect.
* **Master (tag 26.12.15, reports 6.12.15) built from public sources.** Maven 3.9.11 and JDK 21 under
  `D:\test\osprey-runs\_tools`; installed jchronologer 1.0.10, JavaPot 26.11.17 and MSRawJava core 26.12.15
  (`-Dskip.build.natives=true`), then `mvn -DbuildJars=true -Dmaven.test.skip=true package`. Both decoy commits
  cherry-pick cleanly onto master (worktree `C:\proj\encyclopedia-master`, local branch `fix/hcd-decoys-master`).
  Nothing is pushed anywhere.
* **Master on the small library slice, file 005** (generated decoys; entrapment FDP is the tool's own log
  estimate; timings taken with other jobs running):

  | Engine, setting | Peptides at 1% | Tool's peptide FDP estimate | Time |
  |---|---|---|---|
  | Classic, HCD | 3,400 | 2.29-4.49% | 27.9 min |
  | Classic, CID | 3,112 | 0.26-0.51% | 18.1 min |
  | EncyclopeDIA 2, HCD | 4,146 | 19.0-31.9% | 42.6 min |
  | EncyclopeDIA 2, HCD, with the two decoy commits | 2,631 | 0.23-0.46% | 38.1 min |

  EncyclopeDIA 2 falls back to generated (shuffled) decoys when the library carries no matched decoy spectra, so
  the HCD defect applies there too. Its intended path is a library with predicted decoys
  (`-convert -fastaToJChronologerLibrary -addDecoys true`, optional `-generateProteinEntrapments`).
* **Direction.** Test current EncyclopeDIA the way it is meant to be run (predicted library and decoys), keeping
  the decoy commits as an offer for the generated-decoy path. For Skyline 27.1 the question is whether modern
  EncyclopeDIA merits the work of updating File > Search > EncyclopeDIA Search, or the entry is removed. The
  note to the authors is on hold until the current state is understood.
* Night session 2026-12-24 (log `ai\.tmp\night-session-budget-20261224.md`): first performance numbers for
  master on a full file, and whether it needs changes to run under 30 minutes per file. Results follow.

### 2026-12-24/25 - EncyclopeDIA master (6.12.15): first full-file performance, night session (UW8)

Goal for the night: first performance numbers for modern EncyclopeDIA, and whether it needs changes to run
under 30 minutes per file. Timeline: `ai\.tmp\night-session-budget-20261224.md`. Runs: SEA-AD file 005,
`-encyclopediatwo`, 32 threads, `-Xmx100g`, under `D:\test\osprey-runs\sea-ad\encyclopedia\full-master\<tag>`
(`search.log`, `profile.jfr`, `mem.log`, `timing.txt`). Nothing is pushed to any EncyclopeDIA or Searle lab repository.

* **mzML input is re-read once per isolation window.** Master reads mzML in place (`MzmlFileReader` ->
  MSRawJava `MzmlFile`); `MzmlToDIAConverter` is no longer in the reader list and `-convert -processDIA` on one
  mzML writes nothing. `MzmlSpectrumReader.parseSpectraData` stream-parses the file from the start for every
  `getStripes` call: about 5.5 s per 3 m/z window for a 4.1 GB file that is already in the file cache, on one
  thread with the scoring threads parked (thread dumps `e2-mzml-killed-at-5min\ts*.txt`). 167 windows, two
  passes, and again after the search. Pinning the file in memory (the DIA-NN prefetch sidecar) would not help
  here: the file was already cached, and the time is XML parsing.
* **Timings, existing split-sized library, generated decoys, `-frag HCD`, with the two decoy commits:**

  | Input | Reader | Wall | Peak | Tag |
  |---|---|---|---|---|
  | mzML | as built | 63.0 min | 35 GB | `e2-mzml-shuffled-decoyfix-asbuilt-reader` |
  | mzML | read by recorded offsets (local change) | 29.4 min | 61 GB | `e2-mzml-shuffled-allfixes` |
  | `.dia` (written by 4.9.19) | n/a | 27.1 min | 34 GB | `e2-dia-shuffled-decoyfix` |
  | `.dia` + moving-median commit | n/a | 25.9 min | - | `e2-dia-shuffled-decoyfix-median` |

  Outputs are byte-identical within each input type (mzML v. mzML, `.dia` v. `.dia`) and deterministic run to
  run. The 61 GB peak is with a 100 GB heap limit and was not tested under a smaller one.
* **Local reader change:** MSRawJava branch `perf/mzml-stripes-by-offset` (88b1943, `C:\proj\searlelab\MSRawJava`),
  33 lines: `getStripes`/`getPrecursors` decode the matching spectra from the offsets recorded at indexing, in
  parallel, with the whole-file parse as the fallback. Small slice 38.1 -> 3.9 min, byte-identical.
* **Result with generated decoys + decoy commits** (`e2-dia-shuffled-decoyfix`): 39,504 real peptides, 310
  entrapment, FDP 1.56% by our manifest (`enc-patch\elib_fdp.py`); 4.9.19 + fixes on the same file gave 40,803
  and 1.44%. The tool's own log estimate (0.40-0.80%) counts 160 entrapment peptides.
* **Profile** (`jfr view hot-methods`, `e2-dia-shuffled-decoyfix\profile.jfr`): `MassTolerance.getIndices` 20%,
  moving median 13.5% + QuickMedian 6%, XCorr about 15%, GC pauses 39 s. Of the four 4.9.19 speed commits only the
  moving median applies to master (4% faster, local branch `perf/master-xcorr`); the merged fragment index does
  not carry over because EncyclopeDIA 2 scores each entry against its own RT subset of scans.
* **Chronologer library** (`-convert -fastaToJChronologerLibrary -addDecoys true -generateProteinEntrapments
  true`, human FASTA): 10 h 33 m on CPU, 5.3 GB, 4,125,115 target precursors (real + entrapment, 1.283M unique
  peptides each) and 4,124,658 predicted decoys (`...\encyclopedia\lib-chronologer\library.dlib`). The converter
  downloaded CPU PyTorch 2.7.1 from publish.djl.ai by itself.
* **As meant to be run, unpatched master with that library** (`e2-dia-predicted-unpatched`, `-frag HCD`): 29.6
  min, peak 62 GB, **235,683 peptides at "1%", 117,725 of them entrapment** (tool's estimate 50-67%,
  anti-conservative). The log shows why the intended path was not taken: `decoy strategy: SHUFFLED (unique
  mapped-decoy coverage is below 97.5%; mapped=4017262/4125115, missing=106924, ambiguous=929,
  coverage=97.385%)`. The fallback is a log line only.
* **Why coverage falls short:** decoy charge states are selected for the decoy sequence on its own. 91,182 of the
  106,924 unmapped (target, charge) keys have a decoy at another charge, and 105,470 decoy rows sit at a charge
  their target does not have (e.g. target SQDEVKK at 2+, decoy SKVEDQK at 1+). In
  `JChronologerLibraryPredictionClient` the FASTA path requests every charge for targets and decoys alike and
  keeps what the charge model predicted for each sequence.
* In flight (chain `enc-patch\night_chain1.sh`): the same library with the decoy commits; with the coverage gate
  lowered to 97% (experiment jar, local branch `exp/coverage-gate`) to exercise predicted decoys; and both at the
  default `-frag CID`. Counts to `full-master\predicted-fdp.txt`.

### 2026-12-25 - EncyclopeDIA master on its own predicted library: decoys, `-frag`, and per-file time (UW8)

File 005, EncyclopeDIA 2 from master (6.12.15), `.dia` input, Chronologer library with one entrapment protein
per target (`lib-chronologer\library.dlib`), 32 threads, `-Xmx100g`. Entrapment counted by
`enc-patch\elib_fdp_chron.py` at q <= 1%, FDP = 2E/(T+E); counts in `full-master\predicted-fdp.txt`. Timeline in
`ai/.tmp/night-session-budget-20261224.md`.

| Run folder under `full-master` | Jar / `-frag` / decoys used | Wall | Peak | Peptides real / entrap | FDP | Protein groups real / entrap | FDP |
|---|---|---|---|---|---|---|---|
| `e2-dia-predicted-unpatched` | master, HCD, generated (fallback) | 30.3 min | 62 GB | 117,958 / 117,725 | 99.9% | 18,833 / 18,925 | 100% |
| `e2-dia-predicted-decoyfix-median` | decoy commits, HCD, generated (fallback) | 31.3 min | 44.5 GB | 37,723 / 385 | 2.02% | 2,822 / 10 | 0.71% |
| `e2-dia-predicted-gate97` | gate at 97%, HCD, predicted | 34.8 min | 38.1 GB | 33,868 / 208 | 1.22% | 3,294 / 10 | 0.61% |
| `e2-dia-predicted-unpatched-cid` | master, CID, generated (fallback) | 32.0 min | 42.6 GB | 38,244 / 428 | 2.21% | 2,843 / 26 | 1.81% |
| `e2-dia-predicted-gate97-cid` | gate at 97%, CID, predicted | 34.7 min | 38.7 GB | 34,913 / 242 | 1.38% | 3,318 / 11 | 0.66% |

* Unpatched master with `-frag HCD` and its own predicted library falls back to generated decoys (coverage
  97.385% against a 97.5% gate) and those decoys are the HCD-defective ones: half of what it reports at 1% is
  entrapment. The two decoy commits bring the same run to 2.0%.
* The default `-frag CID` is not affected by the defect (2.2% with generated decoys), which fits the defect
  being specific to the y-plus-b scoring that HCD selects.
* Predicted decoys, when the engine is allowed to use them, are the best calibrated arm at the peptide level
  (1.2% HCD, 1.4% CID) with about 10% fewer peptides and about 16% more protein groups than generated decoys.
  The engine did not use them as built: no command-line override exists for the gate, and the fallback is
  announced only by one log line.
* Generated decoys, even with the fix, run near 2% peptide FDP at a reported 1% on this library; the tool's own
  entrapment line says the same (1.01-2.00%, "anti-conservative").
* Per-file time is 27-35 min from `.dia` input and no XCorr change is needed for that. Master no longer writes a
  `.dia` from mzML; with mzML it is 63 min as built and 29.4 min with the 33-line MSRawJava reader change
  (local branch `perf/mzml-stripes-by-offset`, commit `88b1943`, not pushed). Pinning the mzML in memory does not
  help on UW8: the file is already cached and the cost is one whole-file XML parse per isolation window.
* The profile of the predicted-decoy run matches the generated-decoy one: `MassTolerance.getIndices` 19.5%,
  `fastMovingMedian` 12.6%, XCorr (`binOrderedPeaks`, `normalize`, `dotProduct`) about 16%.
* What would go to the authors, once Brendan decides to write: the two HCD decoy commits; the mzML reader
  change; the charge-state mismatch between predicted targets and decoys that puts a fresh library under the
  gate, and the quiet fallback. Nothing has been sent or pushed.
* Not done: more than one file; the classic engine on master; memory of the reader change under a smaller heap.

### 2026-12-25 - Coverage-bin readout on one file; to run for Radiant and alphaDIA (UW8)

Where shared-half entrapment gets through, by the coverage of its host protein, in absolute units: entrapment
accepted per 10,000 placed, at each list's reported 1%. Bins (0, 0-10%, 10-30%, 30%+) come from ONE independent
reference, Osprey boost off at 82 runs (`seaad-82files-libdecoy-r1.0-defaultshared-r0.2-off-n1128d-auto`), so the same
proteins sit in the same bin for every tool. Binning by a list's own detections is circular: a false target raises its
own protein's coverage. Beside the bins, the own-only entrapment rate is what standard entrapment sees. Script:
`ai/scripts/Osprey/SEA-AD/tools/coverage_bins.py` (`osprey:<run dir>` or `tsv:<file>` with a `peptide` column, one
row per reported precursor at the cut, decoys removed). An earlier version divided each tool by its own no-boost rate,
which hides a tool whose baseline is already over-optimistic; these are absolute.

Osprey on SEA-AD A01_005 alone (1-file runs, n1128d snapshot, split-sized library, precursor q 1% pass 2; MACS2
`D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-1files-libdecoy-r1.0-defaultsplit-sized-{off,bonus-w03,best}-n1128d-1file`):

| Osprey, per 10k placed | own-only | coverage 0 | 0-10% | 10-30% | 30%+ | own half | shared half |
|---|---|---|---|---|---|---|---|
| boost off | 1.09 | 1.12 | 1.16 | 0.91 | 0.57 | 0.55% | 0.54% |
| bonus 6 | 0.95 | 1.00 | 1.32 | 2.27 | 3.15 | 0.45% | 0.67% |
| protein-best | 0.17 | 0.33 | 2.69 | 6.36 | 6.58 | 0.08% | 1.01% |

Random-protein library, same file: 1.1-1.4 per 10k in every bin for all three, shared half 0.55-0.68%.

**Next (UW8, needs a session there):** the same readout for Radiant and alphaDIA on A01_005, split-sized and
random-protein. Either take the A01_005 rows of the 82-run results at each tool's per-run q 1% (alphaDIA's report
keeps per-run q; Radiant's per-file q, read_radiant_placement.py), or a 1-file search of each, and write a `tsv:` list
per arm. The hypothesis to test: tools whose precursor q is corrected by a protein q filter accept at the own-only
rate on uncovered proteins and at the uncorrected precursor rate on covered ones, many times the own-only rate.

### 2026-12-25 - EncyclopeDIA 2 (master): protein filter on one file, and the three 20-file runs (UW8)

**One file, split-sized library** (file 005, decoy commits, `-frag HCD`; `full-master\halves-005.txt`, script
`enc-patch\elib_halves.py`; peptides, library ratios own 0.500 and shared 0.500):

| Peptides at peptide q <= 1% | Targets | Own | Shared | Own half | Shared half |
|---|---|---|---|---|---|
| No protein filter | 39,504 | 160 | 150 | 1.61% | 1.51% |
| A protein of the peptide passes protein q <= 1% | 34,651 | 3 | 38 | 0.03% | 0.44% |

* The halves agree before the filter and separate after it, as for Radiant and Spectronaut: no boost adds a
  target, the protein cut removes entrapment where real proteins are absent. 41 hits on one file, so the size of
  the gap waits for the 20-file runs.
* The per-file search is protein-blind. Small slice, file 005, three libraries that differ only in
  `peptidetoprotein` (split, random, one protein per peptide): every column of `.encyclopedia2.txt` and
  `.features.txt` is identical except the protein-ID column (`ab-small\blind-test.out`).
* The export takes proteins from the per-file results, not from the `-l` library: an export of the split search
  with the random library reports the split proteins. So a grouping cannot be changed by a re-export alone;
  each grouping gets its own search.
* Master's command-line `-libexport` builds only classic `EncyclopediaJobData` jobs and looks for
  `<file>.encyclopedia.txt`, so it finds no EncyclopeDIA 2 results ("Can't find any representative jobs");
  only the GUI builds EncyclopeDIA 2 export jobs. Local experiment branch `exp/e2-cli-export` (9106f0af, not
  pushed) adds them when `-encyclopediatwo -p <prealignment library>` is passed. Jar
  `_tools\encyclopedia\encyclopedia-6.12.15-master-e2export-executable.jar` (decoy commits, moving median, mzML
  reader change, this export change).

**Three 20-file runs, first 20 SEA-AD files in name order**, started 2026-12-25 07:02, about 10 h each, in
turn (`enc-patch\run20_e2.ps1`, `run20_chain.sh`; launcher `Run-EncyclopeDia.ps1 -ElibSuffix
.encyclopedia2.txt.elib`):

1. `run20-e2-split`: `lib-split-sized\library.dlib`, `radiant\fasta\proteins-split.fasta`.
2. `run20-e2-single`: `lib-split-sized-single\library.dlib` (one protein per peptide, from the converted
   library's `database.fasta`).
3. `run20-e2-random`: `lib-split-sized-random\library.dlib` (grouping of `radiant\fasta\proteins-random.fasta`).

The two grouping libraries are copies of the split library with `peptidetoprotein` replaced
(`ai/scripts/Osprey/EncyclopeDIA/make_dlib_grouping.py`).

### 2026-12-25 - EncyclopeDIA 2 (master): 20-file split entrapment run (UW8)

`D:\test\osprey-runs\sea-ad\encyclopedia\run20-e2-split` finished: exit 0, 20 per-file libraries and
`experiment.elib`, 10 h 20 min (07:02 to 17:22). Counts by
`ai/.tmp/sessions/20261129-tdp43-uw8/enc-patch/elib_halves.py` and `halves_summary.py`.

Experiment level (`halves-experiment.txt`; the global pass identified 37,996 peptides at 1%):

| Filter | Targets | Own | Shared | Own half | Shared half |
|---|---|---|---|---|---|
| peptide q 1% | 37,734 | 144 | 118 | 1.52% | 1.24% |
| + protein q 1% (5,206 groups) | 37,086 | 25 | 62 | 0.27% | 0.67% |

Per file, 20 files (`halves-perfile.txt`), median (range):

| Filter | Targets | Own half | Shared half |
|---|---|---|---|
| peptide q 1% | 40,516 | 1.65% (1.45 to 1.85) | 1.56% (1.36 to 1.82) |
| + protein q 1% (median 3,190 groups) | 36,168 | 0.02% (0.00 to 0.07) | 0.53% (0.29 to 0.69) |

- The halves agree before the protein filter and separate after it, as for Radiant and Spectronaut.
- Peptide-level FDP before the protein filter is above 1% per file and experiment-wide.
- The experiment-wide pass finds fewer peptides (37,996) than most single files (32,102 to 48,069);
  cause not examined.
- Performance (`perf.png`, read): search 9 h 33 min, 26 to 30 min per file after the first (35.5 min),
  peak about 62 GB, per-file plateau flat near 32 GB; export 47 min with the run peak of 81 GB.
- No experiment-level numbers exist for the other tools on these 20 files (their runs were 82 files).

`run20-e2-single` started 17:23; `run20-e2-random` follows it.

### 2026-12-26 - EncyclopeDIA 2 (master): 20-file single-protein run (UW8)

`D:\test\osprey-runs\sea-ad\encyclopedia\run20-e2-single`, same 20 files and jar as the split run,
library `lib-split-sized-single` (one protein per peptide). Exit 0, 10 h 18 min (17:23 25 Dec to 03:41 26 Dec).

| Experiment-wide, 20 runs (`halves-experiment.txt`) | Targets | Own half | Shared half |
|---|---|---|---|
| peptide q 1% | 37,734 | 1.52% (144) | 1.24% (118) |
| + protein q 1% | 37,729 | 1.52% (144) | 1.24% (118) |

| Per file, median of 20 (`halves-perfile.txt`) | Targets | Own half | Shared half |
|---|---|---|---|
| peptide q 1% | 40,516 | 1.65% (1.45 to 1.85) | 1.56% (1.36 to 1.82) |
| + protein q 1% | 40,515 | 1.65% (1.45 to 1.85) | 1.56% (1.36 to 1.82) |

- Peptide-level results are identical to the split run, per file and experiment-wide: the search is
  protein-blind, and the grouping acts only through the protein q filter at export.
- With one protein per peptide the protein filter removes 5 peptides experiment-wide and 1 per file.
- With the split grouping the filter removes 648 peptides experiment-wide (about 11% per file) and
  moves the shared half from 1.24% to 0.67%, the own half from 1.52% to 0.27%.
- Own-half to shared-half ratio after the protein filter: 2.5x experiment-wide (25 and 62 peptides);
  about 26x per file, on a median of 2 own-half peptides, so the per-file ratio is imprecise.
- Reading: the protein q filter is what brings a slightly high peptide-level FDP under 1%, and an
  own-protein-only entrapment would understate FDP after it. Same shape as Radiant and alphaDIA,
  and in part Spectronaut.
- Performance (`perf.png`, read): search 9 h 30 min, export 48 min, per-file plateau 31 to 35 GB with
  no accumulation, peak 84 GB in export, 68 GB disk.
- Coverage-weighted shared-half FDP not computed for EncyclopeDIA.

Performance deck (artifact 2cfde039): added two EncyclopeDIA 2 slides under Other tools (experiment-wide
table and perfviz plot, 20 files); the 4.9.19 slides follow them as the posted-release comparison.

Queued behind `run20-e2-random` (`enc-patch\osprey_diann20_after_random.sh`): Osprey
(`runs\seaad-20files-libdecoy-r1.0-default-enc20`) then DIA-NN 2.7.0 from mzML
(`runs-uw8\diann-split-sized-20-uw8`) on the same 20 files, for experiment-wide rows beside EncyclopeDIA.

### 2026-12-26 - Decoy construction arms (completed in their own TODO)

Six decoy constructions on SEA-AD, 82 files, protein boost off, one Osprey build (`a030342683`); full record in
`todos/completed/2026/12/TODO-20261225_osprey_decoy_strategy_mutated.md`. Pass 2, combined FDP 2E/(T+E):

| Arm | FDP at q 1% | Precursors at FDP 1% |
|---|---|---|
| A Carafe-predicted reversed (canonical) | 0.83% | 87,235 |
| B Osprey-generated reversed (copied spectra) | 2.34% | 84,947 |
| C mutated, DIA-NN/Radiant style (copied spectra) | 3.57% | 79,521 |
| D swapped 2nd/penultimate (copied spectra) | 1.36% | 86,848 |
| E-rev predicted reversed, SEA-AD-tuned model | 0.85% | 91,656 |
| E-swap predicted swapped, SEA-AD-tuned model | 0.86% | 92,021 |

Radiant's per-file optimism (1.96% median at q 1%) is reproduced by Osprey with Radiant's mutated decoys (1.99%), so
it comes from its decoys, not its scoring. Copying the target's spectrum and RT adds about 0.5 points at q 1%; the
sequence edit decides the extreme tail. E-rev and E-swap compare with each other only (different prediction basis).
### 2026-12-26 - EncyclopeDIA 2 (master): 20-file random-protein run (UW8)

`D:\test\osprey-runs\sea-ad\encyclopedia\run20-e2-random`, same 20 files and jar, library
`lib-split-sized-random` (random protein assignment). Exit 0, 10 h 12 min (03:41 to 13:53 26 Dec).

| peptide q 1% + protein q 1% | Split | Single | Random | No protein filter (all three) |
|---|---|---|---|---|
| Experiment-wide targets | 37,086 | 37,729 | 37,688 | 37,734 |
| Experiment-wide own / shared half | 0.27% / 0.67% | 1.52% / 1.24% | 1.52% / 1.23% | 1.52% / 1.24% |
| Per file, median targets | 36,168 | 40,515 | 38,120 | 40,516 |
| Per file, own / shared half | 0.02% / 0.53% | 1.65% / 1.56% | 1.54% / 1.44% | 1.65% / 1.56% |

- Random assignment does not behave like single protein. Per file the protein filter removes 5.9% of
  peptides (40,516 to 38,120) with random groups, against 1 peptide with single-protein groups.
- That loss buys no calibration: entrapment falls roughly in step with targets (own 172 to 156,
  shared 162 to 138 per file), so the estimate stays near 1.5%, above the 1% threshold.
- Experiment-wide the random filter removes 46 peptides (0.1%); the per-file effect is the larger one.
  Why the two scopes differ was not examined.
- Expectation being tested: random assignment should remove the association between detections and
  protein membership, as single protein does. That held for Osprey and DIA-NN. It does not hold here
  (6% detection loss per file), and did not for Spectronaut (detections gained, q values far off);
  the effect was weak in Radiant and alphaDIA.
- Performance (`perf.png`, read): search 9 h 24 min, export 48 min, plateau 31 to 36 GB, peak 85 GB
  in export, 66 GB disk. All three groupings ran in 10 h 12 min to 10 h 20 min.

Osprey on the same 20 files started 13:54; DIA-NN follows it.

### 2026-12-26 - Osprey and DIA-NN on the same 20 SEA-AD files as EncyclopeDIA (UW8)

Same 20 mzML files and split-sized library as the EncyclopeDIA 2 runs. Osprey: `runs\seaad-20files-libdecoy-r1.0-default-enc20`
(`_bin\pboost1`, protein boost best, exit 0, 1 h 19 min; `split-readout.txt`). DIA-NN 2.7.0 from mzML:
`runs-uw8\diann-split-sized-20-uw8` (search exit 0, 110 min; `placement-readout.txt`). The launcher's copy to
`M:` failed (drive not mapped in that shell), so nothing was copied to the lab share.

| Experiment-wide q 1%, 20 runs | Real peptides | Real precursors | Own / shared entrapment | Own half | Shared half | Weighted |
|---|---|---|---|---|---|---|
| DIA-NN 2.7.0 (Global.Q.Value) | 85,091 | 93,714 | 143 / 245 | 0.61% | 1.04% | 0.89% |
| DIA-NN, also Global.PG.Q.Value 1% | 84,499 | 93,119 | 16 / 177 | 0.07% | 0.76% | 0.54% |
| Osprey, after reconciliation | 80,842 | 89,769 | 4 / 288 | 0.02% | 1.28% | 0.85% |
| EncyclopeDIA 2, protein q 1%, split | 37,086 | 37,086 | 25 / 62 | 0.27% | 0.67% | 0.55% |
| EncyclopeDIA 2, peptide q only | 37,734 | 37,734 | 144 / 118 | 1.52% | 1.24% | 1.29% |

- EncyclopeDIA finds 44% of DIA-NN's peptides on these files; Osprey 95%.
- Osprey peptides are from `fdrbench.pass2.tsv` at q 1% (90,025 real precursors); precursors and FDP from the
  model diagnostics view. Peptide counts: `encyclopedia\run20-peptides-diann-osprey.txt`.
- EncyclopeDIA coverage-weighted values (`enc-patch\elib_weighted.py`, `encyclopedia\run20-e2-weighted-experiment.txt`):
  random groups 37,688 at 1.29%, single protein 37,729 at 1.29%.

Decks: the Measuring Protein-Aware Detection deck (artifact d0d361ae, renamed) gained `encyclopedia` and
`encyclopedia-chart` slides after alphaDIA (generator `encyclopedia_chart_gen.py` in the session folder); the
performance deck's EncyclopeDIA 2 slide now carries the three tools side by side. Neither viewed rendered.

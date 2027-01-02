# Osprey: measure what a cohort-tuned Carafe library is worth, and how to choose the tuning run

## Branch Information
- **Branch**: none (research runs on MACS2; a code or docs change only if the recipe changes)
- **Base**: `master`
- **Status**: Active - planned; the decoy study (`todos/completed/2026/12/TODO-20261225_osprey_decoy_strategy_mutated.md`) completed 2026-12-26, so this is next
- **Created**: 2026-12-26
- **Module**: `osprey`

## Why now

Every Osprey count on SEA-AD, TDP-43 and CHS since August was searched against
`target+decoy+entrapment-20260817`, whose Carafe RT and MS2 models were fine-tuned on one run from the regression
set, `Ast-2024-12-05_HeLa_3mzDIA_6mIIT_400-900_55` (RT R² 0.9978, MS2 median cosine 0.9777; build record in the
2026-08-18 entries of `todos/completed/2026/08/TODO-20260801_decoy_similarity_gate.md` and its
`-library-comparison.html`). None of the three cohorts shares that run's sample type or acquisition date, and CHS
was acquired at Seer on another instrument. Tuning on the data being searched is what Carafe was built for, and
Osprey's own chain (`--fasta --training-input`) now does it in one command.

DIA-NN in our comparisons never used this library: `Run-DiannCohort.ps1`, `Run-DiannEntrapment.ps1` and
`Run-DiannComparison.ps1` give it the pre-digested peptide FASTA (`--fasta --cut '' --fasta-search --predictor
--gen-spec-lib`), so it predicts with its own generic model and adapts to the data only through its own passes
(`--reannotate --gen-spec-lib --out-lib`). The Osprey vs DIA-NN gap was therefore measured with Osprey on a
HeLa-tuned library, against neither tool's recommended practice for Osprey.

## What is known

Decoy-study arm E-rev (2026-12-26 entry of the decoy TODO) re-predicted every precursor of the canonical library
with a model fine-tuned on SEA-AD A01_005 (Osprey `a030342683`, PredictTrainingLibrary through TrainModel on the
CPU, 67 min; `--task PredictLibrary`, 9,263,526 precursors in 51 min; 934 not predicted). Same sequences, pairing
and reversed decoys as arm A; 82 files, protein boost off:

| | FDP at q 1% | Precursors at q 1% | Precursors at FDP 1% |
|---|---|---|---|
| A canonical (HeLa-tuned) | 0.83% | 86,254 | 87,235 |
| E-rev (SEA-AD-tuned) | 0.85% | 90,324 | **91,656 (+5.1%)** |

- Calibration does not move: tail ratio 0.96 / 0.83 (A 0.93 / 0.85), decoy win fraction 0.50 in every bin.
- RT after calibration on the first file: +/-0.43 min (3 MAD) vs +/-0.59 min; widest local RT tolerance 1.32 vs
  1.95 min. Predicted RTs of the two libraries correlate at 0.993 and diverge at the late end (max 22.9 vs 19.9 min).
- Fragment content is alike (about 8 fragments per precursor, m/z 200-800), so the difference is the prediction.
- Scripts: `ai/.tmp/sessions/20261121-tdp43/arm-e/` (`Start-ArmE-Tune.ps1`, `arm_e_precursors.py`,
  `arm_e_assemble.py`, `Start-ArmE-Runs.ps1`; `repredict_variant.py` re-predicts any existing library variant,
  such as split-sized, in the new basis, keeping its protein assignment). Prediction:
  `D:\Users\brendanx\test\osprey-runs\arm-e\pred.blib`; model `arm-e\tune\tune.model.zip`.

The Carafe paper (Wen et al., Nat. Commun. 16:9815, 2025, PMC12592563) trains on one single-shot DIA run of a
complex lysate "under specific LC-MS/MS settings of interest" and tests on other runs with the same LC and MS
settings. It reports no controlled test of transfer across gradients. Same-run, replicate and yeast-run training
gave FDR estimates of 1.02%, 1.07% and 1.09% (from a summary of the paper's text, not verified verbatim). Whether
the HeLa run matched SEA-AD's LC method has not been checked.

## Open questions

1. **Calibration or memorization?** Split E-rev's gain over A by whether a peptide was in the A01_005 training
   set. A gain spread over unseen peptides is the model learning the LC and instrument; a gain concentrated on
   training peptides is memorization. Needs no new runs.
2. **Hypothesis, not yet tested: the tuning-run asymmetry is small.** About 1% of the training detections are false
   targets; the model learns them, and their entrapment partners are never in training, so entrapment cannot see
   that bias. Bounded by the training-set size. Question 1 and arm 2 below bound it from the data.
3. **Which run to tune on.** Candidates, in order: a pooled QC injection from the middle of the acquisition
   (SEA-AD has 7; same LC and MS settings, the whole cohort's composition, not a searched subject run); a subject
   run from the middle of the series; a matched-settings HeLa run (the paper's recipe, not possible after the fact).
4. **The DIA-NN gap under recommended practice.** The headline (Osprey 96,654 vs DIA-NN 101,269 at measured FDP
   1%, 82 files) was read on the split-sized library with shipped defaults. It needs Osprey with shipped defaults
   on a cohort-tuned split-sized library.
5. **Other cohorts.** TDP-43 (plasma EVs) and CHS (another instrument) are further from HeLa than SEA-AD brain;
   their gain may be larger.

## Plan: one cohort-tuned split run per cohort, for the protein-aware presentation (2026-12-26)

Goal: detection counts and q-value calibration with each cohort's own library, read beside the deck's existing
split-sized cells. Not a performance measurement: no timing, any thread count, machines may be shared.

**What changes and what does not.** Only the predicted spectra and RTs. Each tuned library is the deck's
`target+decoy+entrapment-20260817-split-sized-master` with every precursor re-predicted by a model tuned on that
cohort: same sequences, the same reversed library decoys (libdecoy r1.0, swap decoys off), the same entrapment and
target/entrapment pairing, and the same host-protein assignment, so the shared and own halves are the deck's halves.
The re-prediction must start from `-split-sized-master`, never `-split-sized` (the stale derivation reads the target
half as targets with no message; 2026-12-15 entry of `TODO-20261215_osprey_protein_boost_fdr_diagnostics.md`).

**Machines.**

| Cohort | Tuning and prediction (GPU) | Search |
|---|---|---|
| SEA-AD, 82 runs | UW25 | UW25 |
| TDP-43, 163 runs | UW8 | UW8 (raw already in `U:\data\MacCoss\Osprey\tdp43-plasma-ev\raw` from the Radiant run) |
| CHS, 446 runs | UW8 or UW25, whichever is free | MACS2 (raw on E:; the library is copied over) |

Their `.spectra.bin` caches were deleted 2026-12-20, so each first search rebuilds them (SEA-AD about 1 h of the
first run). Check D: free space on UW8 and UW25 before staging; MACS2 keeps D: above 1 TB.

**Steps per cohort.**

1. Choose the tuning run, recorded in this TODO before tuning:
   - SEA-AD: a pooled QC injection from the middle of the series (7 pools).
   - TDP-43: a batch QC or reference well from the middle of plate 1 (plate 2 has the RT artifact).
   - CHS: a mid-series NP A subject run (Mike's note in `osprey-large-datasets.md`: he tuned on one from the middle
     of the experiment). Hypothesis, not tested: one model serves both nanoparticles, since LC and MS settings are
     shared; the per-nanoparticle readout below checks it.
2. Tune on the GPU (CarafeSharp, PredictTrainingLibrary through TrainModel, as arm E-rev did on the CPU in 67 min):
   the training set comes from a search of that one run against the canonical library.
3. Predict every precursor of the canonical library (`--task PredictLibrary`; 9.26M precursors, 51 min on the CPU
   for arm E-rev) and assemble the split-sized variant with `repredict_variant.py`
   (`ai/.tmp/sessions/20261121-tdp43/arm-e/` on MACS2; copy the script to UW8/UW25), keeping its protein assignment.
   Name it `target+decoy+entrapment-20260817-<cohort>tuned-split-sized-master` so the runners take it with
   `-LibraryBuild`/`-Library`.
4. Check the build before searching: precursor count, target/decoy/entrapment counts and pairing equal to
   `-split-sized-master` (only RT and fragments differ); the number not predicted (934 in arm E-rev) recorded.
   Copy the CHS library to MACS2 and compare SHA-256 after the copy.
5. Search once per cohort with the sanctioned runner (`Run-SeaAd.ps1`, `Run-Tdp43.ps1`, `Run-Chs.ps1`, `-WhatIf`
   first), libdecoy r1.0, protein boost off (NOTE: the shipped HRAM default is `best`; `ResolutionDefaults.LEGACY` is the only off default, so the boost-best cells come from the `-LinkFrom` re-reads of the kept scores, which retrain the first-pass per-file model with the protein-best column), `--model-diagnostics`, `-KeepScoresParquet`.
   One exe for all three: pwiz master 0b33b24ae2, snapshot `_bin\cohorttuned-0b33b24ae2` built on each machine.
   Arm-E scripts for UW8/UW25: `\\gs-ddn2\maccoss-vol1\home\brendanx\data\MacCoss\Osprey\arm-e-scripts` (MACS2 paths
   hardcoded; repoint before use).
6. Fill the deck's boost rows from that one search, not new searches: repeat the FDR stages only, linked from it,
   with bonus 6 and protein-best (`-LinkFrom`; about 1 h each on SEA-AD, as for
   `seaad-82files-libdecoy-r1.0-default-mdiag-split-pboost1-fdr`). Drop these if only the boost-off reading is wanted.
7. Copy each run's FDRBench output, diagnostics JSON and logs to MACS2 and read all three cohorts there with the
   deck's scripts (`ai/.tmp/sessions/20261121-tdp43`: halves and weighted estimate, kept at shared-half FDP 1%,
   `ci_fdp.py` intervals, `fdp_curve.py`). Trim scores parquet afterwards, as usual.

**Readout per cohort and boost mode**, tuned beside the deck's HeLa-tuned cell:

- Detections: targets at q 1%; precursors kept at shared-half (weighted, under a boost) FDP 1%; proteins at q 1%.
- Calibration: combined, own-half, shared-half and weighted FDP at q 0.5%, 1% and 2%; tail ratio; the 95%
  counting-noise interval (`ci_fdp.py`). Under a boost the weighted shared-half FDP is the value reported.
- RT: calibration window and widest local RT tolerance on the first file, as for arm E-rev.
- CHS only: the same readouts split by nanoparticle (NP A, NP B), for the one-model hypothesis.

**Comparators already in the deck** (split-sized, HeLa-tuned; read the cell from the deck's scale slide before
comparing, these are the TODO records):

| Cohort | Boost off | Boosted |
|---|---|---|
| SEA-AD 82 | 86,223 targets at q 1%, weighted 0.80% (`...-mdiag-split-boostoff`) | 97,351 at q 1%, weighted 0.81% (`...-split-pboost1-fdr`) |
| TDP-43 163 | 57,938 kept, shared half 0.91% (2026-12-04) | weighted 1.13% (2026-12-15 entry) |
| CHS 446 | 67,527 at q 1% (2026-12-05) | protein-best 76,732 kept at shared-half FDP 1%; bonus w 0.03 74,633 at 1.04% |

**Risk: the deck's cells came from older exes** (`n1128d`, `pboost1`, `aa864c3d2e`), so a difference mixes the
library with code changes since then. Decision rule: if a cohort's tuned gain is under about 2%, or its calibration
moves by more than the counting-noise interval, re-run the HeLa-tuned split control on the same exe for that cohort
before quoting it. Above that, quote it with the exe difference stated. SEA-AD's recent arm A (canonical library,
boost off, decoy study) is a partial check on drift for that cohort.

- [ ] Tuning runs chosen and recorded (SEA-AD, TDP-43, CHS)
- [ ] SEA-AD: tune and predict on UW25; build checked; search on UW25; FDR re-reads
- [x] TDP-43: tune and predict on UW8; build checked; search on UW8; FDR re-reads
- [ ] CHS: tune and predict on UW8/UW25; library copied to MACS2 and checked; search on MACS2; FDR re-reads
- [ ] Readout of all three on MACS2; table beside the deck's cells; decision on same-exe controls
- [ ] Deck: tuned-library rows or a slide; record the recipe in `ai/docs/osprey-library-generation-guide.md` and
      the cohort READMEs

## Later (not in this plan)

- [ ] Question 1 from existing outputs (A and E-rev runs, the A01_005 training set from `arm-e/tune`)
- [ ] Check the HeLa `_55` run's LC method against SEA-AD's
- [ ] Pool-tuned vs A01_005-tuned on SEA-AD (does the choice of run inside the cohort matter?)
- [ ] Single-peptide arm and DIA-NN gap on the tuned libraries (question 4)

## Progress Log

### 2026-12-26 - Opened from decoy-study arm E-rev

Found while reading arm E-rev: the canonical library's models were tuned on the regression-set HeLa run, and a
SEA-AD-tuned model gives +5.1% at measured FDP 1% with calibration unchanged. The provenance correction is in
`ai/scripts/Osprey/SEA-AD/README.md` and `ai/docs/osprey-large-datasets.md` (pwiz-ai 5b08d855 and its parent).
Work starts after the decoy study completes.

### 2026-12-26 - TDP-43 leg started on UW8

- **Tuning run chosen: `2025-0724-TDP43-PlasmaEV-PLT1-D02-CATLAT-038.raw`** (a CATLAT reference well, started
  2025-07-25 16:11, run 41 of 78 on plate 1 and the plate's time midpoint). Not a pool: the raw headers show all
  three pool injections precede each plate (PLT1 pools 2025-07-24 19:18 to 20:17, plate 1 samples 07-24 21:03 to
  07-26 11:19; PLT2 pools 07-26 13:31 to 14:30), so no pool is mid-plate. Acquisition order of all 164 files:
  `ai\.tmp\sessions\20261129-tdp43-uw8\tdp43-raw-acq-order.txt` (UW8; `raw_times.py` beside it reads the
  header FILETIME at byte 40, since the files' modified times are copy times).
- Exe: master `0b33b24ae2`, snapshot `D:\test\osprey-runs\_bin\cohorttuned-0b33b24ae2` on UW8
  (`Osprey v26.1.2.360 (0b33b24ae2)`), the commit and tag agreed with the MACS2 session for all three cohorts.
- UW8: D: 3.37 TB free; RTX 4000 Ada with the CUDA runtime already in `%LOCALAPPDATA%\Osprey\torch`, so tuning
  and prediction run with `--device gpu`. The 163 raw files are being copied from the U: share to
  `D:\test\osprey-runs\tdp43-plasma-ev\raw` (log `...\20261129-tdp43-uw8\tdp43-raw-copy.log`).
- Arm-E scripts were copied by the MACS2 session to `U:\data\MacCoss\Osprey\arm-e-scripts` (not committed).
  `targets.fasta`, which `Start-ArmE-Tune.ps1` reads, is not among them; requested.
- `-split-sized-master` holds the canonical TSV (a hard link); its protein assignment is in its own pairing
  manifest and `assign.tsv`. `repredict_variant.py` copies the manifest and FASTA only, so `assign.tsv` is copied
  by hand, and the build check compares the tuned `.blib`'s proteins with the master's.

### 2026-12-26 - SEA-AD leg started on UW25

- **Tuning run chosen: `Astral-SEA-AD_2-MTG-May2026_SEA-AD-pool-04_D08_057.raw`**, the 4th of the 7 pooled QC
  injections and the middle of the acquisition (pools are at wells 009, 028, 032, 057, 067, 078, 098).
- Exe: master `0b33b24ae2`, snapshot `D:\test\osprey-runs\_bin\cohorttuned-0b33b24ae2` on UW25
  (`Osprey v26.1.2.360 (0b33b24ae2)`). RTX 4070 (12 GB, driver 617.24), CUDA runtime installed with
  `--install-cuda-runtime`; D: 2,447 GB free. Tuning and prediction run with `--device gpu`, 30 threads, from .raw.
- **`-split-sized-master` built on UW25 from the files already here.** UW25's `-split-sized` folder holds the
  right inputs (TSV `8A49E261...`, pairing manifest `79F1B971...` and `assign.tsv` `2F2BF0ED...` equal the
  `SHA256SUMS.tsv` of `lib-variants-20261129` on the share); only its `.tsv.blib` cache is the stale conversion
  (1,544,873 `DecoyPairs` rows flagged entrapment, not 3,087,492). `-split-sized-master` here is hard links to those
  four files with no `.blib`, so the current exe converts it; its entrapment count is checked before the search.
- The UW25 perfviz series (SEA-AD, TDP-43, CHS; time and memory) searched the stale `.blib`, so its Osprey runs
  read the in-target entrapment half as targets. Timing is unaffected; the performance deck's CHS Osprey detection
  count (79,126 real) comes from that search and has not been re-read on a correct conversion.
- Chain (pid 6564, started 23:07): `ai\.tmp\sessions\20261217-perfviz-uw25\arm-e\Start-SeaAdTuned.ps1`, log
  `chain-seaad-tuned.log` beside it: precursors of the canonical TSV, tune (the arm-E task chain and digest options,
  `targets.fasta` from the share), `--task PredictLibrary` to `D:\test\osprey-runs\sea-ad\cohort-tuned\pred.blib`,
  then `repredict_variant.py` to `lib\target+decoy+entrapment-20260817-seaadtuned-split-sized-master` with
  `assign.tsv` copied. It stops before the search, for the build check.

### 2026-12-26 - SEA-AD on UW25: tuned and predicted on the GPU in 38 min, build checked, search running

- Chain 23:07 to 23:45 (`ai\.tmp\sessions\20261217-perfviz-uw25\arm-e\chain-seaad-tuned.log`, `tune.log`,
  `predict.log`, `repredict.log`): precursors 1 min; tune 21 min (PredictTrainingLibrary 10 min, the four search
  tasks 8 min, TrainModel 168 s); `--task PredictLibrary` 6,178,120 precursors in 649 s; re-prediction 5 min. All on
  the RTX 4070 (the log names the device).
- Tuning on pool-04: RT 50,255 training rows, R2 0.9968 pretrained to **0.9986** tuned (n=839); MS2 19,762 training
  rows, cosine 0.9509 to **0.9656**, PCC 0.9481 to 0.9634 (n=812). Model `D:\test\osprey-runs\sea-ad\cohort-tuned\tune\tune.model.zip`.
- Build check (`build_check.py`, `build_check.log` beside the chain log) against `-split-sized-master`: 6,176,841 of
  6,178,120 TSV precursors written, **1,279 not predicted** (627 targets, 652 decoys; 1,140 at charge 2), none added,
  no Decoy or PrecursorMz difference. Fragments per precursor 10.26 (source 14.62). Predicted RT 0.87 to 26.78 min
  (source 1.64 to 20.09), correlation 0.9915.
- Osprey's read of the tuned library (search log): 6,166,591 precursors after merging duplicates; 3,083,017 decoys,
  3,077,218 paired, 5,799 decoys and 6,356 targets without a partner; 532 entrapment peptides excluded for no target
  pair. Converted `.blib`: 3,083,169 `DecoyPairs` rows flagged entrapment (1,541,631 targets + 1,541,538 decoys), so
  the in-target half is read as entrapment. The same counts for `-split-sized-master` itself were not taken on UW25
  (no `.blib` was built for it here).
- **Search started 23:49** (pid 21944): `Run-SeaAd.ps1 -Tag cohorttuned-0b33b24ae2 -DecoyMode libdecoy -Ratio 1.0
  -InputFormat raw -LibraryBuild 20260817-seaadtuned-split-sized-master -Threads 30 -FdrBenchPass both
  -ProteinBoost off -KeepScoresParquet`, 82 .raw files, one file at a time, spectra caches rebuilt. Run folder
  `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`.

### 2026-12-27 - TDP-43 tuned split library built on UW8; 163-file search started

All logs and scripts: `ai\.tmp\sessions\20261129-tdp43-uw8\tuned\` on UW8 (`Start-Tdp43-Tune.ps1`,
`Start-Tdp43-Library.ps1`, `Start-Tdp43-Search.ps1`, `tune.log`, `predict.log`, `assemble.log`, `check_build.log`,
`chain-tdp43-tune.log`). Outputs: `D:\test\osprey-runs\tdp43-plasma-ev\tuned\` (`tune\tune.model.zip`, `pred.blib`).

- **`targets.fasta`** (from the MACS2 session): the canonical pairing manifest's rows with `peptide_type == target`
  and `decoy == No`, one entry per peptide, 1,391,588 entries. The same file serves every cohort.
- **The exe needs the vendor reader.** The first attempt stopped at the tuning search ("no reader for this
  instrument vendor format"): the `.spectra.bin` caches are gone, so a raw file is read directly. Rebuilt
  `0b33b24ae2` with `Build-Osprey.ps1 -VendorReader` and replaced the snapshot under the same tag. CHS tuning from
  raw needs the same.
- **Tuning** on `PLT1-D02-CATLAT-038`, GPU, 8 min from the search to the saved model: 30,769 training precursors
  (RT 27,177 peptide forms, MS2 15,614 spectra); RT R2 0.9923 pretrained to 0.9978 fine-tuned; MS2 median cosine
  0.9563 to 0.9687 (PCC 0.9526 to 0.9669). NCE 27 read from the file.
- **Prediction** (`--task PredictLibrary`, GPU): 6,178,116 of 6,178,120 precursors in 11 min. The list is the
  split-sized-master TSV's unique (stripped sequence, charge), `precursors.py`.
- **Library** `target+decoy+entrapment-20260817-tdp43tuned-split-sized-master` (UW8, under `sea-ad\lib`), assembled
  by `repredict_variant.py`; manifest, FASTA and `assign.tsv` from `-split-sized-master`.
- **Build check** (`check_build.py`): 1,544,823 targets, 1,544,566 entrapment, 3,088,727 decoys; the 4 precursors
  not predicted are 1 target and 3 decoys; no shared precursor differs in m/z, ProteinID or Decoy. RT correlation
  with the HeLa-tuned prediction 0.9909, RT maximum 27.15 vs 20.09 min; fragments per precursor 14.19 vs 14.62.
- **Search started 2026-12-27 01:00** on UW8: `Run-Tdp43.ps1 -Tag -tdp43tuned-split-boostoff -LibraryDir <the tuned
  library> -Threads 32 -ParallelFiles 2 -FdrBenchPass both -ProteinBoost off -KeepScoresParquet`, exe
  `_bin\cohorttuned-0b33b24ae2`, no spectra cache (raw read directly from the D: copy). Output
  `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-boostoff`;
  console `...\tuned\search-console.log`.

### 2026-12-27 - CHS tuned split library built on UW8 and placed on the share for MACS2

Requested by the MACS2 session (CHS raws are on UW8's D: from the DIA-NN run; MACS2 has only the caches).
Script `ai\.tmp\sessions\20261129-tdp43-uw8\tuned\Start-Chs-Library.ps1`, logs `chain-chs.log`, `chs-tune.log`,
`chs-predict.log`, `chs-assemble.log`, `chs-check_build.log` beside it. Ran while the TDP-43 search used the CPU.

- **Tuning run chosen: `EXP25033_2025us0061aX12_A.raw`**, started 2025-03-13 03:56. The acquisition runs from
  2025-03-08 22:37 to 2025-03-17 07:27 (time midpoint 03-13 03:02; the two letters alternate through plate 0061),
  and X12 is the letter-a run nearest the midpoint. The MACS2 session checked the plate 0061 layout: X12 is an
  XT NP A subject well, and letter a is NP A on that plate. Order of all 446 files:
  `ai\.tmp\sessions\20261129-tdp43-uw8\chs-raw-acq-order.txt`.
- **Tuning** (GPU; 26 min with the CPU shared): 28,911 training precursors (RT 26,177 peptide forms, MS2 11,747
  spectra); RT R2 0.9838 pretrained to 0.9979; MS2 median cosine 0.9609 to 0.9704. NCE 25 read from the file
  (TDP-43 27).
- **Prediction**: 6,177,600 of 6,178,120 precursors in 15 min; **520 not predicted** (124 targets, 146 entrapment,
  250 decoys; the first listed are 7 to 8 residue peptides such as ADPRNER, ADPRLVR). The log gives no reason;
  TDP-43 lost 4 and arm E-rev 934. Not investigated.
- **Build check**: no shared precursor differs in m/z, ProteinID or Decoy. RT correlation with the HeLa-tuned
  prediction 0.9780; **RT maximum 37.19 min vs 20.09** (TDP-43 27.15) although the training run's rt_max is 23.87,
  so the late end is extrapolated further than for the other cohorts. Worth a look at the first file's RT
  calibration before reading counts. Fragments per precursor 13.77 vs 14.62.
- **Library** `target+decoy+entrapment-20260817-chstuned-split-sized-master`: on UW8 under `sea-ad\lib`, and
  copied with `SHA256SUMS.tsv` to `U:\data\MacCoss\Osprey\lib-variants-chstuned\` (model `tune.model.zip` beside
  it). TSV SHA-256 `ee394f39...9144647`, 11,879,592,302 bytes.

### 2026-12-27 - CHS tuned split search started on MACS2

- **Library copied and checked**: all five files match the share's `SHA256SUMS.tsv`; now at
  `D:\Users\brendanx\test\osprey-runs\lib\astral\target+decoy+entrapment-20260817-chstuned-split-sized-master`.
- **Comparator library is the same assignment**: the deck's CHS cells came from MACS2's
  `lib\astral\target+decoy+entrapment-20260817-split-sized`, whose `assign.tsv`, `osprey_library_db_pairing.tsv` and
  `osprey_library_db_peptides.fasta` have the same SHA-256s as the `-split-sized-master` files the tuned library
  kept. Only RT and fragments differ between the two searches' libraries (the exe also differs; see the risk note).
- **Search** started 2026-12-27 02:14 with `Run-Chs.ps1 -LibraryBuild 20260817-chstuned-split-sized-master
  -ProteinBoost off -FdrBenchPass both -Threads 72 -ParallelFiles -1 -KeepScoresParquet`, model diagnostics on,
  exe `_bin\cohorttuned-0b33b24ae2` (Osprey v26.1.2.360). 446 inputs read from `.spectra.bin`; the comparator
  (`chs-446files-libdecoy-r1.0-defaultsplit-sized-off-n1128d-auto`) ran the same switches minus diagnostics and
  kept scores. Out dir `chs-seer\runs\chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`.
- **RT calibration on the same file is no worse** despite the extrapolated late end: `EXP25033_2025us0059aX13_A`
  pass 1 184 points (comparator 179), pass 2 378 (354); computed RT tolerance +/-0.56 min, under the 1 min floor.

### 2026-12-27 - CHS at 104 of 446 files: the apparent gain over the deck is the newer build; per file the tuned library is 4% below HeLa

Per-file first-pass count: `[COUNT] First-pass per-file model [...]: safeguard: model passes N target(s) at run q
0.01`, on the 104 files done at 06:14 (script `ai\.tmp\sessions\20261121-tdp43\perfile_compare.py`).

| Baseline (HeLa-tuned library) | Exe | Tuned / baseline, sum | Median per file | Files up | NP A (letter a) | NP B (letter b) |
|---|---|---|---|---|---|---|
| Deck cell, `chs-446files-...-split-sized-off-n1128d-auto` (MACS2) | n1128d | 1.130 | 1.120 | 104 / 104 | 1.136 | 1.113 |
| UW25 perfviz `chs-446files-...-uw25-split-sized-20261221_023721` | master 53e33a020e | **0.961** | 0.940 | 9 / 104 | 0.976 | **0.923** |

- The newer build alone moves the HeLa library from the deck cell up by 1.181x per file over all 446 files
  (446 / 446 up), and the final blib from 67,810 to 79,433 spectra. The deck's CHS cells predate that.
- The Osprey commits between 53e33a020e and 0b33b24ae2 are a reconciliation peak-width floor (#5099), diagnostics
  and release plumbing, none of which touches first-pass per-file scoring, so the UW25 row is effectively the
  same-exe control for this readout.
- Against it the CHS-tuned library (trained on one NP A subject well) is 2.4% lower on NP A and 7.7% lower on NP B.
  Hypothesis, untested: a model tuned on one nanoparticle's run fits the other worse.
- Caveat: UW25's copy of `-split-sized` was reported stale for split-entrapment FDP estimates; per-file target counts
  should not depend on that. FDP and the experiment-level counts wait for the end of the run (~19:30).
- Logs of all MACS2 full-cohort runs copied to `U:\data\MacCoss\Osprey\osprey-logs-macs2\{tdp43,sea-ad,chs}\`.

### 2026-12-27 - Correction: the previous entry compared across protein-boost settings; the tuned gain stands

The UW25 baseline ran `protein boost best` (the default of master 53e33a020e; its command line has no
`--protein-boost`), not boost off. Its per-file counts are **identical on all 446 files** to the deck's
`chs-446files-...-split-sized-best-n1128d-auto`, and both wrote 79,433 blib spectra. So there is no build effect
between n1128d and 53e33a020e and no spread between UW25 and the earlier measurements; the 1.181x was boost best vs
boost off (the per-file model's protein-best column), not the newer build. Strike the previous entry's conclusion.

Matched readout at 108 of 446 files, boost off on both sides: **the CHS-tuned library passes 13% more targets per
file than the HeLa library** (104 / 104 up, NP A +13.6%, NP B +11.3%), and is 4% below HeLa with boost best.
The remaining confound is the exe (n1128d vs 0b33b24ae2); FDP and experiment-level counts wait for the end of the run.

### 2026-12-27 - TDP-43 mid-run readout on UW8: tuned library +9.7% per file, exe confound removed

At 113 of 163 files (06:25). Scripts and logs in `ai\.tmp\sessions\20261129-tdp43-uw8\tuned\`
(`firstpass_compare.py`, `cal_compare.py`, `search-console.log`, `control2-console.log`).

- **Per-file first pass, boost off on both sides** (`model passes N target(s) at run q 0.01`), against the deck's
  `tdp43-163files-...-split-sized-off-n1128d-auto` (log on the share under `osprey-logs-macs2\tdp43\`): sum
  2,388,240 -> 2,620,530 (**+9.7%**), 113 / 113 files up, per file +4.4% to +13.1%, median +9.5%. The tuning run
  `D02-CATLAT-038` is +12.9%.
- **Same-exe control**: files A01 and A02 scored with the HeLa-tuned `-split-sized-master` library on
  `_bin\cohorttuned-0b33b24ae2`, boost off, give 21,312 and 19,189, identical to the n1128d deck run. The tuned
  run gives 23,731 and 20,740. So the exe does not move the boost-off first pass on TDP-43, and the deck's
  boost-off cells are valid comparators.
- **Best single feature** (`spec_match_prob_max`) passes 8.3% more with the tuned library (104 / 104 files up,
  measured against UW25's run; boost does not enter this count).
- **Calibration points are lower with the tuned library**: final median 391 vs 431 (lower in 91 of 113 files);
  first-attempt retries 65% vs 69%. No second-attempt failures. Not costing detections.
- An earlier comparison against UW25's `tdp43-163files-...-uw25-split-sized-20261218_175224` showed -7.2%; that
  run used `protein boost best`, so it is tuned boost off vs HeLa boost best, the same mismatch as the CHS entry
  above. The linked boost re-reads on the tuned library give the matched comparison.
- **Memory** (perfviz, `tdp43-search-perfviz.png`): PerFileScoring band level after the first 10 min, managed
  10-15 GB, private peak 21.4 GB; the RISING text verdict is the start-up ramp.
- Experiment-wide detections and FDP wait for the end of the run.

### 2026-12-27 - All three searches run boost off; the HRAM default is protein-best

The plan said "shipped defaults (protein boost off)"; that is wrong for HRAM data. At 0b33b24ae2,
`ResolutionDefaults.HRAM` and `UNIT_RESOLUTION` default to `ProteinBoost.best`; only `LEGACY` is off. All three
cohort searches (SEA-AD on UW25, TDP-43 on UW8, CHS on MACS2) were started with `-ProteinBoost off`. No restart is
needed: the protein-best column enters the first-pass per-file model, which is FDR-side and keyed in the FDR
validity key (`OspreyConfig.ProteinBest`), so a `-LinkFrom` re-read of each run's kept `.scores.parquet` with
`-ProteinBoost best` retrains it and gives the default cell. That re-read is the headline comparison against the
deck's `...-split-sized-best-...` cells.

### 2026-12-27 - Both readouts per cohort: boost off to completion, then the protein-best re-read

Each cohort's boost-off search runs to completion and is compared with the deck's boost-off cell; the protein-best
(HRAM default) re-read follows immediately and is compared with the deck's best cell. Re-read:
`-Task FirstPassFDR -LinkFrom <boost-off run> -ProteinBoost best`, same library, exe and threads. It is a true
boost-best result, because the linked `*.1st-pass.model.json` fail the protein-best validity term and each per-file
model is retrained with the column. The `(protein-best column Ns)` timing lines should show N above zero.
CHS on MACS2 is chained: `ai\.tmp\sessions\20261121-tdp43\launch-chs-cohorttuned-best.ps1` (pid 28928) waits for
`RUNNER_EXIT=0` from the boost-off run, writes `chs-cohorttuned-best-runner.log`, and outputs to
`chs-seer\runs\chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2-best`. UW8 (TDP-43) and UW25 (SEA-AD) were sent the same recipe.

### 2026-12-27 - Protein-best recipe corrected: `-LinkUpTo Features`, no `-Task`

`-Task FirstPassFDR` (previous entry) runs only that task on the HPC route and gives no second-pass cell. The deck's
best cells are second-pass results. Recipe now: no `-Task`, `-LinkUpTo Features -LinkFrom <boost-off run>
-ProteinBoost best`. That links each run's `calibration.json` and `features.parquet` (written by
`-KeepScoresParquet`), retrains every run's model with the protein-best column, and runs FirstPassFDR,
PerFileRescoring and SecondPassFDR as an ordinary run (`OspreyDatasetRun.psm1`, `-LinkUpTo` notes). The CHS waiter
was restarted with it (pid 47016). UW8 had already chained TDP-43 without `-Task` (all three FDR stages) and was
sent the `-LinkUpTo Features` form; UW25 (SEA-AD) was sent the correction.

### 2026-12-27 - TDP-43 schedule estimate on UW8 (written 07:10)

Estimates from stage timings of earlier TDP-43 runs, not measurements of this run. Naming: **HeLa-lib** is the
library trained on the HeLa regression data, **cohort-lib** the one trained on a run of the experiment.

| Step | Basis | Estimated end (2026-12-27) |
|---|---|---|
| Boost off, PerFileScoring | 127 of 163 at 07:07, about 2.85 min/file with 2 files at once | 08:50 |
| Boost off, FirstPassFDR + PerFileRescoring + SecondPassFDR | UW25's 30-thread TDP-43 run: 984 s + 6,341 s + 777 s, about 2 h 15 min | 11:15 |
| Boost off readout (detections, FDP, beside the deck's HeLa-lib cell) | about 30 min | 11:45 |
| Protein-best re-read, per-run model retrain from features (`-LinkUpTo Features`) | no TDP-43 timing; guessed 1.5 to 2.5 h from CHS's about 280 s per run | 12:45 to 13:45 |
| Protein-best re-read, the three FDR stages | same 2 h 15 min | 15:00 to 16:30 |
| Protein-best readout | about 30 min | 15:30 to 17:00 |

- The re-read starts by itself when the boost-off runner logs exit 0 (`Start-Tdp43-BestReread.ps1`, waiter pid
  71900, in `ai\.tmp\sessions\20261129-tdp43-uw8\tuned\`); out dir
  `tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-best`.
- May run longer than UW25's stages: this run reads .raw directly (no spectra caches), and rescoring reads all
  163 files in each of the two runs.
- Mid-run per-file first pass at 125 files, boost off both sides: cohort-lib +9.5% over HeLa-lib (125 / 125 up).

### 2026-12-27 - SEA-AD on UW25: schedule, and the boost-off per-file readout at 82 of 82 files

**Schedule (PT, estimates written 07:10).** All on `_bin\cohorttuned-0b33b24ae2`, 30 threads, runs under
`D:\test\osprey-runs\sea-ad\runs\` on UW25.

| Run | Folder | State | Complete numbers |
|---|---|---|---|
| Tuned, boost off | `seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2` | started 12/26 23:49; scoring ended 06:17; rescoring file 30 of 82 at 07:04 | exit 08:15-08:35, readout ~08:30 |
| Tuned, protein-best (`-LinkUpTo Features -LinkFrom` the run above) | `...-defaultcohorttuned-0b33b24ae2-best` | `-WhatIf` checked (164 files linked, "every run retrains its model"); starts when the boost-off run exits | ~4 h: 12:30-13:30 |
| HeLa-tuned control, boost off (`-split-sized-master`, fresh conversion, same exe and arguments, scores kept) | `...-defaulthelacontrol-0b33b24ae2` | started 07:04, shares the machine with the two above | mid to late afternoon (7h 22m alone on this machine) |
| HeLa-tuned control, protein-best re-read | not launched | would follow the control, ~4 h | evening, if wanted |

The protein-best estimate is 82 per-file model retrains at about 1.5 min each, then first-pass FDR, rescoring
(about 1 h) and the second pass. Launchers: `ai\.tmp\sessions\20261217-perfviz-uw25\arm-e\`
(`Start-SeaAdTunedBest.ps1`, `Start-SeaAdHelaControl.ps1`).

**Per-file first pass, boost off on both sides, all 82 files** (`model passes N target(s) at run q 0.01`;
`compare_calibration.py` in the same folder), against MACS2's decoy-study runs on the share
(`osprey-logs-macs2\sea-ad\seaad-82files-libdecoy-r1.0-defaultdecoyarm-{carafe,armErev}-off-a030342683`):

| | HeLa-tuned (arm A) | A01_005-tuned (arm E-rev) | Pool-04-tuned (this run) |
|---|---|---|---|
| First-pass targets, sum over 82 files | 4,012,524 | 4,311,998 (+7.5%) | 4,285,749 (**+6.8%**, 82 / 82 up, +3.6% to +11.2%) |
| RT fit residual SD, median (min) | 0.264 | 0.194 | 0.185 |
| Widest local RT tolerance, median (min) | 1.79 | 1.26 | 1.12 |
| Files with a first-attempt calibration retry | 10 | 14 | 19 |

- Pool-04-tuned vs A01_005-tuned: median -0.6% per file (13 / 82 up). The choice of tuning run inside the cohort
  moves the first pass by under 1%.
- Not a strict control: the two MACS2 runs searched the canonical library from mzML on `a030342683`; this run the
  split-sized library from .raw on `0b33b24ae2`. Same sequences and decoys; no scoring commit between the builds
  (53e33a020e..0b33b24ae2 has only the reconciliation width floor #5099, in a030342683 too, and diagnostics #5162).
  The control in the table above removes all three.
- An earlier comparison against UW25's 12/17 perfviz run showed -5.0% per file; that run was `protein boost best`,
  the same mismatch as the CHS and TDP-43 entries. Its RT calibration rows match arm A's.
- UW25's stale `-split-sized` conversion flagged the own half only (772,520 target-side and 772,353 decoy-side
  rows); the shared half read as targets. The deck's CHS Osprey count (79,126 real, 307 entrapment) was labelled
  by sequence from the pairing manifest (`count_blib_real.py`), not from that flag, so it is not affected.
- No boost-off split-sized HeLa run for SEA-AD is among the logs on the share (the 86,223-target comparator).
- UW25 perfviz series logs (nine runs, all three tools): `U:\data\MacCoss\Osprey\perfviz-series-20261217-uw25`.

### 2026-12-27 - CHS schedule estimate on MACS2 (written 07:15)

Estimates from this run's rate and the two n1128d CHS comparators' stage timings (`[TASK]` lines in their run.log:
scoring 15.7 h / 16.8 h for 446 files, then FirstPassFDR through SecondPassFDR 2.2 h / 2.0 h).

| Step | Basis | Estimated end (PT) |
|---|---|---|
| Boost off, PerFileScoring | 132 of 446 at 07:10 after 4 h 56 min, 26.7 files/h | 12-27 18:45 to 19:15 |
| Boost off, FDR stages + model diagnostics | comparator 2.2 h, plus about 0.3 h for diagnostics (comparator ran without) | 12-27 21:00 to 21:45 |
| Boost off readout (detections, FDP, by nanoparticle, beside the deck's HeLa-lib cell) | about 30 min | 12-27 22:15 |
| Protein-best, per-run model retrain from features (`-LinkUpTo Features`) | 446 retrains at about 224 s on 8 threads, about 9 at once on 72 threads | 12-28 00:00 to 01:15 |
| Protein-best, FDR stages + diagnostics | comparator 2.0 h + 0.3 h | 12-28 02:30 to 03:30 |
| Protein-best readout | about 30 min | 12-28 04:00 |

Waiter: `ai\.tmp\sessions\20261121-tdp43\launch-chs-cohorttuned-best.ps1` (pid 47016). No same-exe HeLa control is
scheduled for CHS; UW8's two-file TDP-43 control and UW25's SEA-AD control stand in for the exe question.

### 2026-12-27 - SEA-AD tuned, boost off: complete (exit 0, 8h 55m); protein-best re-read started 08:47

Run `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2` on UW25,
12/26 23:49 to 12/27 08:45 PT. No error or exception lines in `run.log`. Experiment-level lines from the three
boost-off logs (arm A and arm E-rev from `osprey-logs-macs2\sea-ad\...decoyarm-{carafe,armErev}-off-a030342683`):

| Boost off, 82 files | HeLa-tuned (arm A) | A01_005-tuned (E-rev) | Pool-04-tuned (this run) | Pool vs HeLa |
|---|---|---|---|---|
| First-pass target precursors at experiment q 1% | 86,637 | 90,720 | 91,232 | +5.3% |
| Spectra written to `out.blib` (second pass) | 86,615 | 90,708 | 91,224 | +5.3% |
| Target peptides at experiment q 1% | 77,371 | 81,011 | 81,558 | +5.4% |
| Protein groups at protein q 1% | 6,480 | 6,589 | 6,742 | +4.0% |

- Against the deck's boost-off split-sized cell (86,223 targets at q 1%): 91,224 is +5.8%.
- By sequence from the pairing manifest (`count_blib_real.py`): 90,801 real and 423 entrapment precursors,
  combined FDP 0.93% (entrapment x 2 / all). This is not the deck's weighted estimator; arm A and E-rev were
  0.83% and 0.85% on the canonical library. The halves, the weighted estimate and the intervals are for the
  MACS2 readout with the deck's scripts.
- Pool-tuned vs A01_005-tuned: +0.6% precursors, +0.7% peptides, +2.3% protein groups (153 groups).
- Outputs for the readout: `U:\data\MacCoss\Osprey\cohort-tuned\sea-ad\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`
  (`run.log`, both FDRBench TSVs with pairing manifests, the model-diagnostics JSONs and HTML,
  `out.2nd-pass.protein-entrapment.json`; UW25 scripts and chain logs under `uw25-scripts-logs`).
- Protein-best re-read (`-LinkUpTo Features -LinkFrom` this run, wrapper pid 21864) started 08:47; its log shows
  `protein boost best` and `Protein-best training column: on`. Estimate 12:30-13:30. The HeLa-tuned same-exe
  control (started 07:04) continues beside it.

### 2026-12-27 - TDP-43 boost off complete on UW8: cohort-lib +7.2% targets at q 1%, shared half unchanged

Run `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-boostoff`,
exit 0 after 10 h 21 min (PerFileScoring 27,677 s, FirstPassFDR 994 s, PerFileRescoring 8,021 s, SecondPassFDR
566 s). Reader `ai\.tmp\sessions\20261129-tdp43-uw8\tuned\read_fdp.py` over the experiment-wide `fdpViews` of the
two model-diagnostics JSON files; MACS2's `ci_fdp.py` intervals are not run here.

| Boost off, experiment-wide | HeLa-lib (deck, n1128d) | cohort-lib | Change |
|---|---|---|---|
| Target precursors at 1% experiment FDR (run.log "Across 163 files") | 58,273 | 62,461 | +7.2% |
| Kept at shared-half FDP 1% | 57,938 | 62,610 | +8.1% |
| Shared-half FDP at q 1% | 0.91% | 0.91% | none |
| blib spectra | 58,206 | 62,432 | +7.3% |

cohort-lib, pass 2 experiment-wide (pass 1 is within 20 targets and 0.01 points on every cell):

| q | Targets | Entrapment | Combined | Shared half | Own half | Weighted |
|---|---|---|---|---|---|---|
| 0.5% | 58,220 | 123 | 0.42% | 0.39% | 0.45% | 0.40% |
| 1% | 62,037 | 298 | 0.96% | 0.91% | 1.00% | 0.92% |
| 2% | 66,619 | 666 | 1.98% | 1.92% | 2.04% | 1.92% |

- Protein groups at q 1%: 4,667 target, 9 entrapment (combined FDP 0.39%). No HeLa-lib figure read here.
- The gain is well above the plan's 2% threshold and the shared-half FDP did not move, and the two-file same-exe
  control already matched the deck run, so no full same-exe HeLa-lib control is needed for boost off.
- Per-file first pass over all 163 files is in `search-console.log`; the mid-run figure was +9.5% at 125 files.
- **Outputs on the share**: `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-boostoff`
  (FDRBench pass 1 and 2 TSVs, the pass-1 pairing file, both model-diagnostics JSON files, the protein-entrapment
  JSON, the diagnostics HTML, `run.log`, `search-console.log`; 423 MB). Not read here: tail ratio, counting-noise
  intervals, RT window on the first file.
- **Protein-best re-read started 11:23** by the waiter, `-LinkUpTo Features`: 326 files linked, every run
  retrains its model (first two: 96 s and 92 s wall, protein-best column 2.6 s and 3.4 s, so the column is in
  use). First-pass per file 27,602 and 24,575 on A01 and A02. Estimated end about 16:15 (retrain about 2 h 10 min
  at two files at once, then the 2 h 40 min the FDR stages took in the boost-off run).

### 2026-12-27 - TDP-43 protein-best complete on UW8: cohort-lib +7.9% targets at q 1%, weighted FDP 1.07%

Re-read `D:\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-best`,
`-LinkUpTo Features` from the boost-off run, exit 0 after 4 h 56 min (11:23 to 16:19: model retrain 8,206 s,
FirstPassFDR 933 s, PerFileRescoring 8,101 s, SecondPassFDR 532 s). Reader `read_fdp.py`, pass 2 experiment-wide.

| Protein boost best, experiment-wide | HeLa-lib | cohort-lib | Change |
|---|---|---|---|
| Target precursors at 1% experiment FDR (run.log) | 67,266 (UW25, 53e33a020e) | 72,551 | +7.9% |
| blib spectra | 67,160 | 72,457 | +7.9% |
| Per-file first pass, sum over 163 files | 3,943,565 | 4,251,341 | +7.8% (163 / 163 up) |
| Weighted FDP at q 1% | 1.13% (deck, 2026-12-15 entry) | 1.07% | |

cohort-lib, pass 2:

| q | Targets | Entrapment | Combined | Shared half | Own half | Weighted |
|---|---|---|---|---|---|---|
| 0.5% | 68,404 | 135 | 0.39% | 0.76% | 0.03% | 0.48% |
| 1% | 72,132 | 311 | 0.86% | 1.66% | 0.06% | 1.07% |
| 2% | 76,517 | 640 | 1.66% | 3.15% | 0.17% | 2.04% |

- Kept at weighted FDP 1%: 71,912. Protein groups at q 1%: 4,961 target, 9 entrapment (boost off: 4,667 and 9).
- Boost best over boost off on cohort-lib: +16.2% targets at q 1% (62,461 to 72,551); on HeLa-lib the same step
  was +15.4% (58,273 to 67,266). The library gain and the boost gain add: the cohort-lib gain is about the same
  with the boost on (+7.9%) as off (+7.2%).
- The HeLa-lib FDP cell is the deck's; UW25's 2026-12-18 diagnostics JSON cannot supply it (entrapment ratio
  0.3336 and no placement split, the stale `-split-sized` copy noted in the CHS entry), so only its counts are
  used here. Counting-noise intervals and tail ratio are left to the combined readout.
- **Outputs on the share**: `U:\data\MacCoss\Osprey\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default-tdp43tuned-split-best`
  (same file set as the boost-off folder, plus `best-console.log`).
- Bonus re-read not run: the plan from the user for all three cohorts is boost off and protein-best only.
- Scores and features parquets of both runs are still on UW8's D: (not trimmed), in case the generated-decoy
  comparison in `TODO-20261226_osprey_swap_decoys.md` or another linked arm wants them.

### 2026-12-27 - SEA-AD tuned, protein-best: complete (exit 0, 8h 29m); the control's first pass equals arm A exactly

Run `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2-best` on UW25,
08:47 to 17:16 PT (`-LinkUpTo Features -LinkFrom` the boost-off run). No error lines. All 82 per-file models
retrained with the column: `(protein-best column Ns)` is 4.5 to 14.1 s on every file. It took twice the 4 h
estimate: PerFileScoring was 5h 21m (model retraining, beside the control on the same machine), FirstPassFDR
1h 05m, PerFileRescoring 1h 37m, SecondPassFDR 26m.

| Protein-best, 82 files | HeLa-tuned (UW25 12/17, `53e33a020e`) | Pool-04-tuned (this run) | Tuned vs HeLa |
|---|---|---|---|
| First-pass target precursors at experiment q 1% | 97,748 | 101,704 | +4.0% |
| Spectra written to `out.blib` (second pass) | 97,691 | 101,661 | +4.1% |
| Real / entrapment by sequence; combined FDP | 97,377 / 314; 0.64% | 101,322 / 339; 0.67% | |
| Target peptides at experiment q 1% | 86,908 | 90,482 | +4.1% |
| Protein groups at protein q 1% | 6,774 | 6,913 | +2.1% |

- Against the deck's boosted cell (97,351 at q 1%): 101,661 is +4.4%.
- The HeLa baseline is the perfviz run `runs\perfviz\seaad-raw-82files-libdecoy-r1.0-defaultuw25-split-sized-20261217_214521`
  (split-sized, .raw, protein boost best by default). Its exe predates the reconciliation width floor (#5099),
  which acts after the first pass, so the first-pass row is same-code and the second-pass rows are not strictly.
  Its stale library conversion does not enter these counts (labelled by sequence from the manifest).
- Combined FDP here is entrapment x 2 / all, not the deck's weighted estimator.
- Tuned library, best vs off: 91,224 -> 101,661 spectra (+11.4%); HeLa: 86,615 (arm A) -> 97,691 (+12.8%).
- **Same-exe control** (`...-defaulthelacontrol-0b33b24ae2`: HeLa-tuned `-split-sized-master`, fresh conversion,
  .raw, boost off, `0b33b24ae2`): first pass gives 86,637 target precursors at experiment q 1%, identical to
  MACS2's arm A (canonical library, mzML, `a030342683`). So library layout, input format and build do not move
  the boost-off first pass on SEA-AD, and arm A is a valid comparator. The control was rescoring file 41 of 82
  at 17:17; second-pass numbers about 18:30.
- Outputs for the readout: `U:\data\MacCoss\Osprey\cohort-tuned\sea-ad\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2-best`.
- Not launched: a protein-best re-read of the control (about 8 h at this pace). The 12/17 run stands in for it.

### 2026-12-27 - SEA-AD same-exe control, boost off: complete (exit 0); identical to arm A except protein groups

Run `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-libdecoy-r1.0-defaulthelacontrol-0b33b24ae2` on UW25,
07:04 to 18:09 PT (11h 04m, sharing the machine). HeLa-tuned `-split-sized-master`, fresh conversion (entrapment
flags 1,543,880 target-side and 1,543,612 decoy-side rows), .raw, `0b33b24ae2`, boost off. No error lines.

| Boost off, 82 files, split-sized, same exe | HeLa-tuned control | Pool-04-tuned | Tuned vs control |
|---|---|---|---|
| First-pass target precursors at experiment q 1% | 86,637 | 91,232 | +5.3% |
| Spectra written to `out.blib` | 86,615 | 91,224 | +5.3% |
| Real / entrapment by sequence; combined FDP | 86,254 / 361; 0.83% | 90,801 / 423; 0.93% | |
| Target peptides at experiment q 1% | 77,371 | 81,558 | +5.4% |
| Protein groups at protein q 1% | 6,575 | 6,742 | **+2.5%** |

- Precursors, peptides, blib peaks (7,100,699) and the real/entrapment split equal MACS2's arm A exactly, so the
  precursor-level result does not depend on library layout, input format or the build.
- Protein groups differ from arm A (6,480) because the split-sized layout assigns proteins differently. The
  earlier entry's protein row compared across layouts: the tuned gain in protein groups is +2.5%, not +4.0%.
- Combined FDP moves from 0.83% to 0.93% (entrapment 361 -> 423 while real rises 5.3%). Whether that exceeds
  counting noise is for the weighted estimate and `ci_fdp.py` in the MACS2 readout.
- Outputs: `U:\data\MacCoss\Osprey\cohort-tuned\sea-ad\seaad-raw-82files-libdecoy-r1.0-defaulthelacontrol-0b33b24ae2`.
- Scores parquet of all three UW25 runs is still on D: (about 570 GB in total), untrimmed until the re-reads are settled.

### 2026-12-27 - Deck-method readout of the tuned runs: Osprey best above DIA-NN, weighted FDP up on TDP-43

Counted with the deck's estimator (real precursors at q 1% from `fdrbench.pass2.tsv`; coverage-weighted
shared-half estimator B, own-run coverage, as on the scale slide) by `tuned_weighted.py`, which imports
`scale_weighted.py`. Log and table: `ai\.tmp\sessions\20261121-tdp43\tuned-weighted.{log,tsv}` on MACS2. The same
script reads the deck's HeLa-library best runs back exactly (97,377 at 1.01%, 66,908 at 1.14%).

| Arm | SEA-AD 82: kept | weighted (plain) | TDP-43 163: kept | weighted (plain) |
|---|---|---|---|---|
| HeLa-lib best (deck) | 97,377 | 1.01% (1.24%) | 66,908 | 1.14% (1.45%) |
| cohort-lib boost off | 90,801 | 0.94% (0.99%) | 62,133 | 0.89% (0.91%) |
| cohort-lib best | 101,322 | 1.07% (1.30%) | 72,146 | 1.32% (1.66%) |
| DIA-NN 2.7.0 (deck) | 99,189 | 0.87% | 68,010 | 1.10% |

- cohort-lib best vs DIA-NN: +2.2% (SEA-AD), +6.1% (TDP-43); both at a higher weighted FDP than DIA-NN.
- TDP-43 cohort-lib best reads 1.32% here, not the 1.07% of UW8's entry above: that was Osprey's diagnostics
  view, a different estimator. The deck's estimator is the one to quote; the counting-noise interval is not yet run.
- DIA-NN searched its own prediction from the FASTA (`library.predicted.speclib` in each run's `command.txt`), as
  did alphaDIA. Correction (2027-01-01): Radiant did not. Its container (Radiant 3.0.0 + Fulcrum) has no library
  predictor, and on UW25 it searched the converted HeLa-tuned Carafe split-sized library, the one Osprey searched before
  cohort tuning (`TODO-osprey_radiant_perf_comparison.md`, Conditions). So Radiant carried the HeLa-tuned library too.
- Correction slides added after `detections` and `detections-chart` in the UW25 performance deck
  (`detections-tuned`, `detections-chart-tuned`); bonus 6 not re-run, shown as its HeLa-library figure.
  CHS slide waits for the CHS protein-best run.

### 2026-12-27 - CHS tuned boost off complete on MACS2: +10.0% at the deck's estimator, weighted FDP 0.79% -> 0.92%

Run `D:\Users\brendanx\test\osprey-runs\chs-seer\runs\chs-446files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2`,
exit 0 after 17 h 52 min (02:14 to 20:07; FirstPassFDR 3,009 s, PerFileRescoring 11,822 s, SecondPassFDR 1,721 s).
run.log: 74,668 target precursors at 1% experiment FDR; 74,643 blib spectra. Deck-method readout
(`ai\.tmp\sessions\20261121-tdp43\chs-tuned-weighted.log`):

| CHS 446, boost off | Kept at q 1% | weighted (plain) shared-half FDP |
|---|---|---|
| HeLa-lib (deck, n1128d) | 67,527 | 0.79% (0.82%) |
| cohort-lib (0b33b24ae2) | 74,286 (+10.0%) | 0.92% (0.97%) |

- Exe differs (n1128d vs 0b33b24ae2); the SEA-AD and TDP-43 same-exe controls show the exe does not move the
  boost-off result, and no CHS control was run.
- Boost off, weighted FDP with the tuned library vs the deck: SEA-AD 0.77% -> 0.94%, TDP-43 0.89% -> 0.89%, CHS
  0.79% -> 0.92%. Hypothesis, untested: shuffled entrapment is predicted as well as the targets by a tuned model,
  so entrapment gains alongside the targets.
- Protein-best re-read started 20:07 by the waiter (`chs-cohorttuned-best-runner.log`).

### 2026-12-28 - SEA-AD on UW25: HeLa-tuned control, protein-best re-read (same exe as the tuned run)

- `seaad-raw-82files-libdecoy-r1.0-defaulthelacontrol-0b33b24ae2-best`, `-LinkUpTo Features` from the boost-off
  control, exe `cohorttuned-0b33b24ae2`, exit 0, 6h 11m (the machine was shared), settings line `protein boost
  best`, protein-best column timed on all 82 files.
- First pass 97,748 targets at experiment q 1% (the 12/17 perfviz run on exe 53e33a020e: 97,748, identical).
  `out.blib` 97,663 = 97,349 real + 314 entrapment (combined 0.64%); 86,892 peptides; 6,774
  protein groups.
- **Tuned against HeLa-tuned, protein-best, same exe and layout**: precursors 101,322 against 97,349 (+4.1%),
  peptides 90,482 against 86,892 (+4.1%), protein groups 6,913 against 6,774. Boost off was +5.3% / +5.4%.
- Outputs copied to `U:\data\MacCoss\Osprey\cohort-tuned\sea-ad\<run>`.

### 2026-12-28 - CHS protein best on the tuned library: 85,636, +8.2% over the HeLa library

The protein-best re-read (`-LinkUpTo Features` from the tuned boost-off run, master 0b33b24ae2) exited 0 at 02:27
after 6 h 19 min on MACS2. Deck-method readout (`chs_tuned_weighted.py`, `chs-tuned-weighted.tsv` and `.log` in
`ai/.tmp/sessions/20261121-tdp43` on MACS2):

| Arm | Kept | E_sh | E_own | Plain | Weighted (own) |
|---|---|---|---|---|---|
| HeLa library, boost off (deck) | 67,527 | 139 | 144 | 0.82% | 0.79% |
| HeLa library, best (deck) | 79,126 | 297 | 10 | 1.50% | 1.19% |
| Tuned, boost off | 74,286 | 181 | 176 | 0.97% | 0.92% |
| Tuned, best | 85,636 | 341 | 18 | 1.59% | 1.26% |

- Tuned best is 5.4% above DIA-NN 2.7.0's 81,263 on the CHS slide (DIA-NN predicting from the FASTA); combined FDP,
  the CHS slide's measure, 0.84% against DIA-NN's 0.34%.
- All three cohorts now: tuned best gains 4.1% (SEA-AD), 7.8% (TDP-43) and 8.2% (CHS) over the HeLa library, and
  the weighted FDP rises 0.06, 0.18 and 0.07 points.
- Correction slide `chs-detections-chart-tuned` added after `chs-detections-chart` in the performance deck.
- Both CHS tuned runs were trimmed to every 10th file's per-file parquet to free D: for the swap-decoy arms, so a
  bonus-6 test on this library needs a new boost-off run.

### 2027-01-01 - Radiant on SEA-AD 82 with the cohort-tuned and the DIA-NN libraries (UW25)

Same Radiant image (`sha256:249f0e9b...`), config and Fulcrum threshold 0.01 as `radiant-split-sized-82-uw25-20261220_061031`;
split-sized entrapment; readout `make_protein_fasta.py split` + Fulcrum-only + `read_radiant_placement.py`,
unique real precursors at experiment-wide q 1%.

| Library searched by Radiant | Real | E own / on | Combined | Own half | Target half | Weighted | Wall |
|---|---|---|---|---|---|---|---|
| HeLa-tuned Carafe (12/20) | 83,360 | | | | | 0.89% | 7h 28m |
| Cohort-tuned Carafe (`convert_library.py`) | 92,208 | 49 / 233 | 0.61% | 0.21% | 1.01% | 0.75% | 6h 27m |
| DIA-NN 2.7.0 `library.predicted.speclib` | 85,084 | 39 / 162 | 0.47% | 0.18% | 0.76% | 0.58% | 5h 56m |

- Cohort-tuned against HeLa-tuned in Radiant: +8,848 real precursors (+10.6%) at a lower weighted FDP.
- DIA-NN arm: speclib exported with `diann.exe --lib X --gen-spec-lib --out-lib`, converted by `diann_lib_to_radiant.py`.
  106 of 3,081,739 precursors had no peptide in the Carafe reference and were dropped from `precursors.parquet`
  (labels and ratios only; the searched `library.tsv` kept them).
- `precursors.parquet` is written by no repo script; `make_precursors.py` (session folder and share) builds it.
- One estimator for both tools (`equal_fdp.py`: labels from the manifest and `assign.tsv`, coverage against library
  precursors per protein, walked in q order). Real precursors at q 1% (weighted) / at weighted 0.5% / at target-half 1%:
  Osprey cohort-tuned best 101,322 (0.86%) / 96,324 / 99,312; boost off 90,801 (0.93%) / 84,919 / 90,957;
  Radiant cohort-tuned 92,208 (0.75%) / 88,023 / 91,996; Radiant DIA-NN library 85,084 (0.58%) / 83,761 / 85,084.
  The Fulcrum report stops at q 0.01, so Radiant cannot be walked up to a weighted FDP of 1%. Osprey best reads 0.86%
  here against 1.07% from `tuned_weighted.py`, whose coverage denominator is scored, not library, precursors.
- Peak memory 32.9 / 32.6 GB; library load 104 s median of 267 / 248 s per file. Machine load logged per minute.
- Runs: `D:\test\osprey-runs\sea-ad\runs\perfviz\radiant-{seaadtuned-82-uw25-20270101_085235,diann-82-uw25-20270101_153119}`
  (+ `-fulcrum-split-fdr01`). Readouts and logs: `U:\data\MacCoss\Osprey\perfviz-series-20261217-uw25\radiant-libs-20270101\`.
- Started 21:38 PT at MACS2's request: cohort-tuned protein-best with `OSPREY_GBT_PREFILTER_SIZE=3000000`,
  `OSPREY_GBT_PREFILTER_Q=0.5`, exe `cohorttuned-0b33b24ae2`, tag `cohorttuned-0b33b24ae2-best-prefq50`.

### 2027-01-02 - SEA-AD cohort-tuned protein-best with the wider round-2 training pool (UW25, MACS2's request)

`OSPREY_GBT_PREFILTER_SIZE=3000000 OSPREY_GBT_PREFILTER_Q=0.5`, otherwise the 101,322 row's recipe (exe
`cohorttuned-0b33b24ae2`, `-LinkUpTo Features`), exit 0, 5h 16m. Read with `equal_fdp.py` (and `at_fdp.py`).

| Pass 2, 82 files | prefq50 | Baseline (200k round 2) | Change |
|---|---|---|---|
| Real precursors at q 1% | 102,878 | 101,322 | +1.5% |
| Entrapment own / on target at q 1% | 7 / 375 | 8 / 331 | |
| Combined / target half / weighted at q 1% | 0.74% / 1.45% / 0.96% | 0.67% / 1.30% / 0.86% | |
| Real at weighted FDP 0.5% | 97,168 | 96,324 | +0.9% |
| Real at weighted FDP 1% | 103,248 | 102,752 | +0.5% |
| Real at target-half FDP 1% | 99,256 | 99,312 | -0.1% |
| Protein groups at protein q 1% (entrapment) | 6,984 (7) | 6,905 (8) | |

- Round-2 pool per file: mean 527,305 rows (274,878 targets) against 199,999; final "% of training targets at 1% FDR"
  mean 21.5% against 53.8%. The q <= 0.5 cut admits about 166k-183k targets per file.
- The +13.1% MACS2 measured on Apex 12 SPD does not carry over: on SEA-AD the gain at a matched FDP is under 1%.
- Run `D:\test\osprey-runs\sea-ad\runs\seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2-best-prefq50`;
  outputs in `U:\data\MacCoss\Osprey\cohort-tuned\sea-ad\`, readouts in
  `U:\data\MacCoss\Osprey\perfviz-series-20261217-uw25\radiant-libs-20270101\`.

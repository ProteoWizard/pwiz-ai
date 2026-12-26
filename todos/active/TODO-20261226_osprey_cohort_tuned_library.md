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

## Plan (MACS2; a full SEA-AD search with `--parallel-files` is about 3 h)

- [ ] Question 1 from existing outputs (A and E-rev runs, the A01_005 training set from `arm-e/tune`)
- [ ] Check the HeLa `_55` run's LC method against SEA-AD's
- [ ] Tune on a mid-series SEA-AD pool (about 1 h); re-predict the canonical set and the split-sized variant
- [ ] Shipped defaults, split-sized, 82 files: canonical (HeLa) vs A01_005-tuned vs pool-tuned, one exe for all three
- [ ] Compare the pool-tuned and A01_005-tuned results: if they agree, the choice of run inside the cohort hardly
      matters and the recipe is "tune on a pool"
- [ ] TDP-43 and CHS: tune on a pool or mid-series run, headline pair only (split-sized vs single-peptide, boost on)
- [ ] Decide which existing results to re-run and which to qualify; record the recipe in
      `ai/docs/osprey-library-generation-guide.md` and the cohort READMEs

## Progress Log

### 2026-12-26 - Opened from decoy-study arm E-rev

Found while reading arm E-rev: the canonical library's models were tuned on the regression-set HeLa run, and a
SEA-AD-tuned model gives +5.1% at measured FDP 1% with calibration unchanged. The provenance correction is in
`ai/scripts/Osprey/SEA-AD/README.md` and `ai/docs/osprey-large-datasets.md` (pwiz-ai 5b08d855 and its parent).
Work starts after the decoy study completes.

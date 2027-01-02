# Close Osprey's first-pass time and disk gap to Radiant

**Status**: Backlog. Written 2026-12-21 on BRENDANX-UW25 (Brendan), from the UW25 perfviz series
(Osprey vs DIA-NN vs Radiant on SEA-AD and TDP-43). CHS 446 figures added 2026-12-26 when the series finished;
the series write-up is `D:\test\osprey-runs\perfviz-series-20261217\FINDINGS.md`.
**Module**: `osprey`
**Related**:
[TODO-20261125_osprey_diagnostics_after_per_run_models-scores_parquet_reduction.md](../active/TODO-20261125_osprey_diagnostics_after_per_run_models-scores_parquet_reduction.md)
(shrinking the stub), [TODO-20261213_osprey_stub_one_run_q.md](../active/TODO-20261213_osprey_stub_one_run_q.md)
(#5150, one run q-value in the stub), [TODO-20261214_osprey_memory_for_time.md](../active/TODO-20261214_osprey_memory_for_time.md),
`ai/scripts/Osprey/Radiant/README.md` (how to run Radiant; licence note).
**Deck**: https://claude.ai/artifact/6ZEbrv7rUyV9hqf9d2SaeE (private to Brendan; ask him to share it).

## Why

Performance work on Osprey has been measured against DIA-NN only. Radiant (Seer Radiant DIA 3.0.0 + Fulcrum,
free and open source) is a second reference, and on per-file work it is well ahead of Osprey once its
per-file library reload is discounted. On disk it writes about a quarter of what Osprey writes. For Osprey to
be a comparable choice among DIA search tools, both gaps need closing, and Radiant should be in the
comparison from now on.

**Licence**: benchmarking Radiant and reading its logs and output files is fine. Do not copy Radiant code into
Osprey. Everything below comes from logs and output files only.

## Conditions

BRENDANX-UW25: i9-14900 (32 logical), 64 GB RAM, raw files and output on local D:. Same split-sized library
(6,175,389 precursors: 3,088,004 targets + 3,087,385 library decoys; Radiant gets the targets and makes its own
decoys). Cold file cache before every run. Osprey master 53e33a020e (v26.1.1.350), 30 threads, sanctioned
runners. Radiant in the vendor container under WSL2 (56 GB), 32 threads, Fulcrum threshold 0.01.

## Whole-run results

| | Osprey | DIA-NN 2.7.0 | Radiant |
|---|---|---|---|
| SEA-AD (82) wall | 7h 22m | 12h 45m | 7h 28m |
| SEA-AD peak memory | 23.0 GB | 28.4 GB | 34.8 GB |
| SEA-AD disk at peak | 13.5 GB | 7.2 GB | 3.1 GB |
| TDP-43 (163) wall | 15h 42m | 19h 58m | 12h 57m |
| TDP-43 peak memory | 23.2 GB | 29.3 GB | 30.0 GB |
| TDP-43 disk at peak | 19.5 GB | 5.6 GB | 3.5 GB |
| CHS (446) wall | 40h 00m | 57h 32m | 31h 49m |
| CHS peak memory | 23.0 GB | 64.4 GB | 25.0 GB |
| CHS disk at peak | 48.1 GB | 14.7 GB | 7.3 GB |
| CHS real precursors at q 1% | 79,126 | 81,263 | 69,257 |
| CHS entrapment precursors (combined FDP) | 307 (0.77%) | 137 (0.34%) | 378 (1.09%) |

The CHS FDP is the plain combined estimate (entrapment x 2 over all reported), not the coverage-weighted
shared-half estimate. On CHS Osprey through first-pass FDR is 35h 10m; rescoring plus second-pass FDR add 4h 50m.
Radiant's CHS search is 31h 28m (median 248 s per file, 143 s of it the library read: 17.8 h in total) and
Fulcrum 21m 11s. DIA-NN's 64.4 GB is its final cross-run step, above the machine's 63.7 GB of RAM.

Radiant has no second per-file pass. Osprey through first-pass FDR is 6h 13m (SEA-AD) and 13h 43m (TDP-43);
rescoring plus second-pass FDR add 1h 09m and 1h 59m.

Radiant launches one `RadiantDIA` process per raw file and re-reads the library each time (145 s per file:
3h 18m of the SEA-AD run, 6h 32m of TDP-43). Its paper reports runtime on about 100 HPC nodes (Mike), which
fits that design. Loading the library once, Radiant would finish SEA-AD in about 4h 10m and TDP-43 in about
6h 25m.

## Per-file breakdown, first pass (median seconds per file)

| Stage | Osprey TDP-43 | Radiant TDP-43 | Osprey SEA-AD | Radiant SEA-AD |
|---|---|---|---|---|
| Library read | 0 (once, 51 s) | 144 | 0 (once) | 145 |
| Raw file read | about 16 (waited) | 41 | about 14 (waited) | 45 |
| Calibration | 14 | 9 | 8 | 8 |
| Candidate scoring | 193 | 56 | 144 | 76 |
| Per-file model | 71 | 6 | 92 | 12 |
| Total | 300 | 273 | 262 | 312 |
| Total without library read | 300 | about 123 | 262 | about 161 |

## Findings

1. **Candidate scoring is 1.9x to 3.4x slower in Osprey.** Both tools use 12 fragments per precursor and
   similar retention-time windows (first TDP-43 file: Radiant +/-62 s, Osprey +/-69 s). Osprey's window threads
   are 92% busy, so it is work per candidate, not idle time. What that work consists of is not yet measured;
   profile Osprey's coelution scoring on one file to find it.
2. **Osprey's scoring time does not follow detections.** It is slower on TDP-43 (193 s) than SEA-AD (144 s)
   although fewer candidates get a scored peak (median 3.55 million vs 4.45 million). Radiant goes the other
   way (56 s vs 76 s). Unexplained; first guess is wider RT tolerance from TDP-43's weaker calibrations
   (112 calibration retries in that run). Not checked.
3. **The per-file model is 8x to 12x more expensive in Osprey, because of row count.** Radiant keeps only
   candidates passing a loose 50% FDR cut on a simple score (median 87,000 rows TDP-43, 174,000 SEA-AD) and
   trains a small neural net ensemble on them. Osprey trains gradient-boosted trees in two rounds with 3-fold
   cross-validation (300,000 then 200,000 rows; 59 to 76 s of training) and scores every candidate with a peak.
4. **The stub's row count is the disk difference.** A CHS `.scores.parquet` (`osprey.feature_columns: stub`,
   no features written): 13 columns, 3,112,438 rows, 92 MB, about 30 bytes per row. Rows are every candidate
   with a scored peak, about half the library, so the file scales with the library, not with detections.
   Radiant's per-file `.radiantDIA` (parquet) is 46 columns but about 188,000 rows, 45 MB. At 30 bytes per row
   a stub with that many rows would be about 6 MB.
5. **Where the stub's bytes are**: `fragment_coelution_sum` + `score` 41.9 MB; `run_precursor_q` +
   `run_peptide_q` + `protein_best` 33.6 MB; `apex_index` + `start_span` + `end_span` 17.1 MB; ids, charge,
   decoy flag and the RT table 3.7 MB. Five double columns are 78% of the file.
6. **`.model.json` is a second per-file cost**: about 4.7 MB per file (215 MB for the first 46 CHS files),
   about 2.1 GB over 446 files.
7. **Osprey is ahead on raw reading**: it reads the next file in the background, so scoring waits about 15 s
   where Radiant spends 41 to 45 s.
8. **Radiant frees everything between files** (0.4 GB floor, peaks of 16 to 35 GB per file), a consequence of
   one process per file. Its Fulcrum step took 12m 26s / 22.4 GB at 82 files, 11m 18s / 21.5 GB at 163 and 21m 11s / 20.2 GB at 446, so neither
   Radiant nor Osprey (23.0, 23.2, 23.0 GB) shows memory growth with file count; DIA-NN does.

## Questions for the next session

- Can the stub hold only rows that could still matter downstream (a loose per-run cut, as Radiant does),
  and what do FirstPassFDR, rescoring and the diagnostics need from the rows that would be dropped?
- Would training and scoring the per-file model on a pre-filtered set cut the 71 to 92 s without moving
  results? The entrapment oracle decides, not parity.
- Why is coelution scoring slower on TDP-43 than SEA-AD (finding 2)? Profile one file of each.
- What is the per-candidate cost in coelution scoring made of, now that features are 70 and not written?
- This compares time and disk only. Detections at matched error (UW8's detections slides in the deck) are the
  other half and must be read alongside any change here.

## Evidence on disk (BRENDANX-UW25)

- Series folder, plots and summaries: `D:\test\osprey-runs\perfviz-series-20261217\` (`<cohort>-<tool>.png`,
  `.html`, `-summary.txt`; `chain*.log`; `<cohort>-radiant-perfile.tsv`).
- Osprey: `D:\test\osprey-runs\sea-ad\runs\perfviz\seaad-raw-82files-libdecoy-r1.0-defaultuw25-split-sized-20261217_214521\run.log`,
  `D:\test\osprey-runs\tdp43-plasma-ev\runs\perfviz\tdp43-163files-libdecoy-r1.0-defaultuw25-split-sized-20261218_175224\run.log`.
- Radiant: `D:\test\osprey-runs\sea-ad\runs\perfviz\radiant-split-sized-82-uw25-20261220_061031\` and
  `D:\test\osprey-runs\tdp43-plasma-ev\runs\perfviz\radiant-split-sized-163-uw25-20261220_133830\`
  (`run.log`, `run.perf.log`, `results\radiant-results\*.raw.log` and `*.radiantDIA`).
- DIA-NN: `diann-split-sized-82-uw25-20261218_050732` and `diann-split-sized-163-uw25-20261219_093414` under
  the same `runs\perfviz` folders.
- CHS: `D:\test\osprey-runs\chs-seer\runs\perfviz\chs-446files-libdecoy-r1.0-defaultuw25-split-sized-20261221_023721\`
  (intermediate files were removed when the run exited 0; the stub figures in finding 4 were read mid-run),
  `diann-split-sized-446-uw25-20261222_183720` and `radiant-split-sized-446-uw25-20261225_040911` beside it.
- The per-file medians came from a session script, `ai\.tmp\sessions\20261217-perfviz-uw25\compare_perfile.py`
  (not committed; it greps `[TIMING]` lines in Osprey's log and the stage stamps in Radiant's per-file logs).
  Move it to `ai/scripts/Osprey/Radiant/` if the comparison is repeated.

## Radiant bisection (2027-01-01)

Radiant leads Osprey on one private collaborator dataset when both search the same Carafe library. That data is
unpublished, so its results, file names and counts stay out of this repository. The bisection notes are in
`notes\radiant-bisection.md` beside the dataset on U:. Radiant's licence adds the Commons Clause to
Apache 2.0, so we use the ideas, never the code.

Leads under test. Each needs an entrapment check before any default changes:
- The cap on Osprey's RT window (`OSPREY_MAX_RT_TOLERANCE`, local branch only) matters only where the computed
  window passes 3 min. Cohort runs (SEA-AD, TDP-43) never reach it.
- The protein-best second-round training pool: every peak above q 50% (`OSPREY_GBT_PREFILTER_SIZE=3000000`,
  `OSPREY_GBT_PREFILTER_Q=0.5`) instead of 200,000 rows. The first entrapment checks are running: SEA-AD on UW25,
  and Stellar library decoys plus entrapment on MACS2.
- Stellar library decoys plus entrapment (regression data, 3 files, MACS2, 2 Jan). The q50 pool grew only from
  200,000 to about 370,000 peaks, and nothing moved:
  - experiment q 1%: 40,976 default vs 40,826 q50;
  - measured FDP at q 1%: 0.17% for both;
  - precursors at a measured FDP of 1%: 47,845 vs 47,918 (pass 1, combined estimator, r = 1.0).
  No inflation, but a weak test, because the pool barely grew. Other runs where the pool stays small behave the
  same, within 1.5%. The pool grows only where many candidates pass q 50%, so SEA-AD on UW25 is the decisive
  check. Script: `ai/.tmp/sessions/20261121-tdp43/bisect/stellar_fdp.py` (runs in the MACS2 test area).
- TDP-43, 11 files (every 16th), Arabidopsis library decoys, protein-best (UW8, 2 Jan; runs
  `tdp43-11files-libdecoy-r1.0-default-arab-gate{,-q50}` on UW8): at q 50% the round-2 pool shrank from 200,000
  to 88,000-213,000 per file (mean about 162,500), because these files have few peaks at q 50%.
  - T at q 1%: 38,839 → 38,489 (−0.9%).
  - FDP at q 1%: weighted 0.95% → 1.01%; shared-half 1.45% → 1.54%.
  - T at shared-half FDP 1%: 37,456 → 37,128.
  A q-only rule therefore shrinks the pool on sparse files. Any change needs a floor of the current 200,000:
  round-2 pool = max(200,000, peaks at q 50%). An arm at q 80%, where the pool does grow, is queued on UW8.
- SEA-AD, 82 files, protein-best, same library and exe as the baseline (UW25, 2 Jan, 5 h 16 m; run
  `seaad-raw-82files-libdecoy-r1.0-defaultcohorttuned-0b33b24ae2-best-prefq50`; readouts `equal-fdp-prefq50.log`,
  `at-fdp-prefq50.log` under `radiant-libs`). The round-2 pool grew about 2.6x (a mean of 527,305 rows against
  200,000), and the gain at matched measured error is small:

  | | prefq50 | baseline |
  |---|---|---|
  | T at q 1% | 102,878 | 101,322 (+1.5%) |
  | weighted / target-half FDP at q 1% | 0.96% / 1.45% | 0.86% / 1.30% |
  | T at weighted FDP 0.5% | 97,168 | 96,324 (+0.9%) |
  | T at weighted FDP 1% | 103,248 | 102,752 (+0.5%) |
  | T at target-half FDP 1% | 99,256 | 99,312 (−0.1%) |
  | protein groups at 1% | 6,984 | 6,905 |

  - Most of the gain at q 1% is looser error, not more identifications.
  - Round 2 ends at 21.5% of training targets at 1%, against 53.8% for the baseline.
  - Hypothesis under test: the gain is large only where the default 200,000-row pool is saturated with confident
    targets, so the model rarely sees the borderline. UW25 is correlating per-file saturation with per-file gain
    from the existing logs.
- TDP-43, 11 files, at q 80% (UW8, `...-arab-gate-q80`). The round-2 pool grew to 305,000-773,000 (a mean of
  about 578,000, or 2.9x), and the result is neutral. Baseline → q80:
  - T at q 1%: 38,839 → 38,832;
  - shared-half FDP at q 1%: 1.45% → 1.49%;
  - T at shared-half FDP 1%: 37,456 → 37,480;
  - T at shared-half FDP 0.5%: 34,903 → 35,215 (+0.9%);
  - wall time: 37.1 → 40.9 min.
  So on cohort data a larger pool costs nothing in error and buys little, provided it never falls below 200,000.
- Per-file saturation test on SEA-AD (UW25, from the two run logs; `radiant-libs\pool-saturation.tsv`). The
  files whose default pool was most saturated gain most. Saturation is the baseline round-2 final "% of training
  targets at 1%". The gain is the change in the file's own run-level count.
  - Spearman rho is +0.57. The top quartile of saturation (61-73%) gains +1.9%, and the bottom quartile
    (31-47%) gains +0.6%. Over all files the mean gain is +1.1% (−0.6% to +4.6%).
  - Saturation and file size cannot be separated here (rho 0.995): the pool is a fixed 200,000, so saturation
    is the file's ID count over about 107,000 pool targets.
  - Even the most saturated files gain 2-5%, so saturation alone does not explain a 13% gain on larger files.
  - Candidate rule to test: round-2 pool = max(200,000, k × round-1 targets at 1%), or pool size scaled with
    the file's ID count, rather than a fixed q.
- On that dataset, most precursors that only Radiant finds sit on the same peak as in Osprey and score lower.
  The gap is in rescoring, not peak picking.

#### SEA-AD at equal measured error (UW25, one script for both tools, `radiant-libs\equal_fdp.py`)

Weighted FDP 0.5% (the highest point both reach): Osprey cohort-tuned protein-best 96,324, Radiant arm 1 (split
FASTA) 88,023. Target-half FDP 1%: 99,312 vs 91,996 (+8.0% Osprey). On SEA-AD, Osprey leads, so Radiant's
advantage is specific to the private dataset below.

#### Radiant's rescoring, read from source (ideas only, no code copied; notes in `ai/.tmp/agent-radiant-features-status.md`)

- The NN is an MLP with 3 hidden ReLU layers, about 150 inputs, BCE loss and 24 fixed epochs. It uses 4 folds by
  default, grouped by peptide family (I/L merged, mods stripped), and a target shares its decoy's fold. No row is
  scored by a model that trained on it.
- Training pool: every row, target or decoy, above the DiscriminantScore at separate-list q 50% (at least 50,000
  rows). Labels are target vs decoy across the whole pool. Osprey's Percolator takes only targets at q 1% as
  positives.
- DiscriminantScore: a Fisher LDA on 37 features, fitted once on all pairs.
- q-values: separate-list (D+1)/T within one run, at precursor level, without pairwise target-decoy competition.
  Pairs from library decoys count as decoys on both sides. Fragment competition deduplicates targets and decoys
  alike, with ties going to the decoy. Nothing found that inflates counts at a nominal 1%, which agrees with
  UW25's SEA-AD entrapment (0.75% weighted at Radiant's 1%).
- Inputs with no Osprey counterpart:
  - the amino-acid composition (26 counts);
  - the absolute predicted RT;
  - the apex-RT gap to the same peptide at other charges;
  - the target-minus-partner-decoy score difference;
  - the LDA score as an input;
  - window position, ion counts and matrix sparsity.
- Osprey has inputs Radiant lacks: xcorr and hyperscore, median polish, time-correlation and heavy-isotope fragment
  traces.
- Candidate experiments for Osprey: the same inputs as hypotheses, and a training pool of every target, not only
  targets at q 1% (`OSPREY_FDR_TRAIN_FDR`, arm t-pos05 in flight).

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

## Detections on the same library: Radiant ahead on some arms (2027-01-01, proposal to bisect)

Radiant (3.0.0 + Fulcrum, fdr 0.01) searched the Carafe libraries that Osprey searches, converted by
`convert_library.py`, so library and engine can be separated for the first time.

Apex tech-note triplicates on MACS2, per-run mean at q 1%. The Osprey column is the ft25 run, which searched the
same `*-tuned.predicted.blib` file (its run log names the library). Counts by `technote/radiant_counts.py`
(tables `U:\data\MacCoss\Osprey\apex-technote\results\radiant-carafe-*-counts.tsv`):

| Arm | Protein groups: Radiant DIA-NN lib / untuned Carafe / tuned Carafe / Osprey tuned | Peptides: same order |
|---|---|---|
| FAIMS 10 ng | 6,560 / 6,545 / 6,786 / 6,588 | 40,322 / 40,302 / 43,620 / 44,029 |
| FAIMS 100 ng | 6,825 / 6,986 / 7,234 / 6,874 | 49,093 / 50,570 / 54,944 / 52,237 |
| No FAIMS 200 ng 12 SPD | 8,102 / 8,091 / 8,236 / 8,310 | 101,290 / 99,779 / 105,029 / 87,022 |

- Tuning, not library source, moves Radiant: untuned Carafe is within -1.5 to +3% of the DIA-NN library.
- Same tuned library, Radiant against Osprey: protein groups +3.0%, +5.2%, -0.9%; peptides -0.9%, +5.2%, +20.7%;
  precursors at 200 ng 118,517 against 98,383.
- These libraries have no entrapment, so each tool is read at its own q. Radiant counts a protein group in a run
  when it has a precursor at run q 1% and global group q 1% (Fulcrum writes no per-run group q).

SEA-AD 82 files on UW25, cohort-tuned library, with entrapment (split FASTA readout, coverage-weighted):
Radiant 92,208 real precursors at 0.75% weighted FDP; Osprey boost off 90,801 at 0.94%, protein-best 101,322 at
1.07% (deck estimator, `tuned-weighted.tsv`). The two readouts are different scripts; confirm they are the same
library file and estimator before quoting a difference.

**Plan, if the lead holds at equal measured error** (hypothesis, not yet shown):

1. Read both tools at the same weighted FDP with one script on SEA-AD (Osprey boost off and Radiant, since Radiant
   does no protein boosting). If Radiant's lead disappears, stop here.
2. Per precursor, classify Radiant-only detections by where Osprey loses them: never a candidate (window, RT,
   tolerance), scored but ranked below threshold, or lost at experiment-level FDR. The per-file scores parquet on
   a 3-file Apex 200 ng run gives this; that arm has the largest gap.
3. Compare shared precursors: apex RT and peak boundaries, fragment matches per precursor, calibrated mass and RT
   windows from both logs.
4. Cross-feed where formats allow: Fulcrum (`run_fulcrum_only.sh`) on Osprey's per-file output, or Osprey's FDR
   on Radiant's, to split first-pass scoring from FDR.
5. Then review Radiant's scores and features for anything Osprey lacks.

Licence (seerbio/radiant `LICENSE.md`, "Mandatory Grant-Back Apache 2.0 license, as modified by the Commons
Clause", July 2026): the grant-back (section 4e) and the no-sell condition (section 10) attach to Modified Works and
Derivative Works of Radiant's code, not to ideas. Reading the source to learn which scores or stages carry the
advantage, then writing Osprey's own implementation from that description, keeps Osprey outside both. Translating or
copying Radiant code would make Osprey a Derivative Work: it would have to be submitted to Seer, carry Radiant's
licence, and could not be sold or offered with paid hosting or support, which conflicts with Osprey's Apache 2.0.
Same rule as the October feature review: use the ideas, never the code.

### 2027-01-01 - First bisection lead: Osprey's RT window cap (hypothesis under test)

Apex no-FAIMS 200 ng 12 SPD, same tuned library (union at experiment q 1%, `bisect/overlap_200ng.py` on MACS2,
log `overlap_200ng.log`): Radiant 130,742, Osprey ft25 109,282, both 105,003, Radiant only 25,739, Osprey only
4,279. RT residual of each Radiant detection against the library RT (`Tr_recalibrated`), mapped by the shared
detections:

- shared: 0.5% beyond 3 min; Radiant only: 22.7% beyond 3 min (5,847 precursors, 5.4% of Osprey's count), and
  almost none beyond 5 min. Counts per 0.5 min bin for Radiant only: 1,204 at 2.5-3.0, then 2,690 at 3.0-3.5.
- Osprey's log on every file: "RT tolerance ... +/-3.22 to 3.32 min computed (3*MAD*1.4826), capped at +/-3.00".
  `RTCalibrationConfig.MaxRtTolerance` is a hard 3.0 with no override.
- Radiant's per-file log: "ScanTimeStDev x 3 : 247.662 seconds" (+/-4.13 min), 3 SD with no cap
  (`scanTimeWindowStDevs = 3`).
- The remaining ~20,000 Radiant-only precursors sit inside 3 min and skew to low intensity (39% of Radiant's
  bottom intensity decile is Radiant-only, 5.5% of the top decile): a scoring or FDR difference, the next layer.

Test running on MACS2 (exe branch `nightlywork/20270101_osprey_max_rt_tolerance`, local only, adds experiment
`OSPREY_MAX_RT_TOLERANCE`): base (cap 3.0), cap 6 (computed window about 3.3 min) and cap 6 with
`OSPREY_MIN_RT_TOLERANCE=4.13` (Radiant's window). Runs under `D:\Users\brendanx\test\osprey-runs\apex-technote\rtcap`.

#### RT-cap result (1 Jan 2027, MACS2, logs under `rtcap\<arm>\<arm>.log`)

| Arm | Global RT window | Per-run at 1% | Experiment at 1% | Protein groups | Radiant only |
|---|---|---|---|---|---|
| base (cap 3.0) | +/-3.00 (computed 3.22-3.32) | 101,643 / 102,329 / 101,755 | 109,621 | 8,630 | 25,739 |
| cap 6 | +/-3.43-3.44; local window up to 6.00 at 55% of points | 106,553 / 107,255 / 106,996 | 114,879 (+4.8%) | 8,650 | 21,702 |
| cap 6, floor 4.13 | +/-4.13 | 105,135 / 107,669 / 107,652 | 114,720 (+4.7%) | 8,643 | 21,850 |

- The base arm matches UW8's ft25 run exactly (109,621), so the test setup reproduces the tech-note search.
- Lifting the cap gains 4.8%, about what the 5,847 Radiant-only precursors beyond 3 min predicted. Forcing Radiant's
  4.13 min window adds nothing over cap 6. The cap removed the local window's width as well as the global one's.
- No entrapment in this library, so the gain is at q 1%, not at a measured FDP. It needs an entrapment check
  before `MaxRtTolerance` changes.
- About 21,700 Radiant-only precursors remain. 8% of them are still beyond 3 min, and the rest skew to low intensity
  as before (37% of the bottom intensity decile, 3% of the top).

Stage counts per file, unique precursors at target-decoy q 1% (`bisect/radiant_stages.py`, `bisect/osprey_stage.py`):

| File | Radiant pre-NN discriminant | Radiant after NN | Osprey coelution sum (peak pick) | Osprey final, base / cap 6 |
|---|---|---|---|---|
| 01 | 99,144 | 118,161 | 60,103 | 101,039 / 105,839 |
| 02 | 101,741 | 125,227 | 61,475 | 101,824 / 106,627 |
| 03 | 102,447 | 124,690 | 60,542 | 101,247 / 106,233 |

Radiant's pre-NN stage is already a multi-feature discriminant. Osprey's scores parquet stores only the peak-pick
coelution sum and the final score, so it has no matching middle stage. After the RT fix, the remaining gap
(about 106,000 vs 123,000 per file) is in what the final classifier makes of the features.

#### Radiant-only precursors in Osprey's own scores (1 Jan 2027 night, `bisect/radiant_only_in_osprey.py cap6`)

For each file, the precursors Radiant reports at run q 1% and Osprey cap 6 does not. Each is looked up in Osprey's
scores parquet (`entry_id` is the library's natural RefSpectra row order). Osprey's apex RT comes from `apex_index`,
interpolated through the run's passing precursors in the output blib.

| File | Radiant-only | Same peak as Radiant (apex within 0.1 min) | Other peak (> 1 min) | Not scored | Osprey run q 1-2% / 2-5% |
|---|---|---|---|---|---|
| 01 | 14,896 | 76.0% | 8.7% | 1,408 | 2,930 / 3,262 |
| 02 | 20,418 | 74.2% | 10.0% | 1,959 | 3,063 / 3,423 |
| 03 | 20,390 | 74.8% | 9.4% | 1,910 | 3,302 / 3,635 |

About three quarters of the gap is the same peak that Osprey scores below its cut. It is a scoring and ranking
difference, not peak picking or candidate generation.

#### SEA-AD at equal measured error (UW25, one script for both tools, `radiant-libs\equal_fdp.py`)

Weighted FDP 0.5% (the highest point both reach): Osprey cohort-tuned protein-best 96,324, Radiant arm 1 (split
FASTA) 88,023. Target-half FDP 1%: 99,312 vs 91,996 (+8.0% Osprey). On SEA-AD, Osprey leads, so Radiant's
advantage is specific to the Apex data, and largest at 12 SPD.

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

#### Second-round training pool: +13% on the Apex 12 SPD files (MACS2, 1 Jan, entrapment check pending)

Same exe, library and files as the RT-cap chain, with `OSPREY_MAX_RT_TOLERANCE=6` on every arm. Arm t-q50 sets
`OSPREY_GBT_PREFILTER_SIZE=3000000` and `OSPREY_GBT_PREFILTER_Q=0.5`, so the protein-best second round trains on
every peak above q 50% (about 1.1M peaks, 584k targets) instead of the default 200,000.

| Arm | Per-run at 1% | Experiment at 1% |
|---|---|---|
| cap6 | 106,553 / 107,255 / 106,996 | 114,879 |
| t-q50 | 119,265 / 121,233 / 121,238 | 129,893 (+13.1%) |

- Per run, this matches or passes Radiant's post-NN 118,161 / 125,227 / 124,690.
- Round 1 is unchanged (300,000 peaks, about 5% of training targets at 1%). Round 2 begins at about 20% of
  training targets at 1%, against 68% on the 200,000-row pool. The larger pool is mostly weak peaks, so a
  smaller share passes.
- Not yet shown: that the gain is real. The Apex library has no entrapment. Two checks are in flight:
  - Stellar library decoys plus entrapment (regression data, 3 files), base vs q50, on MACS2.
  - SEA-AD with the prefilter at q 50% on UW25, read with `equal_fdp.py`.
- Logs: `D:\Users\brendanx\test\osprey-runs\apex-technote\rtcap\{cap6,t-q50}\*.log`. Timeline:
  `ai/.tmp/night-session-budget-20270101.md`.

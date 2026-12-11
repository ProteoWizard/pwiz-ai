# Close the default disk-space gap between Osprey and DIA-NN

**Status**: Completed. PR [#5133](https://github.com/ProteoWizard/pwiz/pull/5133) (merged 2026-12-11) as bd4c35432a.
Steps 1 and 2 shipped; steps 3-6 did not (see the merge entry at the end).
**Branch**: `Skyline/work/20261210_osprey_stub_disk` (from master 4e2bce16a7), checkout `C:\proj\pwiz`
**Module**: `osprey`
**Related**: #5025 ([TODO-20261112_osprey_scores_parquet_slim.md](../11/TODO-20261112_osprey_scores_parquet_slim.md)),
#5070, [TODO-20261125_osprey_diagnostics_after_per_run_models-scores_parquet_reduction.md](../../../active/TODO-20261125_osprey_diagnostics_after_per_run_models-scores_parquet_reduction.md)
(the earlier stub analysis; it stalled on a layout choice and has no code), #5127 (UW8, removing the need
for `.spectra.bin`), MACS2's protein-boost work (owns `protein_best` and `RunModelScorer`; do not collide).

## Why

Ignoring `.spectra.bin`, a default Osprey run still leaves about three times what DIA-NN leaves per run,
almost all of it the per-run `<stem>.scores.parquet` stub PerFileScoring writes. Brendan's constraint
change (2026-12-10): it is acceptable to require `--model-diagnostics` on the original command line, so
nothing has to stay on disk only to serve a later `--task ModelDiagnostics`.

The gate on every step: **the blib is identical** (same precursors, q-values, PEPs, peaks).

## Measurements (CHS, plate 0059, files aX1 / aX10 / aX11, SKYLINE-DEV6)

Library `target+decoy+entrapment-20260817-single-peptide`, `--spectra-cache off`, no model diagnostics,
30 threads. Runs under `D:\test\osprey-runs\chs-seer\runs\chs-3files-libdecoy-r1.0-default-cacheoff-<tag>`.
Compare blibs with `ai\.tmp\sessions\20261210-stubdisk\blib_hash.py` (session file; hashes every table).

| | aX1 | aX10 | aX11 |
|---|---|---|---|
| DIA-NN 2.7.0 `.quant` | 52.0 MB | 62.9 MB | 60.3 MB |
| Osprey master stub (`-diskbase`) | 177.0 MB | 191.8 MB | 194.1 MB |
| Step 1 (`-stubstep1`) | 128.1 MB | 138.5 MB | 140.3 MB |
| Step 2, `entry_id` delta-packed (`-stubstep2`, superseded) | 84.3 MB | 90.5 MB | 91.3 MB |
| Step 2, `entry_id` plain (`-stubstep2b`, current code) | 91.7 MB | 98.5 MB | 99.4 MB |

DIA-NN over all 446 CHS runs (`...\runs\diann-single-peptide-446-dev6`): `.quant` 12.97 GB (29.8 MB/run),
report parquet 2.75 GB.

Other default Osprey output in the 3-file run: reconciled stubs 5.4-5.6 MB each (4.0 MB after step 1),
`1st-pass.model.json` ~4.9 MB per run, `out.1st-pass.fdr_experiment.bin` 238 MB (O(library), not
O(runs)), `out.1st-pass.consensus.json` 13.5 MB, `out.blib` 30 MB. The library's derived `.blib`
(3.16 GB beside the 12.4 GB TSV) is written once per library.

Per-row compressed bytes of the master aX10 stub (3,359,810 rows): score 7.41, coelution 6.91,
bounds_area 6.70, bounds_snr 5.98, start_rt 5.86, end_rt 5.85, apex_rt 5.66, run_precursor_q 3.56,
run_peptide_q 3.28, entry_id 2.81, scan_number 2.70, charge 0.33, protein_best ~0, is_decoy 0.
Only 1.13% of rows score >= 0 and 2.59% >= -0.5.

## Reader audit (master bbbdcb75ed) - what limits the reduction

- Every row's score and decoy flag is needed: pass-2 `Pass2FdrSidecar.TransferOneFileByScore` builds its
  score-to-q table from all rows, and first-pass protein FDR, PEP and the experiment competition read
  them too. Rows cannot be dropped without changing results.
- Row count and order are relied on widely (`ParquetIndex`, `score_index`, footer row-count checks).
- `bounds_snr` had no functional reader; `bounds_area` only the training export, which reads
  `.features-reconciled.parquet`.
- apex/start/end are exact spectrum retention times, so a run has only ~140,000 distinct values.
- The stored run q-values have many readers; only FirstPassFDR's score pass recomputes them. They are a
  pure function of (score, decoy flag, entry id, modified sequence) via
  `PercolatorQValues.ComputePerFileRunQvalues`.

## Decisions (Brendan, 2026-12-10)

- **No rewrite of a stub after FirstPassFDR.** It breaks file immutability and does not lower the
  high-water mark. The goal is a smaller write-once file.
- **No zeroing or nulling of values** (q-values, decoy coelution): it makes the file misleading to an
  outside script. Decoy rows do carry real run q-values today (255,565 distinct on aX10, none 0).
- **Coded peak location is acceptable**: a reader is assumed to have an LLM, `.quant` is custom binary, and
  rows already need a library lookup by id. The stub carries the decode rule in footer key
  `osprey.peak_coding`; `ai/scripts/Osprey/read_stub.py` applies it (verified bit-equal to master's
  columns on all three files).
- **The score-floor idea of the 2026-11-24 TODO is closed**: its own 2026-11-25 findings showed a floor
  does not cover the retained set, and the writer cannot know that set.

## Steps

1. **Done** - stub leaves out `bounds_area` and `bounds_snr`; `score` byte-stream-split. No validity-key
   bump: old stubs still read.
2. **Done** - `scan_number`, `apex_rt`, `start_rt`, `end_rt` replaced by `apex_index`, `start_span`,
   `end_span` against a per-run retention time table (`PeakRtTable` in `ParquetScoreCache.cs`), held in the
   stub's own leading rows (`rt_table_rt`, `rt_table_scan`, length in footer key `osprey.rt_table_rows`).
   Rows that cannot be coded keep the old columns. The reconciled stub is written uncoded (~4 MB).
3. **`entry_id` delta-packing, blocked on the library** (-8 MB). Tried and removed: the patched
   Parquet.Net (6.1.0-osprey3, DLL only in `pwiz_tools/Shared/Lib/Parquet`) writes the delta header of a
   decoy id (high bit set, UINT_32 on INT32) so that pyarrow fails with "Unexpected end of stream:
   InitHeader EOF" on every decoy row group; Parquet.Net reads its own output. Needs the patch source.
4. **Open, Brendan to choose**: the two run q-values as float32 columns (about -7 MB, needs rounding at
   the point of computation and new goldens) or recomputed in the reader (about -22 MB, exact, columns
   gone, needs library peptides at each `ReadScoreRecords` caller).
5. `fragment_coelution_sum` as float32 (about -10 MB): measure the effect on the discovery set first.
6. Outside the stub: decoy rows copied into the reconciled stub; the 238 MB first-pass experiment
   sidecar; when the first-pass stub's last reader runs (early deletion).

What the 98.5 MB aX10 stub holds: score ~22, coelution ~23, two q ~22, coded peak + table ~19, entry_id
~9, rest ~1 MB. zstd 19 instead of 3 saves 3.4 of 94 MB at 35x the write time - not worth it.
Parity with DIA-NN (62.9 MB) needs step 3 plus the q recompute (~68 MB), or more.

## Gates run (2026-12-10)

- CHS 3 files: blib identical to master (11 tables SAME); stubs 91.7 / 98.5 / 99.4 MB.
- `regression-parallel.ps1 -Dataset All`: 49 PASS / 0 FAIL in 58:14
  (`ai\.tmp\sessions\20261210-stubdisk\regression-all.log`), run before the review fixes.
- Perf gate, Stellar, 3 reps vs `C:\proj\pwiz-perfbase` (created 2026-12-10 at master 4e2bce16a7): PASSED,
  total 5:48 -> 5:47, stage5 -3.4%. Verdict `ai\.tmp\perf-gate\20261211-013900Z\verdict.md`.
- `/code-review medium`: fixed the vacuous area/snr same-peak compare, the training-export reader with no
  table, unchecked coded columns and indices, a comment. Dropped: a log line on fallback (the writer has no
  logger), the table load re-opening row group 0 (table columns are a few hundred bytes in later groups),
  doubled binary searches at write time (perf gate flat).
- Inspection: 232 warnings (culture rules), none on a changed line; not yet compared with unmodified
  master (jb global tools here are 2026.3.0.2).

## Next

- Push the branch, open the PR (`osprey` label), ask before the TeamCity Perf/Regression gate.
- Second branch: remove the run peptide q-value (Brendan 2026-12-10: no reason to keep a second run-level
  q; DIA-NN, Spectronaut and EncyclopeDIA store only the run precursor q; the experiment peptide q stays).
  It is functional today: protein FDR input and gate, the first-pass retained set, consensus qualification,
  gap-fill / planner (min of the two), the pass-2 transfer's second score-to-q table, and the blib's
  per-run q (max of the two). New goldens and an entrapment check; about -11 MB per stub.
- `entry_id` delta fix (step 3) once the patched Parquet.Net source is located.
- Target agreed 2026-12-10: about 1.25x DIA-NN's `.quant` is fine; no float32 columns needed.

## Later, separate topic (Brendan, 2026-12-10)

Review the settings that control how much Osprey writes to files and the log, including a way to lower
progress-report frequency for long overnight runs (reporters currently keep gaps under 30 s).

## Progress Log

### 2026-12-11 - Merged

PR #5133 merged as commit bd4c35432a. Shipped: steps 1 and 2 (the stub without `bounds_area` /
`bounds_snr`, `score` byte-stream-split, and the coded peak columns against a per-run retention time
table), taking the CHS stubs from 177-194 MB to 92-99 MB per run with every blib table identical to
master's. TeamCity Perf/Regression build 4304804 on `pull/5133` finished green on 2026-12-10, after the
token on this machine was replaced. Not shipped: step 3 (`entry_id` delta-packing, still needs the
patched Parquet.Net source), step 4 as written (superseded: the run peptide q-value is removed outright
on the stacked branch `Skyline/work/20261210_osprey_run_precursor_q`, see
TODO-20261210_osprey_run_precursor_q.md, measured at a further 11% off each stub), steps 5 and 6, and
the later topic of output and log verbosity settings. No issues were filed for these.

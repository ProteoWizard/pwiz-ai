# Store one run q-value in the per-run scores stub

## Branch Information
- **Branch**: `Skyline/work/20261213_osprey_stub_one_run_q` (worktree `C:\proj\pwiz-delta` on SKYLINE-DEV6)
- **Base**: `master` (249bafce98, the #5140 squash)
- **Created**: 2026-12-13
- **Status**: Experimental draft PR, held (Brendan, 2026-12-13): not for merge until the `--fdr-level` semantics are settled with Mike. Local gates all pass; TeamCity Perf/Regression deliberately not run.
- **PR**: [#5150](https://github.com/ProteoWizard/pwiz/pull/5150) (draft)
- **Module**: `osprey`
- **Follows**: [TODO-20261210_osprey_run_precursor_q.md](TODO-20261210_osprey_run_precursor_q.md) (#5134, closed
  unmerged 2026-12-13; this is the part of it that changes no result)

## Goal

Part of closing the default-disk gap between an Osprey run and a DIA-NN run. The first-pass
`<stem>.scores.parquet` stub stores `score`, `run_precursor_q` and `run_peptide_q` for every row. The run
peptide q is a competition over that file's own scores, decoy flags and peptides, so it can be computed
when the file is read. This branch stops storing it and computes it on load. **No output changes: the
goldens are not touched.**

Measured on master-era stubs before this branch (`ai\.tmp\sessions\20261210-stubdisk\runq\colsize.py`):
`run_peptide_q` is 11.01 MB of a 98.5 MB CHS stub (11.2%, 3.36 M rows).

## Why #5134 was closed

#5134 removed the run peptide q-value altogether. That changed what the pipeline reports (the library's
per-run q, the experiment q floor, three internal gates) while the meaning of `--fdr-level` is still under
review with Mike. Decision (Brendan, 2026-12-13): close it, take the disk saving alone in this branch, and
settle the q-value levels separately. The review sheet of every q-value gate on master is at
`ai\.tmp\sessions\20261210-stubdisk\qgates\index.html`.

Decision on what the stub keeps (Brendan, 2026-12-13): `run_precursor_q` stays stored, so a stub read
outside Osprey still carries one q-value per row; only the peptide column is computed.

## Design

- `Osprey.IO/StubRunPeptideQ.cs` (new): holds the library identity and the competition, and computes a
  stub's run peptide q-values from its `entry_id`, `is_decoy` and `score` columns in row order. Osprey.IO
  cannot reference Osprey.FDR, so the competition is a delegate
  (`PercolatorQValues.ComputeRunPeptideQvalues`, the same routine the writer's values came from).
- Every `FdrScoresSidecar` reader and `ParquetScoreCache.ReadScoreRecords` / `ReadStubScoreRows` takes a
  required `StubRunPeptideQ`, with no default on purpose: a caller that forgets fails to compile. Two
  sentinels: `NOT_READ` (the caller does not use the value; rows read NaN) and `STORED` (the file must
  carry the column; a file without it throws).
- `<stem>.scores-reconciled.parquet` keeps `run_peptide_q`. Its values cannot be recomputed from its own
  rows: it holds survivors only, an unmoved row keeps the first-pass value, and a re-scored row's value is
  a lookup in the first pass's score-to-q table.
- `Regression/OspreyStubReader` has no library and reads first-pass records with `NOT_READ`, so regression
  mode 3 no longer compares the first-pass run peptide q directly. The values still reach every golden
  through the retained set, the reconciled stub and the library's per-run q.

## Gates

All logs are under `ai\.tmp\sessions\20261210-stubdisk\`.

- [x] Build, unit tests 668/668 on the final code (`test-stubq4.log`)
- [x] `regression-parallel.ps1 -Dataset All` on the final code: 49 PASS / 0 FAIL / 0 SKIP in 00:57:00,
  goldens untouched (`regression-stubq2.log`; the run before the review fixes is `regression-stubq.log`)
- [x] Inspection at the 232-warning baseline (`inspect-stubq2.log`)
- [x] Stellar perf gate: passed against the pinned baseline
  (`ai\.tmp\perf-gate\20261213-182705Z\verdict.md`) and against current master built in
  `C:\proj\pwiz-5127` (`ai\.tmp\perf-gate\20261213-191237Z\verdict.md`)
- [x] Stub contents checked (below); the size saving is quoted from the column size measured before the
  branch, since no run keeps a before and an after stub of the same file
- [x] `/code-review medium`: two findings, both fixed
- [ ] TeamCity Perf/Regression on the PR (ask first)

## Progress Log

### 2026-12-13 - Implemented

Branch created from master. Writer drops the column from the first-pass stub; readers compute it; all
call sites threaded; `docs/00-pipeline-architecture.md` and `docs/14-intermediate-files.md` updated.
`TestUserExceptionsUseResources` required the two new exceptions to be defect types
(`InvalidOperationException`), since no user can act on them.

### 2026-12-13 - Review fixes, perf and final gates

`/code-review medium` returned two findings, both verified and fixed:

1. The stub layout key was not bumped, so a stub from an earlier build (with the column) and one from this
   build would have shared a cache key. `STUB_PARQUET_KEY_TERM` is now `;parquet=stubscores3`.
2. A training export written from disk loaded the library twice (a targets-only load, then the full
   library for the run peptide q). `PerFileRescoreTask.WriteTrainingExports` now always takes the
   pipeline's own library. Behavior change: the export-only resume arm loads the full library with decoys.

Also after review: the two misuse exceptions became `StubRunPeptideQ.DefectException`, which
`FdrScoresSidecar.TryWalkStubRecords` lets through instead of reporting an unreadable file; and a reader
passing `NOT_READ` no longer reads `entry_id`, `is_decoy` and `score` a second time.

Perf against current master (249bafce98), Stellar, 3 files, measured before the `NOT_READ` fast path:
stage 5 5.5 -> 6.2 s, stage 6 8.1 -> 8.6 s, stage 7 1.0 -> 1.2 s, library write 2.1 -> 2.6 s, total
5:37 -> 5:38 (+1.0%). About 0.2 s per stub read at 0.5 to 1 M rows. Not measured at CHS size (3.36 M
rows a file). The pinned `pwiz-perfbase` baseline (4e2bce16a7) predates #5127's read-ahead, which is
most of the +37% it showed for stage 6; it needs re-pinning.

Stub from this branch (`pwiz_tools\Osprey\TestResults\regression-20261213_091914_16996\StellarGenDecoyEntrap\straight\`,
959,441 rows, 24.5 MB): no `run_peptide_q`; `run_precursor_q` 2.95 MB, `score` 6.48 MB,
`fragment_coelution_sum` 7.29 MB, `entry_id` 0.02 MB.

Not done: no unit test asserts the computed values equal the previously stored ones bit for bit (the
subset tests have no easy route to the full library with decoys); the unchanged goldens are the evidence.

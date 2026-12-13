# Delta-pack `entry_id` in the per-run scores stub

## Branch Information
- **Branch**: `Skyline/work/20261211_osprey_entry_id_packing` (worktree `C:\proj\pwiz-delta` on SKYLINE-DEV6)
- **Base**: `master` (a669bc05a2)
- **Created**: 2026-12-11
- **Status**: Completed
- **PR**: [#5140](https://github.com/ProteoWizard/pwiz/pull/5140) (merged 2026-12-12)
- **Module**: `osprey`
- **Follows**: [TODO-20261210_osprey_stub_disk.md](../completed/2026/12/TODO-20261210_osprey_stub_disk.md) (#5133, which
  halved the stub and left `entry_id` plain)
- **Depends on**: `uw-maccosslab/developers` PR #10 (branch `Skyline/work/20261211_parquet_delta_uint`,
  commits `a961ddc`, `99eba6d`), the Parquet.Net fork fix this branch's `Parquet.dll` is built from
  (6.1.0-osprey4)

## Goal

Part of closing the default-disk gap between an Osprey run and a DIA-NN run. After #5133 the per-run
`<stem>.scores.parquet` stub stores `entry_id` plain (4 bytes a row before compression). A stub's rows
ascend by `entry_id`, so the ids pack as small deltas, about a sixth of their plain size.

## Why it was not in #5133

Parquet.Net 6.1.0 wrote a `DELTA_BINARY_PACKED` page for a `uint` column that other Parquet readers
(pyarrow was the one tested) refuse when a value has the high bit set or the column steps down.
Osprey's decoy ids set the high bit, so a stub with a decoy was unreadable outside Osprey.
#5133 therefore left the column plain. The fork's `PATCH-NOTES.md` describes the defect and the fix.

Decision (Brendan, 2026-12-11): `entry_id` stays the library's own id, a plain join key between the
library and the parquet, so the column is not remapped to make it pack; the fix belongs in the writer.
(Measurements of the alternatives: `D:\test\osprey-runs\entry-id-options`.)

The upstream project does not accept patches created with LLM assistance, so the fix stays in the
team's fork (`skylinedev/Parquet.Net6`, `PATCH-NOTES.md` there) and is not submitted upstream.

## The change

- `pwiz_tools/Shared/Lib/Parquet/Parquet.dll`, `Parquet.xml`: rebuilt from the fork at 6.1.0-osprey4.
- `pwiz_tools/Shared/Lib/Parquet/ParquetNet.targets`: the comment listing the fork's patches.
- `pwiz_tools/Osprey/Osprey.IO/ParquetScoreCache.cs`: `ColumnEncodingHints[COLUMN_ENTRY_ID] =
  EncodingHint.DeltaBinaryPacked` for the stub (the same condition that byte-splits `score`).
- `pwiz_tools/Osprey/docs/14-intermediate-files.md`: the stub's column description.

## Measurements (SKYLINE-DEV6, 2026-12-11)

- CHS, 3 files (plate 0059), stubs total **233.6 MB against 257.2 MB** plain (-9.2%).
  Runs: `D:\test\osprey-runs\chs-seer\runs\chs-3files-libdecoy-r1.0-default-cacheoff-entryid-delta-20261211_082336`
  against `...-cacheoff-p0059-20261211_081613`.
- pyarrow reads the delta-packed stubs and returns the same `entry_id` values as Osprey wrote
  (decoy ids with the high bit set included).
- Unit tests 665/665 on the branch as first written (stacked on #5134).
- `regression-parallel.ps1 -Dataset All` on that branch: 49 PASS / 0 FAIL / 0 SKIP in 01:09:18, goldens
  unchanged (`ai\.tmp\sessions\20261210-stubdisk\delta-regress-all.log`).

## Tasks

- [x] Fork fix and rebuilt `Parquet.dll` (fork PR #10)
- [x] Osprey encoding hint and doc
- [x] Unit tests, regression (All) on the stacked branch
- [x] Moved onto master as its own branch (Brendan, 2026-12-11: it does not need to be stacked on the
      run q decision, #5134), commit 4b5170ae07: 668/668 unit tests; inspection 232 issues, the master
      baseline on this machine; `regression.ps1 -Dataset Stellar` PASSED
      (`ai\.tmp\sessions\20261210-stubdisk\packing-regress-stellar.log`)
- [x] `/code-review medium`: no findings
- [x] PR #5140
- [x] Perf gate (`Test-PerfGate.ps1 -Dataset Stellar -BranchRoot C:\proj\pwiz-delta`, 2026-12-12 14:36-15:15,
  quiet machine): PASSED. Total 5:32 baseline against 5:34 branch, median +1.5% (per rep +6.2, -1.3, +1.5; the
  gate fails only above 4% with every rep agreeing). Verdict `ai\.tmp\perf-gate\20261212-223638Z\verdict.md`,
  log `ai\.tmp\sessions\20261210-stubdisk\perfgate-5140.log`
- [x] TeamCity Perf/Regression: build #411 (4307210) on `pull/5140` at 4b5170ae07, SUCCESS (2026-12-12)
- [x] Fork PR #10 merged 2026-12-12 with a merge commit (`13137a5`, parents `5040ca9` and `99eba6d`), so the
  commits the committed `Parquet.dll` was built from are in the fork's master history and no rebuild is needed

## Progress Log

### 2026-12-11 - Written, measured, moved to its own branch

Written on a local branch stacked on #5134 and verified there (above). Moved the five files to a branch
from master on the night of 12/11 (`git apply --3way`, clean).

### 2026-12-12 - Merged

PR #5140 merged as commit 249bafce98. Shipped: the patched Parquet.Net at 6.1.0-osprey4 and the per-run scores
stub's `entry_id` column written `DELTA_BINARY_PACKED` (-9.2% on the stubs of 3 CHS runs), with `entry_id` still
the library's own id. The fork fix (uw-maccosslab/developers PR #10) merged the same day with a merge commit
(`13137a5`). Nothing deferred. Left on SKYLINE-DEV6: the superseded stacked branch
`Skyline/work/20261211_osprey_entry_id_delta` in `C:\proj\pwiz` with uncommitted copies of the same five files.

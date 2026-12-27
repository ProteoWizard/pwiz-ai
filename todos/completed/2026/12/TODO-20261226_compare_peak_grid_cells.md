# ComparePeakPickingDlg grids gave every row its own cells, slowing all later garbage collection

## Branch Information
- **Branch**: `Skyline/work/20261226_compare_peak_grid_cells` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`4ea14b4124`)
- **Created**: 2026-12-26
- **Status**: Completed
- **GitHub Issue**: none (found investigating BSPRATT-UW2's slow Performance Tests nights)
- **Module**: `skyline`
- **PR**: [#5197](https://github.com/ProteoWizard/pwiz/pull/5197) (merged 2026-12-26)

## Objective

Stop Refine > Compare Peak Scoring Models from leaving a Skyline process with slower garbage collection
for the rest of its life after models are added on a large document.

## Root cause

- `ComparePeakPickingDlg.UpdateDetailsGrid()` and `UpdateCompareGrid()` cleared the drivers' bound
  `SortableBindingList` and added matches one at a time, so the DataGridView received one `ItemAdded`
  notification per row.
- A bound DataGridView adds a row from an individual `ItemAdded` with a row object and cells of its own,
  instead of a shared row. Every DataGridViewCell implements WinForms' internal `IKeyboardToolTip` and is
  hooked into `KeyboardToolTipStateMachine`'s per-UI-thread `ConditionalWeakTable`.
- That table frees a slot (and its dependent GC handle) only when it next has to grow, never on unhook or
  when the cell dies, and it never shrinks. Every collection, gen0 included, scans those handles.
- `UpdateAll` refreshes both grids several times per model added. In TestPeakPerf, data set 21 has 43,001
  rows (about a million cells per refresh), and the table reached 4,194,304 slots.

## Evidence

All under `ai/.tmp/sessions/20261221-scdp/` on BSPRATT-UW4.

- UW2 nights: the slowdown starts at TestPeakPerf every time; tests after it run x1.25-1.5.
- Local: TestPerfTicArea after TestPeakPerf 104 s vs 59-60 s cold; TestAssayLibraryImport 57 s vs 35 s.
- dotTrace over the same 50 s window: [Garbage collection] 23.6 s -> 89.3 s.
- Heap after TestPeakPerf: one 67,108,888-byte `ConditionalWeakTable<IKeyboardToolTip, ...>+Entry[]`.
- `cwt_gccost.ps1` (pwsh, .NET 10): after a 4.2M-cell grid is disposed, the same allocation workload
  spends 56.6 s in GC instead of 3.5 s. Removing the rows first: no help (56.9 s). Clearing the table:
  3.7 s, managed memory 173 MB -> 13 MB.
- `profile/cwtprobe-run2.txt`: table capacity per stage of TestPeakPerf; every jump is at "added model".
- `profile/cwttypes-set0.txt`: live table entries by type; 12 cells per row in dataGridViewScore and 14
  in dataGridViewScoreComparison.
- `cwt_bound_probe.ps1`: 1,000 bound items added one at a time -> 3,978 entries; same with events
  suspended and one reset -> 16.

## Fix

- Both update methods now call the existing `SimpleGridViewDriver.Populate()`, which suspends list
  notifications, fills the list and resets the binding once.
- `SimpleGridViewDriver.DistinctRowObjectCount` (test support): distinct row objects behind the rows,
  via `Rows.SharedRow(i)`.

## Tasks

- [x] Failing test: `TestPeakBoundaryCompare` checks the grids' row objects after adding models
      (red: 344 row objects for 344 rows)
- [x] Fix: use `Populate` (green)
- [x] Measure at scale: TestPeakPerf, TestPerfTicArea, TestAssayLibraryImport in one process
      (before: 1388 / 104 / 57 s; after: 339 / 54 / 31 s; cold 53-60 / 29-35 s;
      managed memory after TestPeakPerf about 100 MB -> 20 MB; `profile/fixed-aftereffect.txt`)
- [x] CodeInspection test
- [x] tcinspect (clean; run from the exact-case path `C:\Dev\WebStuff`, a mis-cased path gave WFO1000
      pre-build failures through reused MSBuild nodes)
- [x] `/code-review medium` (no important findings)
- [x] No UI change: TestPeakBoundaryCompare with a temporary dump of both grids (every formatted cell,
      current cell, sort state, scroll, selection) at five stages, old vs new code: 3,110 lines,
      identical (`griddump-old.txt` / `griddump-new.txt`). Developer also checked the grids live
      on screen (sorting, scrolling, links) and saw nothing wrong.
- [x] PR (no reviewers)
- [ ] (Deferred) Separate follow-up PR: TestRunner fails the test that grows the UI thread's keyboard tooltip
      table past a threshold. A check, not a silent clear between tests: clearing would have hidden
      this bug (only the after-effect was visible) and would not protect users.

## Progress Log

### 2026-12-26 - Root cause, test and fix

Investigation of BSPRATT-UW2's slow perf nights traced the after-TestPeakPerf slowdown to the WinForms
keyboard tooltip table filled by ComparePeakPickingDlg's grids. Wrote the failing test, applied the fix.

### 2026-12-26 - Merged

PR #5197 merged as commit 0b33b24ae2. Shipped the single-reset fill for both Compare Peak Scoring
Models grids, `SimpleGridViewDriver.DistinctRowObjectCount`, and the shared-row check in
TestPeakBoundaryCompare. Deferred: the TestRunner check that fails a test growing the keyboard tooltip
table (log-only first, threshold from an overnight run), to come as a separate PR.

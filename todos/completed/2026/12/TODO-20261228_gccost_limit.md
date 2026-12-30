# TestRunner GC-COST check: set the limit and fail tests over it

## Branch Information
- **Branch**: `Skyline/work/20261228_gccost_limit` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`543fbd1f32`)
- **Created**: 2026-12-28
- **Status**: Completed
- **GitHub Issue**: none (follow-up to #5197 and #5199)
- **Module**: `skyline`
- **PR**: [#5211](https://github.com/ProteoWizard/pwiz/pull/5211) (merged 2026-12-30)

## Objective

PR B of the two-PR plan in TODO-20261227_tooltip_table_check.md. #5199 made TestRunner log, after
every test, any test that took WinForms' keyboard tooltip table to 8,192 slots or more (log-only).
This PR picks `KeyboardToolTipTableCheck.MaxCapacity` from real data and sets `FailTests` on, so a
test over the limit logs `!!! <test> GC-COST ...` and fails with the full explanation.

Background: since the .NET 10 port, WinForms enters every DataGridViewCell, ToolStripItem and
TreeNode in this per-UI-thread table, which holds a GC handle per slot and never shrinks; every
later garbage collection scans them. .NET Framework never builds the table.

## Data so far

From #5199's own TeamCity runs (build logs in `ai/.tmp/sessions/20261221-scdp/tc-4326476.log` and
`tc-4326482.log`), limit 65,536:

| Slots | Tests |
|-------|-------|
| 8,192 | 14 in the main Skyline build (1,917 tests), plus TestDdaTutorial, TestDiaToSrmTutorialDraft, TestImportHundredsOfReplicates, BrukerPrmPasefImportTest |
| 16,384 | TestPeakBoundaryImputationDiaTutorial, TestThermoNegativeFAIMS, TestLiveReportsTutorial (x2) |
| 32,768 | TestUpdateGlobalStandard, TestDiannSearchTutorialDraft, TestDriftTimePredictorTutorial, BrukerPasefMascotImportTest |
| 131,072 (41,905 in use) | **TestHugeAssociateProteins** - over the default limit |

Nightly data starts with the first build containing 543fbd1f32 (expected the night of 12-28).

## Tasks

- [x] Investigate TestHugeAssociateProteins: find what fills the table (a grid filled one row at a
      time, as in #5197?) - fix it, or justify an exception (justified: legitimate SequenceTree
      nodes; per-test limit via `[MaxToolTipTableCapacity]`, committed b948dcdffa)
- [x] Collect `GC-COST` lines from Nightly x64 and Performance Tests logs (night of 12-28; the
      nightly builds keep reporting GC-COST lines, so no more waiting)
- [x] Choose `MaxCapacity`: stays 65,536 (everything else at 32,768 or below)
- [x] Remove the `FailTests` switch: a test over its limit always fails (9b168afe7f)
- [x] Verify: TestPeakBoundaryCompare passes; with #5197 temporarily backed out the test fails with
      the full message (covered: VerifyToolTipTableCheck fills the uncorrected grid pattern and
      requires a report; TestHugeAssociateProteins without its attribute failed with the message)
- [x] CodeInspection + tcinspect, `/code-review`, PR (no reviewers)

## Progress Log

### 2026-12-28 - Started

Branch created after #5199 merged. First data from #5199's TeamCity runs: most reporting tests sit
at 8,192 slots, a few at 16-32K, and TestHugeAssociateProteins at 131,072.

### 2026-12-29 - First nightly data, TestHugeAssociateProteins, per-test limit

Nightly data, first build with the check (`5a14504c0`). Runs: Performance Tests 87660
(BSPRATT-UW2) and 87654 (BRENDANX-UW7); Nightly x64 87659 (BRENDANX-DT1), 87658 (BSPRATT-UW3),
87657 (KAIPOT-PC1) and 87653 (NICKSH9). The 553 GC-COST lines match the TeamCity data:
- 33 tests at 8,192 slots, 4 at 16,384 and 4 at 32,768.
- TestHugeAssociateProteins at 131,072 (41,905 in use) on both perf machines.
- TestPeakPerf now at 16,384.
- The check was not disabled anywhere.
Summary script: `ai/.tmp/sessions/20261221-scdp/gccost_summary.py`.

TestHugeAssociateProteins was investigated by another session in C:\Dev\CodeInspection (logs in
`ai/.tmp/sessions/20261229-tooltip/`):
- Opening the document fills the table. Its 57,431 proteins each add a PeptideGroupTreeNode
  and a DummyNode: 115,454 entries in use at the peak, 131,072 slots.
- The dialog's grid adds only 12.
- The nodes already go in with one AddRange, and WinForms hooks every TreeNode, so it is not a
  #5197 pattern.
- Dropping the DummyNodes is not usable: collapsed proteins lose their expand arrow, and it
  would still sit at 65,536.

Added `[MaxToolTipTableCapacity(capacity, reason)]` in TestUtilCore. TestInfo reads it and passes
it to `CheckAfterTest` as an optional limit that replaces `MaxCapacity` for that test. The GC-COST
line and the failure message show the limit that applied. TestHugeAssociateProteins gets 131072.

Verified with `FailTests` temporarily true (Release):
- With the attribute: TestHugeAssociateProteins passed, "limit 131072".
- Without it: it failed with the `!!!` line and "over the limit of 65536".
- TestPeakBoundaryCompare: VerifyToolTipTableCheck now also covers a test's own limit, under
  and over it.

Gates: CodeInspection and tcinspect pass. `/code-review medium` raised 3 findings:
- Fixed: the "under" check could flake on GC timing, so its limit is now capacity * 2.
- Fixed: the attribute doc said the test fails past its limit, which is untrue while
  `FailTests` is off.
- Dropped: 131072 has no headroom. It was exactly 131,072 in all four runs, and while `FailTests`
  is off a 262,144 would appear as a nightly log line first.

Committed b948dcdffa (local, not pushed). `FailTests` is still off pending more nights of data.

### 2026-12-29 - Check fails tests

Brian: strip out FailTests. The nightly builds already report GC-COST, and this branch finalizes the
behavior.

Changes:
- Removed the switch, so `fail = capacity > limit`, and updated the doc comments.
- The failure message now ends with the attribute to paste, filled in with the capacity reached:
  `[MaxToolTipTableCapacity(131072, "<what the test creates>")]`. It gives the protein-tree case as
  an example and says that the reached capacity is the smallest limit that passes.

Verified with real output (Release):
- TestHugeAssociateProteins without its attribute failed with the new message (checked in
  TestHugeAssociateProteins.log).
- With the attribute restored: TestHugeAssociateProteins, TestPeakBoundaryCompare and
  CodeInspection passed, and tcinspect succeeded.

Committed 9b168afe7f (local, not pushed).

### 2026-12-30 - Second night of data, review, PR

Night of 12-29 (`7caad3c48`): Performance Tests 87679 (BSPRATT-UW2) and 87672 (BRENDANX-UW7);
Nightly x64 87675 (KAIPOT-PC1), 87676 (NICKSH9), 87677 (BSPRATT-UW3) and 87678 (BRENDANX-DT1).
- 31 tests at 8,192 slots, 5 at 16,384 and 4 at 32,768 (most in use: TestUpdateGlobalStandard,
  23,467).
- TestHugeAssociateProteins again at exactly 131,072 (41,905 in use) on both perf machines.
- TestReplicatePivotGrid reached 16,384 once in 16 runs over two nights (GC timing).

`/code-review medium` on the final diff raised 2 findings, both dropped:
- "Fails every test over 65,536 without an audit": the two nights of data are that audit.
- "131072 has no headroom": exactly 131,072 in all 6 runs on 3 machines; nodes removed from the
  tree leave the table at once, and the table compacts at its size before it doubles.

Pushed the branch and opened the PR. Copilot reviewed it: approval recommended, no comments.

### 2026-12-30 - Merged

PR #5211 merged as commit 4c4164a632. TestRunner now fails any test that takes the WinForms
keyboard tooltip table past 65,536 slots, or past the limit its `[MaxToolTipTableCapacity]`
attribute gives; TestHugeAssociateProteins is the only test with one (131,072). Nothing deferred.

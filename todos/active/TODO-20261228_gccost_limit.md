# TestRunner GC-COST check: set the limit and fail tests over it

## Branch Information
- **Branch**: `Skyline/work/20261228_gccost_limit` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`543fbd1f32`)
- **Created**: 2026-12-28
- **Status**: In Progress
- **GitHub Issue**: none (follow-up to #5197 and #5199)
- **Module**: `skyline`
- **PR**: (pending)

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

- [ ] Investigate TestHugeAssociateProteins: find what fills the table (a grid filled one row at a
      time, as in #5197?) - fix it, or justify an exception
- [ ] Collect `GC-COST` lines from a few nights of Nightly x64 and Performance Tests logs
      (`save_run_log` + grep), across machines and passes
- [ ] Choose `MaxCapacity` with headroom over legitimate tests (capacity doubles, so the choice is a
      power of two)
- [ ] Set `FailTests = true` (default) and the chosen `MaxCapacity`
- [ ] Verify: TestPeakBoundaryCompare passes; with #5197 temporarily backed out the test fails with
      the full message
- [ ] CodeInspection + tcinspect, `/code-review`, PR (no reviewers)

## Progress Log

### 2026-12-28 - Started

Branch created after #5199 merged. First data from #5199's TeamCity runs: most reporting tests sit
at 8,192 slots, a few at 16-32K, and TestHugeAssociateProteins at 131,072.

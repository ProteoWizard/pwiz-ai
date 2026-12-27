# TestRunner GC-COST check: report tests that fill WinForms' keyboard tooltip table

## Branch Information
- **Branch**: `Skyline/work/20261227_tooltip_table_check` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`0b33b24ae2`)
- **Created**: 2026-12-27
- **Status**: In Progress
- **GitHub Issue**: none (follow-up to #5197)
- **Module**: `skyline`
- **PR**: [#5199](https://github.com/ProteoWizard/pwiz/pull/5199)

## Objective

Make TestRunner catch the next bug like #5197 at the test that causes it, instead of as an
unexplained slowdown of every test after it.

#5197 fixed ComparePeakPickingDlg filling its grids one ItemAdded notification per row, which
gave every row its own cells. Every cell is entered in WinForms' per-UI-thread keyboard tooltip
table (a ConditionalWeakTable in KeyboardToolTipStateMachine) that frees slots only when it next
grows and never shrinks, so every later garbage collection scanned millions of GC handles. Only the
after-effect was visible (tests after TestPeakPerf 30-75% slower), so it took a profiling
investigation to find. Users who do the same thing in Skyline get the same slowdown until they
close it.

## Plan: two PRs

1. **PR A (this branch) - log-only check.** After every test TestRunner reads the table's capacity
   by reflection, logs `# <test> GC-COST keyboard tooltip table N slots (M in use), limit L` for
   tests at or above 8,192 slots, and clears the table. Merged, the nightlies show over a few days
   what ordinary tests reach.
2. **PR B - turn failing on** with a limit chosen from the nightly data. A test over the limit then
   logs `!!! <test> GC-COST ...` and fails with a full explanation in the FAILED block.

## Design

- `TestRunnerLib/KeyboardToolTipTableCheck.cs`: reads `s_instance` ([ThreadStatic]) ->
  `_toolToTip` -> `_table` -> `_container` -> `_entries.Length` / `_firstFreeEntry`; clears with
  `ConditionalWeakTable.Clear()`. Missing field -> logs once and disables itself.
- Called from `RunTests.HandlePostTestProfiling`, after the GC-LEAK check, on the thread that ran
  the test (Skyline's UI thread in functional tests: `Program.Main` runs on it).
- Reports before it clears. Clearing alone would hide the bug and would not help users.
- Named GC-COST, not GC-LEAK: nothing leaks (the cells are collected); the cost is the slots and
  handles every collection scans. SkylineNightly parses only FAILED/LEAKED/HANDLE-LEAKED, so either
  way LabKey sees an ordinary FAILED with the message.
- Test: `TestPeakBoundaryCompare` -> `VerifyToolTipTableCheck` proves the check can still read and
  clear the table on the current WinForms, reports a throwaway bound grid filled one row at a time
  and does not report one filled with a single reset.

## Tasks

- [x] Check class, RunTests hook, VerifyToolTipTableCheck
- [x] TestPeakBoundaryCompare passes; no GC-COST line with the fix in place (under 8,192 slots)
- [x] Red check with #5197 temporarily backed out: offscreen run logged 131,072 slots; on-screen
      run 65,536 (capacity doubles, so it lands on powers of two). With failing on and a demo
      limit of 32,768 the test FAILED with the full message (`gccost-demo-fail.log`)
- [x] CodeInspection + tcinspect (clean on the final code)
- [x] `/code-review medium`: one finding, fixed - the verification cleared the table after the
      dialog filled its grids, hiding that growth from TestRunner's check. Moved it to the start of
      DoTest and made it fail if the table already holds 8,192+ slots. With the old grid code the
      after-test check then saw 99,579 slots in use (was 30,333)
- [x] PR A (no reviewers): #5199
- [ ] After a few nights: collect `GC-COST` lines from nightly logs, pick the limit, PR B

## Progress Log

### 2026-12-27 - Check written and demonstrated

Wrote the log-only check and its test. Demonstrated it against the pre-#5197 grid code, offscreen
and on screen, in log-only and failing modes. Renamed the tag from TOOLTIP-TABLE to GC-COST and
reduced the `!!!` line to a one-line summary at the developer's request.

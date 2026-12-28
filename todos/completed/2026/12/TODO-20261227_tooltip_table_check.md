# TestRunner GC-COST check: report tests that fill WinForms' keyboard tooltip table

## Branch Information
- **Branch**: `Skyline/work/20261227_tooltip_table_check` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`0b33b24ae2`)
- **Created**: 2026-12-27
- **Status**: Completed
- **GitHub Issue**: none (follow-up to #5197)
- **Module**: `skyline`
- **PR**: [#5199](https://github.com/ProteoWizard/pwiz/pull/5199) (merged 2026-12-28)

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
- [x] Copilot review: two findings, both fixed (d4eafea) - GC-COST lines split the test's result
      line, so SkylineTester dropped those tests from its count and memory graph (now written after
      the result line); a reflection failure in a logger-less call disabled the check silently (the
      cause is now kept until a call with a logger reports it)
- [x] `/code-review high`: one finding, fixed (4bb5129) - VerifyToolTipTableCheck's no-op logger
      used up the one "check disabled" report; the logged text now goes into the assertion message
- [ ] (Deferred) After a few nights: collect `GC-COST` lines from nightly logs, pick the limit,
      PR B - continued in TODO-20261228_gccost_limit.md

## Progress Log

### 2026-12-27 - Check written and demonstrated

Wrote the log-only check and its test. Demonstrated it against the pre-#5197 grid code, offscreen
and on screen, in log-only and failing modes. Renamed the tag from TOOLTIP-TABLE to GC-COST and
reduced the `!!!` line to a one-line summary at the developer's request.

### 2026-12-28 - Merged

PR #5199 merged as commit 543fbd1f32. TestRunner now logs any test that takes the keyboard tooltip
table to 8,192 slots or more and clears the table after every test; log-only. PR B (limit and
failing) is deferred to TODO-20261228_gccost_limit.md, waiting on nightly data.

Findings from the same day, recorded for PR B:
- The first nightly with #5197 (289621bb9) confirmed the fix: TestPeakPerf 1,679-1,854 s ->
  375-402 s on BRENDANX-UW7 and 6,205 -> 765 s on BSPRATT-UW2; tests after it were a median 1.18x
  (UW7) and 2.25x (UW2) faster, tests before it unchanged.
- The problem came in with the .NET 10 port (merged to master 2026-10-08, 156dab478b). On .NET
  Framework 4.8, `KeyboardToolTipStateMachine` exists but is never instantiated on Skyline's UI
  thread, so there is no table; the one-by-one fill costs only fill time. Probe under
  TestPeakBoundaryCompare with the old grid code: .NET Framework, no table and 2-14 ms per 50 gen0
  collections throughout; .NET 10, 131,072 slots kept after the dialog closed and 3 -> 171 ms.
- Release 26.1.1 (6b4e7d3f16) TestPeakPerf on BSPRATT-UW4: 1,163 s as shipped, 665 s with
  Populate. Not cherry-picking (developer's decision).

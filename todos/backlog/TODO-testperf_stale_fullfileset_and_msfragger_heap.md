# TODO-testperf_stale_fullfileset_and_msfragger_heap.md

## Branch Information
- **Branch**: (not created) `Skyline/work/YYYYMMDD_testperf_fullfileset_msfragger_heap`
- **Base**: `master`
- **Created**: 2026-12-17
- **Status**: Backlog
- **Module**: `skyline`
- **PR**: (pending)

## Objective

Make three TestPerf tests pass in a parallel SkylineTester run. All three fail on master today. No TeamCity
configuration and no nightly run executes them in the way that fails, so nothing reports it.

Found 2026-12-17 on SKYLINE-DEV6 in a parallel TestPerf run of PR #5078 at `3b595b5016` (`perftests=on
parallelmode=server workercount=8`, English only). The other 93 tests in that run passed. #5078 does not change
the files involved: `TestPerf/DiaUmpireTutorialTest.data` is identical to master, and the heap code is the same
line on master.

Timing: if #5078 merges first, this is an ordinary follow-up on master. If #5078 is held up, do this against
master ahead of it and merge master into the #5078 branch.

## The failures

### 1 and 2. Stale expected values in the DIA-Umpire full-fileset tests

| Test | Expected (proteins, peptides, precursors, transitions) | Actual |
|---|---|---|
| `TestDiaQeDiaUmpireTutorialFullFileset` | 1469, 15792, 17579, 105474 | 1468, 7896, 8791, 52746 |
| `TestDiaTtofDiaUmpireTutorialFullFileset` | 2370, 27486, 31256, 187536 | 2369, 13743, 15632, 93792 |

Both fail in `DiaUmpireTutorialTest.ValidateTargets` (`TestPerf/DiaUmpireTutorialTest.cs:966`, called from line
688) with "Expected target counts ... do not match actual ...".

Cause: #4944 (`a669bc05a2`, 2026-12-12) changed what the final target counts include. It re-recorded the small
tests in the same class (`TestDiaQeDiaUmpireTutorialExtra` went from 11, 183, 221, 1325 to 10, 97, 116, 695) but
not the two full-fileset files, last recorded 2026-10-31 in #4947. The full-fileset actuals show the same shift:
one fewer protein group and exactly half the peptides, precursors and transitions.

The tests are `NoNightlyTesting(EXCESSIVE_TIME)`, the Ttof one is also `NoParallelTesting(RESOURCE_INTENSIVE)`,
and both are in `tc-perftests-skiplist.txt`. Only a developer's TestPerf run executes them.

### 3. `TestDiaSearchQeTutorialDraft`: MSFragger runs out of Java heap in parallel mode

MSFragger exits 1 with "Not enough memory allocated to MSFragger". The command line shows `-Xmx8192M`.

Cause: `JavaDownloadInfo.DefaultJavaMaxHeap` (`Util/UtilInstall.cs:180` on master) gives 8 GB when
`TryHelper.IsParallelClient` is true and two-thirds of physical memory otherwise (about 43 GB on a 64 GB
machine). The test is `NoParallelTesting(RESOURCE_INTENSIVE)`, so TestRunner runs it serially on `hostWorker`,
but `hostWorker` is still a parallel client and gets the 8 GB cap.

Not yet confirmed: that the test passes in a serial run with the larger heap. It has no failure history on
skyline.ms, and it is in `tc-perftests-skiplist.txt`.

## Plan

- [ ] Confirm all three fail on master as they do on #5078 (serial run of the two full-fileset tests; parallel run
      of `TestDiaSearchQeTutorialDraft`), and that `TestDiaSearchQeTutorialDraft` passes serially
- [ ] Re-record `TestDiaQeDiaUmpireTutorialFullFileset.json` and `TestDiaTtofDiaUmpireTutorialFullFileset.json`
      with `IsRecordMode` (`DiaUmpireTutorialTest.cs:331`). The tests stopped at the first mismatch, so do not
      hand-edit the counts: later values (#4944 also dropped `ScoringModelCoefficients` from the small files) may
      be stale too. About 40 and 24 minutes of test time, run serially
- [ ] Give a test that TestRunner runs from the non-parallel queue the full Java heap. Options: have TestRunner
      tell the host worker, per test, that it is running alone, so `DefaultJavaMaxHeap` can use the serial value;
      or size the parallel cap from the worker's actual memory limit. Check the Docker workers' `-m` limit
      (about 5 GB in the run above) before raising anything they could use
- [ ] Run the three tests in a parallel TestPerf run and serially
- [ ] Decide whether the two full-fileset tests should stay off every automated run. Expected values that no
      machine checks went stale within six weeks

## Related

- PR #5078 (SkylineCore split), where the failures were seen
- #4944, #4947 for the DIA-Umpire expected values

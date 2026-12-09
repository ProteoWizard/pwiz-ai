# TODO-20261209_perftest_keep_downloads.md

## Branch Information
- **Branch**: `Skyline/work/20261209_perftest_keep_downloads`
- **Base**: `master` (6ec4321c05)
- **Created**: 2026-12-09
- **Status**: In Progress
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5123](https://github.com/ProteoWizard/pwiz/pull/5123)
- **Checkout**: `C:\dev\pwiz-keepdl` (git worktree of `C:\dev\pwiz`; remove once the PR merges)

## Objective

Perf/tutorial builds on TCA1 ("MacCoss TeamCity Agent 1") re-download all of their test data on
every run. Make a long-lived agent able to keep it.

## Findings

- Four TCA1 perf builds (4301703, 4301696, 4299280, 4298114) spent 17-32 min each downloading
  ~120 test data zips, of a ~2h25m run. Slowest: Webinar22_DIAtoSRM (~3.5 min),
  PerfMinimizeResultsTest (2-4 min), Webinar26 (~1.7 min).
- The release build (4298114) downloaded from panoramaweb.org/skyline.ms in 16.8 min; the
  PR/master builds from ci.skyline.ms (`SKYLINE_DOWNLOAD_FROM_S3=1`) took 28-32 min. One sample only.
- Cause: `tc-perftests.bat` passes `teamcitytestdecoration=on`; with `TEAMCITY_VERSION` set,
  `RunTests.cs` forces `DesiredCleanupLevel=all`, and `AbstractUnitTest` then deletes each
  downloaded zip (and `TestFilesDir.Cleanup` each persistent extraction) after the test. Meant
  for single-run cloud VMs; TCA1 has ~330 GB free.
- Docker parallel workers are not affected: they do not get `TEAMCITY_VERSION`, so they run at
  `persistent_files` and keep zips, and persistent-dir cleanup is skipped in parallel mode.

## What was done

- [x] `SKYLINE_KEEP_DOWNLOADS` env var (`TestFilesDir.cs`): 1 keeps downloaded zips, 2 also keeps
      persistent extractions; unset/0 leaves the cleanup level in charge
- [x] `AbstractUnitTest.cs` skips zip deletion when set; `TestFilesDir.Cleanup` keeps the
      persistent extraction at 2 (still lock-checked)
- [x] `tc-perftests.bat` documents it and logs the value (one-line `if`, so a `)` can't break parsing)
- [x] Verified locally: PeakSortingTest with `teamcitycleanup=on` passes at unset/1/2 and leaves
      nothing / the zip / zip + `.raw`; a second run at 2 reuses both (3 sec vs 8 sec)

## Remaining

- [x] PR [#5123](https://github.com/ProteoWizard/pwiz/pull/5123) opened
- [ ] Set `SKYLINE_KEEP_DOWNLOADS` on TCA1 (`env.SKYLINE_KEEP_DOWNLOADS=` in `conf\buildAgent.properties`
      or a machine env var + agent restart) after merge, and confirm the second run drops the downloads

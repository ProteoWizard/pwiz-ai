# Skyline: measure the file behind a symbolic link

## Branch Information
- **Branch**: `Skyline/work/20261215_skyline_link_targets` (worktree `C:\proj\pwiz-skylink` on SKYLINE-DEV6)
- **Base**: `Skyline/work/20261124_skylinecore_split` (PR #5078, Nick), at `d691fa2159`. This is a
  STACKED branch: its PR targets that branch, not master, until #5078 merges.
- **Created**: 2026-12-15
- **Status**: Completed
- **PR**: [#5156](https://github.com/ProteoWizard/pwiz/pull/5156) (merged 2026-12-18, onto master after #5078 merged)
- **Module**: `skyline`
- **Follows**: #5151 (`PathEx.GetTargetFileInfo`, merged 2026-12-14) and #5143 (Thermo reader).
  See `todos/completed/2026/12/TODO-20261213_link_target_file_info.md`.

## Goal

SkylineCmd runs on native Linux after #5078, which puts it under Nextflow, where every input is
staged into the task directory as a symbolic link. `FileInfo` and `File.GetLastWriteTime` measure
the link itself: length 0 on Windows, the length of the stored target path on Unix, and the time
the link was made. Skyline code that sizes a file or decides whether it changed from that metadata
is wrong for a staged input.

Decision (Brendan, 2026-12-15): fix the Skyline sites found in the 2026-12-14 review as a PR stacked
on #5078.

## Design

Two helpers added to `PathEx` beside `GetTargetFileInfo` / `GetTargetFileLength`:

- `GetExistingTargetFileLength(path)` - the target's length, throwing as `FileInfo.Length` does when
  there is no file. For sites that relied on that exception.
- `GetTargetLastWriteTime(path)` - the target's local write time for a file or a directory (a vendor
  data folder staged as a link to the folder). A path that is not a link, and a link whose target
  cannot be reached, answer exactly as `File.GetLastWriteTime` does (1601 epoch for a missing file,
  same exceptions), so no caller's error handling changes.

### Sites

| Site | Was wrong how |
|---|---|
| `BiblioSpecLiteLibrary.Load`, `EncyclopeDiaLibrary.Load`, `MidasLibrary.Load` | linked library has length 0 on Windows and was silently not loaded |
| `FileStreamManager.GetLength` (NIST library cache build) | size 0 on Windows: divide by zero in progress |
| `LineReaderWithProgress`, `HashingStreamReaderWithProgress` | same, for transition lists and `.sky` documents |
| `MsDataFilePath.GetFileLastWriteTime` | link's time stored as the file's modified time; `--import-before` / `--import-on-or-after` filtered on it |
| `HardklorSearchEngine`, `EncyclopeDiaHelpers` mzML reuse | converted mzML compared against the link's time |
| `FileStreamManager.SetCache` / `IsCached` | library cache keyed on the link's time |
| `PooledFileStream`, `PooledSessionFactory`, `PooledSqliteConnection` | modified check and diagnostics read the link |
| `IrtDb`, `IonMobilityDb`, `OptimizationDb` | stored modified time was the link's |

Not converted, on purpose: `BackgroundProteomeManager` (compares a `FileSaver`'s own temp and real
names), the log roll-over name in `UtilIO`, and anything that writes, deletes or renames.

## Tasks

- [x] Helpers in `PathEx`
- [x] Convert the sites above
- [x] `UtilTest.TestLinkTargetSizeAndTime` (link cases run where the account may create links)
- [x] Windows: build + new test; Test.dll (395 run, only the machine's AaantivirusTestExclusion failed: the new worktree is not excluded from antivirus) and TestData.dll all passed
- [x] Linux (WSL): 19 link checks passed in a probe program against SkylineCore (`~/dev/skylink-probe.txt`; source in `ai/.tmp/sessions/20261210-stubdisk/skylink-probe`)
- [x] Commit, push, open the stacked PR (#5156)

## Progress Log

### 2026-12-15 - Started

Review that produced the site list: an agent audited about 75 production sites in Skyline and the
shared libraries; four were spot-checked by hand. Skyline does not use a results file's modified
time for chromatogram cache staleness (the check is commented out in `MeasuredResults.IsValidCache`).

Building #5078's branch needs the `skylinecore_split` branch of pwiz-ai for `Build-Skyline.ps1`
(master's copy passes `-f net10.0-windows` to the plain `net10.0` Test project and fails with
NETSDK1005). Used a detached worktree of that branch for the build scripts only.

### 2026-12-18 - Merged

PR #5156 merged as commit `60c310fd4e`. #5078 merged first, so the branch was reduced to one
commit on master (`38b8b22d3d`) at Brendan's request. What shipped is smaller than the design
above: `PathEx` gained only `GetTargetLastWriteTime`, and it and `GetTargetFileInfo` (#5151)
share one private link-following helper, `GetTargetInfo<T>`. `GetExistingTargetFileLength` was
written and then removed; its six callers in `UtilIO.cs` use `GetTargetFileInfo(...)?.Length` or
`GetTargetFileLength`. A vendor data folder staged as a link to the folder is followed for its
modified time.

`TestLinkTargetSizeAndTime` asserts, on Wine, that a link can be measured but not opened
(`File.OpenRead` throws `IOException`) and stops there; if Wine learns to open one the test fails
and that block is to be removed. All 18 checks passed, including the Docker (Wine) build.

Verified: Windows build and `CodeInspection`; Osprey 679/679 on Windows and on Linux (WSL), where
links can be made. This machine cannot create links, so the Skyline link cases themselves ran
only on TeamCity.

## Resolution

**Status**: Completed - merged as `60c310fd4e` on 2026-12-18.

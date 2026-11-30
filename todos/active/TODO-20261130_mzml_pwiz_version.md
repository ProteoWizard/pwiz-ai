# Linux .NET msconvert writes an outdated ProteoWizard version in mzML

## Branch Information
- **Branch**: `Skyline/work/20261130_mzml_pwiz_version`
- **Worktree**: `C:\dev\pwiz-mzmlversion`
- **Base**: `master`
- **Created**: 2026-11-30
- **Status**: In Progress
- **GitHub Issue**: [#5072](https://github.com/ProteoWizard/pwiz/issues/5072)
- **Module**: `pwiz`
- **PR**: (pending)
- **Requester/Reporter**: Mariia (GitHub @Mariia-Cherhynska, filed the issue directly; outside the dev team)

## Objective

The official Linux archive `ProteoWizard-linux-x64-4.0.26326-0d810a1.tar.gz` reports
`ProteoWizard release: 4.0.26327 (0d810a1)` from the executable, but the mzML it writes
records version `3.0.26056` in the ProteoWizard `<software>` entry. The value comes from
the hard-coded `public const string PwizVersion = "3.0.26056";` in
`pwiz/data/msdata/MSData.cs`.

## Tasks

- [ ] Write a regression test that fails on master: `MSData.PwizVersion` must match the
      assembly's stamped version (`4.0.YYDDD` from `Directory.Build.targets` /
      `build/PwizVersion.targets`), not a literal
- [ ] Derive `MSData.PwizVersion` from the stamped assembly version instead of a const
      (same source msconvert uses for its "ProteoWizard release:" banner)
- [ ] Update callers that depend on it being a `const` (`MSDataFile.cs`, vendor readers,
      `VendorReaderTestHarness.cs` normalization, `FillInCommonMetadataTests.cs`)
- [ ] Confirm vendor-reader reference mzML comparisons still pass (harness normalizes
      the pwiz software version)
- [ ] Check whether a fix in the release branch is wanted (release-cycle-guide.md)

## Regression Test

- **Test name**: (filled in once written)
- **Test project**: pwiz msdata tests
- **Fails on master**: (pending)
- **Passes on fix**: (pending)

## Progress Log

### 2026-11-30 - Session Start

Starting work on this issue. Created worktree `C:\dev\pwiz-mzmlversion` from
origin/master (69cb793982); `C:\dev\pwiz` was left alone because it holds uncommitted
edits to `NativeMessageBoxTest.cs`. Issue had no module label - inferred `pwiz`
(msconvert / msdata) and added it.

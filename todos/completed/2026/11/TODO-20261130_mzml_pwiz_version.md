# Linux .NET msconvert writes an outdated ProteoWizard version in mzML

## Branch Information
- **Branch**: `Skyline/work/20261130_mzml_pwiz_version`
- **Worktree**: `C:\dev\pwiz-mzmlversion` (approved by developer 2026-11-30; `git worktree remove` it when the PR merges)
- **Base**: `master`
- **Created**: 2026-11-30
- **Status**: Completed
- **GitHub Issue**: [#5072](https://github.com/ProteoWizard/pwiz/issues/5072)
- **Module**: `pwiz`
- **PR**: [#5091](https://github.com/ProteoWizard/pwiz/pull/5091) (merged 2026-12-03)
- **Requester/Reporter**: Mariia (GitHub @Mariia-Cherhynska, filed the issue directly; outside the dev team)

## Objective

The official Linux archive `ProteoWizard-linux-x64-4.0.26326-0d810a1.tar.gz` reports
`ProteoWizard release: 4.0.26327 (0d810a1)` from the executable, but the mzML it writes
records version `3.0.26056` in the ProteoWizard `<software>` entry. The value comes from
the hard-coded `public const string PwizVersion = "3.0.26056";` in
`pwiz/data/msdata/MSData.cs`.

## Tasks

- [x] Write a regression test that fails on master: `MSData.PwizVersion` must match the
      assembly's stamped version (`4.0.YYDDD` from `Directory.Build.targets` /
      `build/PwizVersion.targets`), not a literal
- [x] Derive `MSData.PwizVersion` from the stamped assembly version instead of a const
      (same source msconvert uses for its "ProteoWizard release:" banner)
- [x] Callers needed no change (none relied on it being a `const`)
- [x] Confirm vendor-reader reference mzML comparisons still pass (harness normalizes
      the pwiz software version)
- [x] Audit every other version property (developer request) - see Version Audit
- [x] Fix `Reader_Waters` pwiz version and `ProteoWizardVersion.ToString()`
- [x] `/code-review medium` on the branch before the PR (2 nits: strengthened the test to
      reject an unstamped 4.0.0; dropped the 3-part Skyline `--version` note as intended)
- [x] Opened PR #5091 (no cherry-pick label: assumed skyline_26_1 predates the .NET msconvert, not verified)
- [x] TeamCity green (all configs); no Copilot review was posted
- [ ] Release-branch backport - not done; skyline_26_1 contents not checked (see Merged entry)

## Version Audit (developer asked to check every version property)

Method: listed every `Version::str()` use and every `software->version =` in the retired
C++ tree (`git grep ... 6dd40d8c93^`), then checked each C# counterpart. Also grepped all
`*.cs` for version-ish literals and all non-data files for `3.0.NNNNN` / `4.0.NNNNN`.

Wrong (fixing):
- `MSData.PwizVersion` const `"3.0.26056"` - root cause of #5072; feeds FillInCommonMetadata
  and the Agilent/Bruker/Mobilion/Sciex/Shimadzu/Thermo/UIMF/UNIFI readers
- `Reader_Waters.cs` pwiz software `Version = "1.0"` (C++ used `msdata::Version::str()`;
  comment there wrongly claims it matches C++)
- `ProteoWizardVersion.ToString()` returns the 4-part assembly version `4.0.YYDDD.0` while its
  doc claims "3.0.24000"; Skyline net10 `--version` prints it as "ProteoWizard MSData"

Correct, left alone:
- Vendor acquisition software: Shimadzu "5.0", UNIFI "1.0", MassLynx "4.1", Analyst "unknown",
  Bruker API "2.7.300.20-112"/"3.1.7" - same literals as C++; Agilent/Thermo/Mobilion/Bruker
  acquisition read from the data, as in C++
- msconvert banner (`VersionInfo.cs`) and MSConvertGUI (`Application.ProductVersion`) - stamped
- Skyline tool pins (MSAmanda, DIA-NN, EncyclopeDIA, MSFragger, Osprey) - download pins
- `pwiz_tools/Shared/*/AssemblyInfo.cs` `1.0.0.0` - library assembly identities, never shown
  as a pwiz version
- `Examples.cs`, test fixtures - mirror C++ examples

Not ported (no wrong version, just absent): C++ identdata/tradata DefaultReaderList added a
pwiz software entry on read; the C# readers do not.

## Regression Test

- **Test name**: `FillInCommonMetadataTests.PwizVersion_IsStampedAssemblyVersion` (MsData.Tests),
  plus `VendorReaderTestHarness.VerifyPwizSoftwareVersion`, run by every vendor reader test
  before `ManglePwizSoftware` hides the reader's version
- **Test project**: `pwiz/data/msdata/test/MsData.Tests.csproj`; harness check in all vendor `*.Tests`
- **Fails on master**: yes - "Expected:<4.0.26334>. Actual:<3.0.26056>". Harness check: with
  Waters' `"1.0"` restored, 8 Waters reader tests fail "pwiz software 'pwiz_Reader_Waters' has
  version '1.0', expected '4.0.26334'"
- **Passes on fix**: yes - MsData 105, Analysis 207, MsConvert 24, MsDiff 13, Waters 21, Thermo 16,
  Agilent 18, Bruker 17, Sciex 12, Shimadzu 2, Mobilion 2, UIMF 3, UNIFI 45 (vendor licenses on).
  End to end: msconvert on `source_cid_test_3scans.raw` wrote `<software id="pwiz" version="4.0.26334">`,
  matching its "ProteoWizard release: 4.0.26334" banner

## Progress Log

### 2026-11-30 - Session Start

Starting work on this issue. Created worktree `C:\dev\pwiz-mzmlversion` from
origin/master (69cb793982); `C:\dev\pwiz` was left alone because it holds uncommitted
edits to `NativeMessageBoxTest.cs`. Issue had no module label - inferred `pwiz`
(msconvert / msdata) and added it.

Wrote the regression test (red on master), fixed `MSData.PwizVersion`, `ProteoWizardVersion`
and `Reader_Waters`, added the harness check, audited every version property at the
developer's request. 13 test projects green. Code review folded into f05ea5de57; pushed and
opened PR #5091.

### 2026-12-03 - Merged

PR #5091 merged as commit a3fb3815ba; #5072 auto-closed. Shipped: `MSData.PwizVersion` is the
stamped assembly version (major.minor.{YY}{DDD}), so mzML `<software>` entries from every
reader match msconvert's "ProteoWizard release:" line; `Reader_Waters` no longer writes "1.0";
`ProteoWizardVersion.ToString()` returns the same 3-part version. Regression test plus a vendor
harness check guard it. All TeamCity configs green (Core Windows 767, Core Linux 514, no-vendor
604, Docker/Wine 351, Skyline 1865 tests). Deviation: the squash subject landed without the
`pwiz: ` module prefix ("Fixed stale ProteoWizard version written to mzML software entries
(#5091)") - left as is, not rewritten. Not done: release-branch backport (skyline_26_1 not
checked) and the C++ identdata/tradata pwiz-software-on-read behavior, which was never ported.

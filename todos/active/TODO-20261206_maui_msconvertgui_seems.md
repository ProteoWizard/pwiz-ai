# TODO-20261206_maui_msconvertgui_seems.md

## Branch Information
- **Branch**: `Skyline/work/20261206_maui_msconvertgui_seems` (Avalonia Skyline)
- **Checkout**: `I:\skygit_core\sky_avalonia`
- **Base**: stacked on `Skyline/work/20261130_skyline_algorithms` (no PR), which is stacked on
  PR #5078 `Skyline/work/20261124_skylinecore_split`
- **Module**: `skyline`
- **Push**: never pushed without Nick's say-so; 50 commits ahead of origin as of 2026-12-08

## Objective
Run the same tutorial tests against WinForms Skyline and Avalonia Skyline. Tests in
`pwiz_tools/Skyline/TestPortable` derive from AbstractTutorialAppTest / AbstractSkylineAppTest and
talk to the UI only through ISkylineApp / IUiWindow (SkylineCore/Ui). `SKYLINE_TEST_UI`
(`winforms` | `avalonia` | `avalonia-headless`) or the runsettings files
(TestSettings_WinForms / _Avalonia / _AvaloniaHeadless) pick the UI. Port each tutorial, building
whatever SkylineAvalonia dialogs it needs, and make it pass in all three modes.

## Status
Portable tests passing in all three modes (winforms ~2.5-3 min for all, headless ~25 s, avalonia ~30 s):
- [x] TestLiveReportsTutorialPortable
- [x] TestCustomReportsTutorialPortable
- [x] TestGroupedStudies1TutorialPortable
- [x] TestTargetResolver, TestSaveAsAlignmentTarget (moved to TestPortable)
- [ ] Next tutorial: not chosen yet. Do a read-only gap study first (what dialogs/verbs are missing
  in SkylineAvalonia and in the WinForms connector), then build in chunks, as for GroupedStudies1

## Progress Log

### 2026-12-07/08 - Night session (log `ai/.tmp/night-session-budget-20261207.md`)
Local commits on sky_avalonia, none pushed:
- `c917d12eab` Save As document-library rename + TestPortable staging (TestRunner/SkylineTester)
- `d164c00e07` Avalonia dialogs for LiveReports (Document Settings, annotations, lists, metadata
  rules, view editor, pivot, Quantification, Edit Group Comparison, fold change graphs, heat map),
  WinForms connector parity, portable LiveReports test
- `364a1882b8` Fixed IsotopeLabelPivot: after 564f8f003d moved it into pwiz.Skyline.Model.Databinding,
  `typeof(Transition)` bound to pwiz.Skyline.Model.Transition (parent namespace beats the using);
  now Entities.Transition / Entities.Precursor. This was TestCustomReportsTutorial line 301
- `20a18c0d19` file dialogs (in-app FileDialogWindow in test hosts; FormIds Dialog:Save As /
  Dialog:Open like WinForms native), Manage Reports, Preview
- `33f51be8dd` Find (Find All not ported)
- `91c96d0930` portable CustomReports test, AbstractTutorialAppTest
- `5f21d78f6f` open .sky.zip in Avalonia (File > Open, SrmDocumentSharing.Extract)
- `9bfb43ecb9` live group comparison Settings, Delete rows (SkylineCore DocNodeDeleter),
  IUiWindow.SelectGridRows, MultiButtonMsgDlg
- `a2de321507` portable GroupedStudies1 test; ExcelTestUtil moved to TestUtilCore
- `f7ebc17ff0` merged the algorithms branch (21 conflicts, mostly the pre-squash #5107);
  SkylineAiConnector.zip 26.1.2.342
- `72fa895b44` Avalonia heat map uses SkylineCore ClusterInput/ClusterGraphResults (5250 points identical)
- `50c5644669` merged algorithms again (brings #5078's CodeInspection fix 94cc79986f)
- `92de4361dc` removed the UTF-8 BOM from SkylineMcp.sln (added by 564f8f003d); CodeInspection passes

Ported elsewhere during the night:
- PR #5116 (SkylineCmd Save As document library) and PR #5117 (AI Connector control lookup/waits) on master
- #5078: `d14ac4a10b` (DocNodeDeleter, GroupComparisonModel.ApplyChangesToDocument, clustering to
  SkylineCore) and `94cc79986f` (CodeInspection had silently inspected nothing since the move to
  TestUI), both pushed
- algorithms branch: `96244dacae` JsonToolClient package fix, merges `3ef25dbbc4`, `2952cdae39`, pushed

**Next session handoff**: For detailed startup protocol, read
`ai/.tmp/handoff-20261206_maui_msconvertgui_seems.md` before starting work.

### Open items
- CodeInspection scans pwiz_tools\Skyline only, not pwiz_tools\SkylineAvalonia (plain literals,
  BOMs, banned calls go unchecked there). Needs Nick's call on which rules apply
- Avalonia gaps: Find All; Delete with no rows selected does nothing; list-row delete; the live
  group comparison Settings dialog is not closed with its grid; plain string literals; no Group
  Comparisons tab in Document Settings
- Two zip readers: pwiz.Common.SystemUtil.Zip vs SkylineAlgorithms/Formats/Zip
- NU1903 on SkylineAlgorithmsNative (ILCompiler 10.0.12); #5078's KnownILCompilerPack override could apply
- AiFolderTest, LocalizedHtmlTutorialsTest, SchemaDocumentsTest use the same fragile
  path-Replace root lookup that broke CodeInspection
- ConsoleImportPeptideSearchTest foreign key fix (#5078 bfe86fb9c0) should now be here; unverified
- WinForms connector "Copy... has no menu open" (Manage Reports from the Document Grid Reports
  menu) seen only on this branch's WinForms test layer; not reproducible on master
- Windowed Avalonia flake: TestCustomReportsTutorialPortable once failed "MessageDialog:Save As is
  in the way" with a garbled typed path; passed on rerun

### Gotchas
- Never git bisect in place in sky_avalonia: old commits re-point submodule worktrees and leave files
- Build: `build.bat --i-agree-to-the-vendor-licenses --no-tests` stages bin/staging/Release;
  Build-Skyline.ps1 needs `-SourceRoot I:/skygit_core/sky_avalonia -VendorLicenses -Configuration Release`
- Leave `pwiz_tools/Skyline/testEnvironments.json` untracked
- Portable test names end in `Portable`; never leave duplicate test names

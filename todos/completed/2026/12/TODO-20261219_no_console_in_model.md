# No console output in the Skyline model

## Branch Information

- **Branch**: `Skyline/work/20261219_no_console_in_model`
- **Base**: `master`
- **Module**: `skyline`
- **Status**: Completed
- **PR**: [#5169](https://github.com/ProteoWizard/pwiz/pull/5169) (merged 2026-12-19)

## Objective

Enforce the second half of the rule in `ai/docs/architecture-skylinecore.md`: the model has no
UI and no direct stream output. It reports through `IProgressMonitor`/`IProgressStatus` or throws
to its caller, which tells the user with an alert (SkylineWindow) or console output (SkylineCmd).
`Messages.WriteAsyncUserMessage` (Immediate Window in the GUI, console in the CLI) is the sparing
exception for a message with no caller to report it.

Follow-up to #5167, which enforced the UI half through namespaces.

## Tasks

- [x] Remove or reroute the live `Console` calls in `SkylineCore/Model` (four files).
- [x] CodeInspection: no uncommented `Console` output in files declaring
      `namespace pwiz.Skyline.Model`, waived by `// Purposely using Console here`.
- [x] Review every commented-out `Console` line in the model: tag the ones worth keeping, delete
      the rest.
- [x] CodeInspection: a commented-out `Console` line in Skyline or SkylineCore must end with
      `// DEBUGGING` or `// TESTING`.
- [x] TeamCity green; merge.

## Progress Log

### 2026-12-19 - Implemented (SKYLINE-DEV6, `C:\proj\pwiz`)

Live calls, four files:
- `AbstractDiaExporter.cs`: three cycle-debug lines (behind `DebugCycles`) now go through
  `Messages.WriteAsyncDebugMessage`.
- `Lib/BiblioSpecLiteBuilder.cs`: removed `Console.WriteLine(x.Message)`; the exception already
  goes to the progress monitor as the inner exception.
- `MemoryDocumentContainer.cs` and `Util/UtilInstall.cs`: test-log diagnostics that only run
  under a test (`# ` lines SkylineTester ignores). Each keeps one `Console` line in a helper
  (`LogToTestConsole`, `LogToConsole`) carrying the waiver comment. Routing these through
  `Messages` would lose them: tests install no trace listener that writes to the console.

Commented-out lines, decided with Brendan:
- Tagged `// TESTING`: the click-coordinates line in `Controls/Graphs/GraphChromatogram.cs`.
- Tagged `// DEBUGGING`: `MultiFileLoader.cs` (non-final status dump for nightly hangs),
  `Irt/RCalcIrt.cs` (two), `DocSettings/SrmSettings.cs`, `PeakImputation/PeakBoundaryImputer.cs`
  (two), `Results/SpectrumFilterPair.cs`, `TransitionGroupDocNode.cs` (documents the TODO above it).
- Deleted: `Results/ChromDataSet.cs` (two places), `Results/PeptideChromData.cs` (three places),
  `ImportPeptideSearch.cs` (Matt's two lines that built a list only to print its count).

Not in scope: commented-out `Console` lines in test projects (about 20) and in
`pwiz_tools/Shared` (three), and commented-out `Trace.WriteLine` (two in `ArdiaLoginDlg.cs`, one
in `MQuestFeatureCalc.cs`).

Verified, Release:
- Each new inspection fails when its marker is removed from one line and passes with it
  (`console-test-negative.log`, `console-test2-negative.log` in
  `ai/.tmp/sessions/20261210-stubdisk/`).
- CodeInspection 0 failures; ReSharper 2026.3 inspection zero warnings (`console-inspect2.log`).
- Test.dll 396/0 and TestData.dll 183/0, run on the live-call changes before the comment tags
  and deletions; `TestExportDiaList` passes.
- `/code-review` not run.

### 2026-12-19 - Merged

PR #5169 merged as commit `b672ccfa43`. Shipped the live-call cleanup in four model files, the two
CodeInspection rules (no `Console` output in `pwiz.Skyline.Model` namespaces; commented-out `Console`
lines must end with `// DEBUGGING` or `// TESTING`) and the tagging or deletion of the leftover
commented lines. Master (#5168) was merged into the branch first; CodeInspection passed on the
combination locally and all 18 checks passed. The first TeamCity round failed only on
`AaantivirusTestExclusion` on "MacCoss TeamCity Agent 2026-2", an agent antivirus problem that also
fails master builds there (4318584, 4316687) - not fixed here; the agent needs its build folder
excluded again. `/code-review` was not run on this PR. Nothing deferred.

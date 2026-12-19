# TODO-20261218_skyline_util_namespace_split.md

## Branch Information
- **Branch**: `Skyline/work/20261218_skyline_util_namespace_split` (in `C:\proj\pwiz` on SKYLINE-DEV6)
- **Base**: `master`
- **Created**: 2026-12-18
- **Status**: Completed
- **Module**: `skyline`
- **PR**: [#5167](https://github.com/ProteoWizard/pwiz/pull/5167) (merged 2026-12-19)
- **Supersedes**: `TODO-ui_free_model_phase2.md` (removed 2026-12-18; its last copy is in pwiz-ai
  history before this file was added). This is its task T2, "Util split guardrails".
- **Follows**: [#5078](https://github.com/ProteoWizard/pwiz/pull/5078)
  (`completed/2026/11/TODO-20261124_skylinecore_split.md`), which moved the non-UI code into
  `SkylineCore.dll` with every namespace unchanged.

## Objective

One namespace refactor, one PR: after it, a Skyline type's namespace says which side of the
UI line it is on, and no `pwiz.Skyline.Util` namespace is left.

- `pwiz.Skyline.Util` in SkylineCore becomes `pwiz.Skyline.Model.Util`, in folder
  `SkylineCore/Model/Util`.
- `pwiz.Skyline.Util` in the Skyline UI project becomes `pwiz.Skyline.UtilUI`, in folder
  `Skyline/UtilUI`.
- SkylineCore's `Controls` folder goes away.

## Why (Brendan, 2026-12-18)

The Util split was planned as the step BEFORE separating the model into its own assembly. The
plan was written in `TODO-ui_free_model_phase2.md` (deliverable 3) in 2025: "Model can
`using pwiz.Skyline.Util` and reach UI code that lives there." When the assembly split was
handed off, that first step was lost: a 2026-08-18 note recast T2 as "get the Model into its
own assembly" with "move types, KEEP namespaces" as the template, and #5078 recorded that it
superseded T2 and kept namespaces unchanged. So the assembly line exists, but one namespace
still spans both assemblies and does not say which side a type is on.

The full split was chosen over moving only the core side because it draws the line most
clearly, and the UI project already has many folders ending in `UI` (`EditUI`, `FileUI`,
`SettingsUI`, `ToolsUI`).

## Measured 2026-12-18 (master at `80d6fd6210` plus #5156)

| | Count |
|---|---|
| Core files declaring `pwiz.Skyline.Util` | 39, plus 6 in `pwiz.Skyline.Util.Extensions` (45 files, about 19,200 lines) |
| UI files declaring `pwiz.Skyline.Util` | 34 (`pwiz_tools/Skyline/Util`) |
| Files with `using pwiz.Skyline.Util` | 974 (299 in SkylineCore, 675 elsewhere) |
| `.resx` lines naming a `pwiz.Skyline.Util` type | 764 in 529 files |
| `*.Designer.cs` files naming one | 14 |

The `.resx` references are all UI types: `FormEx` (421), `Helpers+ModeUIExtender` (280),
`DockableFormEx` (36), `ModeUIInvariantFormEx` (24), `CreateHandleDebugBase` (3). They become
`pwiz.Skyline.UtilUI.*` by text replacement, in the English, `ja` and `zh-Hans` files alike.

No string outside C# names a CORE Util type. That search was for the namespace text only; see
the audit task below.

SkylineCore's `Controls` folder is four files, 330 lines:

| File | Namespace | Used by |
|---|---|---|
| `Controls/Clustering/ClusterInput.cs` | `pwiz.Skyline.Controls.Clustering` | 3 UI files, nothing in core |
| `Controls/Clustering/ClusterGraphResults.cs` | same | 1 UI file, nothing in core |
| `Controls/Clustering/DataSchemaInput.cs` | same | 1 UI file, nothing in core |
| `Controls/Graphs/GraphTypeSummary.cs` | `pwiz.Skyline.Controls.Graphs` | 29 UI files, 1 core file |

These four are the only files in SkylineCore with a UI-style namespace.

## Tasks

- [x] Audit before renaming: persisted or reflected type names under `pwiz.Skyline.Util`
      (`user.config` and `Settings` types, XML serialization, saved reports and layouts,
      `Type.GetType`, tool and connector APIs, embedded resource names read by string).
      Anything persisted needs a reader for the old name.
- [x] Check the localization tooling (ResourcesOrganizer CSVs, `proteowizard-translation`
      skill) keys on `.resx` path or resource name before moving `UtilResources.resx` and
      `Extensions/ExtensionsResources.resx`, and before rewriting 529 form `.resx` files.
- [x] Move `SkylineCore/Util` to `SkylineCore/Model/Util`; namespaces
      `pwiz.Skyline.Model.Util` and `pwiz.Skyline.Model.Util.Extensions`.
- [x] Move `Skyline/Util` to `Skyline/UtilUI`; namespace `pwiz.Skyline.UtilUI`.
- [x] Fix the 974 `using` sites: each file gets the one or two namespaces it actually needs,
      in the order `ai/STYLEGUIDE.md` gives. Watch for partial qualification inside
      `pwiz.Skyline.Model.*`, where a bare `Util.X` now resolves to `Model.Util` first.
- [x] Rewrite the `.resx` and designer type references to `pwiz.Skyline.UtilUI`.
- [x] `Controls` out of SkylineCore: confirm no non-UI test needs the three Clustering files,
      then move them back to the Skyline project (or to `Model` if one does); move
      `GraphTypeSummary` under `Model` with a `pwiz.Skyline.Model` namespace.
- [x] Guardrail: the existing CodeInspection rule already forbids `pwiz.Skyline.*UI` in Model
      code, which covers `UtilUI`. Add what it does not cover: no file under `SkylineCore/`
      declares a namespace outside `pwiz.Skyline`, `pwiz.Skyline.Model*` and
      `pwiz.Skyline.Properties`, and nothing declares `pwiz.Skyline.Util`.
- [x] Review while there: UI `Util` files that are model code held in the UI project by one
      UI dependency (`SettingsImporter`, `SharedSettingsMerger`, `HistogramHelper`,
      `PanoramaPublishUtil` are candidates). List them; move only the clear ones in this PR.
- [ ] Docs that name the old folders or namespace: `ai/STYLEGUIDE.md`, `ai/docs/`, the
      architecture note carried from #5078 (`ai/docs/architecture-skylinecore.md`, not yet
      written), and a short "Model/Util or UtilUI?" rule.
- [ ] Full gates: build, CodeInspection, ReSharper inspection, the full local test run, all
      TeamCity configurations including Linux and the Wine container.

## Progress Log

### 2026-12-18 - Started; audits; the mechanical split (SKYLINE-DEV6, `C:\proj\pwiz`)

**Audit: persisted or reflected Util type names - nothing blocks the rename.**
- No string in code names a `pwiz.Skyline.Util` type. `Type.GetType` readers
  (`Xml.GetTypeAttribute`, used by `FeatureCalculator`) persist `pwiz.Skyline.Model.Results.Scoring`
  types only.
- The report help pages (`Documentation/Help/*/Reports-*.html`) use the full type name as an
  anchor for `AnnotatedDouble`, `ScoredPeakValue` and `SourcedPeakValue`; rewritten with the rest.
- Form `.resx` `>>x.Type` entries are informational. They named `Helpers+ModeUIExtender`, a
  class since renamed `ModeUIHelpers` (the designer files already use that name); they now say `pwiz.Skyline.UtilUI.ModeUIHelpers+ModeUIExtender`.

**Audit: translation tooling - low risk, not yet proven.** `Translation/LastReleaseResources.db`
(the 26.1 strings) keys localizable text WITHOUT its file (`InvariantResource.File` is null for
text), so moving `UtilResources.resx` and `ExtensionsResources.resx` does not orphan their
translations; its paths are already pre-#5078 (`pwiz_tools\Skyline\Util\UtilResources.resx`,
`...\Skyline\Model\...`). Non-text entries (layout, `>>x.Type`) are keyed with the file, and no
form `.resx` moved. Still to do: a ResourcesOrganizer round trip on the branch.

**The split** (`886e2dfea9`, 1,603 files): done by `util-split.py` and `util-split-fix.py`
(session folder `ai/.tmp/sessions/20261210-stubdisk/`). The script inventories the types and
extension methods each side declares, moves the folders with `git mv`, rewrites namespaces,
qualified names and `.resx` type names, and gives each file the using or usings it needs
(505 core only, 157 UI only, 135 both, 23 neither). A build-and-fix loop then added the using to
32 files that only use extension methods with common names (`IndexOf`, `Contains`, `Deserialize`).
Release build of the solution plus TestTutorial, TestPerf and SkylineTester succeeds;
`CodeInspection` passes. Not yet run: ReSharper inspection (redundant usings), any other test.

**Found on the way:**
- `ai/scripts/Skyline/Build-Skyline.ps1` on pwiz-ai master still built `Test` as `net10.0-windows`;
  #5078 made it plain `net10.0`, so the build failed with NETSDK1005. Fixed on pwiz-ai master
  2026-12-18 (it now omits `-f` for a project that does not target it, and has a `TestUI`
  target). `Run-Tests.ps1` on master was already correct.
- A checkout built before #5078 keeps stale generated files at the old paths
  (`Skyline/ProtocolBuffers/GeneratedCode`, `Skyline/Model/Koina/Config/KoinaConfig.xml`) and stale
  `obj` folders; they show as untracked after the update and should be deleted.

### 2026-12-18 - Controls out of SkylineCore, guardrail, master merged, tests

- `15c7592539`: all four `SkylineCore/Controls` files went under `Model`, not back to the UI
  (Brendan: a prior session judged them non-UI; reading them confirms it). `ClusterInput`,
  `ClusterGraphResults`, `DataSchemaInput` -> `Model/Databinding/Clustering`
  (`pwiz.Skyline.Model.Databinding.Clustering`); `GraphTypeSummary` -> `pwiz.Skyline.Model`
  (user settings store the enum's values, not its namespace). SkylineCore has no `Controls` folder.
- Two `CodeInspection` rules: SkylineCore declares only `pwiz.Skyline`, `pwiz.Skyline.Model.*`
  and `pwiz.Skyline.Properties` (generated protocol buffer code under `obj` exempt), and nothing
  declares or uses `pwiz.Skyline.Util`.
- `d019a7088c`: merged master (with #5156, which edits the moved `UtilIO.cs`) - no conflicts.
- `190f43ab24`: removed the 21 usings in the split's namespaces that the ReSharper inspection
  reported redundant; six comments now name the new file locations. The local inspection cannot
  resolve several referenced projects (6,914 unresolved-symbol errors), so TeamCity's inspection
  is the real check for redundant usings.
- AssortResources (Brendan's question): it names a folder's resource file `<Folder>Resources.resx`
  and its namespace root namespace + folder path. `Model/Util` still gives `UtilResources` and
  `Model/Util/Extensions` `ExtensionsResources`, in the namespaces the designer files now use;
  `UtilUI` has no resource file and would get `UtilUIResources` if it ever needs one.
  `CodeInspection` runs the assorter in inspect mode over SkylineCore and passes.
- The four candidate files stay in `UtilUI`: three use dialogs or graphs; `SharedSettingsMerger`
  has no UI dependency but only `Program.cs` uses it.
- Tests on `190f43ab24` (Release, SKYLINE-DEV6; logs `ai/.tmp/sessions/20261210-stubdisk/utilsplit-tests-*.log`,
  `utilsplit-func-smoke*.log`): Test.dll 396, TestData.dll 183, CommonTest.dll 43, TestUI.dll 69
  (includes `CodeInspection`), all passing; functional sample in en/ja/zh: `TestImportSettings`,
  `TestPeakAreaRelativeAbundanceGraph`, `TestDocumentGridExport`, `TestExportMethodDlg`, and
  `TestClusteredHeatMap`, `TestListClustering` in en/ja. Not run locally: the rest of
  TestFunctional, TestTutorial, TestPerf, TestConnected (they compile).
- At merge: update `ai/docs` (`architecture-files.md`, `architecture-error-handling.md`,
  `project-context.md`, `style-guide.md`, `skyline-mcp-design-guide.md`) and
  `ai/scripts/Skyline/Replace-SkylineDailyResx.ps1`, which still name the old paths and namespace.

### 2026-12-18 - ReSharper 2026.3 warnings to zero; PR #5167 opened

Brendan saw 972 warnings from ReSharper > Inspect > Code Issues in Solution. Not the
reorganization and not #5078: three inspections exist only in ReSharper 2026.3 (Visual Studio
and the global `jb` here), not in the 2025.3.3 TeamCity pins in `.config/dotnet-tools.json`,
whose status on master is clean.

- `InvocationIsCultureSensitive` (776) and `DefaultStringComparerUsage` (81): set to HINT in
  `Skyline.sln.DotSettings`; `Sync-DotSettings.ps1` copied the lines to the Pwiz, AutoQC,
  SkylineBatch and SkylineMcp solution settings.
- `ConfusingCharAsIndex` (104) is the 2026.3 name of `CharImplicitlyConvertedToNumeric`; the new
  name was added beside the old in `SequenceUtil.cs` (Brendan) and `SSRCalc3.cs`. Keep both
  until the pinned tool moves to 2026.x.
- `ArdiaCredentialHelper` made static; `ExportMethodDlg` target type comparison given an
  explicit `StringComparison.CurrentCultureIgnoreCase`; three more redundant usings removed.
- The local inspection was unreliable because `Build-Skyline.ps1 -RunInspection` did not pass
  Platform and pinned one TargetFramework on a solution mixing `net10.0` and `net10.0-windows`.
  Fixed on pwiz-ai master (`70e78b8c`): 8,278 issues became 5 real ones, then zero.
  Log: `ai/.tmp/sessions/20261210-stubdisk/utilsplit-inspect5.log`.

Commit `a0e52ad42d`. CodeInspection, TestExportMethodDlg, TestSummaryGraphVisibility pass; the
four unit-test assemblies were not re-run after this commit. PR #5167 opened with label `skyline`.

### 2026-12-19 - Merged

PR #5167 merged as commit `9a2461677c`. Shipped: `SkylineCore/Util` is `SkylineCore/Model/Util`
(`pwiz.Skyline.Model.Util`), `Skyline/Util` is `Skyline/UtilUI` (`pwiz.Skyline.UtilUI`), SkylineCore
has no `Controls` folder, two CodeInspection rules hold the line, and the ReSharper 2026.3 warnings
are at zero. All 20 PR checks passed. Master had gained #5162, #5164, #5165 and #5166 since the
branch last merged it; the combined tree was built and CodeInspection run locally before merging,
not pushed.

Left unchecked above, and why:
- Docs: the old paths and namespace in `ai/docs` (five files) and `Replace-SkylineDailyResx.ps1`
  were updated at merge. Not written: `ai/docs/architecture-skylinecore.md` and a short
  "Model/Util or UtilUI?" rule. Line ranges in the `architecture-files.md` source table were
  already out of date and were left as they were.
- Full gates: TeamCity ran every configuration; the full local run of TestFunctional and
  TestTutorial was never done, and `/code-review` was skipped by decision.

Follow-ups, none filed as issues:
- #5164 added `SkylineCoreTypesInUINamespacesLookahead()` to CodeInspectionTest for SkylineCore
  types in UI-looking namespaces (`ClusterInput` in `pwiz.Skyline.Controls.Clustering`). This PR
  moved those types, so the helper now matches nothing and its comment is out of date.
- When the pinned ReSharper tool moves from 2025.3.3 to 2026.x, the `CharImplicitlyConvertedToNumeric`
  comments beside `ConfusingCharAsIndex` in `SequenceUtil.cs` and `SSRCalc3.cs` can go.
- `SharedSettingsMerger` has no UI dependency and stayed in `UtilUI` because only `Program.cs` uses it.

### 2026-12-19 - Follow-ups

- PR [#5168](https://github.com/ProteoWizard/pwiz/pull/5168) merged as `1110af9f63`: removed the
  `SkylineCoreTypesInUINamespacesLookahead()` exemption #5164 had added, which matched nothing after #5167.
- `ai/docs/architecture-skylinecore.md` written, including the "Model/Util or UtilUI?" rule.
- The no-stream-output half of the rule is `TODO-20261219_no_console_in_model.md` (PR #5169).

## Timing

The PR touches about a thousand files and conflicts with every open Skyline PR. Announce it,
pick a moment with few open PRs, and merge quickly once green. Other branches then take
`git merge origin/master` and re-run the rename on their own new files.

## Carried from `TODO-ui_free_model_phase2.md`

That TODO's other items are finished and need no successor:

- T0, T3, T4, T5 (headless report export, zero Model-to-UI references): PR #3700, 2025-12.
- T1 (path-scoped inspection rule): the mechanism (`RequiredPathMasks`) landed with the
  CommonUtil WinForms split, #4587. For the model it is now enforced by the compiler instead:
  SkylineCore is plain `net10.0` and cannot reference WinForms.
- T6 (audit `Common` for WinForms that Model could pull in): #5078 split `Common` and
  `PanoramaClient` into plain `net10.0` and WinForms halves.

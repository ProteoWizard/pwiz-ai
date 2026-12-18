# SkylineCore: move all non-UI Skyline code into a plain net10.0 DLL

## Branch Information
- **Branch**: `Skyline/work/20261124_skylinecore_split` (from `origin/master` @ `62b9748240`)
- **Created**: 2026-11-24
- **Status**: Completed
- **PR**: [#5078](https://github.com/ProteoWizard/pwiz/pull/5078) (merged 2026-12-18; diagrams in
  nickshulman/pr-assets `pwiz/5078-skylinecore-split`)
- **Module**: `skyline`
- **Supersedes**: T2 and T6 of `ai/todos/backlog/TODO-ui_free_model_phase2.md`
- **Template**: `ai/todos/completed/2026/08/TODO-20260818_commonutil_winforms_split.md`
  (CommonUtil -> CommonBaseUI: move types, KEEP namespaces, pay only in project references)

## Goal

`Skyline(-daily).exe` references both `SkylineCore.dll` (non-UI) and the UI code it keeps;
`SkylineCmd.exe` references `SkylineCore.dll` only and runs on Linux.

## Decisions (Nick, 2026-11-24)

| Question | Decision |
|---|---|
| TFM of the new DLL | **plain `net10.0` from day one** - the compiler is the verifier. Shared libs it needs get split/retargeted first. |
| Layout | **Move files into a new project folder** `pwiz_tools/Skyline/SkylineCore/`, namespaces unchanged |
| Assembly name | **`SkylineCore.dll`** (same in both channels) |

## Measured state (2026-11-24, before any edits)

Skyline .cs files touching WinForms, by folder: Model 1/593, Util 23/70, Properties 6/7,
Controls 173/197, SettingsUI/EditUI/FileUI/ToolsUI/Alerts/Menus nearly all.

Shared projects Skyline references:

| Project | TFM now | WinForms/Drawing files | Needed by core? |
|---|---|---|---|
| CommonUtil | net10.0 | 0 | yes |
| ProteowizardWrapper | net10.0 | 0 | yes |
| BiblioSpec.IO | net10.0 | - | yes |
| CommonMsData | net10.0-windows | **0 of 49** | yes - retarget only |
| BiblioSpecUtil | net10.0-windows | **0 of 4** | yes - retarget (check its refs) |
| ProteomeDb | net10.0-windows | 2 of 21 (`Forms/ProteomeDbForm`) | yes - move the form out |
| PanoramaClient | net10.0-windows | 7 of 12 (3 picker forms) | yes - split pickers out |
| Common | net10.0-windows | **60 of 208** | yes (DataBinding etc.) - real split |
| CommonBaseUI, CommonFileDialogs, MSGraph, ZedGraph | -windows | UI by design | no |
| CarafeSharp.Core/.Proteome, SkylineTool, Bruker.PrmScheduling | TBD | TBD | check |

### Dependency probe (throwaway csproj, not committed)

`ai/.tmp/sessions/20261124-separateui/probeA/probeA.csproj` compiles Model/**, Util/**,
Properties/**, ProtocolBuffers/GeneratedCode, CommandLine.cs, CommandArgs.cs against the built
Release DLLs (WinForms allowed), so errors = what that set needs from Skyline's own UI.
Roslyn reports declaration-level errors only until those are clean, so each pass shows one layer.

- Pass 1 (`winforms-true.log`): 47 errors, all in Util/Properties `using` of UI namespaces
  plus 2 `SkylineWindow` in Model signatures.
- Pass 2 (`pass2.log`, 31 UI-touching Util/Properties files excluded via `exclude.props`):
  122 errors. Missing types: `IPooledStream` 34, `ILongWaitBroker` 17, `IStreamManager` 16,
  `FileSaver` 9, `ConnectionPool`/`Server` 3, `TemporaryDirectory` 2, Settings list classes.
  i.e. the knots are `Util/UtilIO.cs`, `Util/ILongWaitForm.cs`, `Properties/Settings.cs` +
  `*List.cs`, not Model.
- Not yet seen (body layer): `Program.*` from core files (~100 uses, 16 Model files: Log,
  EXIT_CODE_*, UnitTest, ReportException, MainWindow, FunctionalTest, Name, ModeUI, ...);
  `SkylineWindow` in 28 Model files, mostly databinding link actions via
  `SkylineDataSchema.SkylineWindow` plus statics (`FindChromInfo`, `CreateDeleteNodesEntry`,
  `GetViewFile`); `Properties.Resources` (strings needed by core, images are not).

## Plan

### Phase 0 - shared prerequisites (core can only reference plain net10.0) - DONE `60321a0c1a`
- [x] CommonMsData -> net10.0. CA1416 (on for plain TFMs via Directory.Build.targets) flagged
      DPAPI: `CommonTextUtil.Encrypt/DecryptString` now guard `OperatingSystem.IsWindows()` and
      throw PlatformNotSupportedException, instead of [SupportedOSPlatform] which would have
      spread to RemoteAccount -> Settings -> all of core. Windows behavior unchanged.
- [x] BiblioSpecUtil -> net10.0 (no code change)
- [x] ProteomeDb -> net10.0 (`Forms/ProteomeDbForm` was already Compile-Removed)
- [x] PanoramaClient -> net10.0; pickers + folder browser + unused Settings/App.config -> new
      `PanoramaClientUI` (RootNamespace `pwiz.PanoramaClientUI`, forms keep `pwiz.PanoramaClient`)
- [x] Common -> net10.0; UI half -> new `CommonUI` (pwiz.CommonUI.dll, RootNamespace pwiz.Common)
- [x] CarafeSharp.Core/.Proteome and Bruker.PrmScheduling are already net10.0. SkylineTool is
      net10.0-windows without WinForms - check when core needs it.
- [ ] Inventory Windows-only APIs the core keeps using - CA1416 will report these in Phase 1

#### How the Common split was done (reusable for Skyline)
- Moved: `Controls/**`, `DataBinding/Controls/**`, `Graph/**`, `Resources/**` (images + DPI
  icons), and DataBinding `AbstractViewContext`, `IViewContext`, `EventTaskScheduler`,
  `SortableBindingList`, `Filtering/IFilterAutoComplete`, `Internal/BindingListView`,
  `Internal/QueryRequestor`.
- `RowItemValues` stays (Model's CellLocator uses it); its two grid methods became
  `BoundDataGridView.GetRowItemValues(Type)` / `GetSelectedRowItems()` (7 call sites).
- 8 DataBinding.Internal types made public (QueryResults, QueryParameters, IQueryRequest,
  RowSourceWrapper, TransformResults, Abstract/Foreground/BackgroundQuery). NOT
  InternalsVisibleTo: that would expose Common's internal Resources to CommonUI -> CS0436.
- Resources: classified each entry by which tree uses it (scripts in
  `ai/.tmp/sessions/20261124-separateui/`: resx_usage.py, split_resources.py,
  move_resource.py). Common keeps an INTERNAL `pwiz.Common.Properties.Resources` (71 strings);
  CommonUI owns the one PUBLIC class of that name (images + UI strings) so DpiIcons'
  `<ns>.Properties.Resources` discovery still works. PanoramaClient's class stays public
  (Skyline and CommandLineTest use it), so PanoramaClientUI's is
  `pwiz.PanoramaClientUI.Properties.Resources`.
- Gotcha: the usage scan missed a `Resources\n    .Name` split across lines, and strings used
  by Skyline itself. The compiler caught both; re-run classification with that in mind.
- Wiring: CommonUI/PanoramaClientUI references added next to every Common/PanoramaClient
  reference (Skyline, 8 test projects, CommonTest, SkylineBatch + test); both .sln files;
  installer `Product-template.wxs` + `FileList64-template.txt`; CodeInspection scan roots;
  `LocalizedResourcesTest` + `ResourcesTest` sentinels (ResourcesTest's Common sentinel was
  `typeof(ViewEditor)`, which moved - the #4587 silent-drop pattern); SkylineTester Forms tab
  DLL list; IconBuilder `common.manifest` output path.

#### Installer: nothing to do for new assemblies
The .NET 10 installer is Inno Setup (`Executables/Installer/build.ps1` + `Setup.iss`): it
stages the WHOLE Skyline build output (skipping only doc XMLs and non-Windows runtimes) and
packages it recursively, so new DLLs and satellites ship automatically. The WiX
`Product-template.wxs` / `FileList64-template.txt` are read only by the unused net472
`SetupDeployProject` - dead, per Nick "we don't care about wix anymore". Edits to them in
`60321a0c1a` reverted in `040c420294`. The WiX files were since deleted from master by #5114
(merged 2026-12-08), so the "installer" item in the Wiring list above no longer applies.

#### Other
- `LocalizedResourcesTest` never covered pwiz.Common or PanoramaClient until now (now does, passes).

### Phase 1 - SkylineCore project - DONE `62b02cc88b` (local)

Solution, TestTutorial, TestPerf, SkylineTester all build. SkylineCore is plain net10.0 with
CA1416 clean. Moved (git mv): Model/, ProtocolBuffers/ (+ .gitignore paths), CommandLine.cs,
CommandArgs.cs, CommandArgUsage.*, SkylineResources.*, Properties/{Settings*, *List.cs,
Resources.* (strings), PropertiesResources.*}, ~50 non-UI Util files.

Design decisions taken (worth review):
- **Resources**: core keeps public `pwiz.Skyline.Properties.Resources` (1117 strings, ~1290 refs
  unchanged). The 148 images are `Properties/ImageResources` in the exe; ~360 refs rewritten
  (`Resources.X` -> `ImageResources.X`). `DpiIcons` discovery also accepts
  `*.Properties.ImageResources.resources`; `DpiUtil` and the icon tests use `ImageResources`.
- **Settings lists**: core lists keep data/defaults/Title/Label/CopyItem. Their 31
  EditItem/EditList/AcceptList overrides (+ ServerList's 4 dialog helpers) moved verbatim into
  exe `Properties/SettingsListEditors.cs`: a registry by list type + extension methods of the
  same names, so the ~75 callers did not change. `EditListDlg`/`SettingsListComboDriver` get
  editors via `SettingsListEditors.GetItemEditor<T>(list)` (type tests `as IItemEditor<T>`
  broke silently - caught by TestAccessServer etc.). `IItemEditor<T>` moved to exe
  `Util/ListEditors.cs`; `IListEditor<T>` deleted (no users left).
- **Program**: core `ProgramContext` holds what core needs (test flags, exit codes, Name, CLI
  import options, TestExceptions, ReportException, ModeUI, RunLongOperation) + optional
  `IProgramUI UI` that exe `Program.Init` installs (ModeUI, MainWindow, ActiveDocument,
  ReportException -> dialog, RunLongOperation -> LongOperationRunner, UserLogin). Null in
  SkylineCmd, as Program.MainWindow was. 189 refs renamed. TestRunnerLib's InvokeSkyline
  reflects on Program then ProgramContext (it sets FunctionalTest/UseOriginalURLs by name).
- **SkylineWindow from Model**: core `ISkylineDocumentWindow` (SkylineWindow implements;
  `ShowCalibrationForm(bool singleBatch)`, `ZoomChromatogramToPeak`, explicit impls).
  `SkylineDataSchema.SkylineWindow` is that interface; UI uses `GetSkylineWindow()` extension.
  Static helpers moved: `SkylineViewFile.GetViewFile/EXT_VIEW`,
  `AuditLogEntry.CreateDeleteNodesEntry`, `TransitionGroupDocNode.FindChromInfo`.
- **Split mixed files**: LongWaitBroker.cs (ILongWaitBroker, ProgressWaitBroker,
  ProgressUpdateEventArgs, IWebHelpers, new SilentLongWaitBroker), Server.cs, UiModes /
  UiModeChoices, PeptideToMoleculeTextMapper / ModeUIHelpers.FormTextMapper (exe `Helpers`
  partial renamed `ModeUIHelpers`: partial classes cannot span assemblies; 82 refs),
  ExceptionUtilUI, FileSaver.CanSave(IWin32Window) extension, PanoramaShareVersions (CLI
  Panorama version negotiation), BatchModifyInfo, GraphTypeSummary enum (persisted in
  Settings; namespace kept), CarafeModelChoice -> Model/Lib/AlphaPeptDeep.
- **ZedGraph out of Model**: dead `bootstrapCurves` param deleted; SampleType symbol table
  moved to CalibrationGraphControl; Bruker scheduling points are `(double X, double Y)`.
- **Annotations**: `ColorBrush` (name kept - .skyl audit logs refer to it) is a Color;
  audit text identical (`RgbHexColor.GetHex`); UI `AnnotationBrushes` caches brushes.
- **Report export**: RowFactories used BindingListSource (WinForms) for sorted/pivoted reports;
  now `SynchronousQuery.GetReportResults` in Common (same query pipeline, calling thread).
- **Windows-only APIs guarded** (CA1416): DPAPI throws off Windows; audit user =
  `Environment.UserName` off Windows; portable settings ownership = not owned off Windows;
  process-tree kill via `Process.Kill(true)` off Windows; Thermo/ProteinPilot/DIA-NN registry
  lookups return "not installed". Windows behavior unchanged in all.
- SkylineTool -> plain net10.0; pipe transport classes `[SupportedOSPlatform("windows")]`.
- Version stamping shared via `SkylineAssemblyVersion.targets` (Install reads SkylineCore).
- `InternalsVisibleTo` as attributes (`SkylineCore/Properties/InternalsVisibleTo.cs`):
  GenerateAssemblyInfo=false silently disables `<InternalsVisibleTo>` items.

Found, NOT fixed (pre-existing):
- CodeInspection's `InspectMisplacedResources` has been a no-op since Skyline.csproj went
  SDK-style: AssortResources reads `<Compile Include>` items and there are none. Repointed to
  SkylineCore's Resources.resx so it still runs.

Phase 2 notes:
- app.config (app-scoped settings: InstallUrl, ProductName...) is the exe's; SkylineCmd needs
  its own copy or equivalent once it stops loading Skyline.

### Phase 1b - immutable settings lists (Nick, 2026-11-24) - DONE `de6b7eb330` (local)

Request: the lists stored in Settings should be immutable; listen on Settings property changes,
not list events; with immutable values Settings itself is thread-safe.

Done (builds: Solution, TestTutorial, TestPerf, MSConvertGUI):
- `XmlMappedList` immutable: read-only keyed list (`IReadOnlyMappedList` in CommonUtil, which
  `MappedList` also implements), built only while reading XML / in `ChangeItemsWith` on a copy.
  Deliberately NOT `IList<T>`: tried read-only IList with throwing mutators (as
  System.Collections.Immutable does) and `ShareListDlg` compiled and threw at run time
  (TestShareSettings). Read-only consumers take `IEnumerable`/arrays instead.
- `XmlMappedListChanges`: `ChangeAdd/AddRange/Items/Insert/ItemAt/Remove/RemoveAt/RemoveKey/
  Clear/Value/Replace/AddDefaults`, same semantics as the old mutators. Typed through
  `ISelfTypedList<TList, TItem>`, which each concrete list class declares naming itself
  (inferring TItem from the argument failed for subclass items, e.g. RCalcIrt).
- `SettingsListNotifying` + `ListChanged` deleted; RTLinearRegressionGraphPane and ViewLibraryDlg
  listen to `Settings.Default.PropertyChanged`. SearchToolList's lock workaround deleted.
- Editing split from storage: drivers/EditListDlg edit a copy and store the result through
  `Settings.SetSettingsList(list)` (property found by list type; `IsSettingsList` says whether
  a driver's list came from Settings). Getter `EnsureDefault` returns a list, stored if changed.
- ~300 mutation sites rewritten (script for `Settings.Default.X.Op(...)` statements, the rest
  by hand). Aliasing bug found by PasteTest: `ImportDocumentXml` was given the stored mod lists
  and added to them itself; its two list params are gone, it reads them after updating.
  JsonToolServer.AddSettingsListItem reflected for `Add` (TestJsonToolServerSettings).
- New `SettingsListPropertiesTest`: one property per list type; list classes name themselves;
  setting each list property raises PropertyChanged under the property's name.

Not yet immutable (needed before Settings is actually thread-safe): UniqueList<GraphTypeSummary>
x4 (with CollectionChanged hooks), List<string> x3+, SerializableDictionary x3, PersistedViews,
StringCollection x2, OpenDataSourceState (settable POCO). ~200 uses. Not doing it: Nick
2026-11-24, "Don't worry about making other values thread safe."

### Phase 1 - original checklist
- [ ] `pwiz_tools/Skyline/SkylineCore/SkylineCore.csproj`, RootNamespace `pwiz.Skyline`,
      embedded resources (mapping.xml, iRT .sky, KoinaConfig) and protobuf generation move with it
- [ ] git mv Model/, CommandLine.cs, CommandArgs.cs (+usage resx), ProtocolBuffers, non-UI Util
- [ ] Split mixed files: UtilIO, ILongWaitForm, Util.cs, Settings.cs + list classes
- [ ] Core-side replacement for the `Program` members the core uses (UI members stay in Program)
- [ ] Replace `SkylineWindow` uses in Model with an interface the UI implements
- [ ] Split `Properties/Resources`: strings to core, images stay in the exe
- [ ] Settings: one `pwiz.Skyline.Properties.Settings` type must stay one type so user.config
      keeps its section; move the UI-typed enums it persists into core rather than splitting it

### Phase 2 - SkylineCmd - DONE `536d3c39b8` (local)
- [x] Reference SkylineCore, call CommandLine directly; drop the reflection loader and
      UseWindowsForms; target net10.0 (runtimeconfig: Microsoft.NETCore.App only)
- [x] SkylineCmd `--ui` removed (Nick: "get rid of the --ui argument"). Skyline.exe's own
      `--ui` (CommandLineUI, used by DevTools/ImportPerf) and the `CMD<guid>` pipe mode stay.
- [x] Core `CommandLineProgram`: InitializeProcess (shared with Program.Main) + Run
- [x] A SkylineCore.dll missing beside SkylineCmd fails as Run is JIT-compiled; Run is kept out
      of Main (NoInlining) so Main reports it. TestSkylineCmdInEmptyDirectory asserts that.
- [x] Linux (WSL Ubuntu 24.04, runtime in ~/.dotnet via dotnet-install.sh): `--version`, and
      open .sky + import 2 mzML + save + export report gives a report identical to Windows.
      Fixed on the way (raw P/Invokes CA1416 does not see): IsRunningOnWine, GetTempFileName
      (managed CreateTempFile), DirectSerializer direct I/O (managed path off Windows),
      MemoryInfo (GC info), cache copy with progress, hard links (copy), 8.3 paths,
      Downloads folder (OSVersion.Major >= 6 is true on Linux 6.x kernels).
      Script: ai/.tmp/sessions/20261124-separateui/linux_import.sh
- Not Linux-capable by nature: vendor method export (Advapi32 registry lookups),
  FileLockingProcessFinder (rstrtmgr), vendor raw files.

### Phase 3 - guardrails and packaging (lessons from #4587)
- [ ] CodeInspection rule scoped by PATH to SkylineCore/** (the TFM does most of it)
- [ ] Test projects reference SkylineCore; LocalizedResourcesTest/ResourcesTest sentinels;
      P/Invoke allowlist test reaches the new assembly
- [ ] Installer: none needed (Inno stages the whole output). Check only that build.ps1's
      test-file guard does not trip on SkylineCore
- [ ] Docs: build-and-test guide, skyline-development skill

### Phase 3 - guardrails - DONE `9cb5060f76` (local)
- [x] Windows P/Invokes in the plain net10.0 assemblies are `[SupportedOSPlatform("windows")]`
      (CommonUtil Advapi32/Gdi32/Kernel32/Shell32/Shlwapi, FileLockingProcessFinder, SkylineCore
      Kernel32Unsafe + GetTempFileName + GlobalMemoryStatusEx), so CA1416 (an error locally)
      flags any unguarded caller at build time. It found what Phase 2 found at run time, plus:
      NaturalFilenameComparer (StrCmpLogicalW -> managed natural compare off Windows), vendor
      method export lookups (off Windows = "not installed"), FileLockingProcessFinder, FastRead/
      FastWrite (throw BulkReadException off Windows = managed path).
- [x] `Kernel32.FormatExitCode`/`NtStatus` (pure managed) moved to `ProcessExitCode` so Kernel32
      can be marked whole.
- [x] `PlatformNeutralPInvokeTest`: every [DllImport] in SkylineCore, SkylineTool, pwiz.Common*,
      PanoramaClient, ProteomeDb, ProteowizardWrapper, BiblioSpec* must be platform-marked.
      Checked it fails when a mark is removed. Pwiz.* (pwiz-sharp/vendors) out of scope.
- [x] A path-scoped CodeInspection rule for SkylineCore: not needed - the net10.0 TFM already
      makes WinForms uncompilable there, and CA1416 + the test above cover Win32.
- [x] Installer: build.ps1's test-file guard matches exact names, SkylineCore passes; the
      bundled Windows Desktop runtime includes Microsoft.NETCore.App, which SkylineCmd needs.
- [ ] Docs: land the draft below as ai/docs/architecture-skylinecore.md when the PR merges
      (ai docs are shared by all branches; master does not have SkylineCore yet), and link it
      from build-and-test-guide.md and the skyline-development skill.

#### Draft: ai/docs/architecture-skylinecore.md
> **SkylineCore and SkylineCmd.** Skyline is three assemblies. `SkylineCore.dll`
> (pwiz_tools/Skyline/SkylineCore, plain `net10.0`) holds the model, CommandLine, Settings and
> its lists, string resources and non-UI utilities. `Skyline(-daily).dll` (`net10.0-windows`)
> holds every form, control and image, and references SkylineCore. `SkylineCmd.exe` (plain
> `net10.0`) references only SkylineCore and runs on Linux and macOS.
>
> **Where code goes.** Anything SkylineCmd can reach goes in SkylineCore and must compile
> without WinForms or System.Drawing. Core code reaches the UI only through
> `ProgramContext.UI` (`IProgramUI`, null in SkylineCmd) and `ISkylineDocumentWindow`.
> Namespaces did not change with the move, so a type's namespace does not say its assembly.
>
> **Windows-only calls.** CA1416 is active (as an error) in plain `net10.0` projects. Guard
> Windows APIs with `OperatingSystem.IsWindows()` and give a managed path elsewhere. Mark every
> P/Invoke `[SupportedOSPlatform("windows")]` - the analyzer cannot see an unmarked one, which
> then fails only at run time on Linux; `PlatformNeutralPInvokeTest` enforces the mark.
>
> **Settings lists are immutable.** Change one by setting its Settings property:
> `Settings.Default.StaticModList = Settings.Default.StaticModList.ChangeAdd(mod)`. Listen with
> `Settings.Default.PropertyChanged`. List editors store into the property holding that list
> type (`Settings.SetSettingsList`).
>
> **Running SkylineCmd on Linux (WSL).** Install the runtime without sudo:
> `bash dotnet-install.sh --channel 10.0 --runtime dotnet --install-dir ~/.dotnet`, then
> `~/.dotnet/dotnet <bin>/SkylineCmd.dll --in=doc.sky ...` against the Windows build output.
> Vendor raw files and vendor method export need Windows; mzML and the rest work.

### Phase 4 - verification - DONE
- [x] Build-Skyline.ps1 -VendorLicenses green, CodeInspection green
- [x] Full test pass: Test, TestData, TestTutorial in en/ja/zh and TestFunctional in en, all
      green except two tests that fail inside Osprey.exe from TeamCity build 4279627 ("No
      precursor passed the second pass"): TestOspreySearchTuning (fails the same on master,
      `master_osprey.log`) and TestBuildLibraryCarafeWizard. TestLocalizedTutorialHtml hit a
      one-off AccessViolation and passed on rerun. Logs: `ai/.tmp/sessions/20261124-separateui/full_*.log`,
      `rerun4.log`. Not run: TestFunctional ja/zh, TestPerf, TestConnected (left to nightly).
- [x] SkylineCmd runs a real import/export on Linux (WSL Ubuntu): mzML and Thermo .RAW
      (ThermoQuant QC_03/QC_05) give reports identical to Windows SkylineCmd (`raw_linux.csv`,
      `raw_win.csv`). Thermo works because its reader is managed CommonCore; publish needs
      `-p:IAgreeToVendorLicenses=true` or the vendor DLLs are left out.

Fixes found in Phase 4 and the pre-PR /code-review:
- `c31d1f67ec` EditListDlg Import/Share cast to ICollection<T>, which the immutable lists are not
  (TestDdaSearchSettingsPreset).
- `be6286ad57` EditRTDlg dropped the list `SetInitializedValue` returns; RT/ion mobility editors
  wrote back a list read before their modal dialog, losing nested edits; managed natural sort now
  orders leading zeros as StrCmpLogicalW does (TestNaturalFilenameCompareMatchesWindows).
- `20b389ecf5` SkylineCore was missing from Skyline.sln (built only as a reference, so VS hid it).

### Phase 5 - a test suite that passes on Linux, run by TeamCity (Nick, 2026-12-05)
- [x] TestUtilCore (plain net10.0: AbstractUnitTest, AssertEx, TestFilesDir, test attributes,
      schemas); TestUtil keeps the UI helpers and references it
- [x] Test.dll retargeted to plain net10.0 (SkylineCore + TestUtilCore only); tests that need
      Skyline.exe, WinForms or Windows APIs moved to the new TestUI (net10.0-windows), which is
      in Skyline.sln, SkylineBuild.proj, TestRunner/SkylineTester DLL lists and build.bat pass 0
- [x] Merged Skyline/work/20261205_microsoft_data_sqlite (`cc70ccda06`); SkylineCore and
      TestUtilCore on Microsoft.Data.Sqlite
- [x] Protobuf code generated by Grpc.Tools (cross-platform protoc) instead of generatecode.bat
      and the committed Windows protoc.exe, which could not run on Linux
- [x] build.sh (TeamCity Core Linux x86_64, bt17) builds and runs Test.csproj; Skyline's per-user
      folders (XDG_*, SKYLINE_DOWNLOAD_PATH) point into TestResults/, --blame-hang-timeout 10m
- [x] Verified: tcbuild.sh exactly as bt17 runs it, on a fresh WSL clone: Test.dll 381 passed,
      10 skipped (Windows-only), 50 s; hygiene checks clean; nothing written outside the clone.
      Windows: Test.dll + TestUI.dll 451 pass. Logs: `ai/.tmp/sessions/20261124-separateui/
      linux-ci/`, `tests_test_testui_5.log`

Linux product bugs found by the suite (fixed):
- Windows paths stored in documents and libraries: Path.GetFileName does not split on `\` off
  Windows, so moved iRT/optimization/library files were not found next to the document, result
  file names were whole paths, and library spectra never matched result files (no
  identification). `PathEx.GetFileNameFromAnyPath` in FindExistingRelativeFile, MsDataFilePath
  and LibraryFiles.
- Annotations.Merge joined notes with Environment.NewLine but split on `\r\n\r\n`.
- RawFilePrefetcher matched vendor file names case-sensitively.
- PathEx.GetDownloadsPath fell back to a relative "Downloads" off Windows.
- EncyclopeDiaHelpers.JAVA_TMPDIR_PATH read %SystemRoot%.

Known Linux limitations (tests skip off Windows): saving passwords/Ardia tokens (DPAPI),
EncyclopeDIA (downloads a Windows JRE), Thermo method export, settings beside the executable.

Still to do: TestData and CommonTest are not split; TestUtil.csproj comment on schema embeds.

### Follow-ups discussed, not in this PR (Nick, 2026-11-25: "not now")
- Linux packaging: framework-dependent tar.gz works (`pack_linux.sh`); self-contained needs
  `RuntimeIdentifiers` in Common.csproj and native staging for linux-x64. Launcher name `skyline`.
- Linux-friendly arguments: the shared CommandLineGrammar already supports `--name value` and
  variadic values (Osprey); `--import-file=*.raw` does not glob in bash.
- Split the ~250 UI-only Settings properties into a UISettings class sharing the section
  (`[SettingsGroupName]`).
- Own the value serialization in PortableSettingsProvider (pin element names with annotations,
  golden user.config test), then split each list class into data vs defaults/editor/selection.

## Progress Log

### 2026-11-24 - planning and measurement
Measured coupling (above), got decisions, created branch.

### 2026-11-24 - Phase 0 committed (`60321a0c1a`, local only)
Verified before commit: Build-Skyline.ps1 -Configuration Release -VendorLicenses green
(Solution + TestTutorial + TestPerf + SkylineTester); SkylineBatch.sln and AutoQC.sln green.
Tests green: CodeInspection, CheckForMissingResources, TestLocalizedResources(+GetAssemblies,
GetTypes), TestDpiIconLookup, TestEmbeddedIconSizes, TestEmbeddedCommonIconSizes, TestPanorama,
TestPublishToPanorama, TestRowActions, TestAlphabeticalReportEditor, TestDocumentGridExport,
TestEditablePivot, TestGroupComparisonPivotEditor, TestEditSpectrumFilter, TestAnnotations,
ConsoleShareZipTest, ConsoleRemoveResultsTest. Logs: pwiz_tools/Skyline/bin/staging/Release/*.log.
Not yet run: full suite, ja/zh languages.

### 2026-11-24 - Phase 1 (`62b02cc88b`) and 1b (`de6b7eb330`) committed, local only
1b verified: Solution + TestTutorial + TestPerf + MSConvertGUI build; Test.dll 447, TestData.dll
182, CodeInspection, 58 functional/tutorial tests (EditListDlg users + every touched test file)
all pass. Logs: ai/.tmp/sessions/20261124-separateui/imm2*.log. Next: Phase 2.

### 2026-11-24 - Phase 2 committed (`536d3c39b8`, local only)
Solution builds; Test.dll 447, TestData.dll 182, CodeInspection, TestSkylineCmd(+InEmptyDirectory)
pass. Linux run as in Phase 2. Next: Phase 3 (guardrails, docs) and Phase 4 (full suite, languages).

### 2026-11-24 - Phase 3 committed (`9cb5060f76`, local only)
Solution builds; Test.dll 448, TestData.dll 182, CodeInspection, PlatformNeutralPInvokeTest,
SkylineCmd tests pass. Linux: fresh import (no .skyd) gives a report identical to Windows.
Next: Phase 4 (full suite, ja/zh) and the docs draft at merge.

### 2026-11-25 - Phase 4, master merge, review fixes, PR
Merged origin/master (`96500ea1a7`). Full suites as in Phase 4; fixes `c31d1f67ec`,
`be6286ad57`, `20b389ecf5`. Thermo .RAW verified on Linux. PR description diagrams in
nickshulman/pr-assets.

### 2026-12-06 - Phase 5: Linux test suite
TestUtilCore/TestUI split, SQLite branch merged, Grpc.Tools, build.sh runs Test.csproj on
Linux. Verified as in Phase 5. Next: push and watch bt17 on PR #5078.

### 2026-12-06 - TeamCity fixes after the push (all pushed, head `681777c08f`)
- `bfe86fb9c0`: `ForeignKeys = false` on every production SQLite connection string
  (BlibSqlite, SessionFactoryFactory, BiblioSpec SqliteRoutine/MSF/OSW/MLB readers,
  ResourcesOrganizer). Microsoft.Data.Sqlite's e_sqlite3 enforces foreign keys and BlibFilter
  failed inserting RetentionTimes rows. `14aa65d9b0`: same for the functional tests' own
  writable connections (TestUnreadableBlib failed). BiblioSpec/CarafeSharp/Osprey test
  projects' own connections left as they are.
- `55722074ac`: merged master (Kernel32.cs conflict: kept the page-cache region, dropped the
  exit-code region moved to ProcessExitCode); `f5d45d3373` guarded master's new
  SharesPageCache call in TestRawFilePrefetchFiles (CA1416).
- `00a10f086b`: unboxing inspection warning in BlibReaderTests.
- `681777c08f`: Wine build (Docker container Wine x86_64) ran Test.dll -
  TestNaturalFilenameCompareMatchesWindows now Inconclusive under Wine; SafeDeleteTest uses
  `c:\blah-blah-blah` again on Windows. TestRunnerContext namespace -> pwiz.SkylineTestUtil;
  redundant qualifier in SessionFactoryFactory.
- Local results at `681777c08f`: Test.dll+TestUI.dll 451 pass; Linux 380 pass, 11 skipped.
- Build-Skyline.ps1's TestUI/-f changes were moved off pwiz-ai master (`e7c5ace0`) to the
  pwiz-ai `skylinecore_split` branch (check it out as a separate pwiz-ai worktree). Build this
  branch with that copy of the script; the master copy fails with NETSDK1005 on Test.csproj.
- Next: check the new Windows, Wine and bt17 (Core Linux) TeamCity runs of `681777c08f`.

### 2026-12-06 - TeamCity follow-ups
bt17 green (894 tests). Wine container: master's Test.dll run stopped at
TestThreadDumpNamesRunningFrames (127 tests), so Wine never reached the later tests; this branch
gets through all of Test.dll, which exposed two Wine-only test failures: fixed in `681777c08f`
and `b8be73870c` (TestRunner counts Assert.Inconclusive as a failure, so Wine skips `return`).
CodeQL "23 new alerts" are AutoQC PanoramaUserEmail/Password data flows into shared logging in
files this PR did not touch (pre-existing; CodeQL flags them because the diff is large).

### 2026-12-07 - Copilot + /code-review medium, pushed `eed473b670`
- `41c84d60cb` Copilot: unconverted .group files off Windows skipped the ProteinPilot-required
  error; registry lookup now in a Windows-only FindRegisteredGroupConverter. Thread resolved.
- `306416c2fb` review fixes: NHibernate connections enforce foreign keys again (master's
  SQLite20Driver runs `PRAGMA foreign_keys = ON`; direct connections stay off, as
  System.Data.SQLite left them); locked SearchToolList read-modify-write; BlibBuild SQLite error
  code; NaN cutoff -> NULL; build.sh empty array under bash < 4.4; CreateTempFile/KillProcessTree
  decide by file/process state, not exception type (Nick: fix at the catch site, not by adding
  exception types at the throw site).
- Dropped: SkylineCmd --ui removal (intended), iRT CreateMissingTables vs SchemaUpdate columns
  (only creates IrtHistory), Downloads fallback (old one no better).
- Verified: build, Test.dll, TestData.dll, CodeInspection, 15 iRT/optimization/ion mobility/
  protdb functional tests. Logs in `ai/.tmp/tests_*.log` of the pwiz-ai worktree used.
- Run-Tests.ps1 quirk: a long -TestName list names a log file past MAX_PATH and TestRunner
  crashes before running anything; run in batches.

### 2026-12-09 - pwiz-ai skylinecore_split branch abandoned
- Build this branch with `ai/scripts/Skyline/Build-Skyline-Complete.ps1` (on pwiz-ai master),
  which has the TestUI target and builds plain net10.0 projects without -f.
- When #5078 merges, update `docs/new-machine-setup.md` section 5.3 to name
  `TestSettings_WinForms.runsettings` (and the Avalonia ones); the text is in pwiz-ai
  `skylinecore_split` commit `ca126e92`.

### 2026-12-14 - Window layout and Arrange Graphs moved into core (`1279a2c8fa`, pushed)
- Lesson of the Avalonia port: a `.sky.view` must mean the same windows in both UIs, so its reading,
  writing and the persist-string vocabulary belong in core. New `SkylineCore/Controls/Layout`
  (namespace `pwiz.Skyline.Controls.Layout`; Model/ fails CodeInspection's UI-dependency rule):
  `DockLayout` (docking XML 1.0 read/write, any encoding, no WinForms), `DockLayoutNode` (a zone's
  split-this-pane list <-> split tree), `DockLayoutWindow` (persist string <-> window kind, graph type,
  name), `GraphArrangement` (Arrange Graphs rows, dealing, split proportions, replicate order; the
  three Arrange enums moved here, namespace `pwiz.Skyline.EditUI` kept).
- WinForms: `LoadLayout` reads through `DockLayout` (offscreen moves floating windows in the model);
  `DeserializeForm` switches on `DockLayoutWindow.Parse`; Arrange Graphs uses `GraphArrangement`.
  Fix: tiled arrangement no longer makes empty rows (`rows < groups` guard).
- Verified: CodeInspection, TestLayoutExportImport, TestArrangeGraphs, TestSummaryGraphVisibility,
  TestTreeRestoration, TestFilesTreeForm, TestChromUI, TestManageResults, TestListClustering,
  TestAlignedIdTimes, TestDocumentFileLocking (logs `ai/.tmp/sessions/20261210-smquant/core-layout-tests*.log`);
  a scratch round trip of all 118 `.view` files in the tree (read, write, tree conversion) is exact.
- Still WinForms-only, candidates for the same treatment: Paste text parsing (EditMenu; its messages
  are resx strings tests assert on, so the move carries resx entries in three languages), Export
  Method rules (ExportMethodDlg), Refine document changes, tree expansion-state format.

### 2026-12-15 - Export Method rules moved into core (`1a066a8327`, pushed)
- `ExportInstrumentType.IsSingleDwellInstrumentType` / `IsAlwaysScheduledInstrumentType(type, doc)`;
  `ExportProperties.HasMultipleSchedulingOptions(doc)` and `ValidatePrecursorFit(doc, max, optimizeType,
  stepCount, primaryCount)` returning the message or null. The two messages moved FileUIResources ->
  ModelResources (`ExportProperties_ValidatePrecursorFit_...`, en/ja/zh-Hans). ExportMethodDlg calls them.
- Verified: CodeInspection, TestExportMethodDlg, TestScheduleMethodDlg, TestExportIsolationList,
  TestOptimization (`ai/.tmp/sessions/20261210-smquant/core-export-tests.log`; TestOptimization needs a
  -VendorLicenses build). Merged forward: algorithms b3a3fdb86e, Avalonia 39374951bc.

### 2026-12-15 - Paste text reading moved into core (`17e41d6bcd`, pushed)
- New `SkylineCore/Model/PastedText.cs`: `PastedText.Read(text, settings, modeUI)` -> type (fasta,
  peptide_list_fasta, transition_list, protein_columns, sequences) with MassListInputs / FASTA text /
  IsPeptideList (null = ask) / ErrorMessage; throws InvalidDataException where EditMenu threw.
  `SequencesToFasta`, `FilterPeptideList` -> `PastedPeptides` (All/Accepted/Filtered), `CleanPeptideSequence`.
  EditMenu.Paste keeps PasteTypeDlg, PasteFilteredPeptidesDlg, MessageDlg and the imports.
- Five messages MenusResources -> ModelResources (`PastedText_*`, en/ja/zh-Hans), moved with the session
  script `ai/.tmp/sessions/20261210-smquant/move_resx.py <src> <dst> old=new ...`.
- Verified: CodeInspection, TestCopyPaste, TestPasteMolecules, TestPasteTransitionList, TestAutoSelectPeptides,
  TestCrosslinking, TestExplicitVariable, TestProteinGroupCopy, TestRenameProteins, TestUniquePeptidesDialog,
  TestMinusOnePrecursor (`core-paste-tests.log`). Merged forward to Avalonia fda1b7d5a3.

### 2026-12-15 - Refine pieces moved into core (`96beca9ca6`, `a73d15d2e8`, pushed)
- `SrmDocument.SortMoleculeGroups(comparison)` (iRT standard groups first, decoys last),
  `RenameMoleculeGroups(nameToNewName)` (names looked up before any rename, so renames can swap),
  `GetMoleculeGroupRenamesFromFasta(reader)`; RefineMenu.PerformSort/RenameProtein and
  RenameProteinsDlg.UseFastaFile call them.
- New `SkylineCore/Model/AcceptList.cs`: `AcceptedPeptideList.Read(doc, text, matchModified)` and
  `AcceptedProteinList.Read(doc, text, specType)` with `GetErrorMessage()` / `GetNotFoundQuestion()`;
  RefineListDlg / RefineProteinListDlg keep only their message boxes.
- Verified: CodeInspection, TestRenameProteins, TestSkylineMenu (`core-refine-tests.log`); CodeInspection,
  TestRefineListDlg, TestRefineProteinListDlg, TestMethodRefinementTutorial (`core-acceptlist-tests.log`).
  Merged forward to Avalonia bc7ad193f1, 6467fa530d.

### 2026-12-15 - Peak boundary changes moved into core (`c6db4e1e27`, `66d0b008e8`, pushed)
- New `SkylineCore/Model/PeakBoundsChange.cs` (group path, transition, replicate, file, start/end, identified):
  `ChangePeakBounds(doc, changes)` (was SkylineWindow.ChangePeakBounds: precursors of matching RelativeRT get
  the same bounds), `GetSynchronizedChanges(doc, change, getAlignment)` (alignment passed as a per-file
  AlignmentFunction lookup so GraphValues stays in the UI), `RemovePeak(...)` (was EditMenu.RemovePeakInternal;
  now names the replicate from the document it changes, not DocumentUI). SkylineWindow and EditMenu wrap them,
  converting ChangedPeakBoundsEventArgs.
- Lesson from the port: Avalonia had copied only the synchronized-file part and silently lacked the
  matching-RT propagation; behavior that lives in a UI class gets half-copied.
- Verified: CodeInspection, TestSynchronizedIntegration, TestReimportResults, TestCandidatePeaks, TestChromUI,
  TestGroupedStudies1Tutorial, TestSmallMoleculesQuantificationTutorial, TestMs1Tutorial
  (`core-peakbounds-tests.log`); TestRemovePeakFromAll, TestRowActions, TestScheduleMethodDlg
  (`core-removepeak-tests.log`). Merged forward to Avalonia 2c83375d62, 6ecff96724.

### 2026-12-15 - Wizard transition defaults and tree state format moved into core (pushed)
- `0990f194c8` `ImportPeptideSearch.GetWorkflowTransitionSettings(settings, isDia)` (was inline in
  TransitionSettingsControl.Initialize). Verified: CodeInspection, TestDiaTutorial, TestImportPeptideSearch,
  TestTargetedMSMSTutorial, TestEncyclopeDiaPeptidesWithNoSignal, TestImportEncyclopeDiaLibrary
  (`core-wizard-tests.log`)
- `e6e19b04da` new `Shared/CommonUtil/SystemUtil/TreeStateFormat.cs`: the "expansion|selection|top" text of a
  tree for any node type (was in WinForms TreeViewStateRestorer / TreeViewMSStateRestorer, which now use it).
  `e6b7e9db8d` `DockLayoutWindow.Targets(treeState)` and `TreeState`. Verified: CodeInspection,
  TestTreeRestoration, TestFilesTreeForm, TestLayoutExportImport, TestSummaryGraphVisibility,
  TestDocumentFileLocking (`core-treestate-tests.log`)
- `61a1677a61` `DockLayoutWindow.DataboundGraph(type, ownerGrid)` and `OwnerGrid`: heat map / PCA persist strings
  with the DataGridId of their grid. Verified: CodeInspection, TestLayoutExportImport, TestArrangeGraphs
- `d891c2bd37` `DockLayoutWindow.SummaryGraph(type, graphType, labelLayout)` writes the label layout as
  GraphSummary does. Verified: CodeInspection, TestLayoutExportImport, TestArrangeGraphs, TestSummaryGraphVisibility

### 2026-12-15 - More UI rules moved into core (pushed)
- `5c433697cc` `ImportPeptideSearch.GetSearchFilter` (DDA precursors, auto-select) from PeptideSearchWizardDlg
- `ed2672e5ff` `TransitionFilter.ChangeIonTypeForFullScan` replaces three copies (TransitionSettingsUI peptide and
  small molecule, PeptideSearchWizardDlg). Verified: TestFullScanFilterInteraction, TestEditDialogs,
  TestEditCustomMoleculeDlg, TestFunctionalPrmAcquisitionMethod, TestMs1Tutorial, TestImportPeptideSearch,
  TestSmallMoleculesQuantificationTutorial, TestTargetedMSMSTutorial (`core-iontype-tests.log`)
- `3c28a6a1ac` `PastedText.ReadPeptideList` from SkylineWindow.ImportFasta (`core-peptidelist-tests.log`)
- `d2b3318630` ROC curves: `ComparePeakBoundaries.GetRocPoints/SortBestFirst/GetScalingFactor`, `RocNormalizeType`
  (was ComparePeakPickingDlg.NormalizeType), `RocPoint`; the dialog only converts to ZedGraph
  (`core-roc-tests.log`: TestPeakBoundaryCompare, TestPeakPickingTutorial)
- `56c1f8101d` `SrmDocument.ExcludePeptides(paths)` from UniquePeptidesDlg (`core-unique-tests.log`)
- `b312fbac15` iRT: `IrtLibraryChanges` (from LibraryGridViewDriver.GetPeptideLists) and
  `DocumentRetentionTimeProvider` (from a nested class of EditIrtCalcDlg). Verified: CodeInspection,
  TestIrtTutorial, TestAddIrtStandards, TestIrtCalibration, TestLibraryBuild, TestSmallMoleculeIrt,
  TestPeakImputation (`core-irt-tests.log`)
- Considered and left in the UI (Avalonia copies stay): GraphHelper.AutoZoomChromatograms (tied to ZedGraph panes;
  a core zoom-range calculator would need the WinForms graph code reworked), PeptideSettingsUI.UpdateRanks /
  comboRank (combo state), ImportFastaControl.UpdateDigestSettings (a few lines over combo values),
  RTLinearRegressionGraphPane GetYCorrelation/GetYResidual (one line each), validation in the settings dialogs'
  OkDialog methods (bound to MessageBoxHelper and text boxes; moving it means a validation layer, not a move)

### 2026-12-16 to 2026-12-17 - Test fixes on the way to merge (Brendan with Claude)

Fixes pushed to the branch while it ran as the integration branch: no-vendor test skipping, DDA search tests
reading the search FASTA while it was being written (`fafb271241`), `TestOspreyPackageServerUnavailable` leaving a
folder in TestResults (`e0e658e231`), and Mascot left out of Linux builds because `libmsparser.a` is not
position-independent (`3b595b5016`). Working files: `ai/.tmp/sessions/20261210-stubdisk/`.

### 2026-12-18 - Merged

PR #5078 merged as commit `80d6fd6210`. Shipped: SkylineCore.dll (plain net10.0) holding the non-UI code,
SkylineCmd on SkylineCore alone and running on Linux, the Common/PanoramaClient UI splits, immutable settings
lists, the CA1416 guard, and the Linux test suite on TeamCity. Gate at head `3b595b5016`: all 20 PR checks green,
TeamCity Perf/Tutorial 118 of 118 on MacCoss TeamCity Agent 1 (cloud agents run out of disk on that
configuration), and Integration nightly runs clean: standard (SKYLINE-DEV6 13,111; UW6 9,256 at `e53befc09`),
leak-checking (UW6 14,199 with 0 leaks; UW8 17,771 with one 112 KB memory leak in AgilentFormatsTest, not
seen before or on UW6), perf (UW7 5,005 at `fafb27124`).

Not done, carried forward:
- The unchecked boxes under "Phase 1 - original checklist" and the first "Phase 3" list were superseded by the
  DONE phases that follow them and were left as written
- "Docs: land the draft below as ai/docs/architecture-skylinecore.md when the PR merges" is still to do
- Three TestPerf tests fail in a parallel local run, on master too:
  `ai/todos/backlog/TODO-testperf_stale_fullfileset_and_msfragger_heap.md`
- Designed, not started: the test runner failing at startup when `vendors=on` meets a build with no vendor
  readers, and `vendors=off` switching ProteoWizard to refuse vendor files at run time (same build for pass 0
  and pass 1)
- #5156 was stacked on this branch; retargeted to master and merged up (`5d0babf0b7`)

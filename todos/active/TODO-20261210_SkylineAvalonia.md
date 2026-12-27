# TODO-20261210_SkylineAvalonia.md

## Branch Information
- **Branch**: `Skyline/work/20261210_SkylineAvalonia` (Avalonia Skyline; renamed 2026-12-10 from
  `Skyline/work/20261206_maui_msconvertgui_seems`)
- **Base**: stacked on `Skyline/work/20261130_skyline_algorithms` (no PR), which is stacked on
  PR #5078 `Skyline/work/20261124_skylinecore_split`
- **Module**: `skyline`
- **Push**: only with Nick's say-so; pushed through f21f06df39; the commits after it are local

## Objective
Run the same tutorial tests against WinForms Skyline and Avalonia Skyline. Tests in
`pwiz_tools/Skyline/TestPortable` derive from AbstractTutorialAppTest / AbstractSkylineAppTest and
talk to the UI only through ISkylineApp / IUiWindow (SkylineCore/Model/Ui). `SKYLINE_TEST_UI`
(`winforms` | `avalonia` | `avalonia-headless`) or the runsettings files
(TestSettings_WinForms / _Avalonia / _AvaloniaHeadless) pick the UI. Port each tutorial, building
whatever SkylineAvalonia dialogs it needs, and make it pass in all three modes.

## Status
Portable tests passing in all three modes (winforms ~2.5-3 min for all, headless ~25 s, avalonia ~30 s):
- [x] TestLiveReportsTutorialPortable
- [x] TestCustomReportsTutorialPortable
- [x] TestGroupedStudies1TutorialPortable
- [x] TestTargetResolver, TestSaveAsAlignmentTarget (moved to TestPortable)
- [x] SmallMolecule, AbsoluteQuant, AuditLog, MethodEdit (partial), SmallMoleculeQuantification (2026-12-10)
- [x] 2026-12-11 night: MethodRefine, OptimizeCE (CEOptimization), SmallMolMethodDevCEOpt, ExistingQuant,
  PeakPicking, HiResMetabolomics (perf), MS1Filtering (minus Minimize Results, AB SCIEX export)
- [x] 2026-12-26: iRT, PRM/TargetedMSMS, MethodEdit; see the 2026-12-26 entries for what each UI has passed
- [x] 2026-12-26: DIA-PASEF
- [x] 2026-12-27: DIA-Umpire-TTOF (~25 min, runs the real search; passes avalonia-headless and in WinForms, not run windowed)
- PRMOrbitrap-PRBB has no test of its own
- [ ] Most screenshots of nineteen tutorials (table in the 2026-12-26 day entry); their index.html pages are written

### Full GroupedStudies screenshots in Avalonia (Nick, 2026-12-08)
Goal: every s-NN of the GroupedStudies tutorial from the portable test in Avalonia, saved to
`pwiz_tools/SkylineAvalonia/Documentation/Tutorials/GroupedStudies/en` (TestRunner pause=-3, i.e.
`Run-Tests.ps1 -TakeScreenshots` with SKYLINE_TEST_UI=avalonia). Nick chose to build Import Results so
s-03..s-65 come from a freshly imported document, as in WinForms. Numbering follows the WinForms test.
- [x] Screenshot capture (IUiWindow.GetImage), 20 shots, `ab7cb48513`
- [x] Import Results in Avalonia (ImportResultsDlg, OpenDataSourceDialog, ImportResultsNameDlg; SkylineCore
  ResultsImport), portable test imports the runs (24, all 42 in screenshot mode), `c2942ad0cb`
- [x] s-03 Loading Chromatograms window (AllChromatogramsGraph): live SRM chromatograms, progress held still through ISkylineApp.FreezeImportProgress (8621bb5021)
- [x] s-01 status bar counts (e9d8b7c3c5); s-07 Arrange Graphs Grouped, s-08 maximized window (cb641244fc)
- [ ] s-04..s-06 drag-docking displays; s-08 lacks per-replicate chromatogram windows
- [ ] s-09..s-65 peak review: RT, Peak Areas and chromatogram graphs per peptide and replicate, zoom,
  normalization, and the peak edits the tutorial makes (Remove Peak, peak boundaries)
- [ ] s-16/s-17 Find and Find Results (Find All not ported)
- [ ] s-66..s-72 annotations, Tool Store (MSstats; needs internet), Document Grid replicates
- [x] s-79 Targets tree annotation triangles (81032e2184); s-84..s-90; s-92 (3b2198fe3a)
- [ ] s-67 Tool Store; cover

## Progress Log

### 2026-12-26 day - Missing functionality (session files `ai/.tmp/sessions/20261226-pasef/`)

Nick: keep finishing the functionality; it is mostly a demo and need not be perfect. Features come before screenshots.
- `4ec0fd486d` (local): File > Import Document with results / Annotations / window layouts, exports of chromatograms,
  annotations and layouts, View menu ion types and chromatogram options, Help pages
- `31a4c35020` (SkylineCore moves) and `89cc5b3a4d` (Avalonia), pushed: assay library import with iRT standards, iRT calibrate dialogs, Tools menu
  (External Tools, Search Tools, Immediate Window, Running Jobs, Options, Tool Store, Updates), small molecule add/modify,
  spectrum properties and mirror in Library Match, area CV and detections properties, Relative Abundance Comparison,
  Export Method, results text and peak icons in the Targets tree, Start page with tutorials
- Also: File > Share with raw files and versions, Panorama servers, open and upload, DIA searches (DIA-NN, MSFragger,
  DIA-Umpire), Feature Detection, search settings presets, Koina options, libraries and spectra, chromatograms of
  a library, iRT standards in Build Library, synchronized m/z of Library Match and Full Scan, Auto-zoom and Zoom Out in graph menus
- Moved to SkylineCore for both UIs: ChosenIrtStandards, SmallMoleculeEditor, LibraryMatchSpectrum, LibraryChromatograms,
  BoxPlotStatistics, InstrumentTypeSettings, TextBoxStreamWriterHelper, ToolDescriptionHelpers, TutorialCatalog, ToolStore
  client, AuxiliaryFiles, PanoramaUpload (folder browsing went to Shared/PanoramaClient), KoinaPingRequest, KoinaSpectrumPredictor
- Checked with scratch tests in the session folder (`Scratch*Test.cs.txt`, run by `scr.sh`; never commit them). Koina ran
  against its public server; DIA-NN 2.3.0 on 2 small files at a 0.3 q-value. Its download, and MSFragger's, was not
  tried, since both ask the user to accept a license. Panorama upload was checked against a stand-in, not a real server. All 30 portable tutorials passed headless
- Later: QC traces in the Transitions menus (local commit after `89cc5b3a4d`)
- `menus.py` in the session folder lists the menu items Avalonia still lacks
- `c795bc6273` (local, not pushed): multi-injection folders, CoV tuning and import options in Import Results; iRT calibration
  against another standard or CiRT peptides; Submit Error Report (Shift + Help; built, its window not yet checked)
- EncyclopeDIA search (File > Search), and "Use existing" library in Import Peptide Search. The search sequence and its audit
  settings moved to `SkylineCore/Model/Lib/EncyclopeDiaSearch.cs` and `Model/ImportFastaSettings.cs`. Checked by driving the
  headless Avalonia window on `EncyclopeDiaHelpersTest.zip`: 33 proteins, 35 peptides, 35 precursors, 140 transitions, the counts
  TestEncyclopeDiaSearch expects, with "min product ions" 1 as in that test. With the wizard's default of 6 the tiny data set
  gives no targets, in WinForms' logic too
- That was `a982411767` (local, not pushed)

### 2026-12-26 night - More missing functionality (same session folder); committed, not pushed

- Spectrum sequence rulers, neutral losses and more ion options in Library Match, Full Scan and Library Explorer
- Editors: enzymes, special ions, isotope label types and enrichment, DP, CoV and optimization libraries; Crosslinker (which
  editing a crosslinker used to drop) and 37Cl/81Br in Edit Modification
- Export Method: instrument options, triggered methods. Not here: waters_connect, timsTOF frame metrics, "Use trends"
- Waters lockmass on import, Library Runs in Manage Results, calibration curve options, color scheme editor, global q-value
  cutoff in Import Peptide Search and Library Explorer, Full Scan peak annotations, Library Details
- Edit Linked Peptides, with Reset, Create copy, Edit current and Edit list in Edit Modifications
- Audit log question and Document Change Log Entry on opening, Retention Time Details
- Filter MIDAS Library in Peptide Settings
- Volcano plot: Selection, Auto Arrange Labels, Filter insignificant points (the plot only; Skyline filters the grid too), Remove
  Below Cutoffs. Relative Abundance: Formatting, every selected target
- Moved to SkylineCore: IonSeriesRuler, OptimizationParser, ViewLibrarySettings, ManageResultsSettings, DocumentLibraryRuns,
  LinkedPeptidesEditor
- Skyline behavior change: the optimization library grid shows a small molecule's product adduct after the product ion, where it
  showed the precursor's
- Fixed, older than this work: each document change redrew the graphs once from the document before it, which opened its
  closed library file again, so Manage Results could not delete or replace the library
- Commits: c795bc6273, a982411767, 4b157e9bb5, 406ac87c9e, f8da732a70
- Passed on f8da732a70: all 30 portable tutorials (avalonia-headless), CodeInspection, 11 WinForms tests of audit log, volcano
  plot, relative abundance, calibration and optimization. 15 more WinForms tests (rulers, library explorer, manage results,
  crosslinks, MIDAS, export) passed before the last Avalonia-only fixes. Full suites not run
- Checked with scratch tests, not in the repo: exported lists match Skyline's files; crosslinks; volcano plot; MIDAS filter
- Added after f8da732a70, each with a commit of its own:
  - Library Explorer global q-value cutoff (6746c6043a)
  - Grids: Fill Down, Clear Cells, Copy, Paste, Synchronize Selection, Choose Columns, Add Spectrum Filter (27995676d9)
  - Files view (3504d4c17f). No drag reordering, in-place rename or folder watching; layouts do not keep what is expanded
  - Calculated annotations, Add iRT Database (fbb5528dd4)
  - DIA-Umpire tutorial; Run Peptide Search target FASTA, global q-value, CiRT count, Edit Search Tools, Open Log; Import
    Peptide Search missing results files (f0a36d9666)
  - Measured peptides, Use Results and Show Graph in the retention time predictor editor (572346e688)
  - Add Directory in Build Library; "Store redundant iRT values" now saves the histories (94b9df18fc)
  - iRT standard peptides added to the document, Choose Standards (0dc419fa49)
  - AI Connector: a button's menu that Windows closes because Skyline is not the active program still counts as open. The
    iRT tutorial failed twice in WinForms before this and passed 4 of 4 after (fbd8f78854)
  - Property sheets in Full Scan and Library Explorer, redundant spectra and chromatograms in Library Explorer, transition count
    and minimum detections in the CV graphs, targets at 1% FDR in the regression graphs, preset warning (53a13999e4)
- Passed on 53a13999e4: all 31 portable tutorials (avalonia-headless; before the connector fix, which is WinForms only),
  CodeInspection, 21 WinForms connector tests, TestFullScanProperties, TestFullScanGraph, TestMs1Tutorial, and the DIA-Umpire
  and iRT portable tutorials in WinForms
- Added since, `9a2fa5f6de`: a report export can go on in the background, and the volcano plot filters its grid
- Known gaps left: the timsTOF schedule graph and adding raw files in the Spectrum Grid
- WinForms: all 31 portable tutorials have passed there tonight. iRT needed a fix of the AI Connector (`fbd8f78854`: a button's
  menu when Skyline is not the active program); PeakBoundaryImputationDia needed its test to retry menu clicks that time out
- Tutorial screenshots (`3fe23ffb95`, fixes in `50eb74d477`) taken for the pages that lacked them, and compared with Skyline's. That turned up, now fixed:
  - Insert > Protein List did not fill in proteins from the background proteome
  - Peak Areas and Retention Times Replicate Comparison were empty when a protein or molecule list was selected
  - ticks over 1,000 lost their decimals; legends covered the full-scan graph or took all of a small graph's height; the
    axis title of the peptide graphs lay over the names; panel images had no background
  - a peptide without a measured time was drawn far below zero in the Score To Run regression
- Seen, not fixed: labels of the tallest peaks are cut off at the top of small graphs
- Not explained: the DDASearch tutorial ends with 3,359 proteins, where Skyline's picture s-14 has 3,362 (10,852 against 10,884
  mapped in the FASTA file), with the same peptides, precursors and transitions. The 5,219 in the text of Skyline's page is out
  of date; the Avalonia page now says 3,359
- Screenshots not taken: DIA (needs the 6 GB download) and the two of the Tool Store (GroupedStudies s-67,
  SmallMoleculeIMSLibraries s-20)
- DIA-Umpire failed after 17 min with "Skyline's user interface is busy". The likely cause was the search log, which was laid out
  again for every line; it is now updated in batches, with the last 500 lines while the search runs, and the test passes
- Fixed, older than this work: deleting a row of the iRT grid replaced the peptides below it with their rounded values; the iRT
  tolerance was 0.001 where Skyline's is 0.01
- Checked with scratch tests: lockmass, calibration curve options, Retention Time Details, global q-value cutoff
- Not checked: adding peptides with Add iRT Database (only that it opens and refuses no file), Open Log, the missing results
  files page, Edit Search Tools
- ESP Features is hidden in Skyline too, so it is not a gap
- Still missing: Ardia and remote accounts, Osprey search, Carafe in Build Library, waters_connect methods, Import Settings in Options,
  Language tab (deliberately)

### 2026-12-26 later - DIA-PASEF tutorial; drift time test does not reproduce (second computer, Windows Server 2022)
- TestDriftTimePredictorTutorial passes offscreen here on the branch (6d594f870b, 435 s) and on master (41da3b3dee, 433 s).
  One run each. The "selection dot is not visible" failure is unexplained, so it may depend on the first computer or its
  display. Nick: this is mostly a demo, do not spend long on hard failures; not pursued
- New TestDiaPasefTutorialPortable, a third variant of the portable DiaSwathTutorialTest, on DIA-PASEF-small.zip (5 GB).
  Passes headless, windowed (while taking screenshots) and in WinForms; DIA-QE and DIA-TTOF rerun headless and in WinForms, passed
- New in Avalonia: the Import Peptide Search wizard's full-scan page asks for the ion mobility resolving power when the
  library has ion mobilities
- DIA-PASEF page written (merged from the WinForms page and the Avalonia DIA-TTOF page), with every screenshot it uses
- Pushed as `e5b09078a3`

### 2026-12-26 day - WinForms fixes for the new portable tests; pushed, continuing on another computer
Test state (as of 10:25; the fixes are 6d594f870b and ebae75e342):
- Unit tests (606): all passed on 98eec97d77. Functional tests (134): all passed before 98eec97d77 on slightly older
  code; on 98eec97d77 only the first 4 of the list ran, then the test process crashed. **Not rerun with the fixes**
- Portable tutorials (29), avalonia-headless: all passed on 98eec97d77, in two runs. Not rerun with the fixes, which
  touch only WinForms code and tests
- Portable tutorials (29), winforms: 24 passed on 98eec97d77. Of the other five, DIA-QE, DIA-TTOF, PRM Orbitrap and iRT
  (3 loops of 3) pass with the fixes; IMSFiltering passes too, with the ion mobility fix below. **All 29 not rerun together with the fixes**
- Windowed avalonia: PRM Orbitrap, IMSFiltering and the small molecule tutorials not run

Fixed
- WinForms Skyline bug, on master too: choosing <Add...> or <Edit Current...> in the Ion mobility library list measured
  Use Results with the old window width, not the one typed (IonMobilityFilteringUserControl). In the IMSFiltering tutorial
  one precursor came out 22.71, not 23.04. TestDriftTimePredictorTutorial misses it, as it calls AddIonMobilityLibrary.
  Nick to decide whether master gets it as a fix of its own
- A listed window keeps its form, so the Document Grid taking its report's name cannot lose it
- A summary graph's menu waits for the pending graph update; the menu of a graph split into panes opens on a pane, not in
  the gap between them (JsonUiService.PopulateGraphContextMenu, so the AI Connector gets this too)
- WinFormsAppHost ignored TestFilesZipExtractHere

Next, in order
1. (Dropped 2026-12-26: passes on another computer, see the entry above.) TestDriftTimePredictorTutorial (TestPerf) fails at DriftTimePredictorTutorialTest.cs:236, "selection dot is not visible"
   after 360 s, on this branch without the ion mobility fix. No failure is recorded in the nightly tests, so **suspect this
   branch**: ba0c14f8d8 and the #4546 merge both changed GraphChromatogram and GraphFullScan. Run it on master, then on
   50feabcf54, to place it. The other TestPerf tests of full scans have not been run on this branch
2. Run the 29 portable tests in winforms, the functional tests and the unit tests on the pushed fixes
3. Screenshots, covers and a read through of the pages against them. Images present / wanted: AcquisitionComparison 2/28,
   DDASearch 0/16, DIA-QE 1/32, DIA-TTOF 1/32, DIA 3/31, ExistingQuant 2/37, HiResMetabolomics 1/16, IMSFiltering 0/26,
   MS1Filtering 3/44, MethodEdit 2/23, MethodRefine 2/21, OptimizeCE 1/7, PRM 4/32, PRMOrbitrap 0/41,
   PeakBoundaryImputation-DIA 0/19, PeakPicking 0/26, SmallMoleculeIMSLibraries 0/20, SmallMoleculeMethodDevCEOpt 1/34,
   iRT 1/29. DIA needs the 6 GB DIA-20_2.zip. The DDASearch page says 5,219 proteins: check it against a run

Gotchas
- (Fixed in fbd8f78854) iRT in WinForms failed "&Add... has no menu open": Windows closes the menu (AppFocusChange) when
  Skyline is not the active program. Probably also the cause of "Copy... has no menu open"
- The computer used here is unreliable (six blue screens in 18 days, test processes dying in clrjit.dll, probably its
  i9-14900K). Rerun a test whose process died; it is neither a pass nor a failure of the code
- Portable tests in WinForms cannot find a control by its internal name. Use its label, or its type and place, as "TextBox[2]"

### 2026-12-26 night - Ion mobility, small molecule IMS, PRM Orbitrap and DIA/SWATH tutorials; pushed 2026-12-26
- New portable tests: TestImsFilteringTutorialPortable, TestSmallMoleculeImsLibrariesTutorialPortable (without the
  LipidCreator part), TestOrbiPrmTutorialPortable, TestDiaQeTutorialPortable, TestDiaTtofTutorialPortable
- New in Avalonia
  - Full-scan window: spectra and ion mobility heat maps, zoom, summed spectra, next and previous scan. Not there: the
    circle on the chromatogram for the scan shown, peak annotations, the property sheet
  - Ion Mobility tab and library editor, Import from Spectral Library
  - Re-import and re-schedule: Manage Results > Re-import, Choose Scheduling Replicates, the Scheduling graph's Properties
  - Build Library (files, score thresholds, Input file list). Not there: Koina, Carafe, iRT standards, Add Directory
  - Import Peptide Search for DIA: iRT standards (Biognosys and others), isolation scheme list, decoys, automatic training.
    Not there: an existing library, searches Skyline runs itself, CiRT options, a separate FASTA for targets
  - Edit Isolation Scheme > Import..., Edit Exclusion, Volcano Plot Formatting with Create Match Expression
  - Edit Peak Scoring Model draws its four histograms; a model trained after an import shows itself, as in WinForms
  - Peptide lists pasted without proteins are looked up in the background proteome
- Fixed: saving in Avalonia left the open document with a stale results cache, so a later re-import failed
- Moved to SkylineCore so both UIs share it: FullScanSpectra, HeatMapData (CommonUtil), IonMobilityPrecursorLists,
  ResultsImport, LibraryInputFiles, MatchExpressionBuilder, PointFormat, PeakScoreHistograms,
  AutoTrainManager.ReintegrateWithModel
- IUiWindow.ClickCell clicks a button or link in a dialog's grid (WinForms: the space bar on the current cell)
- Gotcha: the Build-Skyline.ps1 target Solution does not compile Avalonia or the portable tests; TestPortable does
- Later the same night: portable tests and pages for Existing Quant, Method Edit, Method Refine, HiRes Metabolomics,
  Small Molecule Method Dev CE Opt, PRM (TargetedMSMS), MS1 Filtering, DIA, Acquisition Comparison, Peak Boundary
  Imputation DIA and DDA Search. Which have passed, and in which UI, is in the 2026-12-26 day entry
- New in Avalonia, later part
  - Target tips, drag and drop in Targets, statement completion, protein pick list
  - Library Match spectrum lists; chromatogram peak annotations, shading and synchronized zoom; retention time
    alignment form; Minimize Results; Split Graph panes in Peak Areas
  - Run Peptide Search for DDA (MS Amanda, MS-GF+, Comet, Tide). Not there: DIA search, MSFragger, presets
- Fixed: the import window stayed open for good when every file failed to import
- msconvert is now deployed with the Avalonia app: a peptide search runs it for files its engine cannot read
- PRMOrbitrap-PRBB has no portable test of its own; its steps are largely those of PRMOrbitrap

### 2026-12-25 night - Library Explorer tutorial; pushed 2026-12-26
- Committed the 2026-12-16 work as c9d2166528: Importing Assay Libraries and Importing Integration Boundaries
- Library Explorer: TestLibraryExplorerTutorialPortable passes in WinForms, Avalonia and headless, with the same counts
  of labeled ions as the WinForms tutorial test; 23 screenshots, cover and page
- New in Avalonia: Add Modifications, neutral losses in Edit Modification, Explore... in Peptide Settings, ion type and
  charge buttons, peptides styled as in the Targets tree, modification masses in tips, background proteome upgrade
- IUiWindow.GetGraphPanes now gives every ion label of a spectrum, not only those there is room to draw
- TestCustomReportsTutorialPortable failed in WinForms after the #4546 merge: the Document Grid's title changes when its
  report is ready, and the handle looked it up by title. The handle now follows its window
- Not done: choosing between the light and heavy spectrum of a peptide in Library Match (the page selects the heavy
  precursor instead); the explorer's ion mobility and small molecule tips
- Gotchas: Run-Tests.ps1 runs share one TestResults folder, so do not run two at once natively. Rebuild TestTutorial and
  TestPerf after a merge: stale ones overwrite shared DLLs in staging

### 2026-12-25 - Merged algorithms branch and PR #4546 (multi-connection tool service); pushed
- `e1ebf82c90` merged the algorithms branch, putting back SkylineCore files it had reverted that Avalonia uses
  (layout, pasted text, peak bounds, iRT library changes, PCA data)
- PR #4546 (`46c9836aef`): JsonRpcDispatcherBase (SkylineCore/Model/Tools) holds the transport, with thin
  JsonRpcDispatcher (WinForms) and AvaloniaJsonRpcDispatcher. BackgroundJobs and JobProgressStatus moved from
  UtilUI to SkylineCore/Model/Util; BackgroundJobs.GetProgressMonitor is each UI's hook. The Avalonia service is
  one object per request; RunCommand is a job (one at a time) that outlives its client and can be canceled
- SkylineCore/Ui -> Model/Ui and SkylineCore/Controls/Layout -> Model/Layout (CodeInspection allows only
  pwiz.Skyline.Model.* there)
- New portable test TestToolServiceConnections. Also checked live: three MCP servers and three AI Connector
  sessions against one Avalonia Skyline during a long import; cancel from another client; client killed mid-command
- AI Connector zip rebuilt as 26.1.2.359. When #4546 lands on master its zip will conflict again: rebuild it

### 2026-12-14 night - .sky.view window layouts shared with WinForms (log `ai/.tmp/night-session-budget-20261214.md`)
- Nick: a .sky.view must mean the same windows in both UIs, so the code moved into core in #5078
  (`1279a2c8fa`, SkylineCore/Controls/Layout: DockLayout, DockLayoutNode, DockLayoutWindow, GraphArrangement),
  merged #5078 -> algorithms (21f308600a) -> here (536246b576). Merge fixes: Avalonia Associate Proteins calls
  master's AssociateProteinsResults.Calculate (Produce removed); AiConnector csproj pins System.Text.Json only
  through SkylineTool; ModelResources union in 4 files
- 40e336385f MainWindow.Layout.cs: opening a document loads its .sky.view (WinForms windows mapped to Avalonia ids:
  chromatograms, summary graphs by type, grids, lists, fold-change grid/bar/volcano, audit log, calibration,
  candidate peaks, spectrum); panes become Dock docks, zone split trees become ProportionalDocks, floating
  windows SplitToWindow; left/right/top/bottom zones around the graph area; Targets stays docked (left if
  the layout has no place for it), Properties stays right. No .sky.view -> a chromatogram graph per replicate.
  Saving writes the layout (walks the row and any edge splits; floating windows with bounds). Files tree,
  Immediate window, heat map, PCA not mapped (no Avalonia window by persist string yet). A panel is detached
  from its old dock before it goes in a new one (a control can have one parent)
- Arrange Graphs uses core GraphArrangement; Avalonia's own enum copies and dealing code deleted
- 79b65ea1a8 **regression from 64820b192e fixed**: TestMethodRefineTutorialPortable took ~17 min headless (passes
  in 106 s now; e668552b3a, before 64820b192e, 114 s). dotnet-dump: pooled streams on the removed
  WormUnrefined.skyd, reopened by views drawing the previous document after the ChromatogramManager had closed
  them, so imports could not replace the file. MainWindow.CloseRemovedCacheStreams closes, on every shown document
  change, the caches of the previous document the new one lacks (as BackgroundLoader.CloseRemovedStreams)
- Verified: all 18 portable tests headless; CodeInspection, TestLayoutExportImport, TestArrangeGraphs,
  TestTreeRestoration (WinForms, this checkout); MethodRefine opens the tutorial's WinForms .sky.view and saves
  one; 118 .view files in the tree round-trip through core (scratch `layoutcheck`). Not yet verified: a WinForms
  run opening an Avalonia-written layout with graphs, floating windows in Avalonia windowed mode
- Hang-diagnosis tools: `dotnet-stack` / `dotnet-dump` installed to ai/.tmp/sessions/20261210-smquant/tools
  (tool-path, not global). `dotnet-stack report -p <TestRunner pid>` shows the UI and test threads of a stuck
  portable test
- 34f42303bc cross-UI layout verified (scratch TestScratchLayoutPortable + layout-roundtrip.ps1 in the session
  folder): WinForms -> Avalonia -> WinForms keeps zones, panes, Files tab and floating windows exactly; an
  Avalonia arrangement opens in WinForms as written. Fixes: a graph docked beside the whole graph area stays in
  the document zone (was saved as DockRight); windows Avalonia lacks (Files tree) ride along in their pane
  (`_layoutPassengers`) and are written back; Dock `Tool` is also an `IDocument`, so the document-zone test
  excludes tools first
- 5cc86b3ed8 Export Method uses the core rules from #5078 1a066a8327 (copies deleted); run duration now
  respects CanSchedule, COV optimizing counts primary transitions, as WinForms
- Verified after both: all 18 portable tests headless (`merge-headless.log`), CEOpt/SmallMolMethodDevCEOpt/
  MethodRefine again after the export change
- 9c872c7f11 targets paste reads text through core PastedText (#5078 17e41d6bcd); ~210 copied lines gone and
  its messages are now localized. Verified: MethodEdit, AbsoluteQuant, Irt, SmallMolQuant, HiResMetabolomics,
  ExistingQuant, GroupedStudies1 portable tests headless
- 4931ae51d2 Sort Proteins / Rename Proteins use the core SrmDocument methods; 54368ecab6 Accept Peptides /
  Accept Proteins read their lists through core AcceptedPeptideList / AcceptedProteinList. No portable test
  drives these four commands (only build + MethodRefine smoke); worth a portable test
- d417b24740 **fix**: dragging peak bounds (and Apply Peak with synchronized integration) now goes through core
  PeakBoundsChange, so precursors of matching retention time get the same bounds, as in Skyline (Avalonia
  had only the synchronized-file part). a40a48f417 Remove Peak uses core RemovePeak; ChangeSynchronizedPeaks
  deleted. Verified: GroupedStudies1, SmallMolQuant, Ms1FullScanFiltering, PeakPicking, TargetedMSMS headless
- 4ccedba899 Import Peptide Search PRM/DIA transition defaults come from core
  ImportPeptideSearch.GetWorkflowTransitionSettings (#5078 0990f194c8); copy deleted. Verified: TargetedMSMS,
  Ms1FullScanFiltering headless
- 351b45aaba Targets tree expansion and selection now saved and restored in .sky.view through core
  TreeStateFormat (#5078 e6e19b04da) and DockLayoutWindow.Targets(treeState)/TreeState (#5078 e6b7e9db8d).
  Round trip WinForms -> Avalonia -> WinForms keeps "0,1,2,3,4,5,6|5,5" exactly (`layout-roundtrip-treestate.log`).
  Top row restored since 436208de18 (below). Verified: CEOpt, GroupedStudies1,
  MethodEdit headless
- dc5e6e2e9a heat maps in .sky.view: saved as Skyline's HeatMapGraph|<DataGridType>|<name> through core
  DockLayoutWindow.DataboundGraph/OwnerGrid (#5078 61a1677a61), opened after their grid. Also: the first and last
  panes of the panel row always save as the left/right zones (a grid docked at the right edge used to be counted
  as document zone), and a nameless ListGridForm shows the first list as SkylineWindow.CreateListForm does.
  LiveReports cover.view in Avalonia now gives Document [chroms,HeatMap], Left [Targets]/[List:Samples],
  Right [FoldChangeGrid]/[AuditLog] - WinForms' arrangement less the Files tab
  (`test-TestScratchHeatMapLayoutPortable-avalonia-headless.log`). PCA plot not mapped (Avalonia has none).
  Verified: LiveReports, MethodRefine, GroupedStudies1 headless; CEOpt round trip unchanged
  (`layout-roundtrip-zones.log`)
- 6c579349e4 summary graph label layouts (dragged label positions) loaded from a .sky.view are saved again
  unchanged (core #5078 d891c2bd37 `SummaryGraph(type, graphType, labelLayout)`); 262-char layout from
  PeakBoundaryImputationDiaViews cover.view came back byte-identical. 436208de18 Targets tree top row restored
  (LiveReports cover.view: saved back 49, was 11). Verified: LiveReports, CEOpt, MethodEdit, GroupedStudies1,
  PeakPicking headless. Layout types still dropped: Files, FullScan, Immediate, Pca (no Avalonia window);
  FindResults is not restored by WinForms either
- d6c888380f wizard DDA transition filter rules from core ImportPeptideSearch.GetSearchFilter (#5078 5c433697cc);
  5986d2167b Transition Settings full-scan ion type rule from core TransitionFilter.ChangeIonTypeForFullScan
  (#5078 ed2672e5ff, which also replaced three WinForms copies); 1ccaaa2d53 FASTA peptide lists read through
  core PastedText.ReadPeptideList (#5078 3c28a6a1ac), Unimod question now localized; e1f998b63c Compare Peak
  Picking ROC curves from core ComparePeakBoundaries.GetRocPoints (#5078 d2b3318630; no portable test opens
  this dialog, build only); dcad3e01cd Unique Peptides exclusion through core SrmDocument.ExcludePeptides
  (#5078 56c1f8101d). Verified headless: Ms1FullScanFiltering, TargetedMSMS, SmallMolQuant, HiResMetabolomics,
  Irt, MethodEdit, MethodRefine, PeakPicking
- Finding: SkylineResources and the other resx of SkylineCore are usable from Avalonia, and 692 Avalonia string
  literals equal an English core resx string (`ai/.tmp/sessions/20261210-smquant/find_resx_literals.py`, output
  `resx-literals.txt`). Many short ones match by accident ("Properties" -> an audit log property name), so a
  sweep needs a decision on which resources Avalonia may borrow; not done
- f94a391deb Edit iRT Calculator takes IrtLibraryChanges and DocumentRetentionTimeProvider from core (#5078
  b312fbac15). Verified: TestIrtTutorialPortable headless

### 2026-12-14 - Thermo on ARM64, vendor switches per processor
- Thermo ships RawFileReader and MassPrecisionEstimator marked x64 only (IL only, no P/Invoke); ThermoAnyCpu.targets rewrites the extracted copies as AnyCPU at build time. Modified Thermo DLLs are never committed: the repo is public.
- PwizVendorSupport.props: one processor list per vendor (Thermo x64;arm64, the rest x64) and ThermoSdkAvailable, WatersSdkAvailable, ... in place of VendorSdksAvailable / NativeVendorsAvailable / PwizTargetIsX64. Override one build with -p:PwizWatersProcessors=...
- Verified: Thermo.Tests 18/18 on macOS x64 (Rosetta) with the AnyCPU DLLs; 17/18 native osx-arm64, the one failure being HDF.PInvoke, which has no ARM64 natives (mzMLb round trip). On Windows 9/18 fail identically with original and converted DLLs: this machine's en-US decimal separator is customized and Thermo formats filter strings with new CultureInfo("en-US"), user overrides included.
- mzMLb and mz5 are off where HDF.PInvoke has no libhdf5 ($(PwizHdf5Processors) = x64;x86 in MsData.csproj, NO_HDF5, Hdf5Support.IsAvailable): readers leave the file dialogs and throw a NotSupportedException naming the processor, the writer and msconvert --mzMLb refuse, DIA-Umpire in Skyline writes mzML. Verified on a NoMac arm64 Mac: Thermo.Tests 18/18 (was 9 failures).
- Open: ship a libhdf5 1.10 for osx-arm64/linux-arm64 to turn mzMLb back on there; Thermo filter strings follow a customized en-US separator.
- A cross-RID `dotnet build` of one project needs -p:RuntimeIdentifiers=<rid> as well as -r, or its library references stay RID-agnostic, build for the host and stage Windows vendor DLLs (PWIZ0003). build.ps1 already passes it.

### 2026-12-14 - Split Graph, FASTA/peptide paste
- b403225c05 (subagent) chromatogram Split Graph: ReplicateChromatograms.Panes follows GraphChromatogram/PaneKey
  (MS1 vs product panes for one precursor; one pane per precursor key otherwise). Lower panes are child GraphViews
  in ChromatogramView sharing zoom, peak editing, context menu. Scratch (TargetedMSMS, 2-precursor peptide, every
  Transitions choice, split on/off) prints identical panes and curves in both UIs, from the graph menu and the View
  menu. Product ions now take colors after precursor ions, as WinForms (also unsplit Products). Omitted: Copy/Save
  Image and the connector image show only the top pane (needs PlotView); a programmatic ZoomTo on the top pane
  reaches lower panes only on the next redraw
- e668552b3a Edit > Paste of FASTA, ">>" peptide lists, protein columns (FastaImporter.ToFasta) and bare sequences,
  with Paste Type and Paste Peptides dialogs; MainWindow.ImportFastaTextAsync shares the file import path.
  Same commit: View > Transitions > Split Graph. Scratch (MethodEdit) gives identical dialogs, documents, undo
  text and messages in both UIs
- **Core finding (not fixed)**: pasting a bare protein sequence creates `<protein label_name="sequence1">` with
  no name attribute, which fails WinForms test-harness XML validation of the saved document. Same core path
  (">>" custom name for a non-peptide-list group) in both UIs
- Still missing: Koina; chromatogram QC traces
- 64820b192e chromatogram graphs shown as WinForms shows them (Nick: users expect it): each replicate a change adds
  gets a graph (up to MaxChromatogramGraphs), first on top; renamed replicate keeps its graph; choosing a replicate
  with no chromatogram graph open opens one. Scratch (CEOptimization) matches WinForms for import, Close All + switch,
  rename, add. Not copied: WinForms re-shows every hidden (closed) chromatogram graph on any results change
  - Found by it: a graph open during import read a per-file .skyd being rewritten -> FileModifiedException crashed
    Avalonia; ChromatogramView now catches the GraphChromatogram exception set and shows "(load failed: ...)"
  - RetentionTimeRegressionView dialogs did nothing behind another tab (no TopLevel); GraphView.OwnerWindow falls
    back to DialogOwner
  - Portable tests look up GraphChromatogram:<replicate> instead of the only one; MS1 test accepts the Importing
    Results window after Associate Proteins OK (a race the extra graph work exposed). 12 tutorials headless +
    MS1/DIA/AuditLog winforms pass

### 2026-12-11 (autonomous, from 15:12; log `ai/.tmp/night-session-budget-20261211.md`) - menus (all pushed)

- 9a4bb1617a Refine > Associate Proteins (FASTA or background proteome; wizard mode unchanged)
- f8a214dbfb Refine > Rename Proteins; 40a4ff95d8 Refine > Permute Isotope Modifications
- 0e18b5aac5 Edit > Integration > Apply Peak to All / Subsequent (also chromatogram context menu);
  synchronized integration not ported
- bbd83ffbd7 Edit > Edit Note (note, color, annotations, Clear All); 5b801f8656 View > Proteins display modes
- Each verified with an uncommitted scratch portable test (subclass of MethodEdit/GroupedStudies1
  test, kept in the session folder); regression runs of MethodRefine, MS1 Filtering, GroupedStudies1 pass
- d139ec57ed File > Export > Isolation List (ExportMethodDlg takes the file type)
- 023fe101be Edit > Integration > Remove Peak; 324d6da3be Synchronize Integration (dialog; graph peak
  changes, Remove Peak and Apply Peak to All follow it; times not aligned, as Avalonia has no aligned graphs)
- 8917ae17bc EditIsolationSchemeDlg + CalculateIsolationSchemeDlg, Full-Scan <Add...>/<Edit current...>/<Edit list...>;
  b9e4408642 DiaIsolationWindowsGraphForm (Graph... button). Import... (ranges from data files) not ported
- f12a09cc95 TestDiaTutorialPortable (small mode) passes winforms/avalonia/headless (19-23 s); wizard now confirms
  "no results files" and DIA starts with no found results. Gap: Avalonia DIA chromatograms page has no Browse
  (ImportResultsDIAControl), so wizard DIA imports make template documents only
- 1551da3558 Apply Peak to Group + Group Apply to By. **WinForms bug found**: EditMenu.ApplyPeakWithLongWait passes
  the bool `group` as PeakMatcher.ApplyPeak's groupByValue (cd33a55e79 passed the selected replicate's value), so
  WinForms Apply Peak to Group matches no replicate. Avalonia passes the value; WinForms not fixed on this branch
- 4c0ea05cbb Help menu (links, About), File > Open containing folder, group comparison Volcano Plot
  (no formatting rules, Properties or label layout); 7c1da4175e EditableGrid multi-cell Ctrl-V
- Stale gap notes: Results Grid already follows the replicate; report grid already copies/pastes; Find Results exists (s-16/s-17 line is stale)
- 7080f46703 (subagent) DIA Extract Chromatograms page: Browse.../Remove/GPF, simultaneous files + retry on both
  pages; scratch import passed. Gaps: Avalonia shows no error when every file fails to import (AllChromatogramsGraph
  drops the message); "Retry after import failure" saved but unused; tutorial DDA mzXML needs Orbitrap, not Centroided
- d954854b0e graph Properties (RT/Area/MassError/Spectrum/Chrom/Volcano) with font size, axis limits, line width,
  RT digits; View > Text Zoom; Edit > Expand Selection; Integration > Impute Peak Boundaries (matches WinForms on
  GroupedStudies1 = no change; real imputation untested, no Avalonia UI for imputation settings). Omitted: dot
  product options (Area), Show multiple peptides (Chrom), volcano point filtering/formatting rules
- f8f770b7a3 Importing Results shows a failed file's error (More info, Copy Text) and stays open; Peptide Settings
  Prediction "Impute boundaries for" (same field names/undo text as WinForms, verified both UIs). Alignment target
  chooser not ported
- f2c5e5ac17 (subagent) Spectral Library Explorer: library/filter/paged list/spectrum, scratch passes winforms +
  headless. Omitted: Add/Add All (ViewLibraryPepMatching still WinForms-only), Add Modifications, redundant spectra,
  details, chromatograms. Moved ViewLibraryPepInfoList.cs to SkylineCore/Model/Lib
- de95591d37 (subagent) Library Explorer Add / Add All: ViewLibraryPepMatching moved to SkylineCore (its WinForms
  dialogs stay in ViewLibraryDlg), 3 strings moved to LibResources, Avalonia Filter Peptides dialog; Add Modifications
  skipped (document mods used, as WinForms when declined); global q-value cutoff not ported. Scratch gives identical
  counts in both UIs; WinForms TestLibraryExplorer passes. Same commit: Lists > Define New List (verified both UIs)
- 5f438671d5 Importing Results Retry button on a failed row + "Retry after import failure" 30 s countdown
  (ImportResultsRetryCountdownDlg). Verified headless: files fail under Centroided, settings changed to Orbitrap,
  manual Retry loads one, countdown Retry Now loads the other, window then auto-closes
- **Core finding (not fixed)**: retrying the only file in a document when it fails again leaves the document unloaded
  forever: MeasuredResults Loader.Fail filters the last file out, FilterFiles returns null, and ChromatogramManager
  FinishLoad treats a null resultsLoad as "load was cancelled" and never commits. Shared with WinForms (same core path)
- 6d5e8b8a28 (subagent) Refine > Compare Peak Scoring: Add Peak Picking Comparison (model or file), ROC plot,
  Score Details, Score Comparison; identical output both UIs. Omitted: Q-q plot, Run Comparison, Edit List, refresh,
  row click navigation
- b9d473bb92 Peptide Settings Prediction Run-to-run alignment chooser (same options/undo text both UIs)
- b45be88799 Chromatogram Transform (None/Interpolated/Second Derivative/Savitzky-Golay): ReplicateChromatograms.Transform;
  Avalonia now follows TransformTypeChromatogram (default interpolated, as WinForms) instead of always raw. Max/min
  match WinForms per transform
- d72b2fd05f (subagent) Edit > Edit Spectrum Filter (both UIs). Omitted: value auto-complete, inline cell errors,
  Targets context-menu entry, disabling with no precursor selected. Note: GetGridText after a paste returned only the
  header row in both UIs
- 383299f758 (subagent + mine) Edit > Cut/Copy/Paste: text + "Skyline Format" XML, paste XML or transition list;
  same undo/audit text both UIs. Omitted: HTML format, FASTA/peptide-list paste (message points to Edit > Insert),
  CSV clipboard, text-box-focused menu actions. Edit > Set Standard Type, and its audit entry now matches WinForms
- 8239efddcc View > Tool Bar / Status Bar (saves RTPredictorVisible / ShowStatusBar as WinForms; both UIs)
- 1f43be9b34 View > Transform (same choices as the graph menu; both UIs identical)
- b75dc28a10 (subagent) chromatogram Transitions > Base Peak / TIC when whole-file chromatograms are stored
  (ReplicateChromatograms.AllIonsExtractor). TIC max matches WinForms exactly; Base Peak untested on real data
  (MS1 tutorial stores none). Peak editing is off in TIC/Base Peak mode. QC traces not ported
- da4e0926cd Area Graph Properties dot product display: Display Type, Show cutoff value, dotp/idotp/rdotp cutoffs
  (validated 0..1; WinForms Assume uses || so it never refuses - a WinForms bug, not copied)
- a65aeae652 View > Auto-Zoom Retention Time Window / Both (GraphHelper logic, Ctrl+F11 / Ctrl+Shift+F11, disabled
  without a predictor). Verified the modes switch and draw; the zoom range itself is not readable through the verbs
- **Pre-existing**: TestIrtTutorialPortable fails in WinForms at AddLibraryIrtValues (IrtTutorialTest.cs:598,
  Assert.Fail with no message); passes headless. Not caused by this session (fails on the unmodified test)
- 3677c0a7be Chromatogram Graph Properties Show multiple peptides (both UIs: 2 curves on, 0 off)
- 07c9f47d5b Targets context menu Edit Spectrum Filter... (both UIs open the dialog for a precursor or a protein)
- 12857280e1 View > Transitions Base Peak / TIC (same curves as the graph menu in both UIs)
- Still missing: Koina; chromatogram QC traces and Split Graph; FASTA/peptide text paste

### 2026-12-11 - Refine Group Comparison tab, Accept Peptides/Proteins (pwiz c17fc2fe65, not pushed)

- Refine > Advanced Group Comparison tab (group comparisons list + Edit List, p value / fold change
  cutoffs with Log conversion, MS level). CheckedSettingsList moved to its own file (SettingsUI)
- Refine > Accept Proteins / Accept Peptides (`EditUI/RefineProteinListDlg.cs`, `RefineListDlg.cs`),
  SkylineCore message strings; audit entry lacks WinForms' tracked-settings detail lines
- 7 tests opening Refine/Document Settings pass headless, MethodRefine windowed. No test exercises
  the new tab's fields or the Accept dialogs (no tutorial uses them)
- TODO "Find All" gap is stale: FindNodeDlg Find All and FindResultsView exist
- Refine menu: all items ported

### 2026-12-11 - Background proteome, Unique Peptides, Refine Consistency (pwiz 788267763c, not pushed)

- Edit Background Proteome: Create... and Add File... build a .protdb from FASTA in the background
  (status text, repeated-sequence message); a FASTA chosen with Open/Create gets a .protdb beside it
- Edit > Unique Peptides (`EditUI/UniquePeptidesDlg.cs`): per-protein check-box columns, right-click
  selection menu, sequence pane; OK excludes peptides with an audit entry. Gaps: no upgrade of
  old-format proteomes; Include/Exclude act on the current row only
- Refine > Advanced Consistency tab (CV cutoff, normalization, transitions, Q value, detections)
- EditableGrid text escapes tabs/line breaks like the WinForms connector (TextUtil.ToEscapedTSV)
- MethodEdit portable test now covers proteome, protein list and uniqueness; counts match WinForms
  (25/70/70/338 after peptide list). Passes winforms/avalonia/headless; all 18 portable tests pass
  headless; MethodRefine passes headless and windowed. Consistency fields not exercised by a test
- Next ideas: Refine Group Comparison tab, DIA tutorials, screenshots for 12-11 ports,
  WinForms connector menu-mode bug at iRT p.31

### 2026-12-10/11 - Night session: port more tutorials (log `ai/.tmp/night-session-budget-20261210.md`)

Gap study of the next ten tutorials: `ai/.tmp/sessions/20261210-night/gap-study.md` (effort ranking, shared
unlocks: Targets tree context menu, Manage Results, CE optimization set, iRT calculator, Import Peptide Search).
- **MethodRefine ported** (75ec876fb0 Manage Results, RT regression threshold, Prediction tab; 760b07f939
  TestMethodRefineTutorialPortable). Passes WinForms, Avalonia windowed and headless (logs `mr-*.log` in the
  session folder). Multi-injection folders are imported as one replicate per folder (no folder dialog the
  test can drive); graph axis titles and scheduling graph maxima not checked; Refine Consistency tab not done.
  Shared fix in MainWindow.cs: a background change to a loaded document is now shown (hung headless 15 min).
  No screenshots/index.html yet.
- aaa0121268: MethodRefine's Create Regression click now waits for the regression graph to finish instead of
  retrying on "disabled" error text.
- **OptimizeCE ported** (3b6eced70f CE regression data moved from EditCEDlg to SkylineCore; b20a317f2c
  TestCEOptimizationTutorialPortable). Passes all three modes (`ce-*.log`). New Avalonia: Edit Collision
  Energy Equation dialog + regression graph, CE list Add/Edit current/Edit list, Import Results "Optimizing"
  choice, View > Transitions (All/Single/Precursors/Products/Total), per-step curves for Single. Fixed the
  export dialog's "Ignore proteins" (was disabled and forced on; now as WinForms). Not done: window layouts,
  CEOptimizationViews.zip, small-molecule variant, screenshots/index.html.
- **SmallMoleculeMethodDevCEOpt ported** (6c345b6c87 TestSmallMolMethodDevCEOptTutorialPortable). Passes all
  three modes (`smce-*.log`); CE/MethodEdit/MethodRefine re-run headless only. New: Manage Results Rename +
  Rename Replicate dialog; export dialog wording matches WinForms in molecule mode and for scheduled methods.
  Best optimization step read from document peak areas (original read graph curves); the original's
  chromatogram-vs-peak-area correlation check is dropped (no verb reads graph curves). Waters method export
  and screenshot-only steps not ported.
- **ExistingQuant ported** (02c398c592, 40ef96f00f, f8cac00a4b, 1e1c874f0b, 8ed046fee2, 2abb051d47;
  TestExistingQuantTutorialPortable). Passes all three modes (`eq-*.log`, headless 5/5 looped). New: background
  proteomes + protein association, Targets right-click menu (Pick Children for precursors, Delete, Set
  Standard Type, Quantitative), Edit > Modify Peptide (<Add...> only), `ISkylineApp.SelectedPaths`, base-class
  `WaitForBackgroundProteomeLoaderCompleted`. WinForms connector finds the Targets tree by panel caption.
  Not ported: graph-only steps, Apply Peak to All. Dropped: y7 library-spectrum label check (reads a graph).
  **One unexplained WinForms native crash** (access violation ~10 s in, `eq-winforms-10.log`), not reproduced
  in 3 later runs. Four portable tests each carry their own `ColumnIndex` helper; worth one shared copy.
- **PeakPicking ported** (6396a871a7 dialogs, 488079810f WinForms GenerateDecoysDlg tab order in en/ja/zh-Hans
  resx so the "Decoy generation method" label precedes its combo, 7fbea944e0 TestPeakPickingTutorialPortable).
  Passes all three modes (`pp-*.log`); 5 earlier portable tests re-run headless. New: Add Decoys, Reintegrate,
  Edit Peak Scoring Model (no histograms), Re-score (in place only), mProphet Features + export, RT graph
  Points/Calculator menus, EditableGrid check-box columns. Fixed: RT graph never loaded a chosen iRT calculator;
  Reintegrate fell back to "Default" model on list reload. Changed: Q-value report uses "Detection Q Value"
  (legacy annotation_QValue not in the column tree). Not ported: "Targets at 1% FDR", Re-score save-as.
- **iRT partly ported, pages 2-19** (6912c77b18, 1308124440, 67d01d67b4, 8d872d8a50; TestIrtTutorialPortable).
  Passes all three modes (`irt-*.log`), six earlier tests re-run headless. New: Edit iRT Calculator, Calibrate,
  Add iRT Peptides (Add Results), File > Import > Document, RT graph Calculator Add/Edit Current, Yes/No/Cancel
  MultiButtonMsgDlg. Avalonia grid verbs now honour the grid id (they always used a dialog's first grid).
  Not ported: pages 20+ (90-min recalibration, NSAQ, scheduled export); Add Spectral Library / Add iRT
  Database / Choose Standards / recalibrate non-empty DB say "not supported yet"; Calibrate limited to 20
  candidates (AddIrtStandardsDlg missing). Dropped checks for lack of verbs: RT graph labels/outlier counts,
  Find Results item activation (icon, best peak), dialog label text.
- **HiResMetabolomics ported** (d57e9fef57 auto-manage offer to SkylineCore `SmallMoleculeAutoManageOffer`,
  shared normalization-method list, Avalonia Normalization Method grid editing; eae90fc5f4 portable perf test in
  namespace TestPerf). All steps except screenshots. Passes all three modes (`hr-*.log`, 34-73 s); WinForms
  TestPasteMolecules/TestSurrogateStandards and 9 portable tests headless re-run. TestRunner fails before starting
  when given nine test names (log name too long) - run in batches.
- **PRM (TargetedMSMS) partly ported: low-res part** (dbcf2a7e14 Avalonia Import Peptide Search wizard, precursor
  pick list, `Alerts/MessageDlg` form type; 70e6895fd9 TestTargetedMSMSTutorialPortable). Passes all three modes
  (`prm-*.log`), 7 earlier tests headless. Wizard pages mirror WinForms (library, chromatograms, mods, transition,
  full-scan, FASTA) and call the existing ImportPeptideSearch model directly; no WinForms change. Fixed: Avalonia
  Transition Settings did not add p/f ion types when MS1/MS-MS filtering turned on. Not ported: Thermo .meth
  export, report preview, graph checks, 5-run document, TOF part; wizard lacks score-threshold field, existing
  library, DDA search, iRT standards, decoys, Associate Proteins, empty-proteins dialog.
- **MS1Filtering ported, except Minimize Results and AB SCIEX method export** (e10b33bb21 wizard pieces: charges,
  peaks, analyzer-labelled resolution, FASTA page enzyme/missed cleavages and required/optional title, new
  Avalonia AssociateProteinsDlg, SkylineCore `AssociateProteinsResults.Produce`; 55b49f3ac7
  TestMs1FullScanFilteringTutorialPortable). Passes all three modes (`ms1-*.log`), 8 earlier tests headless.
  Not ported: Library Explorer, graph peak labels/picking, full-scan graph, BlibBuild args check.
  Build trap: a stale Google.Protobuf 3.7 in `pwiz/data/vendor_readers/Shimadzu/bin/x64/Debug/net10.0/` (pre-#4974
  output) was copied over Skyline's 3.27 after a NuGet restore and TestRunner could not load tests; deleted here,
  other checkouts may have it too.
- **Verb gaps closed** (248375fc0d, 9a4a44c8bb, 5da07a2cd4, 772a17cba6, 6bac429373). New IUiWindow verbs:
  `GetGraphPanes()` -> `GraphPaneInfo` (title, axis titles, curves with label/X/Y, plot text; WinForms reads
  ZedGraph panes, Avalonia `GraphView.DescribePanes`), `GetTexts()` (visible labels in reading order),
  `SendKeyStroke(controlId, key)`. Restored: iRT outliers (p.13/p.19), RT replicate graph curves/categories,
  Add iRT Peptides counts, Find Results items via Enter (best peak 19.8 from the document); MS1 Associate
  Proteins counts; SmallMolCE `TestSelectedAsymOpt` with the original's correlations; MethodRefine scheduling
  maxima 33/57/93. Fixed: PwizGui `MessageDialog.ShowMessage` completed off the UI thread (iRT "148 rows,
  actual 0" flake); graph `OfferKey` NRE after window close; Avalonia chromatogram/peak-area graphs now show
  optimization steps (interpolated sums, match WinForms exactly). All 17 portable tests pass headless
  (`final-headless-*.log`). Still dropped: MethodRefine regression Y-axis titles (Avalonia always regresses the
  selected replicate; WinForms defaults to all - a missing feature), iRT p.3-5 marked best-peak times, MS1
  CheckAnnotations (painted labels depend on window size), ExistingQuant y7 label (MRMer graph part not walked).
  Gap: Avalonia chromatograms draw raw data; WinForms defaults to interpolated.
- **iRT pages 20-33** (51edfe4a30 Avalonia Add Spectral Library, RT graph Remove Outliers; e74808d32f test).
  Passes Avalonia windowed and headless (`irt2-*.log`). **TestIrtTutorialPortable now FAILS in WinForms at p.31**
  ("&Add... has no menu open"): the click works and the menu shows, then WinForms closes it (AppFocusChange in
  ToolStripManager.ModalMenuFilter.ProcessActivationChange inside the editor's modal loop). The menu filter
  reports `_inMenuMode=True` before every connector click in the run and the test app never has a foreground
  window: a connector menu-item click seems to leave WinForms in menu mode with a stale active window. Shared
  connector bug, not fixed; WinForms steps left in so the failure stays visible (`irt2-winforms-8.log`,
  `-10.log`). Not ported: scheduling-graph steps (screenshot-only), screenshots for p.20+. Dropped: yeast MS/MS
  ID times (no verb reads MS/MS markers); predicted RT read from the document (Avalonia draws no predicted line).
- Night total: 32 commits c48a45bb35..e74808d32f, none pushed. Handoff `ai/.tmp/handoff-20261210_SkylineAvalonia.md`.

### 2026-12-10 (evening) - Refine menu, Library tab, protein list (pushed through c48a45bb35)

- Refine menu: Remove Missing Results, Remove Empty Proteins/Peptides, Remove Duplicate/Repeated Peptides, Sort
  Proteins; Refine > Advanced (`EditUI/RefineDlg.cs`, Document and Results tabs; Consistency and Group Comparison
  tabs not yet ported). `CountNodeDiff`/`CreateRemoveNodesEntry` moved from SkylineWindow/RefineMenu to AuditLogEntry
- Transition Settings Library tab (ion match tolerance, pick N / min product ions, pick source radios, the To-range
  rule); the counts are added text-first so the MCP names them "product ions"/"minimum product ions" as WinForms does
- Edit > Insert > Proteins: Insert dialog has Protein List and Peptide List tabs; `ProteinListInserter` in SkylineCore.
  Built but NOT exercised by a test: the tutorial's protein list is names only, which needs a background proteome
- `FindEditableGrid` passes over grids on unselected tabs (the protein grid took the peptide paste otherwise)
- MethodEdit portable test now adds transition settings (counts match WinForms 35/47/47/223), Remove Empty Proteins,
  peptide list, Refine min transitions 5. Passes WinForms, Avalonia, headless
- Before the PasteDlg change, all 10 portable tests passed WinForms and headless; windowed run was stopped at 7/10.
  After it: MethodEdit (3 modes), AbsoluteQuant and AuditLog (headless + windowed with screenshots) re-run and pass.
  Not re-run since: LiveReports, GroupedStudies1, TargetResolver, SaveAsAlignmentTarget windowed
- Next: BuildBackgroundProteomeDlg (unblocks protein list and Unique Peptides in MethodEdit), RefineDlg remaining tabs

### 2026-12-10 (afternoon) - SmallMoleculeQuantification, label and grid screenshot fixes

This work started from HEAD a284de3607. The night session's uncommitted SmallMoleculeQuantification work,
left in an older checkout of this branch (at 295f80150e), was ported here by hand; that older checkout still
holds the uncommitted originals and can be discarded.
- Transition Settings Filter tab: Molecules page (precursor/fragment adducts, ion types) in molecule and mixed modes;
  the Instrument tab was already here from 88a91780b7. Settings menu and dialog say "Molecule Settings" in molecule mode
- `TestSmallMoleculesQuantificationTutorialPortable` passes on WinForms, Avalonia and headless; s-01..s-21, cover,
  index.html (adapted by the night session)
- Document summary Location shows only the folder name in functional tests (AbsoluteQuant s-06, GroupedStudies s-04
  showed the user's path)
- Replicate/target names standing on end shrink their font (to half at most) when they would take over 30% of the
  graph's height, as ZedGraph does; laid out on SizeChanged because ScottPlot measures axes before RenderStarting
- Grid screenshots taller than the docked grid now show all rows (closes the "blank rows" item): the TableView's
  VirtualizingStackPanel is swapped for a StackPanel during the image, only for grids of <= 200 rows (LiveReports
  screenshot run 127 s vs 105 s without; VirtualizingStackPanel.CacheLength, max 2, did not realize rows off-pass)
- FormPngWithPopups captures open menus before the form image (the panel swap closed a cell's drop-down)
- All 10 portable tests pass in all three modes. Build here: TestRunner had to be built in Release first
  (`dotnet build TestRunner.csproj -c Release -p:Platform=x64`); scripts in `ai/.tmp/sessions/20261210-smquant/`
- Still open: the in-app Open Data Source dialog's "Look in" box shows the full test path with the user name
  (AbsoluteQuant s-09, SmallMolecule s-04 and others); the docked grid's scroll bar shows in tall grid images

### 2026-12-10 - Settings tabs and Import FASTA (pushed through a284de3607)

- 88a91780b7: Transition Settings Instrument and Full-Scan tabs (FullScanSettingsControl port, validation)
- a284de3607: Peptide Settings Digestion and Library tabs, EditLibraryDlg, File > Import > FASTA with
  EmptyProteinsDlg; TestMethodEditTutorialPortable passes under WinForms, Avalonia and headless (same counts:
  35 proteins, 161 then 45 peptides); WinForms PeptideSettingsUI resx tab order swapped so "Peptides" labels
  the count box
- 2d6d200d15: merged #5126 hidden tool menu items and AI Connector sandbox; a71e7ae242: View > Chromatograms
- MCP cannot see the Windows file picker (File > Open, Import FASTA); tests use the in-app dialog
- Next for MethodEdit: BuildLibraryDlg (BlibBuild on Mac/Linux?), BuildBackgroundProteomeDlg (register
  BackgroundProteomeManager), Library Match graph, RefineDlg, UniquePeptidesDlg

### 2026-12-09/10 - Night session (log `ai/.tmp/night-session-budget-20261209.md`)

Local commits, not pushed: ad3d322200, 2de41d1444, 74a36ced3d, cae5a3a652, 47257c44e2.

- **Bug fixed**: the Reports and Group/Total drop-downs of every Avalonia grid opened empty (flyout items filled in
  `Opening` never reached the presenter); `ReportGridView.ShowFilledItems` refills on `Opened`.
- **New Avalonia functionality**: in-cell editing (double click to type, drop-down list for value-list annotations);
  "Record n of N" in the grid tool bar; panels docked at a window edge or beside another panel
  (`MainWindow.DockAtEdge`/`DockBeside`); the fold change bar graph opens beside its grid.
- **New IUiWindow verbs**: `GetImageWithMenu`, `GetControlImage`, `DockAtEdge`, `DockBeside` (WinForms throws NotSupported).
- **Screenshots**: all numbered shots of CustomReports (28) and LiveReports (70) now exist, plus a cover.png for each of
  the three tutorials. GroupedStudies lacks only s-06 (Targets is always docked left; step removed from the page),
  s-67 (Tool Store) and the static s-detection-and-differentiation-phases.png.
- **HTML**: Avalonia index.html written for CustomReports and LiveReports, GroupedStudies reworded (agents' change lists
  and evidence in `ai/.tmp/sessions/20261209-avalonia/html-*-status.md`).
- **Build note**: `Build-Skyline.ps1` fails on this branch (Test.csproj is net10.0, script passes `-f net10.0-windows
  --no-restore`, NETSDK1005); the session built TestPortable.csproj directly (`sessions/20261209-avalonia/build.ps1`).

Later the same night (commits dd2d7218b3, 7faf49f094, 4e16e58da5, ab808f4285, all local):
- Grid clipboard: Ctrl+C (selected rows), Copy button (all, with headers), Ctrl+V at the current cell; a pressed
  cell becomes the current cell. **Not exercised at runtime by any test** (the tests paste through `SetGridText`).
- Results Grid follows the selected replicate and a row click selects its replicate (seen in CustomReports s-24).
- Chromatogram graph: drag beneath the X axis integrates a peak (`PlotView.XAxisDragged`), Remove Peak in the menu,
  Ctrl+Up/Down change replicate. The Grouped Studies test now edits peaks through the graph on Avalonia
  (`IUiWindow.DragGraphXAxis`, `ClickMenuItem(null, "Remove Peak")`).
- 20 mistimed screenshots retaken (agent log `ai/.tmp/sessions/20261209-avalonia/screenshot-fix-status.md`); fixed the
  stale "Record 0 of 0" text. Still open from that pass: a grid screenshot taller than the shown grid has blank rows;
  the replicate header band of a pivoted grid does not scroll sideways with the rows; an overlay scroll bar covers the
  last tree row.
- **SmallMolecule tutorial ported** (eaa244bd1a, local): Edit > Insert > Transition List with paste, column-select and
  error dialogs; UI mode chooser; `TransitionListColumns.cs` in SkylineCore (WinForms dialog delegates its static lists
  to it); `TestSmallMoleculesTutorialPortable` passes on both UIs; s-01..s-06, cover and index.html written. Still missing
  for an Avalonia user: File > Import > Transition List, Associate proteins, Targets tree peak-status marks.
  Behavior change in WinForms `InsertTransitionListDlg`: any text change in the box is accepted, not only a paste.
- **AbsoluteQuant tutorial ported** (de5be2df0e, local): Transition Settings (Prediction, Filter), Peptide Settings
  Modifications tab, Edit Modification, Edit > Insert > Peptides, File > Export > Transition List,
  `PeptideListInserter` in SkylineCore (WinForms `PasteDlg` still has its own copy of that logic);
  `TestAbsoluteQuantTutorialPortable` passes on both UIs; s-01..s-16, cover, index.html. s-10 is a 4x2 composite of
  the one chromatogram graph, not a picture of one window.
- **AuditLog tutorial ported** (295f80150e, local): Undo/Redo tool bar buttons with change lists, audit log grid
  icons (extra info, undo), `IUiWindow.ClickCellImage`, Exclude Standard on the calibration curve (acts on the
  selected replicate; logic in SkylineCore `CalibrationExclusion`), `ImportResultsSettings` moved to SkylineCore,
  `AuditLogEntry.User` now read from the cached `_user`. `TestAuditLogTutorialPortable` passes on both UIs; s-01..s-23,
  cover, index.html. Panorama upload (s-24..s-26) is not in Avalonia: the page carries a note and the WinForms images.
  The new tool bar buttons changed 35 main-window screenshots of the other tutorials (committed, mostly unviewed).
- SmallMoleculeQuantification: integration stopped at 02:44 when the usage limit was reached. Its changes
  (MainWindow.cs, PeptideSettingsUI.cs, TransitionSettingsUI.cs, SmallMoleculesQuantificationTutorialTest.cs, the
  SmallMoleculeQuantification tutorial folder) are uncommitted in the working tree, never built or tested; plan and
  uncertainties in `ai/.tmp/sessions/20261209-avalonia/smquant-staging/`. `next-staging/` (choice of the next
  tutorial) is incomplete. Handoff: `ai/.tmp/handoff-20261210.md`.
- To fix: AbsoluteQuant s-06 shows the local document path; reduce paths to file names as AuditLogTutorialTest does.
  The Undo/Redo buttons changed 35 main-window screenshots of other tutorials, mostly not looked at.

Gaps the HTML review found (tutorial steps an Avalonia user cannot do yet):
- Grid: no clipboard copy or Ctrl-V paste, no new row shown in a list, no row headers/select-all corner, no cell or
  column-description tooltips, no Copy button.
- Results Grid does not follow the selected replicate, nor select the replicate of a clicked row.
- Chromatogram: no peak boundary dragging, no Remove Peak, no candidate peak annotations or dotp label, no y-axis wheel zoom.
- Peak Areas: no Properties (dotp cutoff). No Ctrl-Up/Down to change replicate. No tooltip on the Targets note triangle.
- Menus: File > Share, File > Open containing folder, Tools > Tool Store, Help, Refine are absent or disabled;
  group comparison grid has no Volcano Plot button.
- Screenshots taken at the wrong moment or scroll position: CustomReports s-13 s-15 s-27; LiveReports s-34 s-39 s-40
  s-42 s-43 s-44 s-49 s-67; GroupedStudies s-19 s-66 s-71..s-73 s-77 s-78 s-94 s-97.

### 2026-12-08/09 - Night session (log `ai/.tmp/night-session-budget-20261208.md`)
Local commits on sky_avalonia, none pushed: 3b2198fe3a (Group Comparisons tab), 81032e2184 (tree
annotation triangles), e9d8b7c3c5 (status counts), cb641244fc (View > Arrange Graphs), 505b322fbb and
000bdf5e8c (CustomReports s-01..s-28 except s-16/s-22/s-23; reports filtered by UI mode; grid check
boxes), 0c13f2cd17 (legend race fix), 69ed128a76 (content-sized report columns, FormPng relayout fix) and
6ffd0c3b0d (LiveReports s-01..s-70, 61 shots).
- Legend gap flake: GraphView's figure width was shared by the render thread and the screenshot's UI
  thread render; now ThreadLocal, three runs identical
- FormPng: a form whose wanted size changed was re-laid out by its parent at the docked width during
  UpdateLayout, so sized grid shots kept the docked width; now measured and arranged again after
- Judge positions in screenshots by pixels, not the scaled preview (s-79 triangles were always right)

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
`ai/.tmp/handoff-20261210_SkylineAvalonia.md` before starting work.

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
- TestOptimization fails on this branch at OptimizeTest.cs:337 (transitions without results after a CE
  optimization import with heavy precursors added while loading); fails the same with c2942ad0cb's WinForms
  import refactor reverted, so it predates it. Not yet checked on master
- WinForms connector "Copy..." failure also shows in the portable GroupedStudies test under pause=-3 only
- Windowed Avalonia flake: TestCustomReportsTutorialPortable once failed "MessageDialog:Save As is
  in the way" with a garbled typed path; passed on rerun

### Gotchas
- Never git bisect in place in sky_avalonia: old commits re-point submodule worktrees and leave files
- Build: `build.bat --i-agree-to-the-vendor-licenses --no-tests` stages bin/staging/Release;
  Build-Skyline.ps1 needs `-SourceRoot <checkout> -VendorLicenses -Configuration Release`
- Leave `pwiz_tools/Skyline/testEnvironments.json` untracked
- Portable test names end in `Portable`; never leave duplicate test names

**Session postscript (2026-12-11 15:12-20:47 autonomous session)**: 29 pwiz commits pushed, 5b801f8656..12857280e1
on Skyline/work/20261210_SkylineAvalonia; every feature verified with a scratch portable test (kept in
ai/.tmp/sessions/20261210-smquant, never committed), most in both UIs. Handoff: ai/.tmp/handoff-20261211.md;
timeline: ai/.tmp/night-session-budget-20261211.md.

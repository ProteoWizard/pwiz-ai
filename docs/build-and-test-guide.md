# Build and Test - Comprehensive Guide

> **Long builds and test runs need detaching.** A run past a few minutes can be
> killed by the harness with its output capture silently lost. See
> [long-running-jobs-guide.md](long-running-jobs-guide.md) for how to launch,
> monitor, and chain them - and how to do it without spawning console windows.

Detailed reference for building, testing, and analyzing Skyline from LLM-assisted IDEs.

**Quick reference**: See [../WORKFLOW.md](../WORKFLOW.md) for essential build commands.

## Prerequisites

There are two kinds of tree, and `Build-Skyline.ps1` / `Run-Tests.ps1` pick the path from
`Skyline.csproj` on their own:

| Branch | Skyline targets | Built by | Bootstrap once per checkout |
|---|---|---|---|
| `master` (.NET 10 since 2026-10-08, #4619) and work branches off it | `net10.0-windows` | .NET SDK (`dotnet build`) | `pwiz_tools\Skyline\build.bat Release --i-agree-to-the-vendor-licenses --build-only` (add a `Debug` run to build or test Debug) |
| .NET Framework release branches (`Skyline/skyline_26_1`, `Skyline/skyline_26_1_1`) | .NET Framework 4.7.2 | Boost.Build, then VS MSBuild on `Skyline.sln` | the Boost.Build build in new-machine-setup.md 4.2-4.3 |

- **master:** the .NET 10 SDK, and Visual Studio 2022 or 2026 with the Desktop C++ workload
  (`build.bat` compiles the native Hardklor.exe and MobilionShim.dll). See
  [new-machine-setup.md](new-machine-setup.md) 2.1 and 4.5.
- **.NET Framework release branches:** Visual Studio 2022 (`toolset=msvc-14.3`).

## Script Location and Auto-Detection

All build and test scripts are in `ai/scripts/Skyline/`:

```
ai/scripts/Skyline/
├── Build-Skyline.ps1    # Main build script
├── Run-Tests.ps1        # Test runner wrapper
└── scripts/             # Helper scripts
    ├── Analyze-Coverage.ps1
    ├── Extract-TypeNames.ps1
    └── Sync-DotSettings.ps1
```

### Auto-Detection of pwiz Root

Scripts automatically detect the pwiz source location by checking:

1. **Sibling mode** (recommended): `../pwiz/pwiz_tools` - when `ai/` and `pwiz/` are siblings
2. **Child mode**: `../pwiz_tools` - when `ai/` is inside `pwiz/`

This means scripts work without configuration in both setups:

```powershell
# From your project root (sibling mode) - auto-detects sibling pwiz/
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1'

# From your pwiz checkout (child mode) - auto-detects pwiz_tools/
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1'
```

### Using -SourceRoot for Non-Standard Layouts

If pwiz is in an unusual location, use `-SourceRoot`:

```powershell
# Explicit path to pwiz root
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -SourceRoot 'C:\other\location\pwiz'

# Useful for multiple checkouts with different names
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -SourceRoot './skyline_26_1'
```

## ⚠️ CRITICAL: Pick a Checkout Primed for the Branch You Are Working On

A checkout keeps the build output of every branch it has had checked out. Output from both kinds
of tree in the table above can sit side by side in one checkout. The scripts choose the build path
from `Skyline.csproj`, but they cannot tell stale output from current output.

**The branch that is checked out does not tell you what the checkout was built for.** Switching a
checkout between master and a .NET Framework release branch leaves the other tree's output
behind: Boost.Build output and a net472 `bin\x64\<Config>\` on one side, `bin\x64\<Config>\<tfm>\`
and `bin\staging\` on the other. `Build-Skyline.ps1 -SourceRoot` will then compile Skyline and
"succeed" on top of that state, and many tests pass, so nothing obviously breaks.

**Use a checkout that was bootstrapped for the branch you are working on.** If none is free, ask
the developer to set one up: `clean.bat -cpp` at the checkout root, then the bootstrap from the
table above. Bootstrap the configuration you intend to use: a Release bootstrap does not cover a
Debug build.

**Build in the same vendor mode as the bootstrap.** TeamCity builds with vendor readers. On master,
`build.bat --i-agree-to-the-vendor-licenses` turns them on for that one command line, and
`i-agree-to-the-vendor-licenses.bat` at the checkout root turns them on for every build of that
checkout by writing `Directory.Build.user.props` (gitignored, so new worktrees have none). Without
that file `Build-Skyline.ps1` builds **without** vendor support and prints "Vendor support DISABLED";
over a vendor bootstrap that rebuilds the vendor reader projects in no-vendor mode, and Skyline
fails with `MSB3030: Could not copy ... Clearcore2.*.dll / baf2sql_c.dll` errors. Run the
agreement script once, or pass `-VendorLicenses` to `Build-Skyline.ps1`, and match the bootstrap's
configuration with `-Configuration`.

**For a CI-equivalent inspection verdict on a .NET checkout, run `tcinspect.ps1`.** TeamCity runs
`pwiz_tools\Skyline\tcinspect.ps1` inside the Skyline Windows .NET build (#4685); the .NET Framework
release branches do not have it. `Build-Skyline.ps1 -RunInspection` is an approximation for
iteration (`-QuickInspection` for modified projects only). It passes the same `Platform=x64` and no
`TargetFramework` pin, but uses the global `jb` rather than the version pinned in the tool manifest,
inspects with `--no-build` over its own build rather than letting inspectcode build, and does not
pre-build the projects outside Skyline.sln. On 2026-12-18 both reported a clean `master` (0 issues;
`-RunInspection` in Debug, `tcinspect.ps1` in its default Release):

```powershell
cd <checkout>\pwiz_tools\Skyline
pwsh -File .\tcinspect.ps1 -ReportPath <somewhere outside the checkout>\inspectcode_report.xml
```

It exits 0 by design and prints its verdict
("success - No inspections at WARNING or above"). It does not post a GitHub status without
TeamCity's token. A full run takes about 10 minutes, so launch it detached
(ai/docs/long-running-jobs-guide.md).

**Symptoms of a checkout built for the other kind of tree**, all seen on 2026-10-02 in a
Boost.Build-built checkout switched to a .NET 10 branch (PR #4763):

* A full `-RunInspection` reports thousands of `CSharpErrors` (4504 unresolved symbols) on a
  tree that compiles.
* Tests that look for a built `SkylineCmd.exe` find none, or find a stale net472 one left in
  `bin\x64\Release` (11 of 38 SkylineBatch tests failed this way).
* Results that differ from TeamCity for the same branch.

**A broken build is not a place to establish confidence, even when you are sure you did not
break it.** If the base itself is failing locally, stop and fix the environment, or ask the
developer, before trusting any result from it. Do not explain the failures away and continue.
The comparison that matters is with a working build of the same branch, such as its TeamCity
results. Your change has to fit into that build, not into whatever the
local checkout happens to produce.

## ⚠️ CRITICAL: Never Call MSBuild Directly

**All builds MUST use the `Build-*.ps1` scripts**, never call `msbuild.exe` directly:

- ✅ `ai/scripts/Skyline/Build-Skyline.ps1`
- ✅ `ai/scripts/SkylineBatch/Build-SkylineBatch.ps1`
- ✅ `ai/scripts/AutoQC/Build-AutoQC.ps1`
- ❌ `msbuild.exe Skyline.sln ...` (NEVER DO THIS)

**Why**: Build scripts handle working directory changes, find MSBuild automatically, fix line endings, auto-detect source locations, and provide consistent output formatting.

**Scripts work from any working directory** - they automatically detect the pwiz root and change to the correct project directory.

## Quick Start (PowerShell Helper Script)

### Main Skyline Application

```powershell
# Build entire solution (DEFAULT - recommended, matches Visual Studio Ctrl+Shift+B)
# Works from ANY working directory - auto-detects pwiz location
ai/scripts/Skyline/Build-Skyline.ps1

# Pre-commit validation (recommended before committing)
ai/scripts/Skyline/Build-Skyline.ps1 -RunInspection -RunTests -TestName CodeInspection

# Build, run ReSharper inspection
ai/scripts/Skyline/Build-Skyline.ps1 -RunInspection

# Build entire solution and run unit tests
ai/scripts/Skyline/Build-Skyline.ps1 -RunTests

# Build and run specific test
ai/scripts/Skyline/Build-Skyline.ps1 -RunTests -TestName CodeInspection

# Build specific project only
ai/scripts/Skyline/Build-Skyline.ps1 -Target Skyline
ai/scripts/Skyline/Build-Skyline.ps1 -Target Test
ai/scripts/Skyline/Build-Skyline.ps1 -Target TestFunctional

# Clean build
ai/scripts/Skyline/Build-Skyline.ps1 -Target Clean

# Release build (entire solution)
ai/scripts/Skyline/Build-Skyline.ps1 -Configuration Release
```

### SkylineBatch

```powershell
# Build solution (works from any directory)
ai/scripts/SkylineBatch/Build-SkylineBatch.ps1

# Build and run tests
ai/scripts/SkylineBatch/Build-SkylineBatch.ps1 -RunTests

# Build, inspect, and test
ai/scripts/SkylineBatch/Build-SkylineBatch.ps1 -RunInspection -RunTests

# Release build
ai/scripts/SkylineBatch/Build-SkylineBatch.ps1 -Configuration Release
```

### AutoQC

```powershell
# Build solution (works from any directory)
ai/scripts/AutoQC/Build-AutoQC.ps1

# Build and run tests
ai/scripts/AutoQC/Build-AutoQC.ps1 -RunTests

# Build, inspect, and test
ai/scripts/AutoQC/Build-AutoQC.ps1 -RunInspection -RunTests
```

**Key Features**:
- **Works from any directory** - scripts auto-change to correct project directory
- **Finds MSBuild automatically** using vswhere
- **Fixes line endings** in modified files (CRLF standard)
- **Detects running test processes** - prompts LLM to ask before stopping (exit code 2)
- **Clear success/failure output** with exit codes
- **Default behavior**: Builds entire solution (all projects including tests)

This ensures all compilation errors are detected, matching typical Visual Studio workflow.

> ⚠️ **Tests always run the previously compiled binaries.** Run one of the build commands above after every edit and before invoking any test command.

## MSBuild Path

Use `vswhere` to find MSBuild dynamically:

```powershell
$vsPath = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -requires Microsoft.Component.MSBuild -property installationPath
$msbuild = "$vsPath\MSBuild\Current\Bin\amd64\MSBuild.exe"
```

Or use standard path (Community edition):
```
C:\Program Files\Microsoft Visual Studio\2022\Community\MSBuild\Current\Bin\amd64\MSBuild.exe
```

## How Build Scripts Work

All `Build-*.ps1` scripts follow this pattern:

1. **Auto-locate script directory**: `$scriptRoot = Split-Path -Parent $PSCommandPath`
2. **Change to project directory**: `Set-Location $projectRoot`
3. **Find MSBuild**: Use `vswhere.exe` to locate Visual Studio installation
4. **Fix line endings**: Run `fix-crlf.ps1` on modified files
5. **Build**: Invoke MSBuild with appropriate parameters
6. **Restore location**: Return to original directory in `finally` block

This means **you can call the script from anywhere** without manually changing directories first.

**Exit codes**: `0` = success, non-zero = build failed

## Running Tests

> ⚠️ **Always build first.** Calling `Run-Tests.ps1` without a prior build simply reuses the last binaries.

**Test run directory**: on master, `bin\staging\<Config>\` - `Run-Tests.ps1` stages every test
project's per-project output (`<Project>\bin\x64\<Config>\<tfm>\`) into it before each run. On the
.NET Framework release branches, `bin\x64\<Config>\`.

### Unit Tests (Test.dll - fast, no UI)
```powershell
ai/scripts/Skyline/Run-Tests.ps1 -TestName Test.dll
```

### Unit Tests that need Windows UI code (TestUI.dll, master only - includes CodeInspection)
```powershell
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestUI.dll
```

### Unit Tests with Data (TestData.dll)
```powershell
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestData.dll
```

### Functional Tests (UI tests - slower)
```powershell
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestFunctional.dll
```

### Run Specific Test
```powershell
# Run single [TestMethod] from FastaImporterTest.cs (use the method name, not the file name)
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestFastaImport
```

> ℹ️ **Tip:** If you only know the `.cs` file name, open it and search for `[TestMethod]` to get the method names. Passing the file name (e.g. `FastaImporterTest.cs`) will not work—the script passes method names through to TestRunner.

### Run Tests with Visible UI
```powershell
# Run test with UI on-screen (for visual inspection or PauseTest() breakpoints)
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestFilesTreeForm -ShowUI
```

> ℹ️ **Tip:** Use `-ShowUI` when:
> - Tests contain `PauseTest()` calls (shows a "Continue" button to resume)
> - You need to visually inspect the UI during test execution
> - Debugging layout or visual issues
>
> Without `-ShowUI`, tests run offscreen (hidden) which is faster but invisible.

### Drive a Paused Test over the MCP
```powershell
# The test's Skyline registers with the MCP (~/.skyline-mcp) and screen capture is pre-approved
ai/scripts/Skyline/Run-Tests.ps1 -TestName BuildLibraryCarafeWizardTest -AiConnector
```

`-AiConnector` (TestRunner `aiconnector=on`, implies `-ShowUI`) makes each test's Skyline start
its JSON tool service and write a connection file, as a Skyline configured to connect at startup
does. The Claude Code session then sees the test's Skyline in `skyline_get_instances` (the MCP
accepts a TestRunner-hosted process) and, at each `PauseTest` pause, can capture its forms with
`skyline_get_form_image`, read values with `skyline_get_form_value`, and resume the test by
clicking the pause dialog's Continue with `skyline_click_form_button`. Launch the run detached
(`run_in_background`), since it blocks at every pause until something clicks Continue. Off by
default: the tests of the MCP itself (`McpConnectorTest`) register themselves and keep their
behavior.

### Run Multiple Tests / Languages
```powershell
# Comma-separate test method names and languages.
# Example: run all FastaImporter tests in English, Chinese, and French.
ai/scripts/Skyline/Run-Tests.ps1 `
    -TestName "TestBasicFastaImport,TestFastaImport,WebTestFastaImport" `
    -Language "en,zh-CHS,fr-FR"
```

> ℹ️ **Tip:** Pass `-Language` to exercise multiple UI languages; omit it for the default English run.

### Re-recording tutorial audit logs

A change that alters what a tutorial test does (settings, search engine, result counts)
changes its audit logs in every language. `-RecordAuditLogs` passes `recordauditlogs=on`,
which overwrites `TestTutorial\TutorialAuditLogs\<lang>\<test>.log` instead of comparing:

```powershell
pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -TestName TestA,TestB -Language all -RecordAuditLogs
```

When a test's own expected values change too (`IsRecordMode`), do it in two runs:

1. `IsRecordMode = true`, English only, `-RecordAuditLogs`: records the expected values and the
   English audit log. The test fails on purpose at the end ("Set IsRecordMode to false"), and
   TestRunner does not run a failed test in further languages - so record mode cannot reach them.
2. `IsRecordMode = false`, `-Language all -RecordAuditLogs`: checks the new expected values in
   every language and records the remaining audit logs.

Review the log diffs before committing.

## AI/SkylineTester Integration

Run-Tests.ps1 and SkylineTester share a test list file (`SkylineTester test list.txt`) for bidirectional workflow. This enables seamless handoff between human-driven and LLM-driven test execution.

### Using the Shared Test List

```powershell
# Run tests that developer selected in SkylineTester
ai/scripts/Skyline/Run-Tests.ps1 -UseTestList

# Run tests from SkylineTester list in specific language(s)
ai/scripts/Skyline/Run-Tests.ps1 -UseTestList -Language ja
ai/scripts/Skyline/Run-Tests.ps1 -UseTestList -Language fr,tr

# Update test list and run (developer will see tests pre-checked in SkylineTester)
ai/scripts/Skyline/Run-Tests.ps1 -TestName "TestA,TestB,TestC" -UpdateTestList
```

### Integration Workflows

**Human → LLM Handoff:**
1. Developer selects tests in SkylineTester UI (Tests tab)
2. LLM runs: `Run-Tests.ps1 -UseTestList`
3. Same tests run without re-specifying

**LLM → Human Handoff:**
1. LLM runs: `Run-Tests.ps1 -TestName "TestA,TestB" -UpdateTestList`
2. Developer opens SkylineTester → tests automatically checked
3. Developer can review, modify, or re-run

**Sprint Test Set Management:**
1. Developer curates test set for current work in SkylineTester
2. LLM runs `Run-Tests.ps1 -UseTestList` throughout development
3. Test set persists across SkylineTester restarts and LLM sessions

**Failed Tests Workflow:**
1. Developer runs tests in SkylineTester, some fail
2. Developer clicks "Check Failed Tests" button
3. Developer closes SkylineTester, makes fixes
4. Developer reopens SkylineTester → failed tests still checked (auto-restored)
5. LLM can run same failed tests: `Run-Tests.ps1 -UseTestList`

### Test List File Format

**Location:** `pwiz_tools\Skyline\SkylineTester test list.txt`

```
# SkylineTester test list
# One test name per line
CodeInspection
TestPanoramaDownloadFile
TestProteomeDb
```

Lines starting with `#` are comments. When `-UpdateTestList` is used, the existing file is backed up with a timestamp before being overwritten.

### Running TestRunner.exe Directly (Docker Parallel Testing)

**Setting a machine up for parallel testing is documented on the team wiki, not here**:
"Getting Started for TestRunner parallelmode" at https://skyline.ms/parallelmode.url (the
`parallelmode` page of the `/home/development` container; `mcp__labkey__get_wiki_page` with that
container path reads it). It covers enabling Hyper-V and Containers, installing Docker Desktop in
Windows-containers mode (not WSL 2), and the first TestRunner run, which downloads AlwaysUpRunner,
builds the `chambm/always_up_runner` image and asks for the firewall rule on both network types.
Once that works, `Run-Tests.ps1 -ParallelWorkers N` runs 1 host + N-1 Docker workers.

When `Run-Tests.ps1` is insufficient (e.g. multi-language Docker parallel testing), the developer
may use SkylineTester to configure and run a more complex TestRunner.exe invocation. Claude can
take over the full build-test cycle by reading the TestRunner command-line from `SkylineTester.log`:

1. Read the first few lines of `pwiz_tools/Skyline/SkylineTester.log` for the TestRunner.exe command
2. Extract the command-line arguments (everything after the `.exe` path)
3. Run TestRunner.exe directly with those arguments

**Example from SkylineTester.log:**
```
> "C:\proj\pwiz\pwiz_tools\Skyline\bin\x64\Debug\TestRunner.exe" status=on results="C:\proj\pwiz\pwiz_tools\Skyline\SkylineTester Results" offscreen=True loop=1 runsmallmoleculeversions=on language=en-US,zh-CHS perftests=on parallelmode=server workercount=8 test="@C:\proj\pwiz\pwiz_tools\Skyline\SkylineTester test list.txt"
```

**Key parameters:**
- `parallelmode=server` - host runs en-US, Docker containers run other languages
- `language=en-US,zh-CHS` - test in multiple languages
- `test="@...test list.txt"` - reads test names from the shared test list file

This enables a fully automated debug loop: edit code, build, run the exact same multi-language
Docker test that the developer was using, read the results - all without the developer needing
to manually re-run SkylineTester or copy command-line arguments.

**Important:** Close SkylineTester before running TestRunner.exe directly to avoid port conflicts
on the worker communication port (default 9810).

## Code Coverage Analysis

Skyline uses JetBrains dotCover for code coverage tool integrated with ReSharper, to measure test coverage.

### Running Tests with Coverage

```powershell
# Run tests with code coverage enabled
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestFilesTreeForm -Coverage

# Coverage output defaults to: ai\.tmp\coverage-{timestamp}.json
# Custom output path:
ai/scripts/Skyline/Run-Tests.ps1 -TestName TestFilesTreeForm -Coverage -CoverageOutputPath ".\coverage.json"
```

**Coverage Output**:
- Coverage snapshot (`.dcvr`) is created in the test output directory (`bin\x64\Debug\`)
- JSON report is exported to `ai\.tmp\coverage-{timestamp}.json` by default
- JSON can be analyzed programmatically or opened in Visual Studio (ReSharper > Unit Tests > Coverage)

### dotCover Installation

**Setup**: See `ai/docs/developer-setup-guide.md` for installation instructions.

The `Run-Tests.ps1` script automatically searches for `dotCover.exe` in these locations:

1. **Libraries directory** (recommended):
   ```
   libraries\jetbrains.dotcover.commandlinetools\{version}\tools\dotCover.exe
   ```

2. **.NET global tools** (if installed via `dotnet tool install --global JetBrains.dotCover.CommandLineTools`):
   ```
   %USERPROFILE%\.dotnet\tools\dotCover.exe
   ```

3. **Other common locations**: Downloads folder, user tools directory, etc.

**Note**: dotCover 2025.3.0.2 has a known bug with JSON export. If JSON export fails, use version 2025.1.7 or earlier.

### Analyzing Coverage Results - File-Based Workflow (Recommended)

For accurate coverage measurement of new code, use the **file-based workflow** which measures coverage for all types in new .cs files, avoiding false matches with pre-existing types.

#### Step 1: Create Coverage File List

Create a `TODO-{branch-name}-coverage.txt` file in `ai/todos/active/` listing all .cs files added by your branch:

```bash
# Get list of new .cs files added by this branch
git diff --name-only --diff-filter=A $(git merge-base HEAD origin/master)..HEAD | grep '\.cs$' | sort
```

Create the file with this structure (use relative paths from repo root):

```
# Coverage File List for {Feature Name} (Branch: {branch-name})
#
# Total files added by branch: 35
# Included in coverage: 27 production files
# Excluded: 4 test files, 2 auto-generated resources, 1 designer file, 1 dev tool

# ============================================================================
# PRODUCTION CODE - INCLUDED IN COVERAGE (uncommented file paths)
# ============================================================================

# Core feature components
pwiz_tools/Skyline/Controls/MyFeature/MyFeatureTree.cs
pwiz_tools/Skyline/Controls/MyFeature/MyFeatureNode.cs

# Services
pwiz_tools/Skyline/Services/MyFeatureService.cs

# Model layer
pwiz_tools/Skyline/Model/MyFeatureModel.cs

# ============================================================================
# EXCLUDED FROM COVERAGE (commented out)
# ============================================================================

# Auto-generated designer files
# pwiz_tools/Skyline/Controls/MyFeature/MyFeatureForm.Designer.cs

# Auto-generated resource files
# pwiz_tools/Skyline/Properties/MyFeatureResources.Designer.cs

# Test files
# pwiz_tools/Skyline/TestFunctional/MyFeatureTest.cs

# Developer tools (not part of runtime)
# pwiz_tools/Skyline/Executables/DevTools/MyTool/Program.cs
```

**What to exclude** (comment out with `#`):
- Test files (`Test*.cs`, `*Test.cs`)
- Auto-generated designer files (`*.Designer.cs`)
- Auto-generated resource files (`*Resources.Designer.cs`)
- Developer tools not part of the Skyline runtime

#### Step 2: Run Tests with Coverage

```powershell
# Run your feature-specific tests with coverage enabled
ai/scripts/Skyline/Run-Tests.ps1 -UseTestList -Coverage

# Or run specific tests
ai/scripts/Skyline/Run-Tests.ps1 -TestName "TestMyFeature,TestMyFeatureModel" -Coverage
```

Coverage files are saved to `ai\.tmp\`:
- JSON: `coverage-{timestamp}.json`
- Snapshot: `coverage-{timestamp}.dcvr`

#### Step 3: Analyze Coverage

```powershell
# Analyze using your coverage file list
pwsh -File ai/scripts/Skyline/scripts/Analyze-Coverage.ps1 `
  -CoverageJsonPath "ai/.tmp/coverage-{timestamp}.json" `
  -PatternsFile "ai/todos/active/TODO-{branch-name}-coverage.txt" `
  -ReportTitle "MY FEATURE CODE COVERAGE"
```

**How it works**:
1. `Extract-TypeNames.ps1` reads uncommented .cs file paths from your coverage list
2. Parses each .cs file to extract fully-qualified type names (e.g., `pwiz.Skyline.Model.Files.Replicate`)
3. `Analyze-Coverage.ps1` uses exact type name matching (not wildcards) for precision
4. Reports coverage for exactly the types in your new files

**Output example**:
```
Found 27 .cs files in coverage file
Extracted 38 fully-qualified type names
...
Overall Coverage: 2030 / 2736 statements
Coverage Percentage: 74.2 pct
```

#### Step 4: Review and Improve

The analysis report shows:
- **Overall coverage percentage** for all new types
- **Coverage by type** with breakdown by layer (Model, Service, UI)
- **Low coverage warnings** (types < 50%)
- **Types with 100% coverage** (excellent test coverage)

**Visual Studio Integration** for detailed line-by-line analysis:
1. Open Visual Studio 2022
2. ReSharper > Unit Tests > Coverage > Import from Snapshot
3. Load `ai\.tmp\coverage-{timestamp}.dcvr`
4. View coverage highlights in source code

#### Alternative: Pattern-Based Analysis (Legacy)

For backward compatibility, you can still use type name patterns:

```powershell
pwsh -File ai/scripts/Skyline/scripts/Analyze-Coverage.ps1 `
  -CoverageJsonPath "ai/.tmp/coverage-{timestamp}.json" `
  -Patterns "MyFeature","MyFeatureModel","MyFeatureService" `
  -ReportTitle "CUSTOM COVERAGE"
```

**Warning**: Pattern matching can produce false positives by matching pre-existing types with similar names.

### Coverage Best Practices

- **Aim for ≥80% coverage** on new production code (higher for critical paths)
- **Measure accurately** using file-based workflow to avoid false matches
- **Review by layer**: Model (aim for 90-100%), Service (80-100%), UI (60-80%)
- **Focus on production code** - exclude tests, auto-generated files, dev tools
- **Use `.dcvr` files in Visual Studio** for line-by-line coverage inspection
- **Document your coverage file list** in your TODO as a sprint artifact
- **Don't obsess over 100%** - some defensive code paths may be impractical to test

### Coverage Workflow Example

Complete workflow for a new feature branch:

```powershell
# 1. Create coverage file list (one-time setup)
git diff --name-only --diff-filter=A $(git merge-base HEAD origin/master)..HEAD | grep '\.cs$' > temp-files.txt
# Edit temp-files.txt → ai/todos/active/TODO-myfeature-coverage.txt
# Comment out test files and auto-generated files

# 2. Run tests with coverage
ai/scripts/Skyline/Run-Tests.ps1 -UseTestList -Coverage

# 3. Analyze coverage
pwsh -File ai/scripts/Skyline/scripts/Analyze-Coverage.ps1 `
  -CoverageJsonPath "ai/.tmp/coverage-20251207-224957.json" `
  -PatternsFile "ai/todos/active/TODO-myfeature-coverage.txt" `
  -ReportTitle "MY FEATURE CODE COVERAGE"

# 4. If coverage < 80%, add more tests and repeat steps 2-3

# 5. Load .dcvr in Visual Studio to identify uncovered lines
# ReSharper > Unit Tests > Coverage > Import from Snapshot
# Load: ai/.tmp/coverage-20251207-224957.dcvr
```

## ReSharper Code Inspection

**Using ReSharper Command Line Tools (if installed)**:

```powershell
$jetbrainsHome = $env:LOCALAPPDATA\JetBrains
$inspectCode = "$jetbrainsHome\commandline\inspectcode.exe"  # or specific version like commandline9.0

& $inspectCode Skyline.sln `
    /profile=Skyline.sln.DotSettings `
    /output=InspectCodeOutput.xml `
    /no-swea `
    /no-buildin-settings `
    /properties=Configuration=Debug
```

**Alternative - Use Visual Studio Code Analysis**:
```powershell
& $msbuild Skyline.sln /t:Rebuild /p:Configuration=Debug /p:Platform=x64 /p:RunCodeAnalysis=true /verbosity:minimal
```

## Common Workflows

### Workflow: Code Change → Build → Test
```powershell
# 1. Build (exits non-zero on failure)
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -SourceRoot <checkout>

# 2. Run the relevant tests (exits non-zero on failure)
pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -SourceRoot <checkout> -TestName <TestMethod>
```

### Workflow: Build → Inspect → Test
```powershell
# 1. Build, then the CodeInspection test
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -SourceRoot <checkout> -RunTests -TestName CodeInspection

# 2. ReSharper: tcinspect.ps1 for the CI verdict (see "For a CI-equivalent inspection verdict" above),
#    or Build-Skyline.ps1 -QuickInspection while iterating

# 3. The tests for the area you changed
pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -SourceRoot <checkout> -TestName <TestMethod>
```

### Workflow: Interactive MCP Testing with a Running Skyline Instance

When developing MCP server features or testing report definitions interactively,
you can launch Skyline with a document and interact with it through the MCP tools.
This requires the developer to have run `SkylineMcpConnector` and checked
"Configure Skyline to connect at startup".

**Launch command** (use `--opendoc` to bypass the StartPage):
```bash
"C:/proj/pwiz/pwiz_tools/Skyline/bin/x64/Debug/Skyline-daily.exe" --opendoc "path/to/document.sky"
```

Run in the background so the Claude session remains responsive:
```bash
# Launch Skyline in the background
Bash(run_in_background=true):
  "C:/proj/pwiz/pwiz_tools/Skyline/bin/x64/Debug/Skyline-daily.exe" --opendoc "path/to/document.sky"
```

Wait a few seconds for Skyline to finish loading, then use MCP tools
(`skyline_set_logging`, `skyline_add_report`, `skyline_get_settings_list_item`, etc.)
to interact with the running instance.

**Stop Skyline** when done testing or before rebuilding:
```bash
taskkill //IM Skyline-daily.exe //F
```

**Full edit-build-test cycle**:

```
1. Edit code
2. Stop Skyline (if running)     <-- MUST stop before building
3. Build
4. [Optional] Run automated tests
5. Launch Skyline with --opendoc
6. Test interactively via MCP tools
7. If fixes needed, go to step 1
```

**Critical**: Always stop Skyline **before** building. The running process holds
file locks on the DLLs and EXEs that MSBuild needs to overwrite. If you forget,
the build will fail with file-in-use errors. The correct sequence is:
stop -> build -> launch, never build -> stop -> launch.

**Useful MCP tools for interactive testing**:
- `skyline_set_logging` - Enable diagnostic logs to see resolution details
- `skyline_add_report` - Add a report definition from JSON
- `skyline_get_settings_list_item` - Inspect saved report XML definitions
- `skyline_get_report_from_definition` - Test a report without saving it

### Workflow: Adding a new shared project / DLL (installer)

**On master (.NET 10): nothing to do.** The installer is Inno Setup
(`pwiz_tools/Skyline/Executables/Installer/build.ps1` + `Setup.iss`). It stages the whole
Skyline build output and packages it recursively, so a new DLL and its satellite
assemblies ship automatically. The WiX manifests below were deleted from master in #5114.

**On the .NET Framework 4.7.2 release branches only** (`Skyline/skyline_26_1`,
`Skyline/skyline_26_1_1`), which still build the WiX `.msi`: when you add a new assembly
that Skyline ships (e.g. a new `pwiz_tools/Shared/*` project referenced by Skyline.csproj),
you must also list its outputs in **both** installer manifests, or the application will
build and pass local tests but fail to load the assembly at runtime once installed:

- `pwiz_tools/Skyline/Executables/Installer/FileList64-template.txt`
- `pwiz_tools/Skyline/Executables/Installer/Product-template.wxs`

Add the `.dll` and `.pdb` (mirror an existing peer such as `pwiz.CommonUtil`). Add
`{lang}\{name}.resources.dll` entries **only** if the project has localized `.resx`
satellite assemblies; a pure-BCL project with no `.resx` needs none. Only Skyline-side
DLLs go in the templates - ProteoWizard (C++) build outputs are auto-included by
`SetupDeployProject.cs`, which warns if one is wrongly added to a template.

**Why this matters / how it's caught**: a missing entry does NOT fail the normal build
or `Run-Tests.ps1` (those run from the build output, where ProjectReference already
copied the DLL). It surfaces in the TeamCity **"Skyline admin installer test"**, which
runs against the *installed* build: the missing DLL produces a runtime load failure
(e.g. a `TypeInitializationException` whose inner exception is
`Could not load file or assembly '<name>'`). So even if this doc is missed, CI flags it
before merge - but updating the manifests in the same PR avoids the round-trip.

## Output Interpretation

### Build Output (verbosity:minimal)

**Success**:
```
Build succeeded.
    0 Warning(s)
    0 Error(s)
```

**Errors**:
```
Program.cs(42,15): error CS0103: The name 'foo' does not exist in the current context
Build FAILED.
```

**Warnings**:
```
Program.cs(42,15): warning CS0168: The variable 'x' is declared but never used
Build succeeded.
    1 Warning(s)
```

### Test Output

**Success**:
```
100% tests passed, 0 tests failed out of 42
```

**Failures**:
```
The following tests FAILED:
  1 - MyTest (Failed)
Errors while running CTest
33% tests passed, 2 tests failed out of 3
```

### Handling Intermittent Test Failures

**Critical Rule**: Never commit, push, or merge code without proving tests can pass reliably.

When a test failure is believed to be intermittent or pre-existing:

1. **Re-run the specific failing test** to verify it's truly intermittent:
   ```powershell
   .\ai/scripts/Skyline/Run-Tests.ps1 -TestName FailingTestName
   ```

2. **If the test fails consistently**, it is NOT intermittent—your changes may have made it repeatable, or the "known issue" memory is incorrect.

3. **If the test passes on re-run**, document the intermittent behavior (frequency, suspected cause) and consider:
   - Filing an issue to fix the flakiness
   - Adding retry logic or better test isolation
   - Running multiple iterations to establish failure rate

4. **Document pre-existing failures** in the PR description or commit message if proceeding with known failing tests, but only after confirming they fail on `master` branch as well.

**Rationale**: "I thought it was intermittent" or "I remember it failing before" is not sufficient due diligence. Test failures must be reproducible and understood before being dismissed.

## Configuration Options

### Configuration
- `Debug` - Iterative development (faster compile, easier debugging)
- `Release` - Production builds (optimized, slower compile)

### Platform
- `x64` - 64-bit (standard for Skyline)
- `x86` - 32-bit (legacy)

### Verbosity Levels
- `quiet` - Minimal output
- `minimal` - **Recommended** - Errors and warnings only
- `normal` - Standard output
- `detailed` - Verbose output
- `diagnostic` - Maximum detail

## Troubleshooting

### "The term 'ai/scripts/.../Build-*.ps1' is not recognized" or "cannot open file"

**Symptom**: Build script fails with PowerShell errors about not recognizing the command or file not found.

**Root cause**: You're calling the script with an incorrect path or execution policy issue.

**Solution**: Use the **full relative path from repo root**:
```powershell
# ✅ CORRECT - Works from any directory
ai/scripts/Skyline/Build-Skyline.ps1
ai/scripts/SkylineBatch/Build-SkylineBatch.ps1
ai/scripts/AutoQC/Build-AutoQC.ps1

# ❌ WRONG - These patterns will fail
./ai/Build-Skyline.ps1                    # Wrong directory
c:\path\to\...\Build-Skyline.ps1         # Absolute paths fail
& "path\to\script"                        # Call operator fails with RemoteSigned policy
```

**Note**: The scripts automatically change to the correct project directory, so you don't need to `Set-Location` first.

### "MSBuild not found"
Only the .NET Framework release branches build with Visual Studio's MSBuild; the scripts locate it
with `vswhere.exe`. On master the scripts use `dotnet` and need the .NET 10 SDK instead.

### "Cannot find TestRunner.exe"
On master it is in the staging directory, `bin\staging\<Config>\TestRunner.exe`, which
`Run-Tests.ps1` fills before each run. On the .NET Framework release branches it is
`bin\x64\<Config>\TestRunner.exe`.

### Build succeeds but warnings remain
Skyline requires zero warnings - fix all warnings before committing

### Tests fail with "File not found"
Ensure you're running TestRunner.exe from the test run directory (see "Running Tests" above)

### Admin-installer test fails with "Could not load file or assembly" (TypeInitializationException)
On a 4.7.2 release branch: a new shared DLL is missing from the WiX installer manifests,
so it is not packaged and cannot load at runtime in the installed build. Add it to both
`Executables/Installer/FileList64-template.txt` and `Product-template.wxs` - see
"Workflow: Adding a new shared project / DLL" above. On master those files no longer
exist and the Inno Setup installer packages the whole build output, so a missing
assembly there has a different cause (look at what `build.ps1` skips when staging).

### Build blocked by running processes (Exit code 2)

**Symptom**: Build script exits with code 2 and displays `[LLM-AGENT-ACTION-REQUIRED]` message.

**Root cause**: SkylineTester, TestRunner, or Skyline processes are running and may have filesystem locks on DLLs/EXEs that MSBuild needs to overwrite.

**What the script does**: The build script automatically detects running test processes before attempting the build. It does NOT automatically stop them - it outputs guidance for the LLM agent to ask the developer for permission first.

**For LLM agents**: When you see `[LLM-AGENT-ACTION-REQUIRED]`, you MUST ask the developer before stopping processes:
- Ask: "May I stop [process names] to proceed with the build?"
- Wait for explicit approval
- Only then run the stop command shown in the script output

**For developers**: If you're actively testing and don't want processes stopped, either:
1. Stop them yourself when ready, then re-run the build
2. Tell the LLM to wait while you finish testing

**To stop processes manually** (after approval):
```powershell
Get-Process -Name 'SkylineTester','TestRunner','Skyline*' -ErrorAction SilentlyContinue | Stop-Process -Force
```

**WARNING: MCP server sessions** - The `Skyline*` glob above also matches `SkylineMcpServer.exe`. If a Claude Code session is connected to Skyline via the MCP server, killing `SkylineMcpServer.exe` will break that connection. When working with MCP, prefer killing only the specific Skyline instance (e.g., by process ID from `skyline_get_process_id`) or use `'Skyline-daily'` instead of `'Skyline*'` to avoid killing `SkylineMcpServer.exe`.

**Note**: During an established dev-build-test loop (like debugging with SkylineTester --autorun), the developer may grant blanket permission to stop test processes as needed. See [skylinetester-debugging-guide.md](skylinetester-debugging-guide.md) for automated debugging workflows.

## Pre-Commit Validation (Recommended)

**Before committing LLM-generated code**, it's recommended to run:

```powershell
ai/scripts/Skyline/Build-Skyline.ps1 -RunInspection -RunTests -TestName CodeInspection
```

This validates:
- ✅ Code compiles (MSBuild)
- ✅ No ReSharper warnings (inspectcode)
- ✅ CodeInspection test passes

**Exit code 0 = Safe to commit. Non-zero = Fix issues first.**

**Why recommended**: LLMs frequently create code that compiles but triggers ReSharper warnings or fails CodeInspection test, which can cause TeamCity failures.

**See**: [../scripts/Skyline/PRE-COMMIT.md](../scripts/Skyline/PRE-COMMIT.md) for complete pre-commit workflow documentation.

## See Also

- **[../scripts/Skyline/PRE-COMMIT.md](../scripts/Skyline/PRE-COMMIT.md)** - Recommended pre-commit validation workflow
- [../WORKFLOW.md](../WORKFLOW.md) - Git workflows and TODO system
- [../TESTING.md](../TESTING.md) - Testing guidelines and patterns
- [../CRITICAL-RULES.md](../CRITICAL-RULES.md) - Critical constraints


<#
.SYNOPSIS
    Run Skyline tests with TestRunner.exe - for LLM-assisted IDE use

.DESCRIPTION
    Wrapper for TestRunner.exe that supports natural language-style commands:
    - "Run CodeInspection test in English"
    - "Run current SkylineTester tests in all languages"
    - "Run TestPanoramaDownloadFile in Japanese"

.PARAMETER TestName
    Name of specific test to run, or:
    - "Test.dll" / "TestData.dll" / "TestFunctional.dll" - Run all tests in DLL
    - "@filepath" - Load test names from file (e.g., "@SkylineTester test list.txt")
    - "TestA,TestB" - Several tests, comma-separated. The log is named after this text, so past a
      handful of names its path exceeds 260 characters and TestRunner dies before any test runs;
      put a longer list in a file (one name per line) and pass "@filepath" instead
    Note: Not required when using -UseTestList

.PARAMETER UseTestList
    Read tests from "SkylineTester test list.txt" file.
    Enables bidirectional sync with SkylineTester UI.

.PARAMETER UpdateTestList
    Write specified tests to "SkylineTester test list.txt" before running.
    Use with -TestName to update the shared test list for SkylineTester.

.PARAMETER Language
    Language(s) to run tests in:
    - "en" or "en-US" - English only (default)
    - "ja" or "ja-JP" - Japanese only
    - "zh" or "zh-CHS" - Chinese Simplified only
    - "fr" or "fr-FR" - French only
    - "tr" or "tr-TR" - Turkish only
    - "all" - All supported languages
    - "en,ja" - Multiple languages (comma-separated)

.PARAMETER Configuration
    Debug or Release (default: Debug)

.PARAMETER RecordAuditLogs
    Replace or create the tutorial audit logs (TestTutorial\TutorialAuditLogs\<lang>\<test>.log)
    with what each tutorial test records, instead of comparing against them. Combine with
    -Language all to re-record every language. A test in IsRecordMode fails on purpose and
    is then not run in further languages, so record its expected values in English first;
    see "Re-recording tutorial audit logs" in ai/docs/build-and-test-guide.md.

.PARAMETER AiConnector
    Register each test's Skyline with the MCP (aiconnector=on): the in-process JSON tool service
    starts and writes its connection file to ~/.skyline-mcp, as a Skyline configured to connect at
    startup does, and screen capture is pre-approved for the process. A Claude Code session then
    sees the test's Skyline in skyline_get_instances and, at each PauseTest pause, can capture its
    forms, read their values and click the pause dialog's Continue. Implies -ShowUI. Off by
    default, so the tests of the MCP itself keep their own registration.

.PARAMETER NoVendorReaders
    Run with vendor readers disabled (vendors=off), so tests take the same mzML/mzXML
    path they take in pass 0. Combine with -Loop and -Language fr to soak a pass-0-only
    failure: pass 0 never loops, so a test that fails there once per nightly has no other
    way to be run warm, hundreds of times, in one process.

.EXAMPLE
    .\Run-Tests.ps1 -TestName CodeInspection
    Run CodeInspection test in English (default)

.EXAMPLE
    .\Run-Tests.ps1 -TestName CodeInspection -Language all
    Run CodeInspection test in all 5 languages (en, ja, zh, fr, tr)

.EXAMPLE
    .\Run-Tests.ps1 -TestName TestPanoramaDownloadFile -Language ja
    Run TestPanoramaDownloadFile in Japanese only (offscreen - UI hidden)

.EXAMPLE
    .\Run-Tests.ps1 -TestName TestPanoramaDownloadFile -Language ja -ShowUI
    Run TestPanoramaDownloadFile in Japanese with visible UI (verify Japanese characters)

.EXAMPLE
    .\Run-Tests.ps1 -TestName "@SkylineTester test list.txt" -Language en,ja
    Run tests listed in SkylineTester test list.txt in English and Japanese

.EXAMPLE
    .\Run-Tests.ps1 -TestName Test.dll
    Run all tests in Test.dll (fast unit tests) in English

.EXAMPLE
    .\Run-Tests.ps1 -TestName ThermoCancelImportTest -Language fr -NoVendorReaders -Loop 500 -Configuration Release
    Soak a pass-0 failure: 500 warm iterations under pass-0 conditions (French, no vendor readers)

.EXAMPLE
    .\Run-Tests.ps1 -UseTestList
    Run tests from "SkylineTester test list.txt" (bidirectional sync with SkylineTester)

.EXAMPLE
    .\Run-Tests.ps1 -TestName "TestA,TestB,TestC" -UpdateTestList
    Update "SkylineTester test list.txt" with specified tests, then run them

.NOTES
    Author: LLM-assisted development
    Requires: TestRunner.exe built (run Build-Skyline.ps1 first if needed)
    Working directory: pwiz_tools\Skyline
#>

param(
    [Parameter(Mandatory=$false)]
    [string]$TestName,

    [Parameter(Mandatory=$false)]
    [switch]$UseTestList = $false,  # Read tests from "SkylineTester test list.txt"

    [Parameter(Mandatory=$false)]
    [switch]$UpdateTestList = $false,  # Write tests to "SkylineTester test list.txt"

    [Parameter(Mandatory=$false)]
    [string]$Language = "en",

    [Parameter(Mandatory=$false)]
    [ValidateSet("Debug", "Release")]
    [string]$Configuration = "Debug",

    [Parameter(Mandatory=$false)]
    [switch]$ShowUI = $false,  # Run on-screen (offscreen=off) to see the UI

    [Parameter(Mandatory=$false)]
    [switch]$TakeScreenshots = $false,  # Auto-capture tutorial screenshots (pause=-3, implies -ShowUI)

    [Parameter(Mandatory=$false)]
    [switch]$PauseForScreenshots = $false,  # pause=-1: stop at every PauseForScreenShot with the Pause and Continue form, leaving
                                            # Skyline live to interact with until Continue is clicked. For a live review of a
                                            # tutorial test's UI. Implies -ShowUI. Launch it detached (run_in_background).

    [Parameter(Mandatory=$false)]
    [int]$StartingShot = 0,  # startingshot=N: with -PauseForScreenshots or -TakeScreenshots, run without stopping until
                             # screenshot N (0 or 1 = from the first)

    [Parameter(Mandatory=$false)]
    [switch]$DpiAware = $false,  # dpiaware=on: run system-DPI-aware like shipping Skyline, so screenshots at 125%+ display
                                 # scale render crisp instead of bitmap-stretched. TestRunner defaults to DPI-unaware (96-DPI
                                 # test geometry). Needs a TestRunner that knows the option (PR #4602 onward).

    [Parameter(Mandatory=$false)]
    [switch]$AiConnector = $false,  # aiconnector=on: register each test's Skyline with the MCP (~/.skyline-mcp)
                                    # and pre-approve screen capture, so a Claude Code session can drive
                                    # the test at its PauseTest pauses (capture forms, click Continue).
                                    # Implies -ShowUI, since a test pauses only on screen.

    [Parameter(Mandatory=$false)]
    [switch]$EnableInternet = $false,

    [Parameter(Mandatory=$false)]
    [switch]$NoVendorReaders = $false,  # vendors=off: read data through the pwiz mzML/mzXML path
                                        # instead of vendor readers, as pass 0 does. Pass 0 itself
                                        # runs each test exactly once, so this is how a pass-0
                                        # condition gets looped (-Loop N) to measure a failure rate.

    [Parameter(Mandatory=$false)]
    [switch]$RecordAuditLogs = $false,  # recordauditlogs=on: replace or create the tutorial audit logs
                                        # (TestTutorial\TutorialAuditLogs\<lang>) with what each test records,
                                        # as SkylineTester's "Record audit logs" box does

    [Parameter(Mandatory=$false)]
    [switch]$TeamCityCleanup = $false,  # Use TeamCity-style cleanup (DesiredCleanupLevel=all) for local testing/debugging

    [Parameter(Mandatory=$false)]
    [int]$Loop = 0,  # Number of iterations: 0 (default) and 1 both run once, 20 runs 20 times.
                     # There is no "run forever" here - to soak, pass a count large enough to
                     # outlast the run and stop it when done.

    [Parameter(Mandatory=$false)]
    [switch]$Quality = $false,  # SkylineTester's Quality tab: passes 0, 1 and 2, with the pass-1 leak check.
                                # A test that pass 1 reports as LEAKED then runs FOREVER outside TeamCity
                                # (TestRunner's leak hanger, for attaching dotMemory) - watch for the
                                # "!!! ... LEAKED" line and stop the process; it will not exit on its own.

    [Parameter(Mandatory=$false)]
    [switch]$PerfFirst = $false,  # The nightly perf run's order (perffirst=on): TestPerf tests first in one
                                  # language, then the other tests in each language, then TestPerf in each
                                  # further language, one per loop. Needs a TestPerf test in the list and -Loop
                                  # above 1 to show more than the first perf language.

    [Parameter(Mandatory=$false)]
    [switch]$ReportHandles = $false,  # Enable handle count diagnostics

    [Parameter(Mandatory=$false)]
    [switch]$SortHandlesByCount = $false,  # Sort handle types by count (descending) - leaking types rise to top

    [Parameter(Mandatory=$false)]
    [switch]$ReportHeaps = $false,  # Enable heap count diagnostics (only useful when handles aren't leaking)

    [Parameter(Mandatory=$false)]
    [switch]$AllowConcurrent = $false,  # Run even though another test process is active. Only for runs
                                        # whose memory numbers do not matter - two test processes
                                        # contend and corrupt each other's measurements.

    [Parameter(Mandatory=$false)]
    [ValidateSet("", "deltas", "slopes")]
    [string]$LeakEstimator = "",  # How pass 1 reduces per-iteration memory samples to a leak number.
                                  # "deltas" is TestRunner's long-standing trailing-window mean,
                                  # minimized over windows - a two-point estimate that biases low.
                                  # "slopes" drops a warm-up and fits a least-squares line, reporting
                                  # only when the line is also straight (see -LeakRSquared).
                                  # Empty leaves TestRunner's own default (deltas).

    [Parameter(Mandatory=$false)]
    [int]$LeakIterations = 0,  # Max pass-1 iterations per test (0 = TestRunner's default of 24)

    [Parameter(Mandatory=$false)]
    [int]$LeakWarmup = -1,  # Iterations dropped before fitting, for -LeakEstimator slopes (-1 = default 5)

    [Parameter(Mandatory=$false)]
    [int]$LeakMinIterations = -1,  # Iterations before a clean reading may end a test early (-1 = default 20)

    [Parameter(Mandatory=$false)]
    [double]$LeakRSquared = -1,  # Linearity a rising axis must show to be reported (-1 = default 0.9)

    [Parameter(Mandatory=$false)]
    [string]$LeakSamples = "",  # leaksamples=<csv>: write every pass-1 memory and handle sample in bytes, and
                                # run every leak check its full iteration count so no series stops at
                                # the current thresholds. For choosing thresholds offline.

    [Parameter(Mandatory=$false)]
    [switch]$Coverage = $false,  # Run with dotCover code coverage and export to JSON

    [Parameter(Mandatory=$false)]
    [string]$CoverageOutputPath = "",  # Path for coverage JSON output (default: ai\.tmp\coverage-{timestamp}.json)

    [Parameter(Mandatory=$false)]
    [switch]$MemoryProfile = $false,  # Run under dotMemory CLI profiler

    [Parameter(Mandatory=$false)]
    [string]$MemoryProfileOutputPath = "",  # Path for .dmw workspace output (default: ai\.tmp\memory-{timestamp}.dmw)

    [Parameter(Mandatory=$false)]
    [int]$MemoryProfileWarmup = 5,  # Warmup iterations before first snapshot

    [Parameter(Mandatory=$false)]
    [int]$MemoryProfileWaitRuns = 10,  # Iterations between first and second snapshot (0 = single snapshot only)

    [Parameter(Mandatory=$false)]
    [switch]$MemoryProfileCollectAllocations = $false,  # Collect allocation stack traces

    [Parameter(Mandatory=$false)]
    [switch]$PerformanceProfile = $false,  # Run under dotTrace CLI profiler

    [Parameter(Mandatory=$false)]
    [string]$PerformanceProfileOutputPath = "",  # Path for .dtp snapshot output (default: ai\.tmp\perf-{timestamp}.dtp)

    [Parameter(Mandatory=$false)]
    [ValidateSet("Sampling", "Tracing", "Timeline")]
    [string]$PerformanceProfileType = "Sampling",  # Profiling type (Sampling is fastest, Tracing most accurate)

    [Parameter(Mandatory=$false)]
    [int]$ParallelWorkers = 0,  # Number of parallel Docker workers (0 = off, e.g. 4 = 1 host + 3 Docker)

    [Parameter(Mandatory=$false)]
    [switch]$KeepWorkerLogs = $false,  # Persist individual logs from each Docker worker

    [Parameter(Mandatory=$false)]
    [string]$SourceRoot = $null,  # Path to pwiz root (auto-detected if not specified)

    [Parameter(Mandatory=$false)]
    [switch]$Summary = $false,  # Show only errors and final result (suppresses verbose test output)

    [Parameter(Mandatory=$false)]
    [string]$Pass = "",  # Which passes to run, e.g. "1" or "0,1,2" (default: TestRunner's own default, pass 2 only)

    [Parameter(Mandatory=$false)]
    [ValidateSet("Auto", "Net472", "Net8")]
    [string]$Framework = "Auto",  # Which build output to test. Auto detects it from Skyline.csproj.

    [Parameter(Mandatory=$false)]
    [string[]]$EnvironmentVariables = @()  # NAME=VALUE pairs set for TestRunner, for tests that read a switch
                                           # from the environment, e.g. "SKYLINE_TEST_OSPREY_TORCH_RUNTIMES=$env:LOCALAPPDATA\Osprey\torch".
                                           # Several pairs go comma-separated in one argument ("A=1,B=2"), since
                                           # pwsh -File passes a list as one string; a comma not followed by NAME= stays in the value.
)

# Script location: ai/scripts/Skyline/
# Target: pwiz_tools/Skyline/
$scriptRoot = Split-Path -Parent $PSCommandPath
$aiRoot = Split-Path -Parent (Split-Path -Parent $scriptRoot)  # ai/

# Auto-detect pwiz root location
if ($SourceRoot) {
    # Resolve to absolute path (relative paths break after Set-Location)
    $pwizRoot = (Resolve-Path $SourceRoot).Path
} else {
    # Try sibling mode first: ai/ and pwiz/ are siblings under common parent
    $siblingPath = Join-Path (Split-Path -Parent $aiRoot) 'pwiz'
    # Then try child mode: ai/ is inside pwiz/
    $childPath = Split-Path -Parent $aiRoot

    if (Test-Path (Join-Path $siblingPath 'pwiz_tools')) {
        $pwizRoot = $siblingPath
    } elseif (Test-Path (Join-Path $childPath 'pwiz_tools')) {
        $pwizRoot = $childPath
    } else {
        Write-Error "Cannot find pwiz_tools. Tried:`n  Sibling mode: $siblingPath`n  Child mode: $childPath`nUse -SourceRoot to specify the pwiz root directory."
        exit 1
    }

    # The default is silent about siblings: a session working in pwiz-work1 that forgets
    # -SourceRoot gets a no-op incremental build of C:\proj\pwiz that succeeds in seconds
    # and looks real. Name the other checkouts so the mistake is visible on the first line.
    $otherCheckouts = Get-ChildItem -Directory (Split-Path -Parent $pwizRoot) -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -ne $pwizRoot -and (Test-Path (Join-Path $_.FullName 'pwiz_tools/Skyline/Skyline.csproj')) } |
        ForEach-Object { $_.Name }
    if ($otherCheckouts) {
        Write-Host "Target checkout: $pwizRoot (default; -SourceRoot not given). Other pwiz checkouts here: $($otherCheckouts -join ', ') - pass -SourceRoot to use one of those." -ForegroundColor Yellow
    }
}
$skylineRoot = Join-Path $pwizRoot 'pwiz_tools/Skyline'
$initialLocation = Get-Location

# ---------------------------------------------------------------------------
# net472 vs net8 output layout.
#
# The legacy build drops everything in bin\x64\<Config>. The net8 port builds
# per-project into bin\<Config>\<tfm> and then STAGES the test binaries
# into one flat bin\staging\<Config> - the single-bin layout the runner and
# the Docker workers assume. That staging is what pwiz_tools/Skyline/Stage-Tests.ps1
# does, and pwiz_tools/Skyline/build.bat calls it before every test pass, so this
# reuses that script rather than reimplementing the layout here.
#
# Auto-detection keys on Skyline.csproj declaring a net8 target framework: true on
# the pwiz-sharp branch, false on master.
# ---------------------------------------------------------------------------
$isNet8 = $false
if ($Framework -eq 'Net8') {
    $isNet8 = $true
} elseif ($Framework -eq 'Auto') {
    $skylineCsproj = Join-Path $skylineRoot 'Skyline.csproj'
    if (Test-Path -LiteralPath $skylineCsproj) {
        # Match any modern (SDK-style) TFM, not a hard-coded net8.0: the tree has already
        # moved net8 -> net10 once and a literal broke this silently (it fell back to net472).
        # net(5-9).0 or net(10+).0, deliberately excluding net4xx.
        if ((Get-Content -LiteralPath $skylineCsproj -Raw) -match '<TargetFrameworks?>[^<]*(net(?:[5-9]|\d{2,})\.0[^;<]*)') {
            $isNet8 = $true
            $detectedTfm = $Matches[1]
        }
    }
}

if ($isNet8) {
    # A placeholder for the banner below only. The staging directory name is NOT fixed - it has
    # been "staging" and "staging-net8" on different branches - so the value that gets USED is the
    # one the stager reports after it runs (see below). This reads the same constant the stager
    # compiles in, purely so the banner is not blank before staging happens.
    $stagingRoot = 'staging'
    $stagerSource = Join-Path $skylineRoot 'TestRunnerLib\TestStager.cs'
    if (Test-Path -LiteralPath $stagerSource) {
        if ((Get-Content -LiteralPath $stagerSource -Raw) -match 'STAGING_ROOT\s*=\s*"([^"]+)"') {
            $stagingRoot = $Matches[1]
        }
    }
    $outputDirRelative = "bin\$stagingRoot\$Configuration"
} else {
    $outputDirRelative = "bin\x64\$Configuration"
}
Write-Host ("Framework: {0} (detected: {1}); test dir: {2}" -f `
    $(if ($isNet8) { if ($detectedTfm) { $detectedTfm } else { "sdk-style" } } else { "net472" }), $Framework, $outputDirRelative) -ForegroundColor Gray

# Ensure UTF-8 output for status symbols regardless of terminal settings
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Language mapping (supports short codes)
$languageMap = @{
    "en" = "en-US"
    "ja" = "ja-JP"
    "zh" = "zh-CHS"
    "fr" = "fr-FR"
    "tr" = "tr-TR"
    "all" = "all"
}

# Expand language shortcuts
$expandedLanguages = $Language.Split(',') | ForEach-Object {
    $lang = $_.Trim()
    if ($languageMap.ContainsKey($lang)) {
        $languageMap[$lang]
    } else {
        $lang  # Already full form like "en-US"
    }
}
$languageParam = $expandedLanguages -join ','

# Test list file path (shared with SkylineTester)
$testListFile = Join-Path $skylineRoot "SkylineTester test list.txt"

# Handle -UseTestList and -UpdateTestList parameters
if ($UseTestList) {
    if ($TestName) {
        Write-Host "⚠️ Warning: -TestName ignored when -UseTestList is specified" -ForegroundColor Yellow
    }

    if (-not (Test-Path $testListFile)) {
        Write-Host "❌ Test list file not found: $testListFile" -ForegroundColor Red
        Write-Host "Create tests in SkylineTester first, or use -TestName parameter" -ForegroundColor Yellow
        exit 1
    }

    # Read tests from file (skip comments and blank lines)
    $testsFromFile = Get-Content $testListFile |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') }

    if ($testsFromFile.Count -eq 0) {
        Write-Host "❌ No tests found in: $testListFile" -ForegroundColor Red
        Write-Host "The file exists but contains no valid test names" -ForegroundColor Yellow
        exit 1
    }

    Write-Host "📋 Using test list from: $testListFile" -ForegroundColor Cyan
    Write-Host "   Found $($testsFromFile.Count) test(s)" -ForegroundColor Gray

    # Use @file syntax for TestRunner
    $TestName = "@$testListFile"
}
elseif ($UpdateTestList) {
    if (-not $TestName) {
        Write-Host "❌ -UpdateTestList requires -TestName parameter" -ForegroundColor Red
        Write-Host "Example: .\Run-Tests.ps1 -TestName 'TestA,TestB' -UpdateTestList" -ForegroundColor Yellow
        exit 1
    }

    # Parse test names (comma-separated)
    $testNames = $TestName.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ }

    # Write new test list
    $header = "# SkylineTester test list"
    $timestamp = "# Updated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') by Run-Tests.ps1"
    $content = @($header, $timestamp, "") + $testNames
    $content | Set-Content $testListFile -Encoding UTF8

    Write-Host "📝 Updated test list: $testListFile" -ForegroundColor Cyan
    Write-Host "   Wrote $($testNames.Count) test(s)" -ForegroundColor Gray
}
elseif (-not $TestName) {
    Write-Host "❌ Either -TestName or -UseTestList is required" -ForegroundColor Red
    Write-Host "Examples:" -ForegroundColor Yellow
    Write-Host "  .\Run-Tests.ps1 -TestName CodeInspection" -ForegroundColor Cyan
    Write-Host "  .\Run-Tests.ps1 -UseTestList" -ForegroundColor Cyan
    exit 1
}

# Refuse to start a second test process while one is already running - ANYWHERE on the machine.
#
# This is deliberately NOT scoped to this checkout, and that is the whole point. Build-Skyline.ps1
# has a similar-looking check that IS scoped to its build directory, because what a build has to
# protect is its own output files from being locked, and a run out of D:\Nightly cannot lock those.
# What a test run has to protect is its MEASUREMENTS, and memory, heap and handle numbers are
# properties of the machine, not of a directory. A nightly on another checkout cannot corrupt these
# binaries but it absolutely corrupts these numbers, in both directions.
#
# Measured 2026-09-10, the day this was added: a leak sweep launched against a running
# SkylineNightly read AaantivirusTestExclusion at 13.9 KB/run heap, R2 = 0.78. Relaunched on a quiet
# machine minutes later, the same test read 8.5 KB/run at R2 = 0.52 - a false signal produced purely
# by the other run. Nothing warned, because the build guard had looked only at this checkout and
# found it idle, and its silence read as "the machine is idle".
#
# So: do not "fix" this to match Build-Skyline.ps1. The scopes differ on purpose.
$otherTestProcesses = @(Get-Process -Name 'TestRunner', 'SkylineTester' -ErrorAction SilentlyContinue)
if ($otherTestProcesses.Count -gt 0) {
    # A run that repeats a test is measuring something; a single functional run is just spending
    # wall-clock. Only the first produces silently wrong data, so only the first is a hard stop.
    $measuresMemory = $Quality -or $MemoryProfile -or ($Loop -gt 1) -or ($Pass -match '1')

    Write-Host ""
    Write-Host "========================================" -ForegroundColor Yellow
    Write-Host "⚠️  Another test process is already running" -ForegroundColor Yellow
    Write-Host "========================================" -ForegroundColor Yellow
    foreach ($proc in $otherTestProcesses) {
        $procPath = try { $proc.MainModule.FileName } catch { '(path unavailable)' }
        Write-Host ("  - {0} (PID {1}), started {2}" -f $proc.Name, $proc.Id, $proc.StartTime) -ForegroundColor Gray
        Write-Host ("    {0}" -f $procPath) -ForegroundColor DarkGray
    }
    Write-Host ""

    if ($measuresMemory) {
        Write-Host "This run measures memory, and two test processes contend and corrupt each" -ForegroundColor Red
        Write-Host "other's numbers. Both this run and the one above would produce bad data." -ForegroundColor Red
        Write-Host ""
        Write-Host "[LLM-AGENT-ACTION-REQUIRED]" -ForegroundColor Cyan
        Write-Host "Ask the developer whether to stop the run above - do NOT kill it unasked." -ForegroundColor Cyan
        Write-Host "Pass -AllowConcurrent only if they say the numbers do not matter." -ForegroundColor Cyan
        Write-Host ""
        if (-not $AllowConcurrent) {
            exit 2  # Same code Build-Skyline.ps1 uses for a process block, not a failure
        }
        Write-Host "-AllowConcurrent given; proceeding with untrustworthy memory numbers." -ForegroundColor Yellow
    }
    else {
        Write-Host "Proceeding: this run does not measure memory, so contention costs time," -ForegroundColor Yellow
        Write-Host "not correctness. Results stay valid; the run will just be slower." -ForegroundColor Yellow
    }
    Write-Host ""
}

# Determine output directory
$outputDir = $outputDirRelative
$testRunner = "$outputDir\TestRunner.exe"

# Handle @file references - convert to absolute path if needed
$testParam = $TestName
if ($TestName -match '^@(.+)$') {
    $testFile = $matches[1]
    # If path is relative, make it absolute from Skyline directory
    if (-not [System.IO.Path]::IsPathRooted($testFile)) {
        $testFile = Join-Path (Get-Location) $testFile
    }
    # Convert to absolute path that TestRunner.exe can find from bin\x64\Debug
    $testParam = "@$testFile"
}

# Determine log file name
$testNameForLog = $TestName -replace '@.*[\\/]', '' -replace '\.dll$', '' -replace '\.txt$', ''
$logFile = "$testNameForLog.log"

# Find dotCover if coverage is requested
$dotCoverExe = $null
if ($Coverage) {
    $pwizRoot = Split-Path -Parent (Split-Path -Parent $skylineRoot)
    
    # Search for dotCover Command Line Tools (separate download from JetBrains)
    # Expected location: libraries\jetbrains.dotcover.commandlinetools\{version}\tools\dotCover.exe
    $searchLocations = @()
    
    # Check in libraries directory (most common location for command-line tools)
    if ($pwizRoot) {
        $libPath = Join-Path $pwizRoot "libraries"
        if (Test-Path $libPath) {
            # Look for any version of dotcover commandlinetools
            $dotCoverDirs = Get-ChildItem -Path $libPath -Directory -Filter "*dotcover*commandlinetools*" -ErrorAction SilentlyContinue
            foreach ($dir in $dotCoverDirs) {
                $exePath = Get-ChildItem -Path $dir.FullName -Recurse -Filter "dotCover.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($exePath) {
                    $dotCoverExe = $exePath.FullName
                    break
                }
            }
        }
        
        # Also check the specific path that TestRunner uses
        if (-not $dotCoverExe) {
            $specificPath = Join-Path $pwizRoot "libraries\jetbrains.dotcover.commandlinetools\2023.3.3\tools\dotCover.exe"
            if (Test-Path $specificPath) {
                $dotCoverExe = $specificPath
            }
        }
    }
    
    # Check .NET global tools location (if installed via: dotnet tool install --global JetBrains.dotCover.CommandLineTools)
    if (-not $dotCoverExe) {
        $dotnetToolsPath = Join-Path $env:USERPROFILE ".dotnet\tools\dotCover.exe"
        if (Test-Path $dotnetToolsPath) {
            $dotCoverExe = $dotnetToolsPath
        }
    }
    
    # Check other common locations (user might have extracted it elsewhere)
    if (-not $dotCoverExe) {
        $otherLocations = @(
            "${env:USERPROFILE}\Downloads\dotCover*.exe",
            "${env:USERPROFILE}\dotCover*\dotCover.exe",
            "C:\tools\dotCover*\dotCover.exe"
        )
        
        foreach ($pattern in $otherLocations) {
            $matches = Get-ChildItem -Path (Split-Path $pattern -Parent) -Filter (Split-Path $pattern -Leaf) -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($matches) {
                $dotCoverExe = $matches.FullName
                break
            }
        }
    }
    
    if (-not $dotCoverExe) {
        Write-Host "❌ dotCover.exe not found. Coverage requires JetBrains dotCover Command Line Tools." -ForegroundColor Red
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   The dotCover Command Line Tools are a separate download from JetBrains." -ForegroundColor Yellow
        Write-Host "   Download from: https://www.jetbrains.com/dotcover/download/" -ForegroundColor Cyan
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   Expected location: libraries\jetbrains.dotcover.commandlinetools\{version}\tools\dotCover.exe" -ForegroundColor Gray
        Write-Host "   Or extract the zip file anywhere and update the search paths in this script." -ForegroundColor Gray
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   Run tests without -Coverage flag to skip coverage analysis." -ForegroundColor Yellow
        exit 1
    }
    
    # Determine coverage output path
    if ([string]::IsNullOrEmpty($CoverageOutputPath)) {
        $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
        # Use $PSScriptRoot to find ai/ folder reliably (works in both child and sibling mode)
        $aiRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $aiTmpDir = Join-Path $aiRoot ".tmp"
        if (-not (Test-Path $aiTmpDir)) {
            New-Item -ItemType Directory -Path $aiTmpDir -Force | Out-Null
        }
        $CoverageOutputPath = Join-Path $aiTmpDir "coverage-$timestamp.json"
    }
    
    Write-Host "📊 Coverage enabled - dotCover: $dotCoverExe" -ForegroundColor Cyan
    Write-Host "   Coverage output: $CoverageOutputPath" -ForegroundColor Gray
}

# Find dotMemory if memory profiling is requested
$dotMemoryExe = $null
$explicitMemoryProfileMode = $false
if ($MemoryProfile) {
    # Search for dotMemory Console (separate download from JetBrains)
    # Unlike dotCover/dotTrace, dotMemory is NOT a .NET global tool - it must be manually installed

    # Check ~/.claude-tools/ (primary location for Claude Code tooling)
    $claudeToolsPath = Join-Path $env:USERPROFILE ".claude-tools\dotMemory"
    if (Test-Path $claudeToolsPath) {
        $latestVersion = Get-ChildItem -Path $claudeToolsPath -Directory | Sort-Object Name -Descending | Select-Object -First 1
        if ($latestVersion) {
            $exePath = Join-Path $latestVersion.FullName "tools\dotMemory.exe"
            if (Test-Path $exePath) {
                $dotMemoryExe = $exePath
            }
        }
    }

    # Check NuGet global packages cache (if restored via PackageReference)
    if (-not $dotMemoryExe) {
        $nugetCache = Join-Path $env:USERPROFILE ".nuget\packages\jetbrains.dotmemory.console.windows-x64"
        if (Test-Path $nugetCache) {
            $latestVersion = Get-ChildItem -Path $nugetCache -Directory | Sort-Object Name -Descending | Select-Object -First 1
            if ($latestVersion) {
                $exePath = Join-Path $latestVersion.FullName "tools\dotMemory.exe"
                if (Test-Path $exePath) {
                    $dotMemoryExe = $exePath
                }
            }
        }
    }

    if (-not $dotMemoryExe) {
        Write-Host "❌ dotMemory.exe not found. Memory profiling requires JetBrains dotMemory Console." -ForegroundColor Red
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   dotMemory is NOT a .NET global tool - it must be manually installed." -ForegroundColor Yellow
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   Install to ~/.claude-tools/:" -ForegroundColor Cyan
        Write-Host "     pwsh -File ai/scripts/Install-DotMemory.ps1" -ForegroundColor White
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   Or download from: https://www.jetbrains.com/dotmemory/download/" -ForegroundColor Gray
        exit 1
    }

    # Determine output path
    if ([string]::IsNullOrEmpty($MemoryProfileOutputPath)) {
        $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
        # Use $PSScriptRoot to find ai/ folder reliably (works in both child and sibling mode)
        $aiRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $aiTmpDir = Join-Path $aiRoot ".tmp"
        if (-not (Test-Path $aiTmpDir)) {
            New-Item -ItemType Directory -Path $aiTmpDir -Force | Out-Null
        }
        $MemoryProfileOutputPath = Join-Path $aiTmpDir "memory-$timestamp.dmw"
    }

    # Determine profiling mode: explicit (snapshot-at-iteration) vs snapshot-on-leak
    $explicitMemoryProfileMode = $PSBoundParameters.ContainsKey('MemoryProfileWarmup') -or
                                  $PSBoundParameters.ContainsKey('MemoryProfileWaitRuns')

    if ($explicitMemoryProfileMode) {
        Write-Host "🧠 Memory profiling enabled (explicit) - dotMemory: $dotMemoryExe" -ForegroundColor Cyan
        Write-Host "   Workspace output: $MemoryProfileOutputPath" -ForegroundColor Gray
        Write-Host "   Warmup: $MemoryProfileWarmup, WaitRuns: $MemoryProfileWaitRuns" -ForegroundColor Gray
    } else {
        Write-Host "🧠 Memory profiling enabled (snapshot-on-leak) - dotMemory: $dotMemoryExe" -ForegroundColor Cyan
        Write-Host "   Workspace output: $MemoryProfileOutputPath" -ForegroundColor Gray
        Write-Host "   Snapshots taken automatically when GC leaks are detected" -ForegroundColor Gray
    }
}

# Find dotTrace and Reporter.exe if performance profiling is requested
$dotTraceExe = $null
$reporterExe = $null
if ($PerformanceProfile) {
    # dotTrace CLI is available as a .NET global tool
    $dotTraceExe = Get-Command "dottrace" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source

    if (-not $dotTraceExe) {
        Write-Host "❌ dottrace not found. Performance profiling requires JetBrains dotTrace CLI." -ForegroundColor Red
        Write-Host "" -ForegroundColor Yellow
        Write-Host "   Install as .NET global tool:" -ForegroundColor Cyan
        Write-Host "     dotnet tool install --global JetBrains.dotTrace.GlobalTools" -ForegroundColor White
        exit 1
    }

    # Find Reporter.exe in JetBrains GUI installation (required for XML export)
    $jetBrainsInstallations = Join-Path $env:LOCALAPPDATA "JetBrains\Installations"
    if (Test-Path $jetBrainsInstallations) {
        # Look for dotTrace installation
        $dotTraceDir = Get-ChildItem -Path $jetBrainsInstallations -Directory -Filter "dotTrace*" |
                       Sort-Object Name -Descending | Select-Object -First 1
        if ($dotTraceDir) {
            $reporterPath = Join-Path $dotTraceDir.FullName "Reporter.exe"
            if (Test-Path $reporterPath) {
                $reporterExe = $reporterPath
            }
        }

        # Also check ReSharper installations (includes Reporter.exe)
        if (-not $reporterExe) {
            $reSharperDirs = Get-ChildItem -Path $jetBrainsInstallations -Directory -Filter "ReSharperPlatform*" |
                            Sort-Object Name -Descending
            foreach ($dir in $reSharperDirs) {
                $reporterPath = Join-Path $dir.FullName "Reporter.exe"
                if (Test-Path $reporterPath) {
                    $reporterExe = $reporterPath
                    break
                }
            }
        }
    }

    if (-not $reporterExe) {
        Write-Host "⚠️ Reporter.exe not found. XML report generation will be skipped." -ForegroundColor Yellow
        Write-Host "   Reporter.exe is included with dotTrace GUI or ReSharper installation." -ForegroundColor Gray
    }

    # Determine output paths
    if ([string]::IsNullOrEmpty($PerformanceProfileOutputPath)) {
        $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $aiRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $aiTmpDir = Join-Path $aiRoot ".tmp"
        if (-not (Test-Path $aiTmpDir)) {
            New-Item -ItemType Directory -Path $aiTmpDir -Force | Out-Null
        }
        $PerformanceProfileOutputPath = Join-Path $aiTmpDir "perf-$timestamp.dtp"
    }

    Write-Host "⚡ Performance profiling enabled - dotTrace: $dotTraceExe" -ForegroundColor Cyan
    Write-Host "   Snapshot output: $PerformanceProfileOutputPath" -ForegroundColor Gray
    Write-Host "   Profiling type: $PerformanceProfileType" -ForegroundColor Gray
    if ($reporterExe) {
        Write-Host "   Reporter.exe: $reporterExe (XML export available)" -ForegroundColor Gray
    }
}

# -TakeScreenshots implies -ShowUI (auto-screenshot mode requires visible UI)
if ($TakeScreenshots) {
    $ShowUI = $true
}

# -PauseForScreenshots implies -ShowUI (a test pauses only on screen)
if ($PauseForScreenshots) {
    if ($TakeScreenshots) {
        Write-Error "-PauseForScreenshots and -TakeScreenshots are different pause modes; use one"
        exit 1
    }
    $ShowUI = $true
}

# -AiConnector implies -ShowUI: a test pauses (PauseTest) only on screen, and the pause is
# where the MCP client gets to look at and drive the test's Skyline
if ($AiConnector) {
    $ShowUI = $true
}

Write-Host "Running tests with TestRunner.exe" -ForegroundColor Cyan
Write-Host "  Test: $TestName" -ForegroundColor Gray
Write-Host "  Language(s): $languageParam" -ForegroundColor Gray
Write-Host "  UI Mode: $(if ($ShowUI) { 'On-screen (visible)' } else { 'Offscreen (hidden)' })" -ForegroundColor Gray
Write-Host "  Screenshots: $(if ($TakeScreenshots) { 'Auto-capture (pause=-3)' } elseif ($PauseForScreenshots) { 'Pause at each for live review (pause=-1)' } else { 'Off' })$(if ($StartingShot -gt 1) { ", starting at shot $StartingShot" })" -ForegroundColor Gray
Write-Host "  DPI aware: $(if ($DpiAware) { 'On (dpiaware=on, renders at the display scale)' } else { 'Off (96-DPI geometry; bitmap-stretched above 100%)' })" -ForegroundColor Gray
Write-Host "  AI connector: $(if ($AiConnector) { 'On (aiconnector=on: the test''s Skyline registers with the MCP)' } else { 'Off' })" -ForegroundColor Gray
Write-Host "  Internet: $(if ($EnableInternet) { 'Enabled' } else { 'Disabled' })" -ForegroundColor Gray
Write-Host "  Vendor readers: $(if ($NoVendorReaders) { 'Off (vendors=off, pass-0 data path)' } else { 'On' })" -ForegroundColor Gray
Write-Host "  Loop: $(if ($Loop -le 1) { 'Once' } else { "$Loop iterations" })" -ForegroundColor Gray
Write-Host "  Diagnostics: Handles=$(if ($ReportHandles) { 'on' } else { 'off' }), Heaps=$(if ($ReportHeaps) { 'on' } else { 'off' })" -ForegroundColor Gray
Write-Host "  Coverage: $(if ($Coverage) { 'Enabled' } else { 'Disabled' })" -ForegroundColor Gray
Write-Host "  Memory Profile: $(if ($MemoryProfile) { if ($explicitMemoryProfileMode) { "Explicit (warmup=$MemoryProfileWarmup, wait=$MemoryProfileWaitRuns)" } else { 'Snapshot-on-leak' } } else { 'Disabled' })" -ForegroundColor Gray
Write-Host "  Performance Profile: $(if ($PerformanceProfile) { "Enabled ($PerformanceProfileType)" } else { 'Disabled' })" -ForegroundColor Gray
Write-Host "  Parallel: $(if ($ParallelWorkers -gt 0) { "$ParallelWorkers workers (1 host + $($ParallelWorkers - 1) Docker)" } else { 'Off' })" -ForegroundColor Gray
Write-Host "  TeamCity Cleanup: $(if ($TeamCityCleanup) { 'Enabled (DesiredCleanupLevel=all)' } else { 'Disabled' })" -ForegroundColor Gray
Write-Host "  Log: $outputDir\$logFile`n" -ForegroundColor Gray

# Build TestRunner command line
# buildcheck=1: Verify build succeeded - BUT forces language to en-US and loop=1
#   -> Only use for single-language English runs
# loop=1: Run tests exactly once (default loop=0 means run forever - dangerous!)
# test=...: What to test (method name, DLL, or @file)
# language=...: Which languages to test in
# offscreen=...: Run with UI hidden (on) or visible (off)
# log=...: Where to write output
$offscreenParam = if ($ShowUI) { "off" } else { "on" }

# Only use buildcheck for English-only runs (buildcheck forces language=en-US, loop=1, AND offscreen=on)
$useBuildCheck = ($languageParam -eq "en-US") -and -not $ShowUI

# Register this run as in flight. The marker is removed in the finally block
# below, so one that outlives the process marks a run killed by a restart --
# which is what the next session start reports, along with the partial log.
# Never fatal: bookkeeping must not be able to block a test run.
$runMarker = $null
try {
    $stateScript = Join-Path $aiRoot 'scripts/session/SessionState.ps1'
    if (Test-Path -LiteralPath $stateScript) {
        . $stateScript
        $runMarker = Write-PwizRunMarker -Kind 'test' -Name $testNameForLog `
            -Checkout (Get-PwizCheckoutName $pwizRoot) `
            -CommandLine "$PSCommandPath $($MyInvocation.BoundParameters.GetEnumerator() | ForEach-Object { "-$($_.Key) $($_.Value)" })" `
            -LogPath (Join-Path $skylineRoot "$outputDirRelative\$logFile")
    }
}
catch { }

try {
    Set-Location $skylineRoot

    # Ensure the runner build exists
    $outputDir = $outputDirRelative
    $testRunner = Join-Path $skylineRoot "$outputDir\TestRunner.exe"

    # On net8 the flat run directory is produced by staging, not by the build, so it has
    # to be refreshed EVERY run - guarding on "runner is missing" would stage once and
    # then silently test the previous build forever. Stage-Tests.ps1 copies with
    # robocopy /XO, so re-staging an up-to-date directory is close to free.
    if ($isNet8) {
        # Staging moved from a script into the runner itself partway through the port, so try
        # both. Do NOT fall through when neither is found: skipping staging silently tests
        # whatever is already in the output dir, i.e. the previous build forever - the exact
        # failure the note above says the unconditional re-stage exists to prevent.
        $stageScript = Join-Path $skylineRoot 'Stage-Tests.ps1'
        if (Test-Path -LiteralPath $stageScript) {
            Write-Host "Staging test binaries..." -ForegroundColor Cyan
            & pwsh -NoProfile -File $stageScript -Configuration $Configuration
            if ($LASTEXITCODE -ne 0) {
                Write-Host "Staging failed (exit $LASTEXITCODE)" -ForegroundColor Red
                exit 1
            }
        } else {
            # Newer branches stage with the runner built by the SAME build, out of its own
            # per-project output - never the staged copy, which would stage with whatever
            # stager was staged last.
            $stagerGlobs = @(
                (Join-Path $skylineRoot "TestRunner\bin\x64\$Configuration\*\TestRunner.exe"),
                (Join-Path $skylineRoot "TestRunner\bin\$Configuration\*\TestRunner.exe")
            )
            $stager = $stagerGlobs |
                ForEach-Object { Get-ChildItem -Path $_ -ErrorAction SilentlyContinue } |
                Sort-Object LastWriteTimeUtc -Descending |
                Select-Object -First 1
            if (-not $stager) {
                Write-Host "No way to stage tests was found." -ForegroundColor Red
                Write-Host "Looked for: $stageScript" -ForegroundColor Yellow
                foreach ($g in $stagerGlobs) { Write-Host "        and: $g" -ForegroundColor Yellow }
                exit 1
            }
            Write-Host "Staging test binaries with $($stager.FullName)..." -ForegroundColor Cyan
            & $stager.FullName "stage=1" "configuration=$Configuration" | Tee-Object -Variable stageOutput
            if ($LASTEXITCODE -ne 0) {
                Write-Host "Staging failed (exit $LASTEXITCODE)" -ForegroundColor Red
                exit 1
            }

            # WHERE it staged comes from the stager, not from this script. TestStager owns that
            # decision (it has already been "staging" and "staging-net8"), and a second copy of
            # the rule here is what silently pointed this script at an empty directory. Parsing
            # the one line it prints keeps a single authority; guessing again would recreate the
            # divergence this replaced.
            $stagedLine = $stageOutput | Select-String -Pattern 'tests to:\s*(.+?)\s*$' | Select-Object -Last 1
            if (-not $stagedLine) {
                Write-Host "Staging did not report where it staged, so the run directory is unknown." -ForegroundColor Red
                Write-Host "Expected a line like: Staged net8 tests to: <path>" -ForegroundColor Yellow
                exit 1
            }
            $stagedDir = $stagedLine.Matches[0].Groups[1].Value
            if (-not (Test-Path -LiteralPath $stagedDir)) {
                Write-Host "Staging reported a directory that does not exist: $stagedDir" -ForegroundColor Red
                exit 1
            }
            # Downstream paths (log file, Push-Location) are relative to the Skyline root
            $outputDirRelative = [System.IO.Path]::GetRelativePath($skylineRoot, $stagedDir)
            $outputDir = $outputDirRelative
            $testRunner = Join-Path $skylineRoot "$outputDir\TestRunner.exe"
        }
    }

    if (-not (Test-Path $testRunner)) {
        Write-Host "❌ TestRunner.exe not found at: $testRunner" -ForegroundColor Red
        $hint = "pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -Configuration $Configuration"
        if ($Framework -ne 'Auto') { $hint += " -Framework $Framework" }
        Write-Host "Build first with: $hint" -ForegroundColor Yellow
        exit 1
    }

    Push-Location $outputDir
    try {
        # Switches a test reads from its environment; TestRunner inherits this process's variables
        $pairs = $EnvironmentVariables | ForEach-Object { $_ -split ',(?=[A-Za-z_][A-Za-z0-9_]*=)' }
        foreach ($pair in $pairs) {
            $name, $value = $pair -split '=', 2
            if ([string]::IsNullOrWhiteSpace($name) -or $null -eq $value) {
                throw "-EnvironmentVariables takes NAME=VALUE pairs, not '$pair'"
            }
            Set-Item -Path "Env:$name" -Value $value
            Write-Host "  Environment: $name=$value" -ForegroundColor Gray
        }

        # Build full command line for display
        # perftests=on ensures TestPerf tests are included (excluded by default)
        # runsmallmoleculeversions=on ensures small molecule test variants run (skipped by default)
        $commonArgs = @("test=$testParam", "language=$languageParam", "offscreen=$offscreenParam", "perftests=on", "runsmallmoleculeversions=on", "log=$logFile")

        # buildcheck forces loop=1 and en-US, so don't use it when we want to loop multiple times,
        # profile memory, or run the quality passes - pass 0 is French by design and pass 1 repeats
        # each test, neither of which survives buildcheck.
        if ($useBuildCheck -and ($Loop -eq 0 -or $Loop -eq 1) -and -not $MemoryProfile -and -not $Quality) {
            $runnerArgs = @("buildcheck=1") + $commonArgs
        } else {
            # Use loop parameter if specified, otherwise default to 1 (run once)
            # For memory profiling, need at least warmup (+ waitruns if > 0) iterations
            $loopValue = if ($Loop -gt 0) { $Loop } else { 1 }
            if ($MemoryProfile -and $explicitMemoryProfileMode) {
                # Explicit mode: enforce minimum loop count for warmup/wait snapshots
                # Single-snapshot mode (WaitRuns=0) is for PinSurvivors retention path analysis
                # and only needs 1 warmup run. Multi-snapshot comparison needs more warmup.
                if ($MemoryProfileWaitRuns -eq 0 -and $MemoryProfileWarmup -eq 5) {
                    $MemoryProfileWarmup = 1
                }
                $minLoops = $MemoryProfileWarmup + $MemoryProfileWaitRuns
                if ($loopValue -lt $minLoops) {
                    if ($MemoryProfileWaitRuns -gt 0) {
                        Write-Host "⚠️ Adjusting loop count from $loopValue to $minLoops for memory profiling (warmup=$MemoryProfileWarmup + wait=$MemoryProfileWaitRuns)" -ForegroundColor Yellow
                    } else {
                        Write-Host "⚠️ Adjusting loop count from $loopValue to $minLoops for memory profiling (warmup=$MemoryProfileWarmup, single snapshot)" -ForegroundColor Yellow
                    }
                    $loopValue = $minLoops
                }
            }
            $runnerArgs = @("loop=$loopValue") + $commonArgs
        }

        # Pass 0 is the edge-case pass (French, no vendor readers, no internet), pass 1 is the
        # leak-detection pass that repeats each test, pass 2 is the normal pass that loops
        if ($Pass) {
            $requestedPasses = $Pass -split '[,\s]+' | Where-Object { $_ -ne '' }
            foreach ($p in 0, 1, 2) {
                $runnerArgs += "pass$p=$(if ($requestedPasses -contains "$p") { 'on' } else { 'off' })"
            }
        }

        # The leak check that found the ClrMD attach leak in PR #4618 lives in pass 1, and until
        # this switch existed the only way to reach it was SkylineTester's Quality tab - so no
        # session could run the check that catches leaks.
        #
        # quality=on is NOT enough on its own: TestRunner defaults pass0 and pass1 OFF, so it runs
        # pass 2 only and reports a clean result having skipped the leak detection entirely. The
        # passes have to be asked for by name, which is what the Quality tab does.
        # Exactly what SkylineTester's Quality tab runs, taken from its own logged command line:
        #   quality=on qualityonly=on pass0=True pass1=True
        # qualityonly is kept for parity with the Quality tab; it stopped meaning anything when the
        # NoLeakTesting attribute went (it used to keep the tab from inverting that attribute the
        # way a nightly perf run did). And pass 2 is not part of it: quality is passes 0 and 1,
        # the edge-case pass and the repeat-for-leaks pass.
        if ($Quality) {
            $runnerArgs += @("quality=on", "qualityonly=on")
            if (-not $Pass) {
                $runnerArgs += @("pass0=on", "pass1=on")
            }
        }

        if ($PerfFirst) {
            $runnerArgs += "perffirst=on"
        }

        if ($TakeScreenshots) {
            $runnerArgs += "pause=-3"
        }

        if ($PauseForScreenshots) {
            $runnerArgs += "pause=-1"
        }

        if ($StartingShot -gt 1) {
            $runnerArgs += "startingshot=$StartingShot"
        }

        if ($DpiAware) {
            $runnerArgs += "dpiaware=on"
        }

        if ($AiConnector) {
            $runnerArgs += "aiconnector=on"
        }

        if ($EnableInternet) {
            $runnerArgs += "internet=on"
        }

        if ($NoVendorReaders) {
            $runnerArgs += "vendors=off"
        }

        if ($RecordAuditLogs) {
            $runnerArgs += "recordauditlogs=on"
        }

        if ($ReportHandles) {
            $runnerArgs += "reporthandles=on"
        }

        if ($SortHandlesByCount) {
            $runnerArgs += "sorthandlesbycount=on"
        }

        if ($ReportHeaps) {
            $runnerArgs += "reportheaps=on"
        }

        # Pass-1 leak estimator knobs. Each is only sent when asked for, so TestRunner's own
        # defaults stay the single source of truth for what "unspecified" means.
        if ($LeakEstimator) {
            $runnerArgs += "leakestimator=$LeakEstimator"
        }
        if ($LeakIterations -gt 0) {
            $runnerArgs += "leakiterations=$LeakIterations"
        }
        if ($LeakWarmup -ge 0) {
            $runnerArgs += "leakwarmup=$LeakWarmup"
        }
        if ($LeakMinIterations -ge 0) {
            $runnerArgs += "leakminiterations=$LeakMinIterations"
        }
        if ($LeakRSquared -ge 0) {
            # Invariant formatting: TestRunner parses this as an invariant double, and a machine
            # with a comma decimal separator would otherwise send "0,9".
            $runnerArgs += "leakrsquared=" + $LeakRSquared.ToString([System.Globalization.CultureInfo]::InvariantCulture)
        }
        if ($LeakSamples) {
            $runnerArgs += "leaksamples=$LeakSamples"
        }
        
        if ($TeamCityCleanup) {
            $runnerArgs += "teamcitycleanup=on"
        }

        if ($ParallelWorkers -gt 0) {
            $runnerArgs += "parallelmode=server"
            $runnerArgs += "workercount=$ParallelWorkers"
            if ($KeepWorkerLogs) {
                $runnerArgs += "keepworkerlogs=on"
            }
        }

        # Add dotMemory snapshot arguments if memory profiling is enabled
        if ($MemoryProfile) {
            if ($explicitMemoryProfileMode) {
                # Explicit mode: pass warmup/wait for snapshot-at-iteration behavior
                $runnerArgs += "dotmemorywarmup=$MemoryProfileWarmup"
                $runnerArgs += "dotmemorywaitruns=$MemoryProfileWaitRuns"
            }
            # Snapshot-on-leak mode (default): no warmup/wait args needed -
            # GarbageCollectionTracker.CheckAfterTest detects dotMemory via MemoryProfiler.IsReady
            if ($MemoryProfileCollectAllocations) {
                $runnerArgs += "dotmemorycollectallocations=on"
            }
        }

        # Build dotCover command if coverage is enabled
        $testExecutable = ".\TestRunner.exe"
        $testArguments = $runnerArgs
        $coverageSnapshot = $null
        
        if ($Coverage) {
            # Save .dcvr snapshot to ai\.tmp directory (same location as JSON output)
            # Extract timestamp from JSON path to ensure matching filenames
            $coverageBaseName = [System.IO.Path]::GetFileNameWithoutExtension($CoverageOutputPath)
            $aiTmpDir = Split-Path -Parent $CoverageOutputPath
            $coverageSnapshot = Join-Path $aiTmpDir "$coverageBaseName.dcvr"
            $testRunnerFullPath = (Resolve-Path ".\TestRunner.exe").Path
            $testExecutable = $dotCoverExe
            
            # Check dotCover version to use appropriate syntax
            $dotCoverVersion = & $dotCoverExe --version 2>&1 | Select-String "dotCover" | ForEach-Object { if ($_ -match '(\d+\.\d+\.\d+)') { [version]$matches[1] } }
            $useNewSyntax = $dotCoverVersion -and $dotCoverVersion -ge [version]"2025.3.0"
            
            if ($useNewSyntax) {
                # New syntax (2025.3.0+)
                $dotCoverFilters = "/Filters=+:module=TestRunner /Filters=+:module=Skyline-daily /Filters=+:module=Skyline* /Filters=+:module=CommonTest " +
                                   "/Filters=+:module=Test* /Filters=+:module=MSGraph /Filters=+:module=ProteomeDb /Filters=+:module=BiblioSpec " +
                                   "/Filters=+:module=pwiz.Common* /Filters=+:module=ProteowizardWrapper* /Filters=+:module=BullseyeSharp /Filters=+:module=PanoramaClient " +
                                   "/Filters=-:class=alglib /Filters=-:class=Inference.*"
                $testArguments = @(
                    "cover",
                    $dotCoverFilters,
                    "--target-executable", $testRunnerFullPath,
                    "--snapshot-output", $coverageSnapshot,
                    "--"
                ) + $runnerArgs
            } else {
                # Old syntax (pre-2025.3.0) - each filter is a separate argument
                $testArguments = @(
                    "cover",
                    "/Filters=+:module=TestRunner",
                    "/Filters=+:module=Skyline-daily",
                    "/Filters=+:module=Skyline*",
                    "/Filters=+:module=CommonTest",
                    "/Filters=+:module=Test*",
                    "/Filters=+:module=MSGraph",
                    "/Filters=+:module=ProteomeDb",
                    "/Filters=+:module=BiblioSpec",
                    "/Filters=+:module=pwiz.Common*",
                    "/Filters=+:module=ProteowizardWrapper*",
                    "/Filters=+:module=BullseyeSharp",
                    "/Filters=+:module=PanoramaClient",
                    "/Filters=-:class=alglib",
                    "/Filters=-:class=Inference.*",
                    "/Output=$coverageSnapshot",
                    "/ReturnTargetExitCode",
                    "/AnalyzeTargetArguments=false",
                    "/TargetExecutable=$testRunnerFullPath",
                    "--"
                ) + $runnerArgs
            }
        }
        elseif ($MemoryProfile) {
            # Build dotMemory command - wrap TestRunner with dotMemory CLI
            # Syntax: dotMemory start [options] <application> [-- <app-args>]
            $testRunnerFullPath = (Resolve-Path ".\TestRunner.exe").Path
            $testExecutable = $dotMemoryExe

            # dotMemory CLI start command with API trigger support
            # Note: --collect-alloc is mutually exclusive with --use-api
            # Allocation collection is controlled via MemoryProfiler.CollectAllocations API
            # (set by TestRunner's dotmemorycollectallocations=on argument)
            $dotMemoryOptions = @(
                "start",
                "--use-api",  # Enable JetBrains.Profiler.Api control for snapshots
                "--save-to-file=$MemoryProfileOutputPath",
                "--overwrite"
            )
            # Application path, then -- to separate dotMemory args from TestRunner args
            $testArguments = $dotMemoryOptions + @($testRunnerFullPath, "--") + $runnerArgs
        }
        elseif ($PerformanceProfile) {
            # Build dotTrace command - wrap TestRunner with dotTrace CLI
            # Syntax: dottrace start [options] <executable> [-- <args>]
            $testRunnerFullPath = (Resolve-Path ".\TestRunner.exe").Path
            $testExecutable = $dotTraceExe

            $dotTraceOptions = @(
                "start",
                "--profiling-type=$PerformanceProfileType",
                "--save-to=$PerformanceProfileOutputPath",
                "--overwrite",
                "--propagate-exit-code"
            )
            # Application path, then -- to separate dotTrace args from TestRunner args
            $testArguments = $dotTraceOptions + @($testRunnerFullPath, "--") + $runnerArgs
        }

        $cmdLine = "$testExecutable " + ($testArguments -join ' ')
        Write-Host "Command: $cmdLine`n" -ForegroundColor Gray

        $testStart = Get-Date
        if ($Summary) {
            & $testExecutable $testArguments > $null 2>&1
        } else {
            & $testExecutable $testArguments
        }

        $exitCode = $LASTEXITCODE
        $duration = (Get-Date) - $testStart
        
        # Check if no tests were found (common if using class name instead of method name)
        $logContent = Get-Content $logFile -Raw
        if ($logContent -match "No tests found" -and $TestName -notmatch '@|\.dll$') {
            Write-Host "`n⚠️ No tests found for: $TestName" -ForegroundColor Yellow
            Write-Host "`nSearching for [TestMethod] in class ${TestName}..." -ForegroundColor Cyan
            
            # Search for the test class and find [TestMethod] annotations
            $classFile = Get-ChildItem -Recurse -Filter "${TestName}.cs" | Select-Object -First 1
            if ($classFile) {
                Write-Host "Found class file: $($classFile.FullName)" -ForegroundColor Gray
                
                $content = Get-Content $classFile.FullName -Raw
                $methodMatches = [regex]::Matches($content, '\[TestMethod\]\s+public\s+void\s+(\w+)\s*\(')
                
                if ($methodMatches.Count -gt 0) {
                    Write-Host "`nFound [TestMethod] in ${TestName}:" -ForegroundColor Green
                    foreach ($match in $methodMatches) {
                        $methodName = $match.Groups[1].Value
                        Write-Host "  • $methodName" -ForegroundColor Cyan
                    }
                    Write-Host "`nTip: Use the method name, not the class name. For example:" -ForegroundColor Yellow
                    Write-Host "  .\ai\Run-Tests.ps1 -TestName $($methodMatches[0].Groups[1].Value) -Language en" -ForegroundColor Cyan
                } else {
                    Write-Host "No [TestMethod] found in $($classFile.Name)" -ForegroundColor Yellow
                }
            } else {
                Write-Host "Class file ${TestName}.cs not found" -ForegroundColor Yellow
            }
            
            exit 1
        }
        
        if ($exitCode -ne 0) {
            Write-Host "`n❌ Tests FAILED (exit code: $exitCode) in $($duration.TotalSeconds.ToString('F1'))s" -ForegroundColor Red
            Write-Host "Log file: $outputDir\$logFile" -ForegroundColor Gray

            if ($Summary) {
                # Show only failure lines and first exception from log
                $logLines = Get-Content $logFile
                $logLines | Where-Object { $_ -match 'FAILED|Exception:|Assert\.' } |
                    Select-Object -First 10 | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
            } else {
                # Show last 30 lines of log for quick diagnosis
                Write-Host "`nLast 30 lines of log:" -ForegroundColor Yellow
                Get-Content $logFile -Tail 30 | ForEach-Object { Write-Host "  $_" }
            }

            exit $exitCode
        }
        
        Write-Host "`n✅ All tests PASSED in $($duration.TotalSeconds.ToString('F1'))s" -ForegroundColor Green
        Write-Host "Full log: $outputDir\$logFile" -ForegroundColor Gray
        
        # Export coverage to JSON if enabled
        if ($Coverage -and $coverageSnapshot -and (Test-Path $coverageSnapshot)) {
            Write-Host "`n📊 Exporting coverage to JSON..." -ForegroundColor Cyan
            
            # Check dotCover version to use appropriate syntax
            $dotCoverVersion = & $dotCoverExe --version 2>&1 | Select-String "dotCover" | ForEach-Object { if ($_ -match '(\d+\.\d+\.\d+)') { [version]$matches[1] } }
            $useNewSyntax = $dotCoverVersion -and $dotCoverVersion -ge [version]"2025.3.0"
            
            if ($useNewSyntax) {
                # New syntax (2025.3.0+) - but has bug, so we use old version
                $exportArgs = @(
                    "report",
                    "--snapshot-source", $coverageSnapshot,
                    "--json-report-output", $CoverageOutputPath
                )
            } else {
                # Old syntax (pre-2025.3.0) - uses --Source and --Output
                $exportArgs = @(
                    "report",
                    "--Source", $coverageSnapshot,
                    "--Output", $CoverageOutputPath,
                    "--ReportType", "JSON"
                )
            }
            
            $exportProcess = Start-Process -FilePath $dotCoverExe -ArgumentList $exportArgs -Wait -NoNewWindow -PassThru
            if ($exportProcess.ExitCode -eq 0 -and (Test-Path $CoverageOutputPath)) {
                Write-Host "✅ Coverage exported to:" -ForegroundColor Green
                Write-Host "   JSON:     $CoverageOutputPath" -ForegroundColor Gray
                Write-Host "   Snapshot: $coverageSnapshot" -ForegroundColor Gray
                Write-Host "`n   Analyze coverage with ai\scripts\Analyze-Coverage.ps1:" -ForegroundColor Cyan
                Write-Host "     -CoverageJsonPath `"$CoverageOutputPath`"" -ForegroundColor Gray
                Write-Host "     -PatternsFile <path-to-patterns-file>" -ForegroundColor Gray
                Write-Host "     -ReportTitle <report-title>" -ForegroundColor Gray
                Write-Host "   (See ai\docs\build-and-test-guide.md for examples)" -ForegroundColor Gray
                Write-Host "`n   Or open snapshot in Visual Studio: ReSharper > Unit Tests > Coverage > Import from Snapshot" -ForegroundColor Gray
            } else {
                Write-Host "⚠️ Failed to export coverage to JSON (exit code: $($exportProcess.ExitCode))" -ForegroundColor Yellow
                Write-Host "   Coverage snapshot saved at: $coverageSnapshot" -ForegroundColor Gray
                Write-Host "   Note: You can open the snapshot in Visual Studio (ReSharper > Unit Tests > Coverage) to export JSON" -ForegroundColor Gray
                Write-Host "   Or try manual export: dotCover report --Source `"$coverageSnapshot`" --Output `"$CoverageOutputPath`" --ReportType JSON" -ForegroundColor Gray
            }
        }

        # Report memory profile workspace if enabled
        if ($MemoryProfile -and (Test-Path $MemoryProfileOutputPath)) {
            Write-Host "`n🧠 Memory profile workspace saved:" -ForegroundColor Green
            Write-Host "   Workspace: $MemoryProfileOutputPath" -ForegroundColor Gray
            Write-Host "`n   To analyze:" -ForegroundColor Cyan
            Write-Host "   1. Open dotMemory GUI" -ForegroundColor Gray
            Write-Host "   2. File > Open > Select the workspace file" -ForegroundColor Gray
            if (-not $explicitMemoryProfileMode) {
                Write-Host "   3. Look for snapshot(s) named *_GC_LEAK with pinned survivors" -ForegroundColor Gray
                Write-Host "   4. Inspect retention paths to find what's holding leaked objects" -ForegroundColor Gray
            } elseif ($MemoryProfileWaitRuns -gt 0) {
                Write-Host "   3. Compare the two snapshots (warmup vs analysis)" -ForegroundColor Gray
                Write-Host "   4. Look for objects that grew between snapshots" -ForegroundColor Gray
            } else {
                Write-Host "   3. Inspect the snapshot for retention paths" -ForegroundColor Gray
            }
        }

        # Report performance profile results if enabled
        if ($PerformanceProfile -and (Test-Path $PerformanceProfileOutputPath)) {
            Write-Host "`n⚡ Performance profile snapshot saved:" -ForegroundColor Green
            Write-Host "   Snapshot: $PerformanceProfileOutputPath" -ForegroundColor Gray

            # Generate XML report if Reporter.exe is available
            if ($reporterExe) {
                $aiRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
                $aiTmpDir = Join-Path $aiRoot ".tmp"
                $patternFile = Join-Path $aiTmpDir "dottrace-pattern.xml"
                $reportFile = $PerformanceProfileOutputPath -replace '\.dtp$', '-report.xml'

                # Create pattern file if it doesn't exist
                if (-not (Test-Path $patternFile)) {
                    @"
<Patterns>
  <Pattern PrintCallstacks="Full">pwiz\..*</Pattern>
  <Pattern PrintCallstacks="Full">TestRunner\..*</Pattern>
  <Pattern PrintCallstacks="Full">TestRunnerLib\..*</Pattern>
</Patterns>
"@ | Out-File -FilePath $patternFile -Encoding UTF8
                }

                Write-Host "`n   Generating XML report..." -ForegroundColor Cyan
                & $reporterExe report $PerformanceProfileOutputPath --pattern=$patternFile --save-to=$reportFile --overwrite 2>&1 | Out-Null

                if (Test-Path $reportFile) {
                    Write-Host "   Report: $reportFile" -ForegroundColor Gray

                    # Parse and display top hot spots
                    try {
                        [xml]$report = Get-Content $reportFile
                        $functions = $report.Report.Function |
                            Where-Object { $_.FQN -like "pwiz.*" } |
                            Sort-Object { [double]$_.TotalTime } -Descending |
                            Select-Object -First 10

                        if ($functions) {
                            Write-Host "`n   Top 10 Hot Spots (pwiz.* methods by TotalTime):" -ForegroundColor Cyan
                            Write-Host "   ─────────────────────────────────────────────────────────" -ForegroundColor Gray
                            foreach ($fn in $functions) {
                                $name = $fn.FQN -replace '^pwiz\.', ''
                                $total = [math]::Round([double]$fn.TotalTime, 1)
                                $own = [math]::Round([double]$fn.OwnTime, 1)
                                Write-Host ("   {0,-50} Total: {1,8}ms  Own: {2,8}ms" -f $name, $total, $own) -ForegroundColor White
                            }
                        }
                    }
                    catch {
                        Write-Host "   (Could not parse report: $($_.Exception.Message))" -ForegroundColor Yellow
                    }
                }
            }
            else {
                Write-Host "`n   To analyze:" -ForegroundColor Cyan
                Write-Host "   1. Open dotTrace GUI" -ForegroundColor Gray
                Write-Host "   2. File > Open > Select the snapshot file" -ForegroundColor Gray
                Write-Host "   3. Analyze hot spots and call tree" -ForegroundColor Gray
            }
        }

        exit 0
    }
    finally {
        Pop-Location
    }
}
finally {
    Set-Location $initialLocation
    if ($runMarker) { Remove-PwizRunMarker -Path $runMarker }
}


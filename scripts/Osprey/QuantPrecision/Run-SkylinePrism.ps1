<#
.SYNOPSIS
    Skyline + PRISM quantification of one dataset's old and new Osprey results, MS2 fragments only.

.DESCRIPTION
    Run sky_prep.py <dataset> first (it writes the build commands), with both searches done.

      1. Build <ds>-old.sky from the OLD result: the result .blib is the document library, the
         library peptides are the targets, and the peaks are the old blib's boundaries. Two
         SkylineCmd stages, as the skyline-diann-import skill builds a DIA-NN document.
      2. <ds>-new.sky = the same document with every peak boundary from the NEW result's blib
         imported (sky_boundaries.py, --import-peak-boundaries), so the two differ only in where
         each peak is integrated.
      3. Export the Skyline-PRISM report from each document and run PRISM on each. All three runs
         of a dataset are replicate injections of one HeLa digest, so every replicate is a
         Standard (PRISM's "Reference") and batch correction is off (prism-config.yaml).

    Output: <Root>\skyline\<ds>\{<ds>-old.sky, <ds>-new.sky, reports\, PRISM-old\, PRISM-new\}.
    compare_cv.py <ds> summarizes it. Build one Skyline document at a time.

.PARAMETER SkylineCmd
    A SkylineCmd.exe whose version matches the Skyline that will open the documents (ClickOnce
    installs keep it under %LOCALAPPDATA%\Apps\2.0).

.PARAMETER PrismDir
    A Skyline-PRISM command-line release folder holding prism-win-x64\prism.exe and
    Skyline-PRISM.skyr (github.com/maccoss/skyline-prism releases, prism-win-x64.zip).
#>
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][ValidateSet('Stellar', 'Astral')][string]$Dataset,
    [Parameter(Mandatory)][string]$SkylineCmd,
    [Parameter(Mandatory)][string]$PrismDir
)
$ErrorActionPreference = 'Stop'
$prism = Join-Path $PrismDir 'prism-win-x64\prism.exe'
$skyr = Join-Path $PrismDir 'Skyline-PRISM.skyr'
$here = $PSScriptRoot
$S = Join-Path $Root "skyline\$Dataset"
$w = Join-Path $S 'work'
$old = Join-Path $S "$Dataset-old.sky"
$new = Join-Path $S "$Dataset-new.sky"
$log = Join-Path $S 'run-skyline.log'
$env:OSPREY_AB_ROOT = $Root
function Write-Step($m) { $line = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $m"; Write-Host $line; Add-Content $log $line }

if (-not (Test-Path (Join-Path $w 'skyline_commands.txt'))) { throw "Run python -I sky_prep.py $Dataset first" }
$libraryPeptides = Get-ChildItem -Path (Join-Path $env:USERPROFILE '.claude\plugins\cache\claude-plugin-skyline-diann-import') `
    -Recurse -Filter 'library_peptides.py' -ErrorAction SilentlyContinue | Sort-Object FullName | Select-Object -Last 1
if ($env:SKYLINE_DIANN_IMPORT_SCRIPTS) { $libraryPeptides = Get-Item (Join-Path $env:SKYLINE_DIANN_IMPORT_SCRIPTS 'library_peptides.py') }
if (-not $libraryPeptides) { throw 'skyline-diann-import plugin not found; install it or set SKYLINE_DIANN_IMPORT_SCRIPTS' }

if (-not (Test-Path (Join-Path $w 'build.done'))) {
    Write-Step 'stage 1 (library)'
    & $SkylineCmd --timestamp "--log-file=$w\library.log" "--batch-commands=$w\skyline_library.txt" *> "$w\library.console.txt"
    if ($LASTEXITCODE -ne 0) { throw "stage 1 exit $LASTEXITCODE" }
    python -I $libraryPeptides.FullName ($old -replace '\.sky$', '.blib') "$w\library_peptides.txt"
    if ($LASTEXITCODE -ne 0) { throw "library_peptides exit $LASTEXITCODE" }
    Write-Step 'stage 2 (targets, results, annotations)'
    & $SkylineCmd --timestamp "--log-file=$w\build.log" "--batch-commands=$w\skyline_commands.txt" *> "$w\build.console.txt"
    if ($LASTEXITCODE -ne 0) { throw "stage 2 exit $LASTEXITCODE" }
    Get-Content "$w\build.log" | Select-String 'Error|Warning|Failed' | Select-Object -First 10 | ForEach-Object { Write-Step "  $_" }
    Set-Content "$w\build.done" (Get-Date -Format s)
}

New-Item -ItemType Directory -Force "$S\reports" | Out-Null
$report = @("--report-add=$skyr", '--report-conflict-resolution=overwrite', '--report-name=PRISM', '--report-invariant')
if (-not (Test-Path "$S\reports\old.csv")) {
    Write-Step 'old report'
    & $SkylineCmd --timestamp "--in=$old" @report "--report-file=$S\reports\old.partial.csv" *> "$S\reports\old.skylinecmd.log"
    if ($LASTEXITCODE -ne 0) { throw "old report exit $LASTEXITCODE" }
    Move-Item "$S\reports\old.partial.csv" "$S\reports\old.csv"
}
if (-not (Test-Path "$S\reports\new.csv")) {
    python -I (Join-Path $here 'sky_boundaries.py') (Join-Path $Root "runs\$Dataset\new\output.blib") "$S\boundaries-new.csv"
    if ($LASTEXITCODE -ne 0) { throw "sky_boundaries exit $LASTEXITCODE" }
    Write-Step 'new document + report'
    & $SkylineCmd --timestamp "--in=$old" "--import-peak-boundaries=$S\boundaries-new.csv" "--out=$new" @report "--report-file=$S\reports\new.partial.csv" *> "$S\reports\new.skylinecmd.log"
    if ($LASTEXITCODE -ne 0) { throw "new document exit $LASTEXITCODE" }
    Get-Content "$S\reports\new.skylinecmd.log" | Select-String 'Error|Warning|not recognized' | Select-Object -First 5 | ForEach-Object { Write-Step "  $_" }
    Move-Item "$S\reports\new.partial.csv" "$S\reports\new.csv"
}

# PRISM metadata: every replicate is Standard (three injections of one HeLa digest).
$meta = "$S\reports\replicates.csv"
$reps = Import-Csv "$w\replicates.tsv" -Delimiter "`t" -Header 'Path', 'Replicate'
'"Replicate","SampleType","BatchName","AnalyteConcentration","SampleDilutionFactor"' | Set-Content -Encoding ascii $meta
foreach ($rep in $reps) { "`"$($rep.Replicate)`",`"Standard`",`"`",`"`",`"1`"" | Add-Content -Encoding ascii $meta }
foreach ($v in 'old', 'new') {
    $out = "$S\PRISM-$v"
    if (Test-Path "$out\qc_report.html") { continue }
    Write-Step "PRISM $v"
    & $prism run -i "$S\reports\$v.csv" -m $meta -o $out -c (Join-Path $here 'prism-config.yaml') *> "$S\prism-$v.log"
    if ($LASTEXITCODE -ne 0) { throw "prism $v exit $LASTEXITCODE (see $S\prism-$v.log)" }
}
Write-Step 'done'

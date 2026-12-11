<#
.SYNOPSIS
    Builds and tests the team's patched Parquet.Net 6 fork, and optionally deploys its binaries.

.DESCRIPTION
    The fork lives in the uw-maccosslab/developers repository (checked out as
    <project-root>\maccoss-developers) under skylinedev\Parquet.Net6. This script runs the steps
    in that folder's BUILD.md in the order it requires: tests first (dotnet test rebuilds the
    library without the version properties), then the versioned build, then the copies.

    It exists because direct dotnet build/test calls are blocked for Claude Code sessions
    (.claude/hooks/Deny-DirectBuildTest.ps1); this is the wrapper for the fork.

.PARAMETER SourceRoot
    The maccoss-developers checkout. Defaults to the sibling of the ai folder.

.PARAMETER RunTests
    Run Parquet.Test before building.

.PARAMETER TestFilter
    A dotnet test --filter expression, e.g. "FullyQualifiedName~DeltaBinaryPackedEncodingTest".
    Without it the whole suite runs; its integration tests that shell out to parquet-mr and
    pyarrow fail on a machine without a suitable JDK or Python.

.PARAMETER Version
    Package version of the versioned build, e.g. 6.1.0-osprey4. Without it no versioned build is
    made and nothing can be deployed.

.PARAMETER Deploy
    Copy Parquet.dll, .pdb and .xml to the fork's BinariesForProteoWizard folder.

.PARAMETER PwizRoot
    Also copy Parquet.dll and Parquet.xml to pwiz_tools\Shared\Lib\Parquet in this pwiz checkout.

.PARAMETER Summary
    Print only the result lines; the full output goes to the log file named at the end.

.EXAMPLE
    pwsh -File ai/scripts/Parquet/Build-ParquetFork.ps1 -RunTests -TestFilter "FullyQualifiedName~DeltaBinaryPackedEncodingTest" -Summary

.EXAMPLE
    pwsh -File ai/scripts/Parquet/Build-ParquetFork.ps1 -RunTests -Version 6.1.0-osprey4 -Deploy -PwizRoot C:\proj\pwiz -Summary
#>
param(
    [string]$SourceRoot = $null,
    [switch]$RunTests = $false,
    [string]$TestFilter = $null,
    [string]$Version = $null,
    [switch]$Deploy = $false,
    [string]$PwizRoot = $null,
    [switch]$Summary = $false
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$scriptRoot = Split-Path -Parent $PSCommandPath
$aiRoot = Split-Path -Parent (Split-Path -Parent $scriptRoot)
if (-not $SourceRoot) {
    $SourceRoot = Join-Path (Split-Path -Parent $aiRoot) 'maccoss-developers'
}
$forkRoot = Join-Path $SourceRoot 'skylinedev/Parquet.Net6'
$libProj = Join-Path $forkRoot 'src/Parquet/Parquet.csproj'
$testProj = Join-Path $forkRoot 'src/Parquet.Test/Parquet.Test.csproj'
if (-not (Test-Path $libProj)) {
    Write-Error "Parquet.csproj not found at: $libProj. Use -SourceRoot to name the maccoss-developers checkout."
    exit 1
}
if (($Deploy -or $PwizRoot) -and -not $Version) {
    Write-Error "-Deploy and -PwizRoot need -Version (e.g. 6.1.0-osprey4): only a versioned build is deployed."
    exit 1
}
if ($Version -and $Version -notmatch '^(\d+)\.(\d+)\.(\d+)-osprey\d+$') {
    Write-Error "-Version must look like 6.1.0-osprey4, got: $Version"
    exit 1
}

$logDir = Join-Path $aiRoot '.tmp'
New-Item -ItemType Directory -Force $logDir | Out-Null
$logPath = Join-Path $logDir ("parquet-fork-build-{0:yyyyMMdd-HHmmss}.log" -f (Get-Date))
Write-Host "Parquet fork: $forkRoot" -ForegroundColor Gray

function Invoke-Step([string]$name, [string[]]$dotnetArgs) {
    Write-Host "$name ..." -ForegroundColor Cyan
    "=== ${name}: dotnet $($dotnetArgs -join ' ')" | Add-Content $logPath
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    if ($Summary) {
        $output = & dotnet @dotnetArgs 2>&1 | ForEach-Object { "$_" }
        $output | Add-Content $logPath
        $output | Where-Object { $_ -match '^\s*(Passed!|Failed!|Failed |Total tests|\s+Passed:|\s+Failed:)|error |Build succeeded|Build FAILED|\[FAIL\]| warning\(s\)| error\(s\)' } |
            Select-Object -First 60 | ForEach-Object { Write-Host $_ }
    } else {
        & dotnet @dotnetArgs 2>&1 | Tee-Object -FilePath $logPath -Append | ForEach-Object { Write-Host $_ }
    }
    $code = $LASTEXITCODE
    Write-Host ("{0}: exit {1} in {2:n0}s" -f $name, $code, $sw.Elapsed.TotalSeconds) -ForegroundColor $(if ($code -eq 0) { 'Green' } else { 'Red' })
    return $code
}

$failed = $false
if ($RunTests) {
    $testArgs = @('test', $testProj, '-c', 'Release', '--nologo')
    if ($TestFilter) { $testArgs += @('--filter', $TestFilter) }
    if ((Invoke-Step 'Tests' $testArgs) -ne 0) { $failed = $true }
} elseif (-not $Version) {
    if ((Invoke-Step 'Build' @('build', $libProj, '-c', 'Release', '--nologo')) -ne 0) { $failed = $true }
}

if ($Version -and -not $failed) {
    $major = [regex]::Match($Version, '^(\d+)').Groups[1].Value
    $release = [regex]::Match($Version, '^(\d+\.\d+\.\d+)').Groups[1].Value
    $buildArgs = @('build', $libProj, '-c', 'Release', '--nologo',
        "-p:Version=$Version", "-p:FileVersion=$release.0", "-p:AssemblyVersion=$major.0.0")
    if ((Invoke-Step "Versioned build $Version" $buildArgs) -ne 0) { $failed = $true }
}

if ($failed) {
    Write-Host "FAILED - nothing deployed. Log: $logPath" -ForegroundColor Red
    exit 1
}

$binDir = Join-Path $forkRoot 'src/Parquet/bin/Release/net10.0'
if ($Deploy) {
    $dest = Join-Path $forkRoot 'BinariesForProteoWizard'
    foreach ($ext in 'dll', 'pdb', 'xml') {
        Copy-Item (Join-Path $binDir "Parquet.$ext") (Join-Path $dest "Parquet.$ext") -Force
    }
    Write-Host "Deployed Parquet.dll/.pdb/.xml to $dest" -ForegroundColor Green
}
if ($PwizRoot) {
    $dest = Join-Path $PwizRoot 'pwiz_tools/Shared/Lib/Parquet'
    if (-not (Test-Path $dest)) {
        Write-Error "Not found: $dest"
        exit 1
    }
    foreach ($ext in 'dll', 'xml') {
        Copy-Item (Join-Path $binDir "Parquet.$ext") (Join-Path $dest "Parquet.$ext") -Force
    }
    Write-Host "Deployed Parquet.dll/.xml to $dest" -ForegroundColor Green
}
if ($Version) {
    $info = [System.Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $binDir 'Parquet.dll'))
    Write-Host "Built Parquet.dll ProductVersion=$($info.ProductVersion) FileVersion=$($info.FileVersion)"
}
Write-Host "OK. Log: $logPath" -ForegroundColor Green
exit 0

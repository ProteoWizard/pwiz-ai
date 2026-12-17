# DIA-NN over one large cohort (SEA-AD 82, TDP-43 163, CHS 446) from .raw, with a perfviz-compatible log.
#
# The general form of the CHS launcher of 2026-12-04 (Start-ChsDiann-perf.ps1 on the lab share): the same DIA-NN
# arguments as every SEA-AD / TDP-43 / CHS .raw arm of TODO-20261030_osprey_scoring_library.md, all files in ONE
# search (experiment-level q over every run is the measurement), the file list passed in a --cfg file because 446
# "--f <path>" arguments exceed Windows' 32,767-character command line.
#
# Guards, each of which stops the run before DIA-NN starts:
#   * the number of .raw selected equals -ExpectedFiles; with -ManifestTsv (name<TAB>bytes) every listed file must
#     also be present at the listed size (a .raw still copying opens and then fails as "Corrupt RAW file");
#   * the peptide FASTA matches -FastaSha256;
#   * the predicted library exists, or is predicted first into -SpecLibDir (about 6 minutes) and reused by later
#     cohorts: prediction depends only on the FASTA and the filter flags.
#
# The search writes two logs as DIA-NN prints: search.log (DIA-NN's text, unchanged) and search.perf.log, the same
# lines as [yyyy/MM/dd HH:mm:ss]<TAB>MB<TAB>MB<TAB>message, both memory columns diann.exe's private bytes, plus a
# [DISK] line every 60 s for the run folder's size and [TASK] lines for DIA-NN's phases. Read it with
#   python C:\proj\ai\scripts\perfviz.py <dir>\search.perf.log --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]" --png x.png
#
# diann.exe is opted out of efficiency-core scheduling when it starts (ai/scripts/Set-HighQos.ps1): launched with a
# hidden window on a hybrid CPU it otherwise runs on the E-cores only (long-running-jobs-guide.md).
#
# Example:
#   pwsh -File Run-DiannCohort.ps1 -Name seaad -RawDir D:\test\osprey-runs\sea-ad\raw -ExpectedFiles 82 `
#       -Fasta <...>\target_entrapment_peptides.fasta -FastaSha256 22E3... -SpecLibDir D:\test\osprey-runs\diann-lib\split-sized `
#       -OutDir D:\test\osprey-runs\sea-ad\runs\perfviz\diann-split-sized-82-uw25 -WhatIf
#requires -Version 7
param(
    [Parameter(Mandatory)] [string]$Name,                  # label in the launcher log
    [Parameter(Mandatory)] [string]$RawDir,
    [Parameter(Mandatory)] [int]$ExpectedFiles,
    [string]$ExcludePattern,                               # regex on the file name, e.g. '-bad\.raw$'
    [int]$NumFiles = 0,                                    # the first N in name order, for a smoke test (0 = all)
    [string]$ManifestTsv,                                  # optional name<TAB>bytes list every file must match
    [Parameter(Mandatory)] [string]$Fasta,                 # the arm's target + entrapment peptide FASTA
    [Parameter(Mandatory)] [string]$FastaSha256,
    [Parameter(Mandatory)] [string]$SpecLibDir,            # holds (or receives) library.predicted.speclib
    [Parameter(Mandatory)] [string]$OutDir,
    [string]$Diann = (Join-Path ($env:OSPREYDEV_DIANN_DIR ?? 'C:\DIA-NN') '2.7.0\diann.exe'),
    [int]$Threads = [Environment]::ProcessorCount,
    [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
$highQos = Join-Path $PSScriptRoot '..\..\Set-HighQos.ps1'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$log = Join-Path $OutDir 'launcher.log'
function Say([string]$m) { $line = "$(Get-Date -Format s) $m"; Write-Host $line; $line | Add-Content $log }

# --- inputs -------------------------------------------------------------------
if (-not (Test-Path $Diann)) { Say "ABORT diann.exe not found: $Diann"; exit 1 }
$raws = @(Get-ChildItem $RawDir -Filter *.raw | Where-Object { -not $ExcludePattern -or $_.Name -notmatch $ExcludePattern } |
    Sort-Object Name)
if ($NumFiles -gt 0) { $raws = @($raws | Select-Object -First $NumFiles) }
if ($raws.Count -ne $ExpectedFiles) { Say "ABORT $($raws.Count) .raw selected in $RawDir, expected $ExpectedFiles"; exit 1 }
if ($ManifestTsv) {
    $expected = @{}
    foreach ($line in Get-Content $ManifestTsv) {
        $n, $bytes = $line -split "`t"
        if ($n -like '*.raw') { $expected[$n] = [int64]$bytes }
    }
    $short = @($expected.Keys | Sort-Object | Where-Object { -not (Test-Path "$RawDir\$_") -or (Get-Item "$RawDir\$_").Length -ne $expected[$_] })
    if ($expected.Count -ne $ExpectedFiles -or $short.Count) {
        Say "ABORT manifest lists $($expected.Count) .raw, $($short.Count) missing or short in $RawDir (first: $($short | Select-Object -First 1))"
        exit 1
    }
    Say "raw files: $($raws.Count), every size matches $ManifestTsv"
} else {
    Say ("raw files: {0}, {1:F1} GB in {2}" -f $raws.Count, (($raws | Measure-Object Length -Sum).Sum / 1GB), $RawDir)
}
$have = (Get-FileHash $Fasta -Algorithm SHA256).Hash
if ($have -ne $FastaSha256) { Say "ABORT FASTA checksum $have, expected $FastaSha256"; exit 1 }
Say "FASTA verified ($have)"

# --- DIA-NN with a perfviz-compatible log (Invoke-DiannStamped of Start-ChsDiann-perf.ps1) ----------------------
function Invoke-DiannStamped([string]$Exe, [string[]]$ExeArgs, [string]$Dir, [string]$RawLog, [string]$PerfLog,
        [int]$SampleSeconds = 60) {
    $utf8 = [Text.UTF8Encoding]::new($false)
    $open = { param($p) $w = [IO.StreamWriter]::new([IO.FileStream]::new($p, 'Create', 'Write', 'ReadWrite'), $utf8)
        $w.AutoFlush = $true; $w }
    $raw = & $open $RawLog
    $perf = [IO.TextWriter]::Synchronized((& $open $PerfLog))
    $state = [hashtable]::Synchronized(@{ Mb = 0; Done = $false })
    $dirGb = { param($d) $sum = 0L
        foreach ($f in [IO.Directory]::EnumerateFiles($d)) { try { $sum += ([IO.FileInfo]$f).Length } catch { } }
        $sum / 1GB }
    $baseGb = & $dirGb $Dir
    $drive = [IO.Path]::GetPathRoot($Dir).TrimEnd('\')
    $sampler = Start-ThreadJob -ArgumentList $perf, $state, $Dir, $baseGb, $drive, $SampleSeconds, $PID, $highQos -ScriptBlock {
        param($perf, $state, $dir, $baseGb, $drive, $seconds, $parent, $highQos)
        $proc = $null; $quants = -1; $next = [DateTime]::Now
        while (-not $state.Done) {
            Start-Sleep -Milliseconds 500
            try {
                if (-not $proc) {
                    $c = Get-CimInstance Win32_Process -Filter "ParentProcessId=$parent AND Name='diann.exe'" |
                        Select-Object -First 1
                    if ($c) {
                        $proc = [Diagnostics.Process]::GetProcessById([int]$c.ProcessId)
                        $q = (pwsh -NoProfile -File $highQos -ProcessId $proc.Id *>&1 | Out-String).Trim() -replace '\s*\r?\n\s*', '; '
                        $perf.WriteLine(('[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now) + "`t0`t0`t[QOS] $q")
                    }
                }
                if ($proc) { $proc.Refresh(); if (-not $proc.HasExited) { $state.Mb = [long]($proc.PrivateMemorySize64 / 1MB) } }
                if ([DateTime]::Now -lt $next) { continue }
                $next = [DateTime]::Now.AddSeconds($seconds)
                $sum = 0L; $n = 0
                foreach ($f in [IO.Directory]::EnumerateFiles($dir)) {
                    try { $sum += ([IO.FileInfo]$f).Length } catch { }
                    if ($f.EndsWith('.quant')) { $n++ }
                }
                $stamp = '[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now
                $mb = $state.Mb
                $used = ($sum / 1GB) - $baseGb
                $free = [IO.DriveInfo]::new($drive).AvailableFreeSpace / 1GB
                $perf.WriteLine(("{0}`t{1}`t{1}`t[DISK] used: {2}{3:F2} GB since start, {4:F2} GB free on {5}" -f
                    $stamp, $mb, $(if ($used -ge 0) { '+' } else { '-' }), [Math]::Abs($used), $free, $drive))
                if ($n -ne $quants) { $quants = $n; $perf.WriteLine("$stamp`t$mb`t$mb`t[FILES] $n .quant written") }
            } catch { }
        }
    }
    $emit = { param($msg) $perf.WriteLine(('[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now) + "`t$($state.Mb)`t$($state.Mb)`t$msg") }
    $rc = -1
    try {
        & $emit '[TASK] Load:starting'
        & $Exe @ExeArgs *>&1 | ForEach-Object {
            $line = "$_"
            $raw.WriteLine($line)
            if ($line -match '^First pass') { & $emit '[TASK] FirstPass:starting' }
            elseif ($line -match '^Second pass') { & $emit '[TASK] SecondPass:starting' }
            elseif ($line -match 'Cross-run analysis') { & $emit '[TASK] CrossRun:starting' }
            if ($line.Trim()) { & $emit $line }
        }
        $rc = $LASTEXITCODE
        & $emit "[TASK] Exit:starting"
        & $emit "diann exit code $rc"
    }
    finally {
        $state.Done = $true
        $sampler | Wait-Job -Timeout 10 | Out-Null
        $sampler | Remove-Job -Force
        $raw.Dispose(); $perf.Dispose()
    }
    $global:LASTEXITCODE = $rc
}

# --- library, then the search ---------------------------------------------------
$common = @('--min-pr-mz', '400', '--max-pr-mz', '900', '--min-pr-charge', '2', '--max-pr-charge', '3',
    '--min-fr-mz', '200', '--max-fr-mz', '1960', '--min-pep-len', '7', '--max-pep-len', '35', '--unimod4',
    '--threads', "$Threads", '--verbose', '1')
$specLib = Join-Path $SpecLibDir 'library.predicted.speclib'
if (-not (Test-Path $specLib)) {
    New-Item -ItemType Directory -Force $SpecLibDir | Out-Null
    $p = @('--fasta', $Fasta, '--cut', '', '--duplicate-proteins', '--fasta-search', '--predictor',
        '--gen-spec-lib', '--out-lib', "$SpecLibDir\library.parquet") + $common
    "$Diann $($p -join ' ')" | Set-Content "$SpecLibDir\command-predict.txt"
    if ($WhatIf) { Say "WHATIF library to be predicted into $SpecLibDir" }
    else {
        Say "START predict -> $SpecLibDir"
        $t = Get-Date
        & $Diann @p *>&1 | Set-Content "$SpecLibDir\predict.log"
        if ($LASTEXITCODE -or -not (Test-Path $specLib)) { Say "STOP: predict failed, see $SpecLibDir\predict.log"; exit 1 }
        Say ("predict done in {0:F1} min: {1}" -f ((Get-Date) - $t).TotalMinutes, $specLib)
    }
} else { Say "speclib: $specLib ($((Get-Item $specLib).Length) bytes)" }

$cfg = Join-Path $OutDir 'raw-files.cfg'
$raws | ForEach-Object { "--f $($_.FullName)" } | Set-Content $cfg
$a = @('--cfg', $cfg) + @('--lib', $specLib, '--temp', $OutDir,
    '--out', "$OutDir\report.parquet", '--qvalue', '0.05', '--matrices', '--pg-level', '0',
    '--fasta', $Fasta, '--cut', '', '--duplicate-proteins',
    '--individual-mass-acc', '--individual-windows', '--reanalyse', '--rt-profiling') + $common
"$Diann $($a -join ' ')" | Set-Content "$OutDir\command-search.txt"
$free = [math]::Round((Get-PSDrive ($OutDir.Substring(0, 1))).Free / 1GB)
if ($WhatIf) { Say "WHATIF $Name -> $OutDir (command-search.txt written; $free GB free)"; exit 0 }
foreach ($f in 'search.log', 'search.perf.log') {
    if (Test-Path "$OutDir\$f") { Say "ABORT $OutDir already holds $f; give a new -OutDir"; exit 1 }
}
Say "START diann $Name files=$($raws.Count) threads=$Threads ($free GB free)"
$t = Get-Date
Invoke-DiannStamped $Diann $a $OutDir "$OutDir\search.log" "$OutDir\search.perf.log"
$rc = $LASTEXITCODE
Say "diann $Name exit=$rc wall_s=$([int]((Get-Date) - $t).TotalSeconds)"
if ($rc -or -not (Test-Path "$OutDir\report.parquet")) { Say "STOP: diann $Name failed, see $OutDir\search.log"; exit 1 }
Say 'DONE:'
exit 0

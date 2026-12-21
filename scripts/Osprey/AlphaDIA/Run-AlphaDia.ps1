# alphaDIA over one cohort from .raw with a spectral library, with a perfviz-compatible log.
#
# Runs alphaDIA as installed in a Python environment (pip install "alphadia[stable]==<version>"), with its default
# settings except the thread count, fail_fast (a failed file stops the run instead of being skipped) and whatever
# -ConfigDict adds. The library is a long-format TSV from make_library.py; alphaDIA makes its own decoys.
#
# Writes into -OutDir: alphaDIA's own output (log.txt, frozen_config.yaml, precursors.parquet, pg.matrix..., and
# quant\<run>\psm.parquet per file), launcher.log (START, version, file count, EXIT code), search.log (console
# text) and search.perf.log: the same lines as [yyyy/MM/dd HH:mm:ss]<TAB>MB<TAB>MB<TAB>message, both memory columns
# the private bytes of the alphaDIA process tree, a [DISK] line and a [FILES] line each minute, and [TASK] lines for
# Load, Search and Output. Read it with
#   python C:\proj\ai\scripts\perfviz.py <dir>\search.perf.log --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]" --files N --png x.png
#
# -ReuseQuantFrom <quant dir>: no search; rebuild the output (protein inference, protein FDR, quantification) from
# the per-file results of an earlier run, e.g. a copy whose psm.parquet files carry another protein assignment.
#
# Example:
#   pwsh -File Run-AlphaDia.ps1 -RawDir U:\data\MacCoss\Osprey\sea-ad\raw -ExpectedFiles 82 `
#       -Library D:\test\osprey-runs\sea-ad\alphadia\lib-split-sized\library.tsv `
#       -OutDir D:\test\osprey-runs\sea-ad\alphadia\run82-split-sized
#requires -Version 7
param(
    [Parameter(Mandatory)] [string]$RawDir,
    [Parameter(Mandatory)] [int]$ExpectedFiles,
    [string]$ExcludePattern,                               # regex on the file name, e.g. '-bad\.raw$'
    [int]$NumFiles = 0,                                    # the first N in name order, for a smoke test (0 = all)
    [Parameter(Mandatory)] [string]$Library,
    [Parameter(Mandatory)] [string]$OutDir,
    [string]$ReuseQuantFrom,
    [string]$ConfigDict,                                   # extra settings as JSON, e.g. '{"fdr": {"inference_strategy": "library"}}'
    [string]$Python = 'D:\test\osprey-runs\_tools\alphadia\venv\Scripts\python.exe',
    [int]$Threads = [Environment]::ProcessorCount,
    [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$log = Join-Path $OutDir 'launcher.log'
function Say([string]$m) { $line = "$(Get-Date -Format s) $m"; Write-Host $line; $line | Add-Content $log }

$raws = @(Get-ChildItem $RawDir -Filter *.raw | Where-Object { -not $ExcludePattern -or $_.Name -notmatch $ExcludePattern } |
    Sort-Object Name)
if ($NumFiles -gt 0) { $raws = @($raws | Select-Object -First $NumFiles) }
if ($raws.Count -ne $ExpectedFiles) { Say "ABORT $($raws.Count) .raw selected in $RawDir, expected $ExpectedFiles"; exit 1 }
if (-not (Test-Path $Library)) { Say "ABORT library not found: $Library"; exit 1 }

$settings = @{ general = @{ thread_count = $Threads; fail_fast = $true } }
if ($ReuseQuantFrom) { $settings.general.reuse_quant = $true; $settings.general.reuse_quant_from = @($ReuseQuantFrom) }
$configPath = Join-Path $OutDir 'run-config.yaml'
# JSON is valid YAML, so the settings and the file list go in as one config file (446 --file arguments would
# exceed the Windows command line).
$settings.raw_paths = @($raws.FullName)
$settings | ConvertTo-Json -Depth 6 | Set-Content $configPath -Encoding utf8
$exeArgs = @('-c', 'import sys; from alphadia.cli import run; sys.exit(run())', '--config', $configPath, '--library', $Library, '--output', $OutDir)
if ($ConfigDict) { $exeArgs += @('--config-dict', $ConfigDict) }

$version = (& $Python -c 'import alphadia; print(alphadia.__version__)' 2>$null | Select-Object -Last 1)
Say "START alphadia $version files=$($raws.Count) raw=$RawDir library=$Library threads=$Threads reuse=$ReuseQuantFrom config-dict=$ConfigDict"
Say "host $env:COMPUTERNAME cpus $([Environment]::ProcessorCount) mem $([math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)) GB"
if ($WhatIf) { Say "WhatIf: $Python $($exeArgs -join ' ')"; exit 0 }

$utf8 = [Text.UTF8Encoding]::new($false)
$open = { param($p) $w = [IO.StreamWriter]::new([IO.FileStream]::new($p, 'Create', 'Write', 'ReadWrite'), $utf8)
    $w.AutoFlush = $true; $w }
$raw = & $open (Join-Path $OutDir 'search.log')
$perf = [IO.TextWriter]::Synchronized((& $open (Join-Path $OutDir 'search.perf.log')))
$state = [hashtable]::Synchronized(@{ Mb = 0; Done = $false })
$drive = [IO.Path]::GetPathRoot((Resolve-Path $OutDir).Path).TrimEnd('\')
$sampler = Start-ThreadJob -ArgumentList $perf, $state, (Resolve-Path $OutDir).Path, $drive, $PID -ScriptBlock {
    param($perf, $state, $dir, $drive, $parent)
    $files = -1; $next = [DateTime]::Now; $baseGb = $null
    $dirGb = { $sum = 0L
        foreach ($f in [IO.Directory]::EnumerateFiles($dir, '*', 'AllDirectories')) { try { $sum += ([IO.FileInfo]$f).Length } catch { } }
        $sum / 1GB }
    while (-not $state.Done) {
        Start-Sleep -Seconds 5
        try {
            # private bytes of every process below this launcher (python and any worker processes it starts)
            $all = Get-CimInstance Win32_Process -Property ProcessId, ParentProcessId, PrivatePageCount
            $kids = @{}; foreach ($p in $all) { $kids[[int]$p.ParentProcessId] += @($p) }
            $sum = 0L; $queue = [Collections.Generic.Queue[int]]::new(); $queue.Enqueue($parent); $seen = @{}
            while ($queue.Count) {
                $id = $queue.Dequeue()
                foreach ($p in $kids[$id]) {
                    if ($seen[[int]$p.ProcessId]) { continue }
                    $seen[[int]$p.ProcessId] = $true
                    $sum += [long]$p.PrivatePageCount; $queue.Enqueue([int]$p.ProcessId)
                }
            }
            $state.Mb = [long]($sum / 1MB)
            if ([DateTime]::Now -lt $next) { continue }
            $next = [DateTime]::Now.AddSeconds(60)
            $gb = & $dirGb
            if ($null -eq $baseGb) { $baseGb = $gb }
            $stamp = '[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now
            $mb = $state.Mb
            $free = [IO.DriveInfo]::new($drive).AvailableFreeSpace / 1GB
            $perf.WriteLine(("{0}`t{1}`t{1}`t[DISK] used: +{2:F2} GB since start, {3:F2} GB free on {4}" -f $stamp, $mb, ($gb - $baseGb), $free, $drive))
            $n = @([IO.Directory]::EnumerateFiles($dir, 'psm.parquet', 'AllDirectories')).Count
            if ($n -ne $files) { $files = $n; $perf.WriteLine("$stamp`t$mb`t$mb`t[FILES] $n psm.parquet written") }
        } catch { }
    }
}
$emit = { param($msg) $perf.WriteLine(('[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now) + "`t$($state.Mb)`t$($state.Mb)`t$msg") }
$rc = -1
$searching = $false
try {
    & $emit '[TASK] Load:starting'
    $env:PYTHONUNBUFFERED = '1'
    $env:PYTHONIOENCODING = 'utf-8'
    & $Python @exeArgs *>&1 | ForEach-Object {
        $line = "$_"
        $raw.WriteLine($line)
        # one Search and one Output marker per step, so a two-step run (general.mbr_step_enabled) shows both
        if ($line -match 'Starting Search Workflows') { $searching = $true; & $emit '[TASK] Search:starting' }
        elseif ($line -match 'Processing search outputs') { & $emit '[TASK] Output:starting' }
        if ($line.Trim()) { & $emit $line }
    }
    $rc = $LASTEXITCODE
    & $emit '[TASK] Exit:starting'
    & $emit "alphadia exit code $rc"
}
finally {
    $state.Done = $true
    $sampler | Wait-Job -Timeout 15 | Out-Null
    $sampler | Remove-Job -Force
    $raw.Dispose(); $perf.Dispose()
}
$psm = @(Get-ChildItem $OutDir -Recurse -Filter psm.parquet).Count
Say "EXIT $rc; $psm psm.parquet under $OutDir"
exit $rc

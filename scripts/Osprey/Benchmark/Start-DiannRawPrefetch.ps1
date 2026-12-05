# Sidecar for a running DIA-NN search whose raws are on a hard drive: holds the NEXT raw in memory while the
# current file is being searched, so DIA-NN's "Loading run" finds it already there.
#
# Why: DIA-NN memory-maps each raw and pages it in with the CPU idle. Measured 2026-12-04 on SKYLINE-DEV6
# (12 TB HDD, unfragmented 4 GB Astral raws): 39-45 s per load through the map (about 100 MB/s), 17 s for a
# sequential ReadFile of the same file (243 MB/s), 6-9 s per load with this sidecar running.
#
# How: it follows search.perf.log (written by Start-ChsDiann-perf.ps1). When DIA-NN has finished loading the
# current file ("Pre-processing"), it reads the next file sequentially AND touches it through a memory-mapped
# view, chunk by chunk, so the pages sit in this process's working set - shared with DIA-NN's own mapping of the
# file - until DIA-NN has loaded it. It holds one raw's worth of RAM (about 4 GB). File order comes from
# raw-files.cfg; after the last file it wraps to the first, for the second pass.
#
# Two things that do NOT work (both tried that night):
#   * starting the read while DIA-NN is still loading the current file: two readers on one disk, loads rose
#     from 45 s to 62-64 s;
#   * only reading the next file through the file cache, with no mapped view: the pages did not last (a 3.5 GB
#     file read back in 1.7 s, then 7 s seven seconds later, with DIA-NN's main search running).
#
# It changes when the disk is read, not what DIA-NN computes. A run with it is NOT a measurement of DIA-NN's
# own load time from that disk: say so wherever its timings are reported.
#
# Launch detached (see ai/docs/long-running-jobs-guide.md); it exits when the DIA-NN process does:
#   Start-Process pwsh -WindowStyle Hidden -ArgumentList '-NoProfile','-File',
#       'C:\proj\ai\scripts\Osprey\Benchmark\Start-DiannRawPrefetch.ps1','-DiannPid','<pid>','-Dir','<run folder>'
# Progress: one line per file in <run folder>\..\prefetch.log.
param(
    [Parameter(Mandatory)] [int]$DiannPid,
    [Parameter(Mandatory)] [string]$Dir,             # the run folder: search.perf.log and raw-files.cfg
    [string]$Out                                     # default: prefetch.log beside the run folder
)
$ErrorActionPreference = 'Stop'
if (-not $Out) { $Out = Join-Path (Split-Path $Dir -Parent) 'prefetch.log' }
function Say([string]$m) { "$(Get-Date -Format s) $m" | Add-Content $Out }
$files = @(Get-Content "$Dir\raw-files.cfg" | ForEach-Object { $_ -replace '^--f ', '' })
$proc = [Diagnostics.Process]::GetProcessById($DiannPid)
$chunk = 64MB
$buf = New-Object byte[] $chunk
$pos = 0L; $current = 0; $pass = 1; $loaded = $false
$held = $null          # @{ Key; Mmf; View } of the file pinned for the next load
$doneKey = -1
Say "START pid=$PID diann=$DiannPid files=$($files.Count) dir=$Dir"
function Release { if ($script:held) { $script:held.View.Dispose(); $script:held.Mmf.Dispose(); $script:held = $null } }
try {
    while (-not $proc.HasExited) {
        $fs = [IO.File]::Open("$Dir\search.perf.log", 'Open', 'Read', 'ReadWrite')
        [void]$fs.Seek($pos, 'Begin'); $sr = [IO.StreamReader]::new($fs)
        $text = $sr.ReadToEnd(); $pos = $fs.Position; $sr.Close()
        foreach ($m in [regex]::Matches($text, 'File #(\d+)/\d+|Pre-processing')) {
            if ($m.Value -eq 'Pre-processing') { $loaded = $true; continue }
            $n = [int]$m.Groups[1].Value
            if ($n -lt $current) { $pass++ }
            $current = $n; $loaded = $false
        }
        $key = $pass * 1000 + $current
        # DIA-NN has loaded the current file: drop the pin on it and pin the next one
        if ($current -gt 0 -and $loaded -and $key -ne $doneKey) {
            $doneKey = $key
            Release
            $next = $files[$current % $files.Count]      # 1-based current -> index of the next file; wraps for pass 2
            $sw = [Diagnostics.Stopwatch]::StartNew()
            $len = ([IO.FileInfo]$next).Length
            $in = [IO.FileStream]::new($next, 'Open', 'Read', 'ReadWrite', 1MB, [IO.FileOptions]::SequentialScan)
            # [NullString]::Value: PowerShell turns $null into "" for a string parameter, which CreateFromFile refuses
            $mmf = [IO.MemoryMappedFiles.MemoryMappedFile]::CreateFromFile($in, [NullString]::Value, 0, 'Read', 'None', $true)
            $view = $mmf.CreateViewAccessor(0, 0, 'Read')
            $off = 0L
            while ($off -lt $len) {
                $r = $in.Read($buf, 0, $chunk); if ($r -le 0) { break }
                for ($p = $off; $p -lt $off + $r; $p += 4096) { [void]$view.ReadByte($p) }
                $off += $r
            }
            $in.Close()
            $script:held = @{ Key = $key; Mmf = $mmf; View = $view }
            $ws = [Diagnostics.Process]::GetCurrentProcess().WorkingSet64 / 1GB
            Say ('pass {0} file {1} loaded: pinned {2} {3:F2} GB in {4:F0} s (working set {5:F1} GB)' -f $pass, $current, (Split-Path $next -Leaf), ($len / 1GB), $sw.Elapsed.TotalSeconds, $ws)
        }
        Start-Sleep -Seconds 3
    }
    Say 'DONE: diann exited'
}
catch { Say "STOP: $($_.Exception.Message)"; throw }
finally { Release }

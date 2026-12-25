# EncyclopeDIA over one cohort from .mzML with a .dlib library, with a perfviz-compatible log.
#
# One EncyclopeDIA search per file (its own Percolator run and per-file q), then one library export over all
# files (-libexport -a true: alignment between runs, experiment-wide peptide and protein FDR, quantification)
# into experiment.elib. EncyclopeDIA writes its results beside each input file, so the .mzML files are
# hard-linked into <OutDir>\mzml first and the source folder is left untouched (same drive required).
#
# Writes into -OutDir: mzml\ (links, EncyclopeDIA's .dia cache and per-file .elib / .encyclopedia.txt results),
# experiment.elib, launcher.log (START, version, file count, EXIT code), search.log (console text) and
# search.perf.log: the same lines as [yyyy/MM/dd HH:mm:ss]<TAB>MB<TAB>MB<TAB>message, both memory columns the
# private bytes of the Java process tree, a [DISK] and a [FILES] line each minute, and [TASK] lines for Search
# and Export. Read it with
#   python C:\proj\ai\scripts\perfviz.py <dir>\search.perf.log --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]" --files N --png x.png
#
# A rerun skips files whose per-file .elib exists, so a stopped run resumes.
# EncyclopeDIA 2 (master): -SearchArgs '-encyclopediatwo','-p',<prealignment dlib>,'-frag','HCD'
#   -ElibSuffix .encyclopedia2.txt.elib; its export from the command line needs a jar that accepts those arguments.
#
# Example:
#   pwsh -File Run-EncyclopeDia.ps1 -MzmlDir D:\test\osprey-runs\sea-ad\mzml -ExpectedFiles 82 `
#       -Library D:\test\osprey-runs\sea-ad\encyclopedia\lib-split-sized\library.dlib `
#       -Fasta D:\test\osprey-runs\sea-ad\radiant\fasta\proteins-split.fasta `
#       -OutDir D:\test\osprey-runs\sea-ad\encyclopedia\run82-split-sized
#requires -Version 7
param(
    [Parameter(Mandatory)] [string]$MzmlDir,
    [Parameter(Mandatory)] [int]$ExpectedFiles,
    [string]$ExcludePattern,                               # regex on the file name
    [int]$NumFiles = 0,                                    # the first N in name order, for a smoke test (0 = all)
    [Parameter(Mandatory)] [string]$Library,
    [Parameter(Mandatory)] [string]$Fasta,
    [Parameter(Mandatory)] [string]$OutDir,
    [string[]]$SearchArgs = @('-frag', 'HCD'),             # extra arguments for both the search and the export
    [switch]$ExportOnly,
    [string]$ElibSuffix = '.elib',                         # per-file result after the input name; EncyclopeDIA 2: .encyclopedia2.txt.elib
    [string]$Java = 'D:\test\osprey-runs\_tools\encyclopedia\jdk-21.0.13.1+2\bin\java.exe',
    [string]$Jar = 'D:\test\osprey-runs\_tools\encyclopedia\encyclopedia-4.9.19-executable.jar',
    [string]$Xmx = '100g',
    [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$log = Join-Path $OutDir 'launcher.log'
function Say([string]$m) { $line = "$(Get-Date -Format s) $m"; Write-Host $line; $line | Add-Content $log }

$mzmls = @(Get-ChildItem $MzmlDir -Filter *.mzML | Where-Object { -not $ExcludePattern -or $_.Name -notmatch $ExcludePattern } |
    Sort-Object Name)
if ($NumFiles -gt 0) { $mzmls = @($mzmls | Select-Object -First $NumFiles) }
if ($mzmls.Count -ne $ExpectedFiles) { Say "ABORT $($mzmls.Count) .mzML selected in $MzmlDir, expected $ExpectedFiles"; exit 1 }
foreach ($p in $Library, $Fasta, $Java, $Jar) { if (-not (Test-Path $p)) { Say "ABORT not found: $p"; exit 1 } }

$work = Join-Path $OutDir 'mzml'
New-Item -ItemType Directory -Force $work | Out-Null
foreach ($m in $mzmls) {
    $link = Join-Path $work $m.Name
    if (-not (Test-Path $link)) { New-Item -ItemType HardLink -Path $link -Target $m.FullName | Out-Null }
}
# The jar was built for Java 8; the JAXB flag lets its Unimod reader start on a current Java.
$jvm = @("-Xmx$Xmx", '-Dcom.sun.xml.bind.v2.bytecode.ClassTailor.noOptimize=true', '-jar', $Jar)
$version = ($Jar -replace '^.*encyclopedia-([\d.]+)-executable\.jar$', '$1')
Say "START encyclopedia $version files=$($mzmls.Count) mzml=$MzmlDir library=$Library fasta=$Fasta args=$($SearchArgs -join ' ') xmx=$Xmx exportOnly=$ExportOnly"
Say "host $env:COMPUTERNAME cpus $([Environment]::ProcessorCount) mem $([math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)) GB"
if ($WhatIf) { Say "WhatIf: $Java $($jvm -join ' ') -i <file> -l $Library -f $Fasta $($SearchArgs -join ' ')"; exit 0 }

$utf8 = [Text.UTF8Encoding]::new($false)
$open = { param($p) $w = [IO.StreamWriter]::new([IO.FileStream]::new($p, 'Append', 'Write', 'ReadWrite'), $utf8)
    $w.AutoFlush = $true; $w }
$raw = & $open (Join-Path $OutDir 'search.log')
$perf = [IO.TextWriter]::Synchronized((& $open (Join-Path $OutDir 'search.perf.log')))
$state = [hashtable]::Synchronized(@{ Mb = 0; Done = $false })
$drive = [IO.Path]::GetPathRoot((Resolve-Path $OutDir).Path).TrimEnd('\')
$sampler = Start-ThreadJob -ArgumentList $perf, $state, (Resolve-Path $OutDir).Path, $drive, $PID, $ElibSuffix -ScriptBlock {
    param($perf, $state, $dir, $drive, $parent, $suffix)
    $files = -1; $next = [DateTime]::Now; $baseGb = $null
    # hard-linked .mzML inputs are not output: count everything else
    $dirGb = { $sum = 0L
        foreach ($f in [IO.Directory]::EnumerateFiles($dir, '*', 'AllDirectories')) {
            if ($f.EndsWith('.mzML', [StringComparison]::OrdinalIgnoreCase)) { continue }
            try { $sum += ([IO.FileInfo]$f).Length } catch { } }
        $sum / 1GB }
    while (-not $state.Done) {
        Start-Sleep -Seconds 5
        try {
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
            $n = @([IO.Directory]::EnumerateFiles((Join-Path $dir 'mzml'), "*.mzML$suffix")).Count
            if ($n -ne $files) { $files = $n; $perf.WriteLine("$stamp`t$mb`t$mb`t[FILES] $n per-file elib written") }
        } catch { }
    }
}
$emit = { param($msg) $perf.WriteLine(('[{0:yyyy/MM/dd HH:mm:ss}]' -f [DateTime]::Now) + "`t$($state.Mb)`t$($state.Mb)`t$msg") }
$run = { param([string[]]$a)
    & $Java @jvm @a *>&1 | ForEach-Object { $line = "$_"; $raw.WriteLine($line); if ($line.Trim()) { & $emit $line } }
    $LASTEXITCODE }
$rc = 0
try {
    if (-not $ExportOnly) {
        & $emit '[TASK] Search:starting'
        $i = 0
        foreach ($m in $mzmls) {
            $i++
            $in = Join-Path $work $m.Name
            if (Test-Path "$in$ElibSuffix") { & $emit "File $i/$($mzmls.Count) $($m.Name): per-file elib exists, skipped"; continue }
            & $emit "File $i/$($mzmls.Count) $($m.Name): starting"
            $rc = & $run (@('-i', $in, '-l', $Library, '-f', $Fasta) + $SearchArgs)
            if ($rc -ne 0 -or -not (Test-Path "$in$ElibSuffix")) { if ($rc -eq 0) { $rc = 2 }; & $emit "File $i failed, exit $rc"; break }
        }
    }
    if ($rc -eq 0) {
        & $emit '[TASK] Export:starting'
        $rc = & $run (@('-libexport', '-a', 'true', '-i', $work, '-l', $Library, '-f', $Fasta, '-o', (Join-Path $OutDir 'experiment.elib')) + $SearchArgs)
    }
    & $emit '[TASK] Exit:starting'
    & $emit "encyclopedia exit code $rc"
}
finally {
    $state.Done = $true
    $sampler | Wait-Job -Timeout 15 | Out-Null
    $sampler | Remove-Job -Force
    $raw.Dispose(); $perf.Dispose()
}
$n = @(Get-ChildItem $work -Filter "*.mzML$ElibSuffix").Count
Say "EXIT $rc; $n per-file elib under $work; experiment.elib $(Test-Path (Join-Path $OutDir 'experiment.elib'))"
exit $rc

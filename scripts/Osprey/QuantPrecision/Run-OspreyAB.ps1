<#
.SYNOPSIS
    Searches the standard regression datasets with two Osprey builds, one search at a time.

.DESCRIPTION
    Each search uses the command line of regression.ps1's straight-through leg, plus
    --model-diagnostics / --fdrbench where the dataset has entrapment. Output goes to
    <Root>\runs\<dataset>\<old|new>\ (output.blib, osprey.log, command.txt), and each search
    appends "<dataset> <build> exit N X min" to <Root>\run-ab.log.

    Both builds are stamped with the same version (-VersionOverride, OSPREY_VERSION_OVERRIDE) so
    they share one spectra cache per acquisition under <Root>\cache\. Snapshot each build's
    output folder first (see the osprey-development skill), so a rebuild cannot change a binary
    mid-run. Never run two Osprey processes at once.

.EXAMPLE
    .\Run-OspreyAB.ps1 -Root D:\Osprey-AB -OldExe D:\test\osprey-runs\_bin\master\Osprey.exe `
        -NewExe D:\test\osprey-runs\_bin\branch\Osprey.exe
#>
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][string]$OldExe,
    [Parameter(Mandatory)][string]$NewExe,
    [ValidateSet('Stellar', 'StellarLibDecoy', 'StellarGenDecoyEntrap', 'Astral')]
    [string[]]$Dataset = @('Stellar', 'StellarLibDecoy', 'StellarGenDecoyEntrap', 'Astral'),
    [ValidateSet('old', 'new')][string[]]$Build = @('old', 'new'),
    [string]$VersionOverride = '26.1.1.334',
    [int]$Threads = 16
)
$ErrorActionPreference = 'Stop'
$data = Get-Content (Join-Path $Root 'datasets.json') -Raw | ConvertFrom-Json
$exes = @{ old = $OldExe; new = $NewExe }
$env:OSPREY_VERSION_OVERRIDE = $VersionOverride

foreach ($ds in $Dataset) {
    $spec = $data.$ds
    foreach ($b in $Build) {
        $exe = $exes[$b]
        $work = Join-Path $Root "runs\$ds\$b"
        $cache = Join-Path $Root "cache\$($spec.CacheKey)"
        New-Item -ItemType Directory -Force $work, $cache | Out-Null
        $a = @()
        foreach ($m in $spec.Mzmls) { $a += @('-i', $m) }
        $a += @('-l', $spec.Library, '-o', 'output.blib', '--resolution', $spec.Resolution,
                '--protein-fdr', '0.01', '--threads', $Threads.ToString(), '--work-dir', $work,
                '--cache-dir', $cache, '--keep-scores-parquet', '--timestamp', '--memstamp', '--perf-stats')
        if ($spec.DecoysInLibrary) { $a += '--decoys-in-library' }
        if ($spec.Manifest) { $a += @('--decoy-pairing-manifest', $spec.Manifest) }
        if ($spec.ModelDiagnostics) { $a += '--model-diagnostics' }
        if ($spec.FdrBench) { $a += @('--fdrbench', 'bench.tsv', '--fdrbench-pass', 'both') }

        $log = Join-Path $work 'osprey.log'
        Set-Content -Encoding ascii (Join-Path $work 'command.txt') ("`"$exe`" " + ($a -join ' '))
        Push-Location $work
        try {
            $sw = [Diagnostics.Stopwatch]::StartNew()
            & $exe @a 2>&1 | Out-File -Encoding utf8 $log
            $exit = $LASTEXITCODE
            $sw.Stop()
        }
        finally {
            Pop-Location
        }
        Add-Content (Join-Path $Root 'run-ab.log') ("{0} {1} {2} exit {3} {4:N1} min" -f (Get-Date -Format s), $ds, $b, $exit, $sw.Elapsed.TotalMinutes)
        if ($exit -ne 0) { throw "Osprey exited $exit ($ds $b); see $log" }
    }
}

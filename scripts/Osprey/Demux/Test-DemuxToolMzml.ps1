<#
.SYNOPSIS
    Runs Osprey.DemuxTool on one input and checks the provenance and conventions of the mzML it writes.
.DESCRIPTION
    Checks: the tool is in the software list with a version; every dataProcessing reference resolves; spectrum
    ids are unique and indexes in order; each MS2 selected ion is inside its isolation window. Exits 1 if any
    check fails. Keep the input on a local disk: the tool reads a .raw whole for its SHA-1, and the vendor
    libraries make many small reads. Vendor input needs Build-Osprey.ps1 -VendorReader.
    The whole mzML is loaded to check it, so use --filter or --cycles for a slice of a run.
.EXAMPLE
    # Staggered Astral, per-channel solve, 1,300 scans
    pwsh -File Test-DemuxToolMzml.ps1 -SourceRoot D:\Dev\pwiz-osprey-demux -In D:\data\run.raw -Out D:\out\astral.mzML -ToolArgs:"--scheme staggered --ions --threads 8 --filter 'index [60000,61299]'"
.EXAMPLE
    # ZT Scan, joint solve, three sweeps
    pwsh -File Test-DemuxToolMzml.ps1 -SourceRoot D:\Dev\pwiz-osprey-demux -In D:\data\run.wiff2 -Out D:\out\zt.mzML -ZtScanKernel -ToolArgs:"--scheme scanning --joint --layout centered:7 --ms1 joint --profile --cycles 400:402 --threads 8"
#>
param(
    [Parameter(Mandatory)][string]$SourceRoot,
    [Parameter(Mandatory)][string]$In,
    [Parameter(Mandatory)][string]$Out,
    [Parameter(Mandatory)][string]$ToolArgs,   # one string, passed as -ToolArgs:"..." (the colon matters: it starts with --);
                                               # single quotes around a value holding spaces
    [switch]$ZtScanKernel                      # adds --kernel with the committed A1 transmission profile
)
$osprey = Join-Path $SourceRoot 'pwiz_tools/Osprey'
$exe = Join-Path $osprey 'Osprey.DemuxTool/bin/x64/Release/net10.0/Osprey.DemuxTool.exe'
foreach ($path in $exe, $In) {
    if (-not (Test-Path $path)) { Write-Host "Not found: $path" -ForegroundColor Red; exit 1 }
}
$extra = @([regex]::Matches($ToolArgs, "'([^']*)'|(\S+)") | ForEach-Object { $_.Groups[1].Success ? $_.Groups[1].Value : $_.Groups[2].Value })
if ($ZtScanKernel) { $extra += '--kernel', (Join-Path $osprey 'Osprey.Test/Data/Demux/ztscan-a1-kernel.profile.tsv') }

New-Item -ItemType Directory -Force (Split-Path ([IO.Path]::GetFullPath($Out))) | Out-Null
$log = [IO.Path]::ChangeExtension($Out, '.log')
$clock = [Diagnostics.Stopwatch]::StartNew()
& $exe --in $In --out $Out @extra *> $log
$code = $LASTEXITCODE
"exit $code in $([int]$clock.Elapsed.TotalSeconds) s; log $log"
if ($code -ne 0) { Get-Content $log | Select-String 'Exception|rror' | Select-Object -First 5; exit 1 }

[xml]$doc = Get-Content $Out -Raw
$ns = [Xml.XmlNamespaceManager]::new($doc.NameTable); $ns.AddNamespace('m', 'http://psi.hupo.org/ms/mzml')
function Select-All([string]$xpath, $node = $doc) { , @($node.SelectNodes($xpath, $ns)) }

foreach ($s in (Select-All '//m:software')) { "software $($s.id) $($s.version)" }
foreach ($s in (Select-All '//m:sourceFile')) { "source $($s.name): $(@((Select-All 'm:cvParam' $s) | ForEach-Object { $_.name }) -join '; ')" }
foreach ($d in (Select-All '//m:dataProcessing')) {
    "processing $($d.id)"
    foreach ($m in (Select-All 'm:processingMethod' $d)) {
        "   $($m.order) $($m.softwareRef): $(@((Select-All 'm:cvParam|m:userParam' $m) | ForEach-Object { $_.value ? "$($_.name)=$($_.value)" : $_.name }) -join ' | ')"
    }
}

$spectra = Select-All '//m:spectrum'
$processing = @((Select-All '//m:dataProcessing') | ForEach-Object { $_.id })
$references = @((Select-All '//@dataProcessingRef|//@defaultDataProcessingRef') | ForEach-Object { $_.Value } | Select-Object -Unique)
$ids = [Collections.Generic.HashSet[string]]::new(); $misordered = 0; $outside = 0; $ms2 = 0
for ($i = 0; $i -lt $spectra.Count; $i++) {
    $q = $spectra[$i]
    [void]$ids.Add($q.id)
    if ([int]$q.index -ne $i) { $misordered++ }
    if ($q.SelectSingleNode("m:cvParam[@accession='MS:1000511']", $ns).value -ne '2') { continue }
    $ms2++
    $window = $q.SelectSingleNode('.//m:isolationWindow', $ns)
    $target, $lower, $upper = 'MS:1000827', 'MS:1000828', 'MS:1000829' | ForEach-Object { [double]$window.SelectSingleNode("m:cvParam[@accession='$_']", $ns).value }
    $ion = [double]$q.SelectSingleNode(".//m:selectedIon/m:cvParam[@accession='MS:1000744']", $ns).value
    if ($ion -lt $target - $lower -or $ion -gt $target + $upper) { $outside++ }
}
$checks = [ordered]@{
    'tool recorded with a version' = (Select-All "//m:software[@version!='' and m:cvParam[@value='Osprey.DemuxTool']]").Count -gt 0
    'tool credited with a step'    = (Select-All "//m:processingMethod[starts-with(@softwareRef,'Osprey.DemuxTool')]").Count -gt 0
    'MS2 spectra written'          = $ms2 -gt 0
    'spectrum ids unique'          = $ids.Count -eq $spectra.Count
    'indexes in order'             = $misordered -eq 0
    'processing refs resolve'      = @($references | Where-Object { $processing -notcontains $_ }).Count -eq 0
    'selected ion inside window'   = $outside -eq 0
}
"spectra $($spectra.Count), MS2 $ms2"
foreach ($c in $checks.GetEnumerator()) { "$($c.Value ? 'PASS' : 'FAIL') $($c.Key)" }
exit (@($checks.Values | Where-Object { -not $_ }).Count -gt 0 ? 1 : 0)

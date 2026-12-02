<#
.SYNOPSIS
    Writes datasets.json for an old-vs-new Osprey A/B on the four standard regression datasets.

.DESCRIPTION
    Stage the data first with the regression script of the pwiz checkout under test:

        pwsh -File <pwiz>\pwiz_tools\Osprey\regression.ps1 -Dataset All -StageOnly -NoBuild -DownloadsPath <Root>\Downloads

    That downloads osprey-testfiles-mzML-v2 into <Root>\Downloads\Perftests and derives the
    decoy-stripped entrapment library that StellarGenDecoyEntrap searches, under
    <pwiz>\pwiz_tools\Osprey\TestResults\_derived. The search settings per dataset match
    regression.ps1's straight-through leg.

.PARAMETER Root
    The A/B work folder. Every other script reads datasets.json from here.

.PARAMETER PwizRoot
    The pwiz checkout whose regression.ps1 staged the data (for the derived library).
#>
param(
    [Parameter(Mandatory)][string]$Root,
    [Parameter(Mandatory)][string]$PwizRoot
)
$ErrorActionPreference = 'Stop'
$data = Join-Path $Root 'Downloads\Perftests\osprey-testfiles-mzML-v2'
$stellar = Join-Path $data 'stellar'
$astral = Join-Path $data 'astral'
$libdecoy = Join-Path $data 'stellar-libdecoy\stellar-libdecoy-v3'
$derived = Join-Path $PwizRoot 'pwiz_tools\Osprey\TestResults\_derived\carafe_spectral_library.stellar-libdecoy-v3.nodecoy.tsv'

$stellarRuns = 20, 21, 22 | ForEach-Object { Join-Path $stellar "Ste-2024-12-02_HeLa_4mz_sDIA_400-900_$_.mzML" }
$astralRuns = 49, 55, 60 | ForEach-Object { Join-Path $astral "Ast-2024-12-05_HeLa_3mzDIA_6mIIT_400-900_$_.mzML" }

$spec = [ordered]@{
    Stellar = [ordered]@{
        Mzmls = $stellarRuns
        Library = Join-Path $stellar 'hela-filtered-SkylineAI_spectral_library.tsv'
        Resolution = 'unit'
        CacheKey = 'stellar'
        Fasta = Join-Path $stellar 'hela-filtered.fasta'
    }
    StellarLibDecoy = [ordered]@{
        Mzmls = $stellarRuns
        Library = Join-Path $libdecoy 'carafe_spectral_library.tsv'
        Resolution = 'unit'
        CacheKey = 'stellar'
        DecoysInLibrary = $true
        Manifest = Join-Path $libdecoy 'osprey_library_db_pairing.tsv'
        ModelDiagnostics = $true
    }
    StellarGenDecoyEntrap = [ordered]@{
        Mzmls = $stellarRuns
        Library = $derived
        Resolution = 'unit'
        CacheKey = 'stellar'
        Manifest = Join-Path $libdecoy 'osprey_library_db_pairing.tsv'
        ModelDiagnostics = $true
        FdrBench = $true
    }
    Astral = [ordered]@{
        Mzmls = $astralRuns
        Library = Join-Path $astral 'SkylineAI_spectral_library.tsv'
        Resolution = 'hram'
        CacheKey = 'astral'
        ModelDiagnostics = $true
        Fasta = Join-Path $astral 'uniprot_human_jan2025_yeastENO1_contam_ADpeps.fasta'
    }
}
$missing = foreach ($ds in $spec.Values) {
    foreach ($p in @($ds.Mzmls) + @($ds.Library, $ds.Manifest, $ds.Fasta)) {
        if ($p -and -not (Test-Path $p)) { $p }
    }
}
if ($missing) { throw "Not staged (run regression.ps1 -StageOnly first):`n  " + (($missing | Sort-Object -Unique) -join "`n  ") }
New-Item -ItemType Directory -Force $Root | Out-Null
$spec | ConvertTo-Json -Depth 4 | Set-Content -Encoding utf8 (Join-Path $Root 'datasets.json')
Write-Host "Wrote $(Join-Path $Root 'datasets.json')"

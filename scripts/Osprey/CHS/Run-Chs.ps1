<#
.SYNOPSIS
    Run Osprey over the CHS-SeerData cohort (UW-Floyd Lab, Seer nanoparticle plasma).

.DESCRIPTION
    A thin wrapper over ../Common/OspreyDatasetRun.psm1, like Run-SeaAd.ps1 and
    Run-Tdp43.ps1. Read README.md in this folder before a multi-hour run.

    This dataset exists in the test set for a REASON the other two cannot serve: its
    samples differ in composition from each other, which is what stresses Stage 6
    reconciliation and cross-run consensus RT. SEA-AD and TDP-43 are cohorts of
    comparable material and structurally cannot fail that way.

.PARAMETER Plates
    Which plates to search, e.g. '0059','0060','0061' for the staged 3-plate cohort.
    The source directory is FLAT - 446 files, no per-plate subfolders - and the plate is
    a digit run in the stem (EXP25033_2025us0059aX10_A.raw), so this composes an
    -IncludePattern rather than relying on the layout. Omit to search whatever is present.

.PARAMETER ProteinBoost
    best|bonus|compact|off passes --protein-boost to Osprey (#5043 and later), as in Run-Tdp43.ps1.
    Empty (the default) passes nothing, so the build's own default applies.

.EXAMPLE
    # Prove the wiring first - it prints every resolved path and the exact command line
    .\Run-Chs.ps1 -Plates 0059 -NumFiles 2 -WhatIf

.EXAMPLE
    # The staged 3-plate cohort
    .\Run-Chs.ps1 -Plates 0059,0060,0061 -DecoyMode libdecoy -Ratio 1.0 -Pass2Mode protein-compact

.EXAMPLE
    # Pay for the diagnostics AFTER a run that finished without them (P16). -LinkThroughTask is
    # what makes this a re-entry rather than a re-analysis: it stages each stage's OWN outputs
    # (each carrying its embedded validity stamp), so every pass sees that it has already run and
    # folds its report instead of recomputing it. Without the switch those outputs are absent,
    # the passes recompute, and the RIGHT report appears hours later with nothing in the artifact
    # to say so.
    .\Run-Chs.ps1 -Plates 0059,0060,0061 -Task ModelDiagnostics -LinkThroughTask `
        -LinkFrom D:\test\osprey-runs\chs-seer\runs\<a completed run> -WhatIf
#>
#requires -Version 7
param(
    [string[]]$Plates,
    [ValidateSet('libdecoy', 'gendecoy')] [string]$DecoyMode = 'libdecoy',
    [string]$Ratio = '1.0',
    [ValidateSet('default', 'transfer', 'transfer-compete', 'protein-compact')]
    [string]$Pass2Mode = 'default',
    [ValidateSet('precursor', 'peptide', 'both')] [string]$FdrLevel = 'precursor',
    [ValidateSet('', 'best', 'bonus', 'compact', 'off')] [string]$ProteinBoost = '',
    # --decoy-method for decoys Osprey generates (-DecoyMode gendecoy); empty is the exe default (reverse).
    [ValidateSet('', 'reverse', 'swap')] [string]$DecoyMethod = '',
    # --fragment-tolerance <ppm> (initial; 0 = exe default) and --no-prefilter; see OspreyDatasetRun.psm1.
    [double]$FragmentTolerance = 0,
    [switch]$NoPrefilter,
    [switch]$PickProduct,
    [switch]$LogMemory,
    [string]$ExperimentAgg = '',
    [ValidateSet('run', 'experiment')] [string]$QualifyBy = 'run',
    [int]$NumFiles,
    [int]$SkipFirstFiles = 0,
    [int]$EveryNthFile = 1,
    [string]$ExcludePattern,
    [string]$IncludePattern,
    [int]$Threads = 30,
    [int]$ParallelFiles = 0,
    [int]$ParallelFilesCaching = 0,
    [int]$ParallelFilesScoring = 0,
    [int]$ParallelFilesRescoring = 0,
    # The spectra-cache options the module forwards (as Run-SeaAd.ps1 has them): -SpectraCache off reads each
    # .raw directly and writes no .spectra.bin (point -DataDir at a folder of .raw WITHOUT caches, since an
    # existing cache is read either way); -ReadAhead / -ReadThreads set OSPREY_READ_AHEAD / OSPREY_READ_THREADS
    # (-1 leaves them unset); -CacheDir is --cache-dir.
    [ValidateSet('', 'on', 'off')] [string]$SpectraCache = '',
    [ValidateRange(-1, 64)] [int]$ReadAhead = -1,
    [ValidateRange(-1, 64)] [int]$ReadThreads = -1,
    [string]$CacheDir,
    # Which delivered library set under -LibraryDir to search: '' is the original 'target+decoy+entrapment',
    # '20260817' is 'target+decoy+entrapment-20260817' (the module's Resolve-LibraryVariant). The original set
    # is refused by current Osprey (its pairing manifest lists 35 merged decoy rows as targets).
    [string]$LibraryBuild = '',
    [ValidateSet('none', '1', '2', 'both')] [string]$FdrBenchPass,
    [ValidateSet('SpectraCache', 'PerFileScoring', 'FirstPassFDR', 'PerFileRescoring',
                 'SecondPassFDR', 'ModelDiagnostics', 'TrainingExport', 'FirstPass')]
    [string]$Task,
    [switch]$LinkThroughTask,
    # Stage the link farm up to a boundary OTHER than the one -Task implies. The module has
    # always supported this; this wrapper simply never exposed it, so the only reachable beds
    # were "everything before -Task" and "everything through -Task". Needed whenever several
    # -Task runs share one directory: -Task FirstPassFDR -LinkUpTo ModelDiagnostics stages the
    # whole pipeline's artifacts (diagnostics products are in no stage's list) so a later
    # -Task SecondPassFDR can run in the same bed rather than needing a second staging pass.
    [ValidateSet('SpectraCache', 'PerFileScoring', 'FirstPassFDR', 'PerFileRescoring',
                 'SecondPassFDR', 'ModelDiagnostics', 'Features')]
    [string]$LinkUpTo,
    [string]$Tag = '',
    [string]$DataDir,
    [string]$LibraryDir,
    [string]$OutDir,
    [string]$RunsRoot,
    [string]$SourceRoot,
    [string]$Exe,
    [string[]]$LinkFrom = @(),
    [switch]$Fresh,
    [switch]$Resume,
    [switch]$NoModelDiagnostics,
    [switch]$TrainingExport,
    # Keep each run's features checkpoint for later arms (-LinkUpTo Features); see the module.
    [switch]$KeepScoresParquet,
    [switch]$NoPerfStats,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\Common\OspreyDatasetRun.psm1') -Force

# -Plates composes the include regex so a cohort is expressible as an ARM rather than as a
# hand-listed set of inputs. Both may be given; -IncludePattern then wins and is used as-is.
# PowerShell's -File does not pass an ARRAY: `-Plates 0059,0060,0061` arrives as the single
# string "0059,0060,0061", which joins to 'us(0059,0060,0061)' - a regex matching nothing, so
# the run dies on "matched none of the 446 .raw file(s)". -LinkFrom already splits for this
# reason; -Plates had not, and it is the parameter the README's own examples lead with.
# Splitting on both separators means the documented dot-invoked form still works unchanged.
if ($Plates) {
    $Plates = @($Plates | ForEach-Object { $_ -split '[,;]' } |
                ForEach-Object { $_.Trim() } | Where-Object { $_ } |
                ForEach-Object {
                    # Re-pad to the 4 digits the file name carries (2025us0059a). Unquoted
                    # `-Plates 0059,0060` inside a .ps1 is parsed by PowerShell as INTEGERS,
                    # which drops the leading zero before [string[]] ever sees it and composes
                    # 'us(59|60)' - a pattern matching none of the 446 files. That is the same
                    # class as the -File trap above and it fails the same way, except a chained
                    # overnight job hits it an hour in: the runner exits the host, so a
                    # launcher script sequencing this behind a gate dies with it and the run
                    # that was supposed to start overnight simply does not.
                    if ($_ -match '^\d+$') { $_.PadLeft(4, '0') } else { $_ }
                })
}
if ($Plates -and -not $IncludePattern) {
    $IncludePattern = 'us(' + ($Plates -join '|') + ')'
    $null = $PSBoundParameters.Remove('Plates')
    $PSBoundParameters['IncludePattern'] = $IncludePattern
    # The run directory name carries the file COUNT but not the arm that selected them, and
    # the plates are near-identical in size (0059/0061 are both 86 files). Two single-plate
    # runs would resolve to ONE directory, where the guard rejects the second - or -Resume
    # silently overlays it on the first. Name the plates unless the caller named something.
    if (-not $Tag) {
        $Tag = '-p' + ($Plates -join '_')
        $PSBoundParameters['Tag'] = $Tag
    }
} elseif ($Plates) {
    $null = $PSBoundParameters.Remove('Plates')
}

$dataset = @{
    Key                 = 'chs'
    Name                = 'CHS-SeerData (UW-Floyd)'
    Extension           = 'raw'
    InputLabel          = 'raw dir'
    EnvDataVar          = 'OSPREYDEV_CHS_DIR'
    EnvLibVar           = 'OSPREYDEV_CHS_LIB'
    DataFallbacks       = @('D:\test\osprey-runs\chs-seer\raw')
    # No default cohort size: the plate selection is the cohort here, and a silent default
    # would make -Plates look like it had no effect.
    DefaultNumFiles     = 0
    DefaultFdrBenchPass = 'none'
    MissingCacheNote    = ('These caches are built from .raw by a VENDOR-enabled build ' +
                           '(_bin\26.1.1.233-vendor-20260822 or later). A missing one is ' +
                           'rebuilt at ~2.5 min/file; see README.md.')
    Readme              = (Join-Path $PSScriptRoot 'README.md')
}

$exitCode = Invoke-OspreyDatasetRun -Dataset $dataset @PSBoundParameters
# Propagate Osprey's exit code, so a failed run is not read as success by a harness.
if ($null -ne $exitCode) { exit $exitCode }

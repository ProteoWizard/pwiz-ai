<#
.SYNOPSIS
    Run Osprey over the SEA-AD Pilot-MTG 82-file Astral DIA set.

.DESCRIPTION
    The single runner for this dataset. It replaces the one-off harnesses that produced
    every run under D:\test\osprey-runs\sea-ad\runs on the original machine
    (run-82file-decoyarm.ps1, run-82file-gendecoy.ps1, run-pass2ab-82.ps1): they differed
    only in which decoy arm, entrapment ratio and pass-2 mode they selected, so they are
    parameters here rather than separate scripts. Running the arms through ONE script with
    identical logging is what makes them comparable.

    Everything not specific to SEA-AD now lives in ../Common/OspreyDatasetRun.psm1, shared
    with the other large-dataset runners (TDP-43). This file contributes the descriptor:
    where the data is, what the files are called, and the defaults.

    Nothing is hardcoded. Data, library and Osprey.exe are resolved (parameter, then
    environment variable, then a known fallback) and the run hard-fails with the README
    pointer if any of them cannot be found, rather than searching a wrong or empty
    directory for hours.

    See README.md in this folder for where the data lives, how to build the library
    variants, and the measured facts (wall time, disk, the --model-diagnostics OOM trap).

.PARAMETER DecoyMode
    libdecoy : the library supplies Carafe decoys; adds --decoys-in-library and the
               pairing manifest. No decoy-construction knobs. This is the reference arm.
    gendecoy : the library has NO decoy rows (stripped); Osprey generates its own.

.PARAMETER Ratio
    Entrapment ratio of the library to search, as it appears in the library folder name.
    '1.0' is the unsuffixed 1:1 set. ID yield rises as the ratio shrinks, so two arms are
    only comparable on ID counts when they share a ratio. See README.

.PARAMETER Pass2Mode
    default / transfer / transfer-compete / protein-compact, defaulting to 'default': no
    OSPREY_PASS2_QVALUE, so the binary's own pass-2 mode runs (protein-compact on master,
    transfer on #4950's follow-up). See the module's help.
    `percolator` was removed from Osprey and is no longer accepted here.

.PARAMETER PickProduct
    Use the LEGACY product-form pick instead of the learned linear model. The default is the
    learned model, matching Osprey's own default - this replaces the former -PickLda, which
    defaulted OFF and so pinned the legacy pick on every run that did not opt in. This MOVES
    THE DISCOVERY SET and is recorded in the banner and run.log, because Osprey logs nothing
    that says which pick model a run used. The module still exports OSPREY_PICK_LDA in both
    directions, so the arm is pinned rather than inherited.

.PARAMETER ProteinBest
    on|off passes --protein-best to Osprey (26.1.1.312 until #5043 replaced it with --protein-boost).
    Empty (the default) passes nothing, so the build's own default applies and older builds still run.

.PARAMETER ProteinBoost
    best|bonus|compact|off passes --protein-boost to Osprey (#5043 and later): best is the protein-best
    column with the transfer second pass, bonus the post-classifier protein bonus on each run's scores
    (builds after 2026-11-28), compact the protein-compact second pass (older builds only), off none.
    Empty (the default) passes nothing, so the build's own default applies (best for HRAM data).

.PARAMETER FeatureSet
    all|default|efficient|core passes --feature-set to Osprey: the PIN features the FDR classifier
    uses and scoring records. Empty (the default) passes nothing, so the build's own default
    applies (default for HRAM, core at unit resolution) and builds without the argument still run.
    It changes the discovery set and the scores parquet size; put it in -Tag.

.PARAMETER InputFormat
    mzML (the default) searches the mzML directory and its .spectra.bin caches. raw searches the
    82 vendor .raw files instead (OSPREYDEV_SEAAD_RAW_DIR, else the 'raw' folder beside the mzML
    directory) - the input for a --spectra-cache off measurement, which needs inputs with no
    cache beside them. Run directories are named seaad-raw-... so the two never share one.

.PARAMETER SpectraCache
    on|off passes --spectra-cache to Osprey (#5067 and later). Empty passes nothing. 'off' only
    exercises the direct read on inputs without a .spectra.bin, i.e. -InputFormat raw here.

.PARAMETER ReadAhead
    OSPREY_READ_AHEAD for --spectra-cache off: files read ahead per lane beyond the one being
    scored (Osprey's default 1). -1 leaves it unset. The knob that decides peak memory.

.PARAMETER ReadThreads
    OSPREY_READ_THREADS for --spectra-cache off (Osprey's default 2). -1 leaves it unset.

.PARAMETER ExperimentAgg
    First-pass EXPERIMENT-score aggregation. Empty (the default) means max - the best score
    over runs. 'mean-best-<N>' scores a precursor as the mean of its best N per-run scores
    (OSPREY_EXPERIMENT_AGG). This MOVES THE DISCOVERY SET, so it is recorded in the banner,
    the run.log START line, and the output-directory name.

    It has to be a PARAMETER, not an inherited environment variable: the module clears
    OSPREY_EXPERIMENT_AGG along with every other experimental lever and re-exports it only
    from this argument, so a caller that merely sets the env var before invoking this script
    gets a run silently aggregated as `max` while its directory name claims otherwise.

    Validated against '^mean-best-\d+$' HERE rather than left to Osprey: an unrecognized value
    only WARNS and falls back to max, which for a measurement flag corrupts the comparison
    instead of failing it.

.PARAMETER QualifyBy
    Which q-value qualifies a peptide as DETECTED for protein-compact's >=2-distinct-peptides
    gate: 'run' (default, the shipped behavior - the UNION of each file's 1% detections over
    every run) or 'experiment' (experiment-wide peptide q). Only meaningful with
    -Pass2Mode protein-compact.

    This MOVES THE DISCOVERY SET, so like -PickProduct and -ExperimentAgg it is a parameter rather
    than an inherited environment variable: the module clears OSPREY_PROTEIN_COMPACT_QUALIFY
    and re-exports it from this argument, and records it in the banner, the run.log START line
    and the output-directory name. At 82 files the run-level union is 12.95% false where the
    experiment-wide q is 0.79%, which is the whole point of the arm.

.PARAMETER SvmCTolerance
    First-pass SVM C-selection tolerance, exported as OSPREY_SVM_C_TOLERANCE (pwiz #4703).
    Empty (the default) leaves Osprey's own default; '0' is the strict maximum of the inner-CV
    counts that Percolator and mokapot use. Like -QualifyBy it is a parameter because the
    module strips the variable: exporting it yourself has no effect. Recorded in the banner,
    run.log and the directory name (-csel<value>).

.PARAMETER SvmCValues
    EXPERIMENTAL first-pass SVM C grid, exported as OSPREY_SVM_C_VALUES (a build that has the
    override). '0.1' fixes C for every fold and iteration. Empty leaves Osprey's grid.

.PARAMETER LibraryBuild
    Which delivered r=1.0 library set the variant is resolved from. The default '20260817' is
    'target+decoy+entrapment-20260817' (and '...-20260817-r<ratio>' / 'target+entrapment-r<ratio>-20260817-gendecoy'
    for the derived variants), the set every cross-machine comparison should use. '' selects
    the original 2026-07-27 delivery 'target+decoy+entrapment'. Ignored when -LibraryDir names a
    variant folder directly. The banner and run.log 'LibraryFile:' line record the file's size and
    write time, so runs on different machines can be checked for the same library.

.PARAMETER FdrFileLanes
    Force the FirstPassFDR file-lane count (exported as OSPREY_FDR_FILE_LANES). 0, the default,
    leaves it to Osprey's memory-based FdrLaneResolver. Lanes change wall clock and memory peak,
    never output. The module strips the variable, so exporting it yourself has no effect.
    Recorded in the banner, run.log START/DONE lines and the directory name (-fplanes<N>).
    Pair with -Task FirstPassFDR -LinkFrom <completed run> for a ~30-70 min lane A/B.

.PARAMETER LinkFrom
    Optional. Hard-link the per-file caches from a COMPLETED run over the same file set so
    this run resumes without re-parsing or re-scoring. What is linked is scoped by -Task:
    every stage STRICTLY BEFORE the task under test, never that task's own outputs, so the
    part under test is always regenerated.

    Without -Task (or with -Task FirstPassFDR) that is the Stage 1-4 set and the run resumes
    from Stage 5, which is the historical behavior. With -Task SecondPassFDR it also links
    the Stage 5 artifacts (.1st-pass.fdr_scores.bin and the analysis-wide
    <blib-stem>.1st-pass.model.json / .stratum.json / .consensus.json)
    and the Stage 6 .reconciliation.json and .scores-reconciled.parquet, because a
    --task SecondPassFDR node consumes those. Linking only the Stage 1-4 set there leaves no reconciled parquet, so the frozen
    pass-2 modes fail-fast with "could not run the frozen recompute" - a message that reads
    like a code bug rather than an under-linked input.

    This is what makes a Stage-7-only re-measurement cost ~25 min instead of the ~8.5 h a
    full 82-file run takes.

    SEVERAL sources may be given, probed in order with the first hit winning, so a cohort too
    big to score in one sitting can be scored in legs and joined once. Separate them with ';'
    in a single quoted argument - `pwsh -File` hands arguments over literally and cannot bind
    an array, so -LinkFrom a,b arrives as one string and -LinkFrom a b binds b to the NEXT
    parameter. All sources must carry the same Osprey version stamp or the run refuses to
    start, and the banner tallies what each source contributed so a leg that gave nothing is
    visible before the hours are spent rather than after.

.EXAMPLE
    # Re-measure Stage 7 alone against a completed run (~25 min, not 8.5 h).
    .\Run-SeaAd.ps1 -Task SecondPassFDR -LinkFrom D:\test\...\<completed run> -Fresh

.PARAMETER TrainingExport
    Add --training-export: PerFileRescoring writes each run's <stem>.training.parquet. To
    regenerate the exports of a finished run without re-analysis, give -Task TrainingExport
    -Resume on that run's directory instead.

.PARAMETER NoModelDiagnostics
    Turn OFF the --model-diagnostics HTML report, which is on by default here. Leave it on
    unless you have a reason: it is the only place pass-1 entrapment FDP is reported today.

.PARAMETER NoPerfStats
    Leave out --perf-stats, which is on by default here so the log carries the [PATH] /
    [COUNT] / [STAGE-WALL] lines the route checks and memory scripts read. Use it for a run
    whose purpose is to read the default log a user sees.

.PARAMETER LogMemory
    Export OSPREY_LOG_MEMORY=1 so Osprey emits its post-GC [MEM ...] probes and the
    library-fragment release lines. Each probe forces a full GC, so an arm with it is not
    comparable on wall time with one without. Off by default (the module exports 0).

.PARAMETER ProfileTo
    Run Osprey under dotTrace sampling and save the snapshot to this .dtp path. Combine with
    -Task X -LinkFrom <run> to profile one stage at cohort scale.

.PARAMETER MemoryProfileTo
    Run Osprey under dotMemory and save the workspace to this .dmw path, with a snapshot at
    each forced-GC memory boundary. Needs -LogMemory. For one or two files (-NumFiles), not a
    cohort: each snapshot of a heap of tens of GB takes minutes. Read it in the dotMemory GUI.

.PARAMETER Fresh
    Timestamp the output directory name. Use when repeating an arm you have already run:
    Osprey adopts per-file caches it finds in the output directory, so reusing one turns a
    from-scratch run into a silent resume.

.PARAMETER WhatIf
    Print the resolved paths and the full command line, then stop. Do this first on a new
    machine - it is the cheap way to confirm everything resolved to what you expect
    before committing to a multi-hour run.

.EXAMPLE
    # Prove the wiring on a new machine before trusting it at 82 files.
    .\Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0 -NumFiles 2 -WhatIf

.EXAMPLE
    # Mike's recommended configuration (see peak-model-training.md and the pass-2 TODO).
    .\Run-SeaAd.ps1 -Pass2Mode protein-compact
#>
#requires -Version 7
param(
    [ValidateSet('libdecoy', 'gendecoy')] [string]$DecoyMode = 'libdecoy',
    [string]$Ratio = '1.0',
    [ValidateSet('default', 'transfer', 'transfer-compete', 'protein-compact')]
    [string]$Pass2Mode = 'default',
    [switch]$PickProduct,
    [switch]$LogMemory,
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
    [ValidateSet('SpectraCache','PerFileScoring','FirstPassFDR','PerFileRescoring',
                 'CompactPerFileRescoring','SecondPassFDR','ModelDiagnostics','TrainingExport','FirstPass')]
    [string]$Task,
    [ValidateSet('none', '1', '2', 'both')] [string]$FdrBenchPass,
    [ValidatePattern('^$|^mean-best-\d+$')] [string]$ExperimentAgg = '',
    [ValidateSet('', 'on', 'off')] [string]$ProteinBest = '',
    [ValidateSet('', 'best', 'bonus', 'compact', 'off')] [string]$ProteinBoost = '',
    # --decoy-method for decoys Osprey generates (-DecoyMode gendecoy); empty is the exe default (reverse).
    [ValidateSet('', 'reverse', 'swap')] [string]$DecoyMethod = '',
    # --fragment-tolerance <ppm> (initial; 0 = exe default) and --no-prefilter; see OspreyDatasetRun.psm1.
    [double]$FragmentTolerance = 0,
    [switch]$NoPrefilter,
    [ValidateSet('', 'all', 'default', 'efficient', 'core')] [string]$FeatureSet = '',
    [ValidateSet('run', 'experiment')] [string]$QualifyBy = 'run',
    [ValidatePattern('^$|^(0|0?\.\d+)$')] [string]$SvmCTolerance = '',
    [ValidatePattern('^$|^[0-9.eE+-]+(,[0-9.eE+-]+)*$')] [string]$SvmCValues = '',
    [ValidateRange(0, 64)] [int]$FdrFileLanes = 0,
    [ValidateSet('mzML', 'raw')] [string]$InputFormat = 'mzML',
    [ValidateSet('', 'on', 'off')] [string]$SpectraCache = '',
    [ValidateRange(-1, 64)] [int]$ReadAhead = -1,
    [ValidateRange(-1, 64)] [int]$ReadThreads = -1,
    [string]$Tag = '',
    [string]$DataDir,
    [string]$LibraryDir,
    [string]$LibraryBuild = '20260817',
    [string]$Library,
    [string]$CacheDir,
    [string]$OutDir,
    [string]$RunsRoot,
    [string]$SourceRoot,
    [string]$Exe,
    [string[]]$LinkFrom = @(),
    # Stage the link farm up to a boundary other than the one -Task implies, as Run-Chs.ps1
    # does. `-LinkUpTo SecondPassFDR` with no -Task is the ordinary run resumed at a completed
    # bed: every pre-Stage-7 artifact linked in, no --task on the command line - the shape to
    # time Stage 7 with, since -Task SecondPassFDR is the HPC merge route instead.
    [ValidateSet('SpectraCache', 'PerFileScoring', 'FirstPassFDR', 'PerFileRescoring',
                 'SecondPassFDR', 'ModelDiagnostics', 'Features')]
    [string]$LinkUpTo,
    [switch]$Fresh,
    [switch]$Resume,
    [switch]$NoModelDiagnostics,
    [switch]$TrainingExport,
    # Keep each run's features checkpoint for later arms (-LinkUpTo Features); see the module.
    [switch]$KeepScoresParquet,
    [switch]$NoPerfStats,
    [string]$ProfileTo,
    [string]$MemoryProfileTo,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\Common\OspreyDatasetRun.psm1') -Force

# Last-resort fallback, named once so the README and the code cannot drift apart.
$LAB_SHARE_MZML = 'M:\home\brendanx\data\MacCoss\SEA-AD\Astral-DIA\mzml'

$dataset = @{
    Key              = 'seaad'
    Name             = 'SEA-AD Pilot-MTG'
    Extension        = 'mzML'
    InputLabel       = 'mzML dir'
    EnvDataVar       = 'OSPREYDEV_SEAAD_DIR'
    EnvLibVar        = 'OSPREYDEV_SEAAD_LIB'
    DataFallbacks    = @($LAB_SHARE_MZML)
    DefaultNumFiles  = 82
    MissingCacheNote = 'Convert-SeaAdRaw.ps1 builds them; ~4.5 min/file uncached from HDD.'
    Readme           = (Join-Path $PSScriptRoot 'README.md')
}
if ($InputFormat -eq 'raw') {
    # The vendor files sit in 'raw' beside the mzML directory, so the dataset root (and its
    # runs\) is the same. Their own variable wins; the sibling of the mzML one is the fallback.
    $rawFallbacks = @()
    if ($env:OSPREYDEV_SEAAD_DIR) { $rawFallbacks += Join-Path (Split-Path $env:OSPREYDEV_SEAAD_DIR -Parent) 'raw' }
    $dataset.Key              = 'seaad-raw'
    $dataset.Extension        = 'raw'
    $dataset.InputLabel       = 'raw dir'
    $dataset.EnvDataVar       = 'OSPREYDEV_SEAAD_RAW_DIR'
    $dataset.DataFallbacks    = $rawFallbacks
    $dataset.MissingCacheNote = 'Expected for a --spectra-cache off measurement; with the default (on) the first run writes them.'
}
# Only the module's parameters may be splatted to it.
[void]$PSBoundParameters.Remove('InputFormat')

# @PSBoundParameters carries only what the caller passed, never this script's defaults, and the
# module's own default for -LibraryBuild is '' (the 07-27 set). Forward SEA-AD's default explicitly.
$PSBoundParameters['LibraryBuild'] = $LibraryBuild
$exitCode = Invoke-OspreyDatasetRun -Dataset $dataset @PSBoundParameters
# Propagate Osprey's exit code. Without this a failed run exits 0 and every
# caller - including an overnight harness - reads the failure as success.
if ($null -ne $exitCode) { exit $exitCode }

# Osprey Scripts

Build, test, profile, and (occasionally) cross-impl-compare Osprey.
All scripts default to `-Dataset Stellar` with `-Dataset Astral` and
`-Dataset AstralLibraryDecoy` as alternatives.  Dataset-specific paths
and resolution flags live in [`Dataset-Config.ps1`](Dataset-Config.ps1),
which also exposes project-root helpers (`Get-PwizRoot`,
`Get-OspreyExe`, etc.) so nothing here hard-codes `C:\proj`.

## Layout

```
ai/scripts/Osprey/
  README.md                     (this file)
  DIAGNOSTICS.md                env-var reference for OSPREY_DUMP_*
  PRE-COMMIT.md                 pre-commit + pre-PR validation gates

  Build-Osprey.ps1         build the .sln (+ optional tests/inspection/coverage)
  Update-OspreyResxDesigners.ps1  regenerate each Osprey .resx Designer.cs (ResGen)
  Summarize-Coverage.ps1        summarize a dotCover JSON report (whole-project)
  Run-Osprey.ps1                run Osprey or Rust osprey on a dataset
  Run-FdrBench.ps1              FDRBench entrapment-calibration driver
                                (Osprey run -> FDRBench jar -> FDP metrics)
  Dataset-Config.ps1            dataset definitions + path helpers
  Clean-TestData.ps1            wipe caches / diagnostic dumps

  Test-PerfGate.ps1             perf gate: branch vs pinned pwiz-perfbase
                                (same-session A/B, 3-rep median)
  Test-Snapshot.ps1             stage-isolated bisection (per-stage byte-equality)
  Test-Full-Regression.ps1      wrapper around Test-Snapshot (smoke/quick/full)

  Measure-Pipeline.ps1          perf table generator (Osprey-workflow.html)
  Measure-LibraryLoad.ps1       time one library load (.tsv/.blib parse or cache read) per rep; A/B two exe snapshots
  Profile-Osprey.ps1       dotTrace wrapper for Osprey
  Profile-Stage5.sh             isolated Stage 5 profile (WSL)
  Combine-Stage5-Profile.ps1    merge dotTrace + samply outputs into a table
  samply-to-csv.py              samply JSON -> flat per-function CSV

  Carafe/                       build spectral libraries from a protein FASTA
    README.md                   driver usage + per-machine configuration
    Run-CarafeOspreyWorkflow.ps1  6-stage Carafe + Osprey library build
    tools/                      natural-entrapment generator, m/z occupancy

  Library/                      derive variants of an existing library (no Carafe)
    Build-EntrapmentVariant.py  entrapment-ratio subset / gendecoy strip, streamed

  SubsetData/                   regenerate Osprey.Test's small real-data zips (README.md)

  Benchmark/                    Osprey vs DIA-NN on the Stellar / Astral test data, each tool
                                predicting its own library from the FASTA
    Run-DiannComparison.ps1     wall clock, library generation and search timed separately;
                                each step waits for a quiet machine and logs contention
    plot_diann_comparison.py    library and search timing figures (separate), ID overlap
    Run-DiannEntrapment.ps1     both tools on the same target + natural-entrapment peptides
    Start-DiannRawPrefetch.ps1  sidecar for a running DIA-NN search on a hard drive: holds the
                                next raw in memory so its load takes seconds (changes timing only)
    library_peptide_fasta.py    a predicted .blib's peptides as DIA-NN's peptide FASTA
    plot_entrapment.py          IDs vs entrapment FDP; overlaps at matched FDP (run,
                                experiment, protein)

  Compare/                      cross-impl bridge (used rarely now)
    README.md                   when/how to use the cross-impl gate
    Build-OspreyRust.ps1
    Compare-EndToEnd-Crossimpl.ps1
    Compare-Stage7-Crossimpl.ps1
    Compare-Blib-Crossimpl.ps1
    archive/                    historical sprint-specific tools (26 scripts)

  QuantPrecision/               old-vs-new A/B of two Osprey builds on the standard
    README.md                   datasets: IDs, entrapment FDP, and Skyline + PRISM
                                CVs (MS2-only quantification at the result's boundaries)
```

Osprey is the primary implementation; the Compare/ folder is the
bridge for the rare "did this change drift us from Rust?" question.
The rest of this README focuses on the Osprey-primary workflow.

## Build

```powershell
# Build (Release, all projects)
pwsh -File ./ai/scripts/Osprey/Build-Osprey.ps1

# Build + run all unit tests
pwsh -File ./ai/scripts/Osprey/Build-Osprey.ps1 -RunTests

# Build + ReSharper inspection (zero-warning gate). Results go to
# ai/.tmp/OspreyInspect-<checkout>.net10.0.xml, one file per checkout.
pwsh -File ./ai/scripts/Osprey/Build-Osprey.ps1 -RunInspection

# One build serves the CPU and the GPU: Osprey ships the CPU libtorch in torch\cpu and loads the
# NVIDIA CUDA runtime from a folder of its own when it is installed. To predict on the GPU
# (--device auto, the default, or gpu), download the runtime once (about 3 GB on Windows, 4 GB on Linux):
./pwiz_tools/Osprey/Osprey/bin/x64/Debug/net10.0/Osprey.exe --install-cuda-runtime
# The retired -Torch cuda switch built a second output with CUDA libtorch beside TorchSharp.dll,
# which Osprey now refuses to run with; the script cleans such an output folder once.

# Unit tests under another culture (OSPREYDEV_TEST_CULTURE): ja-JP proves assertions read
# resources, fr-FR proves program-read numbers are invariant
pwsh -File ./ai/scripts/Osprey/Build-Osprey.ps1 -RunTests -Culture fr-FR

# After editing a .resx outside Visual Studio
pwsh -File ./ai/scripts/Osprey/Update-OspreyResxDesigners.ps1 -SourceRoot <checkout>
```

See [PRE-COMMIT.md](PRE-COMMIT.md) for the full pre-commit gate.

## Coverage

`-Coverage` runs the unit tests under JetBrains dotCover and exports a
JSON report; `Summarize-Coverage.ps1` turns that JSON into a
whole-project picture (overall %, per-assembly table, most-uncovered
types, zero-coverage types). This is the measured complement to the
by-eye `/pw-test-review` — run it first to ground the review in actual
numbers.

```powershell
# Build + run all unit tests under dotCover, export coverage JSON
pwsh -File ./ai/scripts/Osprey/Build-Osprey.ps1 -Coverage

# Summarize the exported JSON (path is printed at the end of the run)
pwsh -File ./ai/scripts/Osprey/Summarize-Coverage.ps1 `
  -CoverageJsonPath ai/.tmp/osprey-coverage-<timestamp>.json
```

Coverage spans the `Osprey.*` production assemblies; the
`Osprey.Test` assembly is excluded. The `.json` and `.dcvr`
snapshot land in `ai/.tmp/`; import the `.dcvr` in Visual Studio
(ReSharper > Unit Tests > Coverage > Import from Snapshot) for
line-by-line detail. Requires the dotCover command-line tool
(`dotnet tool install -g JetBrains.dotCover.CommandLineTools`).

## Run

```powershell
# Run Osprey on Stellar single file (default)
pwsh -File ./ai/scripts/Osprey/Run-Osprey.ps1

# Astral all-files
pwsh -File ./ai/scripts/Osprey/Run-Osprey.ps1 -Dataset Astral -Files All

# Clean caches first
pwsh -File ./ai/scripts/Osprey/Run-Osprey.ps1 -Clean

# Run Rust osprey for ad-hoc comparison (optional sibling checkout)
pwsh -File ./ai/scripts/Osprey/Run-Osprey.ps1 -Tool Rust
```

## Regression

Two standing gates guard every C#-side refactor; see
[PRE-COMMIT.md](PRE-COMMIT.md) for the full gate doc.

**Correctness** -- `pwiz_tools/Osprey/regression.ps1` (in the pwiz
tree, self-contained): a straight-through run vs a committed Osprey
golden plus a resume self-consistency leg, both at 1e-9.  No Rust
checkout.  This is also the overnight TeamCity gate for Osprey PRs.

```powershell
# Routine per-change correctness gate
pwsh -File ./pwiz_tools/Osprey/regression.ps1 -Dataset Stellar
```

**Performance** -- `Test-PerfGate.ps1` (this folder): a same-session A/B
of the branch build vs the pinned `pwiz-perfbase` baseline worktree,
3-rep median, failing only on a real regression (non-overlapping noise
bands).

```powershell
# Routine per-refactor perf gate
pwsh -File ./ai/scripts/Osprey/Test-PerfGate.ps1 -Dataset Stellar
```

`Test-Full-Regression.ps1` / `Test-Snapshot.ps1` are now the
stage-isolated BISECTION tools -- run them to localize WHERE a red
`regression.ps1` diverged (per-stage SHA-256 + structured stage7/blib
comparators), not as the first-line gate.

```powershell
# Localize a divergence (~3 min smoke): Stellar single
pwsh -File ./ai/scripts/Osprey/Test-Full-Regression.ps1 -Smoke
```

## FDRBench validation (the correctness oracle)

`regression.ps1` proves the output did not *change*; the FDRBench
entrapment oracle proves the reported FDR is *correct*.  It is the gate
for any change that moves the discovery set or the reported q-values,
and it wins over cross-impl parity when they disagree.  Full doctrine +
mechanism: the "FDRBench entrapment validation" section of
[../../docs/osprey-development-guide.md](../../docs/osprey-development-guide.md).

`Run-FdrBench.ps1` runs one cell end-to-end (Osprey `--fdrbench` run ->
FDRBench jar -> `disc@1%q`, combined/paired FDP@1%q, `disc@1% true FDP`)
and needs `java` on PATH plus the FDRBench jar (auto-found under
`D:\test\fdrbench\`, or `-FdrBenchJar` / `$env:FDRBENCH_JAR`).

```powershell
# Calibrated reference (library-supplied decoys) -- expect ~0.82% Stellar
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -Dataset StellarLibraryDecoy

# Anti-conservative demonstration (Osprey-generated reverse decoys)
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -DecoySource Generated

# --protein-fdr pass-2 A/B on one binary (cell A off vs cell B on)
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -ProteinFdr '' -FragmentTolerance 0.4 -OutName A_noprotein
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -ProteinFdr 0.01 -FragmentTolerance 0.4 -OutName B_proteinfdr
```

Requires an entrapment dataset (`*LibraryDecoy`); precursor level is the
trusted path.  The zoomed q-q calibration *plots* remain a Python helper
(matplotlib, reads each cell's `fdp.csv`); the numeric gate above does
not need it.

## Library generation (Carafe)

The entrapment datasets above depend on Carafe-built libraries.  `Carafe/`
builds them from a protein FASTA instead of depending on a delivered drop,
which is also what makes the *natural* (foreign-species) entrapment variant
possible.  Recipe, prerequisites, and validation:
[../../docs/osprey-library-generation-guide.md](../../docs/osprey-library-generation-guide.md).

```powershell
# Confirm this machine has JDK 21+, carafe.jar, the peptdeep venv, Osprey.exe
pwsh -File ./ai/scripts/Osprey/Carafe/Run-CarafeOspreyWorkflow.ps1 -Preflight
```

To *derive* a variant from a library you already have (entrapment ratio subset,
decoy strip), use [`Library/Build-EntrapmentVariant.py`](Library/Build-EntrapmentVariant.py)
instead -- no Carafe, no GPU, any dataset.  For the SEA-AD/TDP-43 folder naming
the runners resolve, call it through
[`SEA-AD/New-SeaAdLibrary.ps1`](SEA-AD/New-SeaAdLibrary.ps1).

## Performance

`Test-PerfGate.ps1` (see Regression, above) is the pass/fail perf gate
for refactors.  The scripts below are for *characterizing* perf, not
gating: `Measure-Pipeline.ps1` generates the cross-impl Osprey-workflow.html
table, and the profilers attribute time within a stage.

```powershell
# Refresh the Osprey-workflow.html perf table (3 reps median, both impls)
pwsh -File ./ai/scripts/Osprey/Measure-Pipeline.ps1 -Dataset Both -Tool Both -Repeats 3

# Osprey-only Stage 5 profile (dotTrace sampling)
pwsh -File ./ai/scripts/Osprey/Profile-Osprey.ps1 -Dataset Astral -Stage Scoring

# Full Stage 5 cross-impl profile (WSL dotTrace + samply)
wsl bash ./ai/scripts/Osprey/Profile-Stage5.sh
pwsh -File ./ai/scripts/Osprey/Combine-Stage5-Profile.ps1 -CsharpDtp ... -RustJson ...
```

## Test Data

| Dataset | Default Directory | Library | Resolution | Files |
|---|---|---|---|---|
| Stellar | `D:\test\osprey-runs\stellar\` | `hela-filtered-SkylineAI_spectral_library.tsv` | `unit` | 20, 21, 22 |
| Astral  | `D:\test\osprey-runs\astral\`  | `SkylineAI_spectral_library.tsv` | `hram` | 49, 55, 60 |
| AstralLibraryDecoy | `D:\test\osprey-runs\astral-libdecoy\` | `SkylineAI_entrapment_carafe_spectral_library.tsv` | `hram` | 49, 55, 60 |

For unit tests, `Osprey.Test/TestData` holds `StellarSubset.zip` and `AstralSubset.zip`: one
isolation window x a few minutes of these runs, which `SubsetPipelineTest` runs through the whole
pipeline in-process in seconds. `SubsetData/build_subset.py` regenerates them.

Override the base via `-TestBaseDir`, `$env:OSPREYDEV_TEST_BASE_DIR`,
or rely on the default.  Stellar requires `--resolution unit`;
Astral requires `--resolution hram` --- all scripts forward this
automatically via Dataset-Config.

## Cross-impl Bridge

Rarely needed now that Osprey is the primary implementation.
See [Compare/README.md](Compare/README.md) for when to invoke the
1e-9 parity gate, and how to opt in to the historical bisection
tools archived under `Compare/archive/`.

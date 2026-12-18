# TODO-20261217_pluggable_peak_algorithms.md

## Branch Information
- **Branch**: `Skyline/work/20261217_pluggable_peak_algorithms` (pushed)
- **Base**: `master`
- **Created**: 2026-12-17
- **Status**: In Progress - step 1 partly done (contract + built-in integrator committed); seams not started
- **Module**: `skyline`
- **PR**: (pending)
- **Related**:
  - [[TODO-20260902_pluggable_peak_detection_normalization]] - the September start on the same idea, on a
    branch cut from the old `net8_port` tip (now merged to master as a squash, so that branch is stale).
    Its uncommitted `pwiz_tools/Shared/Algorithms` contract draft (normalization and rollup) was carried
    into this branch and is the starting point here. That TODO's decisions still hold unless a 2026-12-17
    decision below replaces them. It deferred peak detection; this TODO takes it up.
  - [[TODO-20260329_rt_loess_normalization]] / PR [#4170](https://github.com/ProteoWizard/pwiz/pull/4170) -
    cherry-pick source for reference normalization algorithms and parity tests (do not merge).
  - PR [#5126](https://github.com/ProteoWizard/pwiz/pull/5126) (`Skyline/work/20261204_tool_min_skyline_version`) -
    adds `tool-inf/tool.json`. Plug-ins are to be distributed as external tools; an `algorithms` section in
    that file is proposed below. Step 6 depends on it landing.
  - `Skyline/work/20261130_skyline_algorithms` - adds `pwiz_tools/Shared/SkylineAlgorithms` (Skyline's own
    algorithms as a dependency-free package for PRISM). Moving the managed peak finder out of
    `Shared/Common/PeakFinding` belongs there, not here; do not move it on this branch.
- **Skills to load**: `/skyline-development`, `/version-control` before any commit.

## Objective

Let algorithms packaged in a separate DLL do Skyline's peak detection, background estimation, peak area
calculation, peak scoring and normalization/rollup, chosen by settings in the document. Sources of the
first external implementations: `maccoss/datum` (peak detection, background, integration; .NET 8) and
`maccoss/skyline-prism` `dotnet/src/SkylinePrism.Core` (normalization, rollup, batch correction; .NET 10).
Those algorithms may be reshaped to fit the interfaces.

## Decisions (Nick, 2026-12-17)

1. **Peak detection is per peptide**: one call gets every precursor and transition of a peptide in one run
   and returns candidate peaks with boundaries per precursor. It replaces both the per-transition
   find/merge (`ChromDataSet.PickChromatogramPeaks`) and the cross-precursor reconciliation
   (`PeptideChromDataSets.PickPeptidePeaks`). Eventually a detector may look at many peptides at once;
   the contract reserves `IRunPeakDetector` for that.
2. **Peak scoring is separate from peak detection.** Any scorer can be used with any detector, whether or
   not the combination makes sense. Detectors return unranked candidates; a scorer picks the best.
3. **Extra per-peak information**: the place for it is new "score" types. Score names in the `.skyd` are
   currently `DetailedPeakFeatureCalculator` class names but can be arbitrary strings. In general do NOT
   store extra per-peak information in the `.skyd`; calculate it on the fly and store it in the document.
4. **Distribution**: the same way as external tools. PR #5126's `tool.json` may also carry information
   about the algorithms.
5. **Scope**: everything (chromatogram-level and matrix-level) is in the first release.

Carried over from the September TODO: contract lives in `pwiz_tools/Shared/Algorithms` (assembly and
namespace `pwiz.Algorithms`, no "Skyline" in the name), `netstandard2.0`, records, no dependencies;
in-process loading; identity in saved files = library `Name` + algorithm `Name`; parameters declared by
descriptors and passed as strings; matrix values are log2 with NaN for missing.

## Design summary

Two families of interface in one contract assembly.

**Chromatogram level** (hot path: once per peptide per run, called from up to 4 threads per file, several
files at once). Each `IAlgorithm` is a factory: the host calls `Create...(parameters)` once and reuses the
configured, immutable, thread-safe instance.

| Algorithm interface | Instance | Input | Output |
|---|---|---|---|
| `IPeakDetectionAlgorithm` | `IPeakDetector` (optionally `IRunPeakDetector`) | `PeptideChromatograms` | unranked `PeakCandidate`s, one `PrecursorPeak` per precursor |
| `IBackgroundAlgorithm` | `IBackgroundEstimator` | one `Chromatogram` + `PeakBounds` | baseline `float[]` (not a subtracted trace) |
| `IPeakIntegrationAlgorithm` | `IPeakIntegrator` | `PeakIntegrationInput` (peptide, precursor index, peak, baselines) | `PeakMeasurement` per transition, with optional declared extra `Values` |
| `IPeakScoreAlgorithm` | `IPeakScorer` | `PeakScoringInput` (peptide, candidate, measurements) | one `float` |

Contract rules: times in minutes; boundaries are times, never indices, and need not sit on a sample point;
areas in intensity x minutes with background removed (host converts to its own units); deterministic;
an unmeasurable peak is `PeakFlags.not_quantifiable`, not an exception or a silent NaN. Each algorithm
declares `ChromatogramSampling` (`as_acquired` or `shared_uniform_grid` = what `EvenlySpaceTimes` does now).

**Matrix level** (once per document state): `INormalizationAlgorithm` (covers batch correction too) and
`IRollupAlgorithm` over `AbundanceMatrix`, from the September draft.

### Where each attaches in Skyline (surveyed on master 2026-12-17)

- Import per peptide: `PeptideChromDataSets.PickChromatogramPeaks` (`Model/Results/PeptideChromData.cs`).
  Detector plug-in replaces the `chromDataSet.PickChromatogramPeaks` loop and `PickPeptidePeaks`; each
  `PrecursorPeak` is wrapped in an `IFoundPeak` adapter that keeps exact times and exposes nearest indices.
- Integration: `PeakIntegrator.IntegrateFoundPeak` (import) and `IntegratePeak` (manual integration,
  imputation, reintegration, via `TransitionGroupIntegrator.CalcPeak`). Skyline calls per transition; compute
  the precursor result once per bounds and cache it in `PeakGroupIntegrator` (as `MedianPeakShape` is).
  `PeakIntegrator.HasBackgroundSubtraction` (none for triggered acquisition and DDA fragments) stays host policy.
- Scores: `PeakFeatureCalculator.CALCULATORS` is a fixed list of 28; `FeatureNames` resolves cache header
  strings back to types and yields null for unknown names, which then reaches `Activator.CreateInstance(null)`
  in the `ChromCacheBuilder` constructor. Import-time best-peak choice is hard-wired to
  `LegacyScoringModel.DEFAULT_MODEL` (`PeptideChromDataPeakList` constructor).
- Reintegration (`MProphetResultsHandler` / `ReintegrateResultsHandler`) only chooses among the stored
  candidates (max 10), so a detector must return several candidates.
- The cache is not keyed on settings. "Rescore" (`MeasuredResults.ChangeRecalcStatus`) re-runs the whole
  picking pipeline from cached chromatograms; that is how a changed algorithm gets applied.
- `ChromPeak` stores start/end as float times, so fractional boundaries need no cache format change.
- Normalization: `NormalizationMethod` has a private constructor and is applied by if/else in
  `NormalizedValueCalculator.TryGetDenominator` and `PeptideQuantifier`; it is one denominator per file,
  so matrix methods need a second, matrix-lookup path cached like `NormalizationData`.

### Proposed, not yet agreed

- **Import-time scorer** becomes a document setting: the default legacy model or one named score.
- **Provenance in the document, not the cache**: each result file's entry in the `.sky` records the
  algorithm identities, versions and parameters in effect at import/rescore; a mismatch with current
  settings is shown and prompts for Rescore. No `.skyd` format change.
- **Extra integrator values** are computed for the chosen peak during results update and stored in the
  `.sky`; this forces reading chromatograms on every results update when the integrator declares any.
- **`tool.json` `algorithms` section** (id, kind, assembly, type, localized names, parameters). Open
  against the September decision that metadata comes from code (`IAlgorithmLibrary`): likely answer is
  code as the source of truth with the manifest section generated at build time by the tool build package.
  An in-process algorithm DLL must target a runtime Skyline itself runs on (no downloaded runtime), and a
  zip may hold algorithms and no menu items - check both against #5126.
- **Missing plug-in**: document opens and shows stored peaks; import, Rescore and manual integration stop
  with a message naming the library. No silent fallback to the built-in integrator.

## Tasks

### Step 1 - Contract assembly and built-in implementations
- [x] Branch from master; carry over the September `pwiz_tools/Shared/Algorithms` draft
- [x] Add chromatogram-level contract types (`Chromatogram`, `PrecursorChromatograms`, `PeptideChromatograms`,
  `PeakContext`, `PeakBounds`, `PrecursorPeak`, `PeakCandidate`, `PeakMeasurement`, the four algorithm
  interfaces, `IRunPeakDetector`); contract version 0.2. Project builds with 0 warnings and is in `Skyline.sln`
- [x] Baseline: full Skyline build on the branch passes. Still to find: the peak-picking and scoring tests that will guard
  the default path (find them: `TestData/Results`, `PeakFinding`, mProphet/scoring tests)
- [x] Reference `Algorithms.csproj` from `Skyline.csproj` (done). Partly done: adapters between Skyline types
  (`ChromData`, `TimeIntensities`, `IFoundPeak`, `ChromPeak`) and the contract types
- [ ] Express Skyline's current integration and background as contract implementations; default path must
  stay byte-identical (existing documents import to identical `.skyd` peaks)
- [ ] Contract-level unit tests

### Step 2 - Score names as strings
- [x] `FeatureNames` / `MeasuredResults.CachedScoreNames` / `ChromCacheBuilder` tolerate unknown score
  names (`UnknownPeakFeatureCalculator` keeps the score's place and yields NaN); scoring model XML
  (`FeatureCalculator`) identifies calculators by name
- [ ] A scoring model that names a score which is not available still fails to deserialize (clear message,
  but the document does not open). Decide in step 5 whether such a document should open with the model disabled

### Step 3 - Integrator and background seam
- [x] Route `PeakIntegrator.IntegrateFoundPeak` / `IntegratePeak` through the selected integrator
  (`TransitionIntegration.PeakIntegrator`, XML `peak_integrator`, document format 26.12, `AlgorithmRegistry`)
- [x] Background estimator setting (`TransitionIntegration.BackgroundEstimator`, XML `background_estimator`)
  and passing `Baselines`; built-in `Skyline/trapezoid` integrator (`BaselinePeakIntegrationAlgorithm`) which
  takes away the baseline it is given
- [ ] A background method named together with an integrator that handles background itself is silently
  ignored; the settings UI should not offer the combination
- [ ] Changing the setting does not re-measure existing peaks; needs Rescore or the provenance check of step 6
- [ ] Settings UI and CLI for the integrator (step 6)
- [ ] Extra values stored with the chosen peak in the document; report columns

### Step 4 - Per-peptide detector seam
- [ ] Review every reader of `IFoundPeak.StartIndex`/`EndIndex`/`TimeIndex` and `IDetailedPeakData` indices
  for the assumption that boundaries sit on grid points
- [x] Plug-in branch in `PeptideChromDataSets.PickChromatogramPeaks` (`TransitionIntegration.PeakDetector`,
  XML `peak_detector`, `AlgorithmPeakDetection`)
- [ ] `IFoundPeak` adapter that keeps exact times: for now a detected boundary is moved to the nearest point
  of the interpolated grid (via the Crawdad finder's `GetPeak(startIndex, endIndex)`), so fractional
  boundaries from a detector are lost at import
- [ ] `PrecursorPeak.TransitionBounds` is ignored (every transition gets the precursor's bounds, as in the
  rest of Skyline); `PrecursorPeak.ApexTime` is ignored; `Chromatogram.LibraryIntensity` is not filled in;
  `PeakContext.AcquiredIntervals` is not filled in
- [ ] Peak detection for triggered acquisition (time intervals) with a plug-in detector is untested

### Step 5 - Scorer setting and plug-in scores
- [x] Import-time scorer setting (`TransitionIntegration.PeakScorer`, XML `peak_scorer`); adapter from
  `IPeakScorer` to `DetailedPeakFeatureCalculator` (`AlgorithmPeakFeatureCalculator`)
- [ ] Offer plug-in scores in Edit Peak Scoring Model (`PeakFeatureCalculator.Calculators` is still the fixed
  list); test training and reintegrating with a model that has a plug-in score as a feature
- [ ] The scorer always gets the interpolated grid (its `Sampling` is not consulted), no mass errors, no
  library intensities, and a `PeakContext` with only the acquisition type (no predicted time or ID times)
- [ ] A score found by name (from a scoring model) gets the default values of its parameters; decide whether
  a model can carry parameter values
- [ ] Changing `peak_scorer` does not re-choose peaks in results that are already imported

### Step 6 - Settings, provenance, manifest, loading (needs #5126)
- [ ] `TransitionSettings.Integration` elements, document format version, audit log, CLI (must work via MCP `RunCommand()`)
- [x] `AssemblyLoadContext` per library (`AlgorithmLibraryLoader.Load(assemblyPath)`)
- [x] SkylineCmd: `--algorithm-library`, `--peak-detector`, `--peak-scorer`, `--background-estimator`,
  `--peak-integrator` (value `library/algorithm:name=value`, or `default`)
- [ ] Discovery of libraries from installed tools at startup (waits for the `tool.json` of #5126, still open
  on 2026-12-17); until then a library is only loaded by `--algorithm-library`, for the life of the process
- [ ] Decide whether a document should open and import in a later session without the library being loaded
  again by hand (it cannot until discovery exists)
- [ ] `AlgorithmsExample` (`pwiz.Algorithms.Example`) is built with Skyline and referenced by Test and
  TestData; decide whether it ships, and where implementers get `pwiz.Algorithms.dll` (NuGet with #5126?)
- [ ] Settings UI: default case unchanged, algorithm choices behind one advanced control

### Step 7 - Normalization, rollup, batch correction
- [ ] Plug-in `NormalizationMethod` / `SummarizationMethod`; matrix cache; wire into `NormalizedValueCalculator`,
  `PeptideQuantifier`, group comparison
- [ ] Decide which precursors a matrix row represents (charge states, labels)

- [x] Plug-in `NormalizationMethod` (`NormalizationMethod.Algorithm`, saved as `algorithm_<library>/<algorithm>`)
  applied in `NormalizedValueCalculator` and `PeptideQuantifier`, cached in `NormalizationData`
- [ ] Transition-level normalization algorithms (reported as not supported); `IRollupAlgorithm` / plug-in
  `SummarizationMethod` not started
- [ ] The matrix is rebuilt and the algorithm rerun for every new document object that asks for normalized
  values (same lifetime as the equalize-medians data); needs a key on what the abundances depend on
- [ ] No progress or cancellation from the UI while an algorithm runs; warnings and `ErrorMessage` are kept
  on `AlgorithmNormalization` and shown nowhere; `SampleDiagnostics` are not report columns yet
- [ ] A normalization method whose library is not loaded gives blank normalized values, and an older Skyline
  reads the unknown name as "None": decide whether either should be louder
- [ ] Parameters: the methods offered in the UI lists have default parameter values only; `protein_name`
  and `sample_annotation` parameter types have no editor (the first `sample_annotation` parameter with a
  value supplies `SampleInfo.BatchId`, otherwise the replicate's batch name does)
- [ ] Review with Nick: a peptide's abundance for the matrix is the sum of its quantitative transitions in
  the precursors whose label is not an internal standard (all precursors if it has no others), with
  truncated peaks left out the way `PeptideQuantifier.GetArea` does
- [ ] Group comparison (`GroupComparer`) with a plug-in method is untested; PRISM parity tests from #4170

### Step 8 - Run-level detection
- [ ] Host support for `IRunPeakDetector` (whole file in memory, or a second pass over the cache)

### External repositories (owner to be agreed with Mike)
- [ ] datum: implement the contract (CWT detectors return several unranked candidates; subtractors return
  baselines; integrators return full measurements); drop the vendored pwiz peak finder
- [ ] skyline-prism: split algorithm code from the DuckDB/Parquet/plotting dependencies and implement the contract

## Open questions
- Exact `tool.json` `algorithms` schema and its relation to `IAlgorithmLibrary` (see above).
- Can the import-time scorer be a trained model, or only the legacy default or a single score?
- Cost of reading chromatograms on every results update for extra integrator values.
- Memory strategy for run-level detection.

## Progress Log

### 2026-12-17 - Design agreed, branch created, contract drafted

Read datum (`Datum.Core/Algorithms/Interfaces.cs`: single-trace `IPeakDetector`, `IIntegrator`,
`IMultiTransitionIntegrator`, `IBackgroundSubtractor`, shared `DetectorParams`; `OspreyCwtDetector.DetectFromXics`
and `ConsensusEmgIntegrator.IntegrateAll` already take all transitions) and PRISM's C# port. Wrote a design
and reviewed it with Nick, who made the five decisions above.

Found the September TODO and its uncommitted contract draft only when starting implementation. Carried the
draft's 15 files into this branch unchanged apart from the version (0.1 -> 0.2) and two comments, and added
the chromatogram-level types in the same style. Differences from the design as first shown to Nick, all to
follow the September decisions: assembly is `pwiz.Algorithms` (not a Skyline-named one); `netstandard2.0`
(so chromatograms are `IReadOnlyList<float>` and baselines `float[]`, no `ReadOnlyMemory`/`Span`);
algorithm metadata comes from `IAlgorithm`/`IAlgorithmLibrary` in code; batch correction is an
`INormalizationAlgorithm`, not a separate interface. New relative to the September draft: hot-path
algorithms are factories for configured instances so parameters are parsed once.

Renamed the contract's `PeakBounds` to `TimeRange` (Skyline already has `pwiz.Common.PeakFinding.PeakBounds`).

Added `Model/Results/Algorithms`: `AlgorithmAdapters` (`TimeIntensities` -> `Chromatogram`, units, nearest index),
`DefaultPeakIntegrationAlgorithm` (the `PeakIntegrator.IntegratePeak` background-subtracting path as an
`IPeakIntegrationAlgorithm`, name `default`) and `BuiltInAlgorithmLibrary` (name `Skyline`). Nothing in the
import pipeline calls them yet. The built-in path is NOT routed through the contract: area conversion
(x interval, then x 60) can differ from `ChromPeak` in the last float bit, so the default must keep calling
the native code to stay byte-identical; the contract implementation is for mixing with plug-in detectors.
`PluggableAlgorithmTest` (3 tests) compares it with `PeakIntegrator.IntegratePeak` to 1e-6 relative: passes.
Full solution build passes. Committed and pushed as 47f6e71193.

Note for scripts: Git Bash `sed -i` rewrites CRLF files as LF; re-add CR afterwards and check with `file`.

### 2026-12-17 - Steps 2 and 3 (integrator seam) committed

**Step 2 (c93493e1a3)**. Scores are identified by `IPeakFeatureCalculator.FullyQualifiedName` (now virtual on
`DetailedPeakFeatureCalculator`) instead of by class type. Found while testing: saved mProphet models name
calculator classes that are not in `PeakFeatureCalculator.Calculators` (`MQuestShapeCalc`), so
`PeakFeatureCalculator.GetCalculator(string)` falls back to the class of that name before failing.
`FeatureNames.FromCalculators` used `GetType().FullName`; it now uses `FullyQualifiedName`.
Note `FeatureNames.Equals` is false for equal lists built from different `ImmutableList` kinds (left alone).

**Step 3 (8f9875661c)**. `AlgorithmReference` (library + algorithm + parameters) is the settings type for any
algorithm choice; `AlgorithmRegistry` resolves it (built-in library `Skyline`; plug-ins will call `Register`).
`PeakGroupIntegrator` carries an `AlgorithmIntegration` and caches one result per peak bounds so the algorithm
is called once per precursor, not once per transition. The algorithm supplies area, background, height, apex,
FWHM and the degenerate/truncated flags; Skyline still computes mass error, points across and peak shape.

Decisions made here that Nick has not seen:
- **Host keeps the no-background policy**: where `PeakIntegrator.HasBackgroundSubtraction` is false (triggered
  acquisition, DDA fragments) Skyline's own no-background integration is used even when an algorithm is named.
- The integrator is given only the precursor being measured (`PeptideChromatograms` with one precursor),
  both at import and at reintegration. Opt-step chromatograms are measured alone.
- A missing algorithm throws `InvalidDataException` naming the algorithm and library (import fails with that
  message; manual integration would surface it as an unhandled error until the UI work in step 6).

Tests: `PluggableAlgorithmTest` (5 tests) plus the scoring-model, settings/document serialization, audit log,
peak boundary, reintegrate, peak imputation, synchronized integration and code inspection tests pass.
`ChromCacheMinimizerTest` and `FullScanTest` cannot run in this checkout: the build has vendor readers
disabled (Thermo .raw), which is independent of this branch.

### 2026-12-17 - Step 4 (detector seam) committed (fc7bbd3bb5)

A named detector is called once per peptide per file with every precursor (`PeptideChromatograms`), after
`EvenlySpaceTimes`, and only when there are no explicit peak bounds. Its candidates go through the same
structures the explicit-peak-bounds path uses: each precursor gets one `ChromDataPeakList` per candidate
(an empty forced-integration list where the candidate has no peak for that precursor, which keeps the
precursors' lists aligned by candidate), and one `PeptideChromDataPeakList` per candidate replaces
`PickPeptidePeaks`. Nothing is merged, narrowed or shifted between precursors: the detector's bounds stand.
Scoring (legacy model), `SortAndLimitPeaks` (max 10, drops a candidate contained in a better one) and
`StorePeaks` are unchanged, so any scorer works with any detector.

Found in testing: transitions without their own `IFoundPeak` are flagged `forced_integration` and count as
missing unless Integrate All is on, so every transition is given the detected peak.

`PluggablePeakDetectionTest` (TestData) imports AsymDIA.mzML with a test detector and checks the stored
peak boundaries are the detector's. 67 other tests (import, settings and document serialization, audit log,
scoring models, code inspection) pass.

### 2026-12-17 - Step 5 (scorer seam) committed (44c9fe329c)

`AlgorithmPeakFeatureCalculator` wraps an `IPeakScorer` as a `DetailedPeakFeatureCalculator`. Its saved name
is `<library>/<algorithm>`; `FeatureNames.CalculatorFromTypeName` (and so `PeakFeatureCalculator.GetCalculator`)
falls through to `AlgorithmRegistry.FindPeakFeatureCalculator` for names that are not built-in calculators.
A class name never contains `/`, so the two kinds of name cannot collide.

At import, when `peak_scorer` is set, `PeptideChromDataPeakList.ScorePeptideSets` takes `CombinedScore` from
that score instead of the legacy model (negated when the algorithm says lower is better; NaN ranks last).
The detail scores stored in the .skyd are unchanged, and the plug-in score itself is not stored (decision 3:
compute on the fly). The scorer is independent of the detector: any detector's candidates, including
Skyline's own, are ranked by any scorer.

The scorer sees every precursor of the peptide for the candidate, with each transition's area (converted to
intensity x minutes), background, height, apex and FWHM as measured by whichever integrator is in effect.

`PluggablePeakDetectionTest` now also imports with a "prefer the earliest peak" score and checks that the
early candidate wins over the apex one, and that the score is found by name only while its library is
registered. 68 tests pass.

### 2026-12-17 - Background estimator setting committed (49bf4f7beb)

`background_estimator` names an `IBackgroundAlgorithm`. With no `peak_integrator`, peaks are measured by the
new built-in `Skyline/trapezoid` integrator: trapezoid sum between the exact boundary times (intensity on the
straight line between points where a boundary is not on a point), less the area under the baseline, which is
clipped to between zero and the signal. Height, apex and FWHM are of the signal above the baseline. With a
named integrator that has `HandlesBackground` false, that integrator gets the baselines. When the estimator
and the integrator want different sampling, the baseline is estimated on the estimator's points and moved to
the integrator's by linear interpolation (`AlgorithmIntegration.ResampleBaseline`). A baseline of the wrong
length is an `InvalidDataException` naming the algorithm.

Host policy is unchanged: where Skyline uses no background at all (triggered acquisition, DDA fragments)
the plug-in is not called.

Tests: `TestBaselinePeakIntegrationAlgorithm` (a triangle on a level signal, checked by hand, including
boundaries between points and truncation), `TestBackgroundAlgorithmSetting`. 70 tests pass.

### 2026-12-17 - Library loader (a890f6d37b) and SkylineCmd arguments (5a44dd0d5d) committed

`AlgorithmLibraryLoader.Load` reads the assembly and its dependencies into memory in an
`AssemblyLoadContext` of their own (files are not locked; dependencies are found beside the assembly with
`AssemblyDependencyResolver`), shares only `pwiz.Algorithms` with Skyline, constructs the type named by
`[assembly: AlgorithmLibrary]` and registers it. Failures are `InvalidDataException` with the path. Native
dependencies are loaded from their files, so those are locked.

`pwiz_tools/Shared/AlgorithmsExample` is a small library with nothing but the contract as a dependency
(`example/highest_point` detector with a `width` parameter, `example/linear` background). The tests load a
copy of it from another folder, so the types really do come from a second load context.

SkylineCmd arguments are in the document settings group; they go through `CommandLine`, so they also work
from the in-process MCP `RunCommand`. Each algorithm value is checked when it is given: it must parse, the
library must be loaded, the algorithm must be of the right kind, and every parameter named must exist.
`TestPluggableAlgorithmCommandLine` loads the example library, imports AsymDIA with its detector and
background, checks the saved document and the peak width, then the four error cases and `default`.
`Documentation/Help/*/CommandLine.html` regenerated in record mode. 76 tests pass.

### 2026-12-17 - Normalization by a library algorithm committed (6ff41e3655)

Skyline's normalization was one denominator per result file. A matrix algorithm can change each peptide
differently in the same file, so `NormalizedValueCalculator` gained a `TryGetDenominator` overload which
takes the peptide, used for transition and precursor values; the per-file overload answers "no single
factor" for a plug-in method (so the Result File normalization factor column is blank).

`AlgorithmNormalization.Calculate` builds the `AbundanceMatrix` at the level the algorithm asks for
(peptide: one row per non-decoy molecule; protein: one row per molecule list, the sum of its peptides),
one column per result file (replicate name, sample type, batch, annotations), log2 with NaN for nothing
measured, runs the algorithm, and keeps `normalized - input` per peptide and file. It lives inside
`NormalizationData`, which both `PeptideQuantifier` and `NormalizedValueCalculator` already receive and
which the `Producer` cache already keys on the document, and runs the first time a value is asked for.

Loaded libraries' normalization algorithms are added to `NormalizationMethod.ListNormalizationMethods`, so
they appear wherever Skyline lists normalization methods (Peptide Settings > Quantification, the Normalize
To menus) without new UI. Not yet looked at in the running program.

The example library gained `example/median_center`. `TestAlgorithmNormalization` runs it on the Bruderer
subset document and checks the matrix shape, that every sample ends with the same median, and that
precursor values and peptide abundances come back multiplied by the algorithm's factor. 88 tests pass
(now also the MSstats normalization, peptide quantifier and group comparison scenario tests).

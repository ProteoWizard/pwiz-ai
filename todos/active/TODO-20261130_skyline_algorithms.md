# SkylineAlgorithms: Skyline's math in a library that Skyline and LabKey both call

## Branch Information
- **Checkout**: `I:\git_i\sky_separateui`
- **Branch**: `Skyline/work/20261130_skyline_algorithms` (from `Skyline/work/20261124_skylinecore_split` @ `05026276ad`)
- **Created**: 2026-11-30
- **Status**: Starting
- **PR**: (none yet)
- **Module**: `skyline`
- **Stacked on**: PR #5078 (SkylineCore split). When #5078 squash-merges, update this branch with
  `git merge origin/master` and resolve; do not rebase.

## Goal

A new project, `pwiz_tools/Shared/SkylineAlgorithms`, holding Skyline's math-heavy algorithms, and later
readers for Skyline's binary formats (for example `.skyd`), written so that:

1. Skyline (SkylineCore) references it as an ordinary `net10.0` assembly and calls it instead of
   keeping its own copy.
2. The same source is published with Native AOT as a native library (`.so` on Linux, `.dll` on
   Windows) with C entry points, so LabKey (Java) can call it in process, replacing re-implementations
   such as `CalibrationCurveDataSet` in the targetedms module.

## Decisions (Nick, 2026-11-30)

| Question | Decision |
|---|---|
| How LabKey calls it | **Native AOT** native library with `[UnmanagedCallersOnly]` C entry points |
| Project name | **`SkylineAlgorithms`** - file-format readers go under a `Formats` namespace so they are findable |
| Branch | Stacked on the SkylineCore split branch |

## Rules for what goes in

- Must compile with `<IsAotCompatible>true</IsAotCompatible>` and no AOT/trim warnings (warnings
  as errors): no reflection, no dynamic code, no XmlSerializer, no NHibernate.
- No UI, no document model (`SrmDocument` etc.), no localized text: return codes and plain
  identifiers; SkylineCore maps them to `.resx` text.
- C entry points take only plain types (double/int arrays, lengths, code strings).

## Findings so far (2026-11-30)

- Calibration math in `SkylineCore/Model/DocSettings/AbsoluteQuantification` is nearly
  self-contained: `RegressionFit`, `CalibrationCurve`, `BilinearRegressionFit`, `ScoredBilinearCurve`,
  `LodCalculation`, `RegressionWeighting`, `WeightedPoint` (~1,000 lines). Their ties outward:
  MathNet.Numerics, `Util/Statistics.cs` (1,628 lines, mostly pure), `LabeledValues` + resources
  (localized labels and error text), `CalibrationCurveMetrics` (report row type).
- `CalibrationCurveFitter` (863 lines) is the document-bound part (collects points from the
  document); it stays in SkylineCore and becomes a caller.
- Later candidates: `LoessInterpolator`, `MedianPolish`, `PValues`, QR/matrix code in
  `Shared/Common/DataAnalysis`, fold change, mass/isotope calculations.

## Open questions

- Does MathNet.Numerics 4.15 survive Native AOT? If not, write the few routines calibration needs
  (weighted least squares, mean/stddev) directly.
- Which Java version LabKey requires: FFM API (final in Java 22) vs JNA.
- Native AOT cannot cross-compile between OSes: the Linux `.so` must be built on Linux (WSL,
  container, or Linux CI agent).

## Plan

- [ ] Phase 1: create `SkylineAlgorithms` (net10.0, AOT analyzers on), move the calibration math
  and the parts of `Statistics.cs` it needs; SkylineCore's `CalibrationCurve` classes delegate to it.
  Existing quantification tests must pass unchanged.
- [ ] Phase 2: Native AOT publish with a few C entry points (fit a curve, compute LOD/LOQ).
- [ ] Phase 3: a small Java (JNA) harness on WSL comparing results with Skyline's.

## Progress Log

### 2026-11-30
- Chose the name and approach with Nick; created the branch from `05026276ad`.

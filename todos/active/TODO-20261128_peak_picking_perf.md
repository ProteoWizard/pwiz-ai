# Peak picking performance improvements

## Branch Information
- **Branch**: `Skyline/work/20261128_peak_picking_perf`
- **Checkout**: `C:\Dev\PerformanceTweaks`
- **Base**: `master`
- **Created**: 2026-11-28
- **Status**: In Progress
- **Module**: `skyline`
- **PR**: (pending)
- **Related**: split out of [#5083](https://github.com/ProteoWizard/pwiz/issues/5083)
  (TODO-20261127_im_peak_picking.md), whose IM band search runs full peak picking on ~94 bands
  per precursor and made these costs visible in profiles

## Objective

Make the chromatogram peak picking and scoring path cheaper without changing any result:
fewer allocations and interface-indexed loops in interpolation, smoothing, peak finding,
the median peak shape and the signal-to-noise score. Output must be bit-identical to master.

## Changes

- [x] `TimeIntensities`: span-based interpolation with a shared helper; new
      `GetInterpolatedIntensityArray`; span-based `MaxIntensityInRange`
- [x] `ImmutableList.AsSpan()` (no copy for the array-backed implementation)
- [x] `ChromSmoother.SmoothVect`: float[] in/out, span loops (same float*float products summed in double)
- [x] `PeakAndValleyFinder`: float[] buffers; `FindCrossPoints` without `SubList(...).All(...)`
- [x] `MedianPeakShape`: float arrays for the per-time medians; Pearson over float spans
      (line-for-line port of MathNet 4.15.0 `Correlation.Pearson`, so bit-identical) instead of
      copying both series into double arrays
- [x] `NextGenFeatureCalc.GetSnValue`: pooled float buffer instead of a new List<double> per call
- [x] `ArrayUtil.QNthItemOfSpan<T>`: quickselect over a span, same algorithm as `QNthItem`
- [x] Test: `PeakShapeStatisticsTest.TestMedianPeakShapeCorrelation` asserts the Pearson port
      matches MathNet bit for bit (real median-shape path, large mean/low variance, constant, 1 and 0 points)
- [ ] Full build of the new checkout, unit tests (PeakShapeStatisticsTest, MQuest*), CodeInspection
- [ ] `/code-review`
- [ ] PR

## Evidence (measured on the #5083 branch, which carries these same changes)

- Non-IM SkylineCmd imports, Release, master (C:\Dev\Waters, b1757d1129) vs branch, 3 interleaved reps:
  all 7 transition reports byte-identical to master (thermo-dda, thermo-faims, thermo-mikeb,
  waters-mse, sciex-stoyan, thermo-labelfree, sciex-zswath; 5 to 137,448 rows). Never slower;
  sciex-stoyan 52.5-60.0 s -> 46.7-48.3 s and ~200 MB lower peak memory; others within noise.
  `D:\bench\nonim-ab\nonim1\results.csv`, rerun after the float/Pearson changes in `nonim2`.
- IM searched import (where peak picking runs per band): Bruker PASEF 10.5 -> 8.6 min, Waters IMS
  20 -> 13 s, reports identical cell by cell.

## Progress Log

### 2026-11-28 - Session Start

Split from the #5083 IM peak-picking work at Brian's request, since these changes affect every
import, not only ion mobility data. Patch applied cleanly to master 63087163d1.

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

## Notes for the PR description

### Why chromatogram spill files are written in 64 KB pieces

Brian asked how the spill-file buffer came to be 64 KB; include this history in the PR. Nobody chose
the size: it is `ushort.MaxValue`, carried through three unrelated changes in
`Model/Results/ChromCollector.cs`:

1. **2013, Don Marsh (`23482ca60f`)**: spill files introduced so that 32-bit Skyline could import
   large data files without running out of memory.
2. **2015, Brendan (`914452d851`)**: the spill `FileStream` created with buffer size `ushort.MaxValue`
   (65,535 bytes), no rationale given. Writes then went straight to the file handle through
   `FastWrite`, bypassing even that buffer, so every 68-byte block was its own write call.
3. **2016, Nick (`f226ce73e8`)**, "Fix performance problem when .sky file is on a network drive":
   wrapped the file in a `BufferedStream`, so writes were buffered for the first time.
4. **2019, Nick (`075ea16f5f`)**, shutdown-exception fix: moved `ushort.MaxValue` from the
   `FileStream` to the `BufferedStream` and set the file's own buffer to 1, so the finalizer never
   flushes. That is today's arrangement.

The reason for spilling unconditionally (32-bit address space) no longer applies to the 64-bit-only
.NET 10 Skyline, though memory is still finite.

Measured evidence that spill writes now set the import time on hard drives (2026-11-28, i9-12900
16 cores / 24 threads, 64 GB, large DIA-QE template of 12,612 target + 12,623 decoy peptides, six
mzML files imported in parallel, `C:\Dev\ai\.tmp\sessions\20261128-82a4d0e8\`):

- CPU-time profile (`perf-large-branch-cpu.dtp`): `BlockedList.WriteBlock -> BufferedStream.Write ->
  OSFileStreamStrategy.Write` is 170 s of wall time against 2.8 s of CPU, on the extraction threads.
- Spill files: 1,021 created during the import (about 170 per data file), all kept open with their
  buffers until it ends; roughly 3.5-5.4 GB spilled at peak.
- Wall clock, documents and spill files on a 7,200 rpm SATA hard drive: master median 106.9 s, branch
  108.4 s (5 interleaved rounds each, `ab-results-large-2.csv`). The same comparison on NVMe: master
  82.9 s, branch 65.8 s (`ab-results-large-nvme.csv`). All runs' reports identical to master.

Options under consideration (not yet decided or implemented): larger spill buffers together with
closing each spill file once read (C), a background writer thread (B), keeping chromatograms in
memory under a budget set from `ChromGroups`' existing size estimates (A), spill files in the system
temp folder rather than beside the document (D).

## Progress Log

### 2026-11-28 - Session Start

Split from the #5083 IM peak-picking work at Brian's request, since these changes affect every
import, not only ion mobility data. Patch applied cleanly to master 63087163d1.

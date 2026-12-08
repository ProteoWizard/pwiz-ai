# Peak picking performance improvements

## Branch Information
- **Branch**: `Skyline/work/20261128_peak_picking_perf`
- **Checkout**: `C:\Dev\PerformanceTweaks`
- **Base**: `master`. Rebased onto `Skyline/work/20261129_raw_file_prefetch_only` (PR
  [#5092](https://github.com/ProteoWizard/pwiz/pull/5092)) on 2026-12-01; #5092 merged 2026-12-02
  and master was merged in on 2026-12-07, so a PR now shows only this branch's changes.
- **Created**: 2026-11-28
- **Status**: Completed
- **Module**: `skyline`
- **PR**: [#5113](https://github.com/ProteoWizard/pwiz/pull/5113) (merged 2026-12-08)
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
- [x] `ArrayImmutableList<T>` (public, sealed; formerly the private `Impl`; first named
      `ArrayBackedImmutableList`, renamed at Nick's request) is the only list type
      with `AsSpan()`, so a span is never a hidden copy; `TimeIntensities`/`MedianPeakShape` times and
      intensities, `ChromPeak`'s raw times and `GetInterpolatedTimes()` are typed as it (`98aced98e1`)
- [x] `ChromSmoother.SmoothVect`: float[] in/out, span loops (same float*float products summed in double)
- [x] `PeakAndValleyFinder`: float[] buffers; `FindCrossPoints` without `SubList(...).All(...)`
- [x] `MedianPeakShape`: float arrays for the per-time medians; Pearson over float spans
      (line-for-line port of MathNet 4.15.0 `Correlation.Pearson`, so bit-identical) instead of
      copying both series into double arrays
- [x] `NextGenFeatureCalc.GetSnValue`: pooled float buffer instead of a new List<double> per call
- [x] `ArrayUtil.QNthItemOfSpan<T>`: quickselect over a span, same algorithm as `QNthItem`
- [x] Test: `PeakShapeStatisticsTest.TestChromPeakCalculationsMatchReference` (added as
      `TestMedianPeakShapeCorrelation` in `461e281c43`, renamed and extended in `675229cf77`) asserts
      bit-for-bit agreement with independent references: the Pearson port against MathNet (real
      median-shape path, large mean/low variance, constant, 1 and 0 points), the median peak shape
      against the original double/full-sort formulation (even and odd counts, irregular and repeated
      times, an all-zero chromatogram, a range past the data, none usable), and points across a peak
      against the original binary search
- [x] Full build of the new checkout, unit tests (PeakShapeStatisticsTest, MQuest*), CodeInspection
- [x] `/code-review` (medium, 2026-12-07): 4 of 7 findings fixed in `c57ff889b8`, 3 dropped
- [x] PR [#5113](https://github.com/ProteoWizard/pwiz/pull/5113) opened 2026-12-08

## Evidence (final code, 2026-12-07)

Release SkylineCmd, master `3bcb1a1472` (C:\Dev\master_clean) vs the branch at `98aced98e1`, run one
after another by `C:\Dev\ai\.tmp\sessions\20261207-perfab\Run-AllPerf.ps1` (nothing else running).
i9-12900 16 cores / 24 threads, 64 GB.

Non-IM imports, 5 interleaved reps each, medians (`D:\bench\nonim-ab\perf-20261207-final\results.csv`),
every transition report byte-identical to master:

| Dataset | Rows | Master | Branch | Change |
|---|---:|---:|---:|---:|
| thermo-labelfree | 137,448 | 122.7 s | 84.5 s | -31% |
| sciex-stoyan | 24,084 | 62.5 s | 48.0 s | -23% |
| thermo-mikeb | 17,238 | 31.4 s | 29.4 s | -6% (every branch rep faster than every master rep) |
| thermo-dda | 1,968 | 10.2 s | 9.9 s | within noise |
| thermo-faims | 3,045 | 22.2 s | 21.8 s | within noise |
| waters-mse | 5 | 31.9 s | 31.7 s | within noise |
| sciex-zswath | 47,400 | 108.4 s | 107.4 s | within noise |

Peak memory comparable throughout (labelfree 5.8-6.6 GB master, 5.9-6.4 GB branch).

Large DIA template (12,612 target + 12,623 decoy peptides, 6 DIA-QE mzMLs in parallel), one warm-up
then 5 alternating rounds, Transition Results and Peak Boundaries reports of all 10 runs identical
to master's first run (`ab-large-hdd.csv`, `ab-large-nvme.csv` in that session folder). This includes
both the peak picking changes and the budgeted spill buffers; the two are not separated here.

| Drive | Master median (range) | Branch median (range) | Change |
|---|---:|---:|---:|
| 7,200 rpm SATA hard drive (D:) | 128.0 s (125.2-133.7) | 111.2 s (90.0-113.8) | -13% |
| NVMe (C:) | 81.1 s (80.3-84.1) | 64.6 s (64.1-64.7) | -20% |

Earlier measurements (Nov 28-29, and IM imports on the #5083 branch, where band search runs peak
picking ~94 times per precursor) were on intermediate code and are superseded by these.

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

Options considered: larger spill buffers together with closing each spill file once read (C), a
background writer thread (B), keeping chromatograms in memory under a budget set from `ChromGroups`'
existing size estimates (A), spill files in the system temp folder rather than beside the document
(D, skipped: same drive on this machine).

### Spill I/O outcomes (large template, 6 DIA-QE files, D: hard drive)

* **C, done (`0c1409341a`)**: buffers sized from a budget of 5% of free memory, shared evenly across
  concurrent imports (`SpillBufferBudget`, `MultiFileLoader` sets the count). Every import got 1 MB
  on this machine; instrumented imports 83.6/90.5/83.5 s vs ~109 s at 64 KB; peak working set
  4.9-5.1 GB vs ~3.95 GB. A/B vs the 64 KB snapshot: median 91.4 vs 98.7 s (bimodal hard-drive noise).
* **B, prototyped, no gain**: side branch `Skyline/work/20261128_peak_picking_perf_spill_writer`
  (`cb65babac3`, local only). 6-round A/B vs `0c1409341a`: median 95.2 vs 95.8 s. Instrumented: per
  import the writer spent ~11.6 s in disk writes while extraction still waited ~10.6 s (full queue or
  read-back wait) - the hard drive is saturated, so there is no idle disk time for a background writer
  to use. Not for the PR.
* **A, ceiling measured**: a TEMP switch that never spills (reverted). Alternating imports: spill
  96.2/95.8/95.6 s vs no spill 84.1/87.6/89.4 s, peak working set 5.0-5.1 vs 5.1-5.2 GB. With 1 MB
  buffers the buffers already hold about as much as the spilled data, so keeping the data in memory
  costs about the same memory and saves ~9 s. A budgeted design would decide per spill file at
  `ChromGroups` construction (from `EstimateGroupSize`) which groups stay in memory, so each
  chromatogram's blocked list is either all in memory or all spilled (`BlockedList.ToArray` assumes
  spilled blocks precede in-memory ones).
* **Remaining hard-drive cost is not spill**: with no spilling, D: still took ~4.5 GB (partial caches
  plus the joined .skyd) and the import was still ~20 s slower than NVMe; the profile shows
  `ChromatogramCache.WriteStructs` at ~19.8 s (summed over threads). Next target if hard-drive
  imports matter.

## Progress Log

### 2026-11-28 - Session Start

Split from the #5083 IM peak-picking work at Brian's request, since these changes affect every
import, not only ion mobility data. Patch applied cleanly to master 63087163d1.

### 2026-12-07 - Master merged, build and tests green

#5092 merged 2026-12-02; merged current master (3bcb1a1472) into the branch, no conflicts. Deleted the
redundant local branches `backup/20261128_peak_picking_perf-pre-rebase` and
`Skyline/work/20261129_raw_file_prefetch` (both at 7879e1b0ff, every commit rebased onto this branch);
the spill-writer prototype branch is kept. Debug build clean (0 warnings); PeakShapeStatisticsTest (9),
MQuestScoringTest (8), TestSpillBufferBudget and CodeInspection all pass.

`/code-review medium`, 7 findings. Fixed (`c57ff889b8`, tests green again): ConcurrentImports now
min(thread count, unfinished files incl. this batch) - the old max/`_loadingPaths` logic could
under-count with incremental batches (multi-process children each over-budget) and over-count with
finished files still in `_loadingPaths`; `SpectraChromDataProvider.Dispose` releases the spill
reservation in a finally even if `_spectra.Dispose()` throws; TestSpillBufferBudget allows for
`reservedAtStart`. Dropped: sorted-intensity ConditionalWeakTable memory (lives only as long as the
intensity list; no peak-memory change measured), base `AsSpan()` copying (chromatogram lists are
array-backed; the per-yield caller is test-only), `--import-concurrent-processes` static (internal
child-process argument; the test restores it).

Release A/B vs master 3bcb1a1472 (branch before the review fixes, which do not touch a one-batch
SkylineCmd import), `D:\bench\nonim-ab\perf-20261207\results.csv`, script
`C:\Dev\ai\.tmp\sessions\20261207-perfab\Run-NonImAB.ps1`: all 7 reports byte-identical. Steady-state
reps: thermo-labelfree 121-123 -> 80-82 s (~34%), sciex-stoyan 52-59 -> 44-45 s (~21%), thermo-mikeb
31.6-31.8 -> 29.2-29.8 s (~7%); thermo-dda, thermo-faims, waters-mse, sciex-zswath within noise. Peak
memory comparable. Some first reps ran slow for both builds (labelfree 170.9 master / 107.9 branch);
labelfree is slower for both builds than on 2026-11-29 (master 107-109 then).

Review follow-up (Brian): replaced the virtual `ImmutableList<T>.AsSpan()` (which silently copied for
lists not backed by an array) with `ArrayBackedImmutableList<T>`, the only type that has it, so the
compiler rules out the copy. Scoring paths that receive `IList<float>` type-test for it and keep their
indexer fallback. `ValueOf` copies exactly as `ImmutableList.ValueOf` did; the `.skyd` time lists and
`GetInterpolatedTimes()` build the array-backed type directly, so no path copies more than master
(a one-point list is now a one-element array rather than a `SingletonImpl`). `ImmutableListTest`
covers the type (span contents, pass-through, shared EMPTY, `TakeOwnership` without copying). 26 tests
green. thermo-labelfree, 5 reps (`D:\bench\nonim-ab\perf-20261207-labelfree5`): master median 120.2 s,
branch 81.4 s (78.0-84.2), reports identical. An earlier 3-rep run with the change read 86-98 s for
the branch; the 5-rep rerun showed that was noise.

Re-ran every performance check on the final code (`98aced98e1`, Release built after its last edit)
so the PR states only current numbers: see Evidence. All 7 non-IM reports and all 20 large-template
reports identical to master.

### 2026-12-08 - Second review, pre-prefetch comparison

`/code-review high`, 5 findings. Fixed (`972b73dae2`): `ChromGroups.Dispose` releases the spill
reservation in a finally (a throw closing spill files left it booked for the session) and guards it
with `Interlocked.Exchange` (`SetRequestOrder` on the import thread and a cancelling `Dispose` could
both release); reworded a code-evolution comment in `MQuestFeatureCalc`. Dropped, as in the first
round: `--import-concurrent-processes` static (internal child-process argument) and the sorted-intensity
`ConditionalWeakTable`. Nick merged master (#5107) into the branch first. Debug build, 26 tests green.

A/B against 7f4483ff8d (master just before #5092 prefetch, built in C:\Dev\TestIssues), stopped by
Brian after 5 of 7 non-IM datasets (`D:\bench\nonim-ab\preprefetch-20261208\results.csv`): medians
sciex-stoyan ~61.6 -> 47.7 s, thermo-mikeb 32.0 -> 30.0 s, others within noise; all 5 reports identical
to 7f4483ff8d, so #5092 changed no results either.

Nick's review: "Looks nice." He removed `TakeOwnership` and master's `ImmutableList.ValueOf(T[], bool
takeBuffer)` (`04ab0b71c0`: both let an immutable list wrap an array someone else holds);
`IndexedMultiArray` still copies once, `MedianPeakShape` now copies its two result arrays (small next
to its times x chromatograms buffer; not measured). He asked to rename `ArrayBackedImmutableList` to
`ArrayImmutableList`; done (`fa3de7e82c`).

Rerun on fa3de7e82c (Release) against master 3bcb1a1472 and 7f4483ff8d: same relative gains
(labelfree -30/-31%, stoyan -22/-23%, NVMe template -21%) and every report identical, but absolute
times were 30-55% above the 2026-12-07 run for both builds because of other load on the machine, so
the PR keeps the 2026-12-07 numbers with a note. Results in `D:\bench\nonim-ab\master-20261208-fa3de7e`,
`preprefetch-20261208-fa3de7e` and `ab-*-20261208-fa3de7e-*.csv` in the session folder.

### 2026-12-08 - Merged

PR #5113 merged as commit 3deaba7373: span-based peak picking and scoring (bit-identical results;
thermo-labelfree -31%, sciex-stoyan -23% single-file imports), `ArrayImmutableList` as the only list with
`AsSpan`, and spill buffers budgeted from 5% of free memory (large DIA template -13% on a hard drive,
-20% on NVMe). Not shipped: the background spill writer (no gain) and in-memory chromatograms under a
budget (~9 s ceiling measured); `ChromatogramCache.WriteStructs` is the next hard-drive cost if it
matters. The WebClient warning CodeInspection tolerated came from a commented-out block in
`SetupDeployProject.cs`; master has since removed that project with the rest of the WiX installer.

The final A/B against 7f4483ff8d (before #5092) was stopped during its hard-drive template step once
the PR merged: single-file medians labelfree 126.9 -> 87.3 s, stoyan 96.9 -> 74.4 s, mikeb 46.8 -> 42.5 s,
others within noise, all reports identical; hard drive rounds 1-4 master 112.8-130.3 s, branch
98.7-111.2 s, on the same loaded machine.

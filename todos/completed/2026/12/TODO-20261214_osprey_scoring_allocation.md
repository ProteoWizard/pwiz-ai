# Osprey scoring allocation: feature rows in blocks and reused scoring arrays

## Branch Information

- **Branch**: `Skyline/work/20261214_osprey_scoring_allocation` (`C:\proj\pwiz` on BRENDANX-UW8)
- **Base**: `master` at bde0dd78cb (#5152, merged 2026-12-14)
- **Created**: 2026-12-14
- **Status**: Completed
- **PR**: [#5153](https://github.com/ProteoWizard/pwiz/pull/5153) (merged 2026-12-14)
- **Module**: `osprey`
- **Predecessor**: `todos/completed/2026/12/TODO-20261213_osprey_memory_followup.md` (PR #5152), which holds
  the measurements behind every item here

## Goal

Cut what Osprey allocates while scoring a file, for speed, with no change to results. Osprey's first
release is 4-6 weeks from 2026-12-13; the memory target is one file comfortable on 32 GB and two or
three at once on 64 GB.

Why: a SEA-AD Astral file allocated about 690 GB against 7.5 GB live. With the collector now set to
conserve memory (#5152), each collection that holds the peak down costs time in proportion to what
there is to collect, so less allocation pays twice.

## Tasks

- [x] Scored rows hold their features as a run of a shared block (`FeatureRow`, `FeatureRowStore`), in
      place of one `double[]` per row. Blocked because rows x features is the one count in range of the
      2 billion element limit of an array.
- [x] The running minimum filters only the peak's range into a thread's scratch; every fragment's
      wavelet convolution goes into one scratch array.
- [x] A candidate's fragment XIC arrays return to a per-thread pool once it is scored (`XicArrayPool`).
- [x] Probe: float feature rows on top of the feature store (Skyline holds its feature scores as float,
      with double weights and sums). Measure peak, allocation and output differences.
- [ ] Remaining scoring sites, 7-10% of allocation each after the three above:
      `TukeyMedianPolish.Compute`, `TimeCorrelations.Compute`, `PeakDetector.ComputeSnr`,
      `FragmentMath.TopIndicesByIntensity`, `LibraryAgreement.Compute`, the rest of
      `ExtractXicsScanMajor`.
- [ ] `FeatureRowStore.NewRow` takes a lock per row; lock contentions rose from 12K to 40K per four
      files. A block per thread would remove it.

## Measurements carried from the predecessor (4 SEA-AD raw files, one at a time, 30 threads)

| Measure | #5152 without the setting | + the three changes | + `ConserveMemory=8` |
|---|---|---|---|
| Wall time | 14.7 min | 13.1 | 13.4 |
| Allocated | 2,750 GB | 1,338 | 1,328 |
| Collection pause | 41.5 s | 25.5 | 33.6 |
| Private peak | 31.6 GB | 29.2 | 22.2 |

One run per arm; the baseline's peak varied by 2 GB between two runs of one binary.

Not doing, measured in the predecessor: `FdrEntry` as a struct array and spectra held in blocks (neither
lowers the peak with the collector setting on).

## Progress Log

### 2026-12-14 - Branch carried forward from the experiment branch

The three changes were made and measured on `Skyline/work/20261214_osprey_feature_store_experiment`,
stacked on #5152's branch: 673 unit tests, inspection clean, `regression-parallel.ps1 -Dataset All`
49 PASS / 0 FAIL in 56:17. After #5152 merged, master was merged into the branch and the branch renamed.

### 2026-12-14 - PR #5153 opened

After merging master: all unit tests pass, inspection clean; `/code-review medium` returned no findings.
TeamCity Perf/Regression not yet triggered.

### 2026-12-14 14:15 - Float feature probe

Local branch `Skyline/work/20261214_osprey_float_features_probe`, stacked on #5153, uncommitted: the
rows of `FeatureRowStore` are `float`; `FeatureRow` hands every reader `double`, so training and
scoring arithmetic is unchanged. Skyline holds its feature scores the same way (`float` from every
calculator and in the `.skyd` cache, `double` weights and composite score). Five training-export unit
tests fail (they compare features at double precision); the rest pass. Same 4 raw files.

| Measure | #5153, default | Float, default | #5153, conserve 8 | Float, conserve 8 |
|---|---|---|---|---|
| Wall time | 13.1 min | 13.0 | 13.4 | 13.3 |
| Private peak | 29.2 GB | 28.9 | 22.2 | **19.7** |
| Managed peak | 19.0 GB | 18.4 | 16.5 | 15.5 |
| Committed peak after a collection | 25.5 GB | 26.2 | 20.2 | 17.6 |
| Large-object heap peak | 8.0 GB | 7.9 | 7.0 | 5.8 |
| Allocated | 1,338 GB | 1,330 | 1,328 | 1,181 |

Targets passing each file's own model at run q 0.01 (identical in both float runs):

| File | double | float | change |
|---|---|---|---|
| 1 | 63,977 | 63,974 | -3 |
| 2 | 71,646 | 71,403 | -243 (-0.34%) |
| 3 | 71,413 | 71,037 | -376 (-0.53%) |
| 4 | 52,736 | 52,473 | -263 (-0.50%) |

2.5 GB off the peak with the setting on, at no cost in time. The count moves one way in all four
files, which rounding noise alone would not explain; which feature needs the precision is not yet known.
Runs: `D:\test\osprey-runs\sea-ad\runs\experiments\seaad-raw-4files-libdecoy-r1.0-default-cacheoffexp6float`
and `...exp6floatgc8`.

### 2026-12-14 19:10 - UW25 (64 GB): `--parallel-files` measured on the #5146 build

From the BRENDANX-UW25 session, for the "two or three at once on 64 GB" target. Full table in
`todos/completed/2026/12/TODO-20261213_osprey_memory_followup.md` (entry of the same time). SEA-AD 12 files,
PerFileScoring only, build `516b252e5d` (before #5152 and this branch):

* 2 files at once: about 10% less scoring time than 1 for mzML and raw, private peaks 48.9 and 42.8 GB, 7 GB
  least available, no paging.
* 3 files at once: 4% more for mzML and nothing for raw, private peaks 52.0 and 47.5 GB, 5-6 GB least
  available, about 1 GB paged.
* Auto chose 2 for mzML and 1 for raw.
* Worth repeating the 2- and 3-file arms on UW25 once this branch merges, since less allocation should help
  most where the collector is short of memory.

### 2026-12-14 - Merged

PR #5153 merged as commit 5d9eedd4c6. Shipped: feature rows as runs of a shared block, scratch arrays for
the running minimum and the wavelet convolution, and the per-thread XIC array pool, with output unchanged.
TeamCity Perf/Regression build 4309901 passed on the PR head. Deferred to
`todos/active/TODO-20261214_osprey_memory_for_time.md`: the two unticked tasks above (remaining scoring
allocation sites, the `FeatureRowStore.NewRow` lock), the follow-up to the float feature probe (an 82-file
run was in progress at merge), and the opt-in memory-for-time arms.

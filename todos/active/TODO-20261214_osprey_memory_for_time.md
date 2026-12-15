# Osprey memory for time: options for a memory-constrained machine

## Branch Information

- **Branch**: `Skyline/work/20261214_osprey_memory_for_time` (`C:\proj\pwiz` on BRENDANX-UW8), local, not pushed
- **Base**: `master` at 5d9eedd4c6 (#5153, merged 2026-12-14)
- **Created**: 2026-12-14
- **Status**: In progress
- **PR**: none yet
- **Module**: `osprey`
- **Predecessors**: `todos/completed/2026/12/TODO-20261214_osprey_scoring_allocation.md` (PR #5153) and
  `todos/completed/2026/12/TODO-20261213_osprey_memory_followup.md` (PR #5152), which hold the measurements
  behind every item here

## Goal

Give Osprey ways to get through a file on a machine short of memory (a 32 GB laptop whose user cannot
free much of it), accepting some time for it, because paging costs far more. These are opt-in: used only
when memory is constrained or on a command argument, with the default path and its output unchanged.
Changes that cost no time and change no output go in for everyone.

Standing: UW25 (64 GB) ran 3 files at once without thrashing on the build before #5152, so the 64 GB
target is met. Testing on a 32 GB laptop starts 2026-12-15. Osprey's first release is 4-6 weeks from
2026-12-13.

## Tasks

- [ ] Measure `OSPREY_READ_DEFER=1` and `2` (existing diagnostic switch, `Osprey.Core/OspreyEnvironment.cs`):
      4 SEA-AD raw files, `ConserveMemory=8`, against 22.2 GB / 13.4 min. No build needed.
- [ ] Out-of-fold scoring no longer copies every row one value wider to append the protein-best column
      (`PerFileFirstPassModel.TrainAndScore`, `PercolatorScorer.ScoreRowsWithModel` `lastColumn`): written,
      not yet built. Build, unit tests, measure. No output change by construction; for everyone.
- [ ] Decide how the opt-in is exposed: a command argument, automatic below a physical-memory threshold,
      or both.
- [ ] Repeat the chosen arms with memory held to 32 GB (needs the memory-hold harness; ask before
      relaunching it).
- [ ] Float feature rows: read the 82-file result (below), then find which feature loses targets in float.
      First change that would alter results; local branch `Skyline/work/20261214_osprey_float_features_probe`.
- [ ] Carried from #5153: remaining scoring allocation sites, 7-10% each (`TukeyMedianPolish.Compute`,
      `TimeCorrelations.Compute`, `PeakDetector.ComputeSnr`, `FragmentMath.TopIndicesByIntensity`,
      `LibraryAgreement.Compute`, the rest of `ExtractXicsScanMajor`).
- [ ] Carried from #5153: `FeatureRowStore.NewRow` takes a lock per row (contentions 12K to 40K per four
      files); a block per thread would remove it.
- [ ] Library fragments packed tighter (estimate 0.5 GB of a constant 2.7 GB; unmeasured).

## Findings so far (2026-12-14)

**Read-ahead.** The default is `OSPREY_READ_AHEAD=0`, not 1 as the SEA-AD runner's help says. Even at 0 the
single reader thread starts the next file at once and fills it within a byte budget of one file as scoring
frees windows, so the next file's spectra (4.4 GB) are fully resident when the current file's model trains.
`OSPREY_READ_DEFER=1` starts the next read when the current file's spectra are released (it reads while
the model trains); `2` starts it only when the lane is idle (`SpectraPrefetcher.IsStartDeferred`).

**Spilling feature rows to a mapped file: dropped.** On the per-file path the features never reach
`.scores.parquet` (a stub); they live from scoring until `TrainOwnModelFromEntries` returns. In that window
the model reads all rows several times in parquet row order, which is random against the blocks:
protein-best scoring, out-of-fold scoring, and a safeguard of one strided pass per feature
(`PerFileFirstPassModel.cs`). Mapped pages would all be in use at the peak, so private bytes would fall
and the physical memory needed would not.

**Widened row copies.** With the protein-best column on (the HRAM default), out-of-fold scoring made a new
`double[nFeatures + 1]` for every row, 4.4M arrays and about 2.5 GB allocated inside the peak window. The
scorer already copies each row into a per-thread buffer, so the column value now goes straight into it.

**Spectra in blocks: not tested as such.** The predecessor's probe moved each spectrum's arrays to the
pinned heap (out of gen2), which showed no gain with the collector setting on; a real block layout would
also remove about 200k array objects per file, which that probe could not show.

## Runs in progress or queued

- 82-file SEA-AD, float feature build (`D:\test\osprey-runs\_bin\exp6float-vendor`),
  `DOTNET_GCConserveMemory=8`, started 2026-12-14 18:47:
  `D:\test\osprey-runs\sea-ad\runs\experiments\seaad-82files-libdecoy-r1.0-default-floatgc8`. Double baseline
  for identifications: `...\runs\phasemem\seaad-82files-libdecoy-r1.0-defaultphasemem11-20261212_212759`
  (3h53m; older build, default collector, so its memory is not comparable).
- Script: `ai/.tmp/sessions/20261129-tdp43-uw8/run-float-82.ps1`; four-file arms:
  `run-exp-measure.ps1 -Exe <snapshot> -Tag <tag> -Conserve 8 [-ReadDefer 1|2]`.

## Progress Log

### 2026-12-14 - Created at the merge of #5153

Branch stacked on #5153's branch before it merged; master still to be merged in. The row-copy change is
uncommitted and unbuilt because a timed 82-file run holds the machine.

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

## Float feature rows at 82 files (2026-12-15)

Run: `D:\test\osprey-runs\sea-ad\runs\experiments\seaad-82files-libdecoy-r1.0-default-floatgc8`
(`run.log`, plot `perfviz.png`), float build `exp6float-vendor`, `DOTNET_GCConserveMemory=8`, exit 0,
5h28m. Double comparator: `...\runs\phasemem\seaad-82files-libdecoy-r1.0-defaultphasemem11-20261212_212759`
(v26.1.1.346). That comparator is valid for identifications: on the four files of the four-file arms its
per-file first-pass counts equal the `exp4bgc8` double arm exactly (63977, 71646, 71413, 52736), so nothing
between v346 and #5153 moved them. Scripts: `ai/.tmp/sessions/20261129-tdp43-uw8/cmp82*.py`.

| | double | float | change |
|---|---|---|---|
| Per-file first pass, targets at run q 0.01, summed over 82 files | 4,669,963 | 4,671,427 | +1,464 (+0.03%) |
| Files down / up / same | | | 42 / 39 / 1 (largest -1,024 and +1,031) |
| Pass 2 precursors at 1% (blib) | 102,676 | 102,823 | +147 |
| Peptides at 1% | 91,338 | 91,479 | +141 |
| Protein groups at 1% | 6,753 | 6,732 | -21 |
| Pass 2 experiment-wide: targets / entrapment at q 0.01 | 102,426 / 41 | 102,687 / 46 | combined FDP 0.08% to 0.09% |
| Pass 2 per-run: targets / entrapment at q 0.01 | 141,049 / 2,159 | 141,083 / 2,227 | combined FDP 3.02% to 3.11% |
| Protein entrapment groups at q 0.01 | 16 of 6,723 | 20 of 6,715 | |

**Reading.** The loss seen on the first four files (-3, -243, -376, -263) is not the direction at 82 files:
files move both ways by up to about a thousand targets and the sum is level. Float rows cost no
identifications. Entrapment counts are a little higher in every view (+5 experiment-wide, +68 per-run,
+4 protein groups); small, but all in one direction, so worth one more look before float rows are proposed.

**Time.** The two wall times are not comparable: the comparator log shows 51 file loads, so 31 files came
from an earlier part of that run. Seconds between successive file loads: double median about 207,
float about 198.

**Memory (plot read).** Per-file scoring holds a level band across all 82 files, about 13 to 21 GB private
with no drift (peak 22.0 GB; the comparator, default collector and older build, 36.1 GB). FirstPassFDR is
now the run's peak at **38.1 GB private** (comparator 42.2 GB), a ten-minute stage; PerFileRescoring 22.2 GB
(27.0 GB); SecondPassFDR 15.9 GB (22.4 GB). On a 32 GB machine an 82-file cohort would page in FirstPassFDR,
which the single-file target does not cover.

## Read-defer and row-copy arms (2026-12-15)

Four SEA-AD raw files, one at a time, 30 threads, `ConserveMemory=8`; runs under
`D:\test\osprey-runs\sea-ad\runs\experiments\seaad-raw-4files-libdecoy-r1.0-default-cacheoff<tag>`
(`run.log`, `perfviz.png`), counters `<tag>.counters.csv` beside them. Every arm gives the same four
first-pass counts (63977, 71646, 71413, 52736). Summary script: `ai/.tmp/sessions/20261129-tdp43-uw8/sum-arms.sh`.

| Arm (tag) | Build | Read defer | Peak private | Peak managed | Wall |
|---|---|---|---|---|---|
| `exp4bgc8` (reference, 12/14 morning) | #5153 | 0 | 22.2 GB | 16.5 GB | 13.4 min |
| `exp7rowcopygc8` | row-copy fix | 0 | 22.3 GB | 16.5 GB | 14.0 min |
| `exp4bgc8defer1b` | #5153 | 1 | 21.2 GB | 16.4 GB | 13.9 min |
| `exp7rowcopygc8defer1` | row-copy fix | 1 | 21.4 GB | 16.1 GB | 13.8 min |
| `exp4bgc8defer2` | #5153 | 2 | **16.5 GB** | 14.4 GB | 14.3 min |
| `exp7rowcopygc8defer2` | row-copy fix | 2 | **18.7 GB** | 15.0 GB | 14.3 min |

(`exp4bgc8defer1`, 20.5 GB / 15.3 min, ran with a cold disk cache straight after the 82-file run: its
first file took 2 minutes to load. Not used.)

- **Read defer 2 is the lever: 3.5 to 5.7 GB off the peak for 0.3 to 0.9 min in 14** (the defer-0 arms
  themselves span 13.4 to 14.0). The plots show a level band; perfviz's text calls the private floor
  RISING on both defer-2 arms, which the plot does not bear out (floor 8.5 GB is the first file's start).
- **Read defer 1 buys about 1 GB.** The next file fills while the model trains, and the model's end is the peak.
- **The row-copy fix shows nothing** in peak, time or collections at this resolution (committed locally,
  601a51cea8; allocation totals between identical builds differ by more than the 2.5 GB it removes).
  Two defer-2 arms differ by 2.2 GB, so differences under about 2 GB need repeats.
- **Where the peak is with defer 2:** the last seconds of the file's model. Managed goes 7.3 to 10.0 GB
  across the safeguard, to 12.0 GB across calibration, and stays there through the stub parquet write
  (`run.log` of `exp7rowcopygc8defer2`, 01:14:02 to 01:14:19). The safeguard counts all 70 features at once,
  each count holding a `ScoreCompetition.Scratch` of 41 bytes per base_id; calibration runs the general
  competition (`PercolatorQValues.ComputePerFileRunQvalues`) and a dictionary of best decoys.
  `OSPREY_SAFEGUARD_THREADS` (diagnostic, uncommitted, snapshot `exp8sg-vendor`) caps the counts in flight
  to measure how much of the peak that is.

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

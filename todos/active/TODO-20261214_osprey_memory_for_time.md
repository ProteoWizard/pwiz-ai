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

- [x] Measure `OSPREY_READ_DEFER=1` and `2`: defer 2 takes 22.2 GB to 16.5-20.0 GB for under a minute in
      14; defer 1 about 1 GB. Results below.
- [x] Out-of-fold scoring no longer copies every row one value wider (601a51cea8, local): built, 679/679
      tests, inspection clean, measured. No gain visible; not worth a PR by itself.
- [x] Cap on the safeguard's parallel feature counts: measured, no gain, removed.
- [ ] Decide how the opt-in is exposed: a command argument, automatic below a physical-memory threshold,
      or both.
- [ ] Repeat the chosen arms with memory held to 32 GB (needs the memory-hold harness; ask before
      relaunching it).
- [ ] Float feature rows: 82-file result read (no identification loss; entrapment slightly up in every
      view, to be looked at before proposing). With defer 2: 16.2-16.3 GB. Find which feature moves in float.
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

### Same-build double run (finished 2026-12-15 10:53)

Run: `D:\test\osprey-runs\sea-ad\runs\experiments\seaad-82files-libdecoy-r1.0-default-doublegc8`
(`run.log`), build `exp4b-vendor` (#5153), `DOTNET_GCConserveMemory=8`, 30 threads, exit 0, 5h45m.
Plots: `ai/.tmp/sessions/20261129-tdp43-uw8/perf82-double.png` and `perf82-float.png`; numbers from
`cmp82e.py` beside them.

**Identifications and entrapment.** Every count of this run equals the older comparator's column in the
table above (4,669,963 first-pass targets; 102,426 / 41; 141,049 / 2,159; 16 of 6,723 protein groups), so
the table stands as a same-build comparison and nothing between v346 and #5153 moved results.

**Memory (both plots read).** Float rows do not lower the run's peak at 82 files.

| Private peak (managed p50) | double | float |
|---|---|---|
| PerFileScoring | 24.1 GB (11.5) | 22.0 GB (10.7) |
| FirstPassFDR (the run's peak) | 36.2 GB | 38.1 GB |
| PerFileRescoring | 22.7 GB | 22.2 GB |
| SecondPassFDR | 13.9 GB | 15.9 GB |

The scoring band is level across 82 files in both, about 1 to 2 GB lower with float rows. FirstPassFDR,
which sets the peak, is 1.9 GB higher in the float run; managed peaks are 27.9 and 26.9 GB, so the two
are equal within the run-to-run spread seen in the four-file arms.

**Time.** Float 5h28m, double 5h45m; PerFileScoring 16,271 s against 17,272 s, the other three steps
within 30 s. The double run shared the machine with Osprey builds and two three-file Stellar runs from
about 08:40 to 10:00 (3h30 to 4h50 elapsed, where its log gaps lengthen), so the 17 minutes cannot be
credited to float rows. Its disk figure (15.8 GB against 12.5 GB) is drive-wide and includes those runs.

**Conclusion.** At cohort scale float rows buy about 2 GB in the scoring band, nothing at the peak, no
identifications either way, and slightly more entrapment in every view. That does not justify a change
that alters results; the probe branch stays local.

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

## Safeguard cap arms (2026-12-15): no gain, switch dropped

Same four files, read defer 2 unless noted, snapshot `D:\test\osprey-runs\_bin\exp8sg-vendor` (row-copy fix
plus a diagnostic `OSPREY_SAFEGUARD_THREADS`, never committed). Same four first-pass counts in every arm.

| Arm (tag) | Read defer | Features counted at once | Peak private | Peak managed | Wall |
|---|---|---|---|---|---|
| `exp8gc8defer2sg4` | 2 | 4 | 16.9 GB | 14.8 GB | 14.6 min |
| `exp8gc8defer2sg8` | 2 | 8 | 17.2 GB | 15.4 GB | 14.4 min |
| `exp8gc8defer2sg0` | 2 | all (30) | 20.0 GB | 14.2 GB | 14.2 min |
| `exp8gc8defer0sg4` | 0 | 4 | 20.9 GB | 16.3 GB | 14.1 min |

- **Uncapped defer-2 arms now span 16.5 / 18.7 / 20.0 GB** on the same settings, so the capped arms
  (16.9, 17.2) are inside the spread. The cap is not shown to do anything, and the switch was removed
  from the working tree.
- **Where the defer-2 peak really is: the next file's calibration scoring**, in 5 of 6 defer-2 runs
  (`run.log` of `exp8gc8defer2sg0`, 02:27:32 to 02:27:55). The model finishes and managed memory falls from
  12.2 to 4.1 GB, but private bytes stay at 16.8 GB; the next file's two calibration passes then allocate
  4 to 5 GB in 2 to 4 seconds each on top of that, to 20.4 GB. How high that lands depends on when the
  collector runs, which is the run-to-run spread. The peak is unreturned heap plus a burst of garbage, not
  data being held.
- Calibration scoring's allocations, for the record (`Calibrator.cs` around line 1589): every window load
  copies the window's resident spectra (`SpectraWindowIndex.CopyResidentWindow`, because calibration
  adjusts m/z in place), and `PreprocessSpectrumForXcorrF32` allocates three working arrays per spectrum
  that a per-thread buffer would remove (about 56 KB per spectrum, 9 GB per pass, 18 GB per file of roughly
  330). A burst that large fills the collector's budget either way, so removing it is not expected to lower
  the peak; unmeasured.
- A zero-output change, committed locally as ddd4716af5 (679/679 tests, inspection clean): the model's
  calibration computed peptide q-values over every row and discarded them
  (`PercolatorQValues.ComputePerFileRunQvalues` with `out _`); it now calls a precursor-only
  `ComputePerFileRunPrecursorQvalues`. Measured with defer 2 (snapshot `exp9cal-vendor`):
  `exp9calgc8defer2` 16.5 GB / 14.2 min, `exp9calgc8defer2b` 19.1 GB / 14.2 min, against the unchanged build
  run alongside, `exp4bgc8defer2c` 18.4 GB / 14.4 min and `exp4bgc8defer2d` 17.7 GB / 14.4 min. Same counts;
  no gain above the spread.
- **Double rows with read defer 2 over ten runs: 16.5 to 20.0 GB, middle about 18 GB.** The access
  violation (next section) did not recur in the two repeats.

## Float rows with read defer 2, and 16 threads (2026-12-15)

Same four files, `ConserveMemory=8`, read defer 2. Double = `exp4b-vendor` (#5153); float =
`exp6float-vendor` (probe branch). Console log `ai/.tmp/sessions/20261129-tdp43-uw8/float-defer-arms.console.log`.

| Arm (tag) | Rows | Threads | Peak private | Peak managed | Wall | First-pass counts |
|---|---|---|---|---|---|---|
| `exp4bgc8defer2`, `exp7rowcopygc8defer2`, `exp8gc8defer2sg0` | double | 30 | 16.5 / 18.7 / 20.0 GB | 14.2 to 15.0 GB | 14.2 to 14.3 min | 63977 71646 71413 52736 |
| `exp6floatgc8defer2` | float | 30 | 16.2 GB | 14.6 GB | 13.8 min | 63974 71403 71037 52473 |
| `exp6floatgc8defer2b` | float | 30 | 16.3 GB | 14.9 GB | 13.9 min | same as above |
| `exp4bgc8defer2t16` | double | 16 | 15.1 GB | 12.0 GB | 17.5 min | 63977 71646 71413 52736 |
| `exp6floatgc8defer2t16` | float | 16 | 12.4 GB | 10.7 GB | 17.0 min | 63974 71403 71037 52473 |

- **Float rows on top of read defer 2: 16.2 and 16.3 GB**, at the low end of the double arms' 16.5 to 20.0 GB
  and without their spread in these two runs; no time cost. Both float peaks are still at the next file's
  calibration scoring. Float changes results (four-file first-pass counts 0.0% to 0.5% lower per file; at
  82 files the totals were level, see above), so it stays a proposal.
- **Fewer threads lower the peak**: 16 threads take double rows to 15.1 GB and float rows to 12.4 GB, for
  about 3 minutes in 14 on this machine. A laptop with fewer cores gets this without asking.
- **One crash, not reproduced:** `exp4bgc8defer2b` (double, 30 threads, defer 2; the #5153 build) ended on
  its fourth file with `System.AccessViolationException` inside `List<int>.Sort` called from
  `CalibrationScorer.CompeteCalibrationPairs` (calibration pass 2; peak to that point 19.6 GB). That code is
  safe managed code with a consistent comparison, so the fault is memory corrupted elsewhere (native reader,
  runtime or hardware), not that method. The Windows event log holds no other Osprey crash in 45 days, and
  the same build and settings completed in `exp4bgc8defer2`. Stack: the console log above, lines 1987 on;
  event 1026 at 2026-12-15 03:46:33. No dump was written. Watch for a second one.

## Laptop recipe (32 GB, from 2026-12-15)

Nothing here needs a new build: master has `ConserveMemory=8` (#5152) and the read-defer switch (#5153).

1. Run master as is, one file at a time, with `--timestamp --memstamp`, and plot the log with
   `ai/scripts/perfviz.py <log> --files N` (or `perfviz.html`). On UW8 at 30 threads this is 22.2 GB.
2. If memory is short, set `OSPREY_READ_DEFER=2` (environment variable). On UW8: 16.5 to 20.0 GB for
   0.3 to 0.9 min in 14. Output is identical.
3. If still short, lower `--threads`. On UW8, 16 threads with defer 2: 15.1 GB, 17.5 min for four files.
4. `OSPREY_READ_DEFER=1` is worth about 1 GB and is not worth choosing over 2.
5. The whole-experiment FirstPassFDR step does not grow with the number of files. Its memory is a flat
   band set by the number of file lanes, which the step chooses from free memory. In the 82-file float
   run the log reads `First-pass FDR file lanes: 7 (limited by memory; 30 threads, 112.4 GB free, 7.3 GB
   per lane, 82 files)`, and managed memory holds at 21 to 27 GB through the diagnostics row walk
   (`--model-diagnostics` on) and at 5.5 to 5.7 GB outside it
   (`D:\test\osprey-runs\sea-ad\runs\experiments\seaad-82files-libdecoy-r1.0-default-floatgc8`). On a
   machine with less free memory the step takes fewer lanes. An earlier version of this item said the
   step scales with the number of files; that was wrong, read from one run's peak, and the step has been
   run at 446 files without such growth.

## 32 GB laptop testing (from 2026-12-15)

- **4 files, raw, cache off** (`seaad-raw-4files-libdecoy-r1.0-default-cacheoff\run.log` on the laptop,
  14:00 to 14:54): identifications reported as matching, no memory issues. Total 54:15; peak 17.5 GB
  private, in PerFileScoring (89% of the wall); FirstPassFDR 2:42 with a peak near 16 GB; one log gap of
  40 s at about 0:46. From the perfviz plot the developer shared; the log itself is on the laptop.
- Next: 12 files, then all 82. The stage to watch at 82 is FirstPassFDR (36 to 38 GB private on the
  64 GB desktop, where it sizes its file lanes from free memory).

## Runs in progress or queued

None running. Finished:

- 82-file SEA-AD with double rows on the float run's own base build (`exp4b-vendor`, `ConserveMemory=8`):
  `D:\test\osprey-runs\sea-ad\runs\experiments\seaad-82files-libdecoy-r1.0-default-doublegc8`, results in
  "Same-build double run" above. Script `ai/.tmp/sessions/20261129-tdp43-uw8/run-double-82.ps1`.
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

### 2026-12-15 - Night session: read defer, float rows, safeguard cap

Timeline in `ai/.tmp/night-session-budget-20261214.md`. Branch is now on master 5d9eedd4c6 with one local
commit (601a51cea8, row-copy fix) and an unbuilt-at-time-of-writing calibration q-value change. Measured:
float rows at 82 files, read defer 0/1/2, row-copy fix, safeguard cap, float with defer 2, 16 threads.
Outcome: `OSPREY_READ_DEFER=2` is the one switch that pays, and it is already on master; none of the
zero-output code changes tried tonight shows a gain above the 2 to 3.5 GB run-to-run spread, so no PR was
opened. Open question for the opt-in: expose read defer 2 as an argument, switch it on automatically below a
physical-memory threshold, or both.

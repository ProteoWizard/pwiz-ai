# TODO: Release per-file scoring's memory between its phases, then reduce what the run's model needs

## Branch Information
- **Branch**: `Skyline/work/20261212_osprey_scoring_phase_memory` (`C:\proj\pwiz` on BRENDANX-UW8; pushed 2026-12-13)
- **Base**: `master` at 4293c73038 (#5127, merged 2026-12-12; master merged into the branch as b6f0196c05)
- **Created**: 2026-12-12
- **Status**: Completed
- **PR**: [#5146](https://github.com/ProteoWizard/pwiz/pull/5146) (merged 2026-12-13)
- **Module**: `osprey`
- **Follows**: `todos/completed/2026/12/TODO-20261207_osprey_raw_read_warm.md` (#5127), whose follow-up list holds the first read of this

## Goal

PerFileScoringTask was written when a file's work ended with its scoring, and it frees a file's memory at the
end of the file. A file now also trains its own first-pass model (the run's model) before it is done, so the
scoring phase's memory is carried through the training. Free everything the scoring phase held before the
model phase starts (Brendan, 2026-12-12: the first line of attack), and only then reduce what the model phase
itself allocates.

## The finding it starts from

From the `--memstamp` columns of a 12/10 probe run (SEA-AD 8 files, `.raw`, one lane, 128 GB machine;
`python ai/.tmp/sessions/20261129-tdp43-uw8/phase_mem.py <run.log>` on
`D:/test/osprey-runs/sea-ad/ioarms/seaad-raw-8files-libdecoy-r1.0-default-iorawcand3-logmem2-20261210_062810/run.log`).
Managed (no forced collection) / private GB, ranges over the 8 files:

| Boundary | Managed | Private |
|---|---|---|
| Coelution scoring done | 15.9-26.3 | 26.9-33.0 |
| Dedup done | 15.1-20.7 | 25.4-29.7 |
| Round 2 of the run's model trained | 18.7-26.4 | 32.9-37.5 |
| Out-of-fold scoring and safeguard done (16-19 s later) | 23.2-38.8 | 50.3-58.2 |
| Stub written | 15.4-32.8 | 52.9-61.8 |

* Each file's peak (56-62 GB private) is set in the model phase, in the 16-19 s after round 2 trains. Scoring
  ends at 27-33 GB.
* These are not post-GC numbers: the two probes the task had (`[MEM post-calibration]`, `[MEM scored file N]`)
  do not force a collection.

## What the model phase held from the scoring phase (read from the code, 2936cbb95f)

1. **Two copies of every entry's features.** `TrainOwnModelFromEntries` copied each entry's FDR features into
   `OwnModelRows` while the entry kept `Features`; the entries' arrays were nulled only after the stub write.
2. **The reference XIC of every entry** (`ReferenceXicRts` / `ReferenceXicIntensities`), also nulled only after
   the stub write. It is written only with the training export (`ParquetScoreCache.WritesReferenceXic`), so in
   an ordinary run it is computed by the scorer, held through the model, and never read.
3. **The scoring phase's locals** in `ProcessFile` (the spectra index, MS1 list, calibration, scorer context):
   in scope until the method returned, and the reader's account of the file was closed after it
   (`ReleasePrefetched` in `ScoreOrLoadForFile`'s finally).
4. The next file's read-ahead (about 4 GB at SEA-AD) is resident by design and is not part of this.

## Tasks

- [x] Step 1 (fc9a62b3f7): free the scoring phase before the model
  - `ProcessFile` calls a new `ScoreSpectra` (pure code motion of the load, calibration, scoring and dedup), so
    the phase's locals are out of scope, then `ReleasePrefetched`
  - `TrainOwnModelFromEntries` drops each entry's `Features` and reference XIC as it copies the row
  - the stub writer takes the coelution sum from `FdrEntry.CoelutionSum` when the entry has no features
    (`ParquetScoreCache.BuildFdrEntryColumns`, stub writes only)
- [x] Phase tracker (fc9a62b3f7): `Osprey.Core/MemoryPhases.cs`, under `OSPREY_LOG_MEMORY`. Each phase starts
      from an aggressive collection and logs `[MEM phase <label>]` with its floor, peak allocated, peak live
      after a gen-2, and private bytes at start and peak. Phases: read and calibrate, score, features
      checkpoint, model rows, model train, protein-best column, train round 2, out-of-fold scoring, safeguard,
      calibration, run q-values, stub write. Also `[MEM read-ahead]` (the reader's resident bytes).
- [x] Step 3a (fc9a62b3f7): the safeguard. `ScoreCompetition` groups the run's rows once and counts each
      feature with reused per-group arrays; `FdrTest.TestScoreCompetitionMatchesGeneralCount` holds it to
      `PercolatorQValues.CountPassingConservative`
- [x] Gates on fc9a62b3f7: 669/669 tests, inspection clean, `regression.ps1 -Dataset Stellar` passed
- [x] Step 2 (8079e69a97; 669/669 tests, inspection clean, Stellar regression passed): the scorer leaves the
      reference XIC null unless the run writes it (`keepReferenceXic`, from `WritesReferenceXic`). About 1 GB
      less per run: live at model rows 14.8 / 10.7 -> 13.8 / 9.8, scoring private peak 29.6 / 23.1 -> 27.3 / 22.1
      (`...-defaultphasemem4-20261212_094407/run.log`)
- [ ] Target (Brendan, 2026-12-12): DIA-NN does this phase comfortably under 20 GB. Remaining gap after the
      safeguard, in order: garbage the collector leaves in scoring (private 8-10 GB over live), the next
      file's read-ahead held through the model (4 GB), the scoring phase's own live peak
- [ ] The same review of PerFileRescoring (its own model phase, `PerFileRescoreTask.cs` near line 1832)
- [ ] Re-measure on a 64 GB machine, and revisit `--parallel-files` (auto mode's 3x-input footprint and
      threads / 8 rule were sized before the direct read; see the 12/12 note in the #5127 TODO)

## Results (SEA-AD, `.raw`, one lane, BRENDANX-UW8 128 GB; runs under `D:/test/osprey-runs/sea-ad/ioarms`)

GB, file 1 / file 2 of a 2-file run. Library resident 4.3; the reader holds 4.05 of the next file during file 1.

| Phase | Floor (live) | Peak allocated | Private peak |
|---|---|---|---|
| Read and calibrate | 4.2 / 9.6 | 16.2 / 19.9 | 20.0 / 21.0 |
| Score | 8.4 / 9.7 | 26.6 / 21.9 | 29.0 / 23.5 |
| Model rows | 14.7 / 10.7 | 18.8 / 13.6 | 20.5 / 14.4 |
| Train round 1 | 13.1 / 8.7 | 22.6 / 18.6 | 23.4 / 19.0 |
| Train round 2 | 13.4 / 9.0 | 16.0 / 11.8 | 17.1 / 13.0 |
| Safeguard, before | 13.4 / 9.0 | 41.8 / 40.5 | 47.2 / 41.0 |
| Safeguard, after | 13.4 / 9.0 | 16.7 / 12.4 | 17.5 / 13.1 |
| Stub write | 10.5 / 6.1 | 11.9 / 7.5 | 12.7 / 8.2 |

* Before: `seaad-raw-2files-libdecoy-r1.0-defaultphasemem2-20261212_090048/run.log`; after:
  `...-defaultphasemem3-20261212_091325/run.log`. The safeguard takes 2.6 s where it took 15 s, the whole
  model 106 / 103 s where it took 121 / 118 s, and it reports the same counts.
* The task's highest private peak is now scoring (29.6 / 23.1 GB), where it was the safeguard (47.2 / 41.0).
* A 4-file run of step 1 alone (`...-defaultphasemem1-20261212_083926/run.log`): the model starts 1.7-2.0 GB
  below what scoring leaves, with the features and XIC dropped as the rows are built.

### Collector settings (same binary, env var only; private peak GB file 1 / file 2, scoring seconds)

| Arm | Scoring | Model training | Coelution scoring s |
|---|---|---|---|
| Default (Server GC, concurrent) | 27.3 / 22.1 | 23.5 / 19.0 | 112 / 107 |
| `DOTNET_GCConserveMemory=7` | 24.6 / 19.0 | 22.1 / 17.8 | 118 / 108 |
| `DOTNET_GCConserveMemory=9` | 22.2 / 17.3 | 20.7 / 15.4 | 117 / 112 |
| `DOTNET_GCgen0MaxBudget` 256 MB | 28.0 / 22.6 | 23.5 / 18.8 | 113 / 107 |
| `DOTNET_GCHeapCount=8` | 30.7 / 21.2 | 24.6 / 20.4 | 114 / 108 |

* Runs `...-defaultgcconserve7-20261212_095348`, `...gcconserve9-20261212_103057`, `...gcgen0-256m-20261212_100312`,
  `...gcheaps8-20261212_104038`. Not adopted: a default needs whole-pipeline timing and a decision.
* Scoring's live peak on file 1 (16.5 GB) is accounted for: library 4.3, scored entries with features about
  5.4 by the end, next file read ahead up to 4.1, windows in flight about 2.5. The file's own spectra are
  already released per window (`SpectraWindowIndex.ReleaseWindowsAsLoaded`). The run trains on 70 of 109
  features, so a compact vector would save about 1.4 GB but every reader assumes the 109-wide layout.

## Goals in machine terms (Brendan, 2026-12-12)

The 20 GB figure was what DIA-NN is known to reach, not a requirement, and is not worth much time. The goals
are: one file at a time runs comfortably on a 32 GB machine, and two or three files at once on a 64 GB machine.
If the 32 GB case costs real time it can be an optional low-memory setting (for example no read-ahead). Explicit
collections in the code are not wanted: where the excess is garbage, the collector handles it best on its own.
A memory profiler (dotMemory) is the tool for setting a held-memory goal per scenario and seeing what is held.

## The full pipeline and the collector (same binary 8079e69a97, no probes)

* The phase probes understate real peaks: each forces a compacting collection, which hands heap back to the OS.
  Without probes the default peak on this 128 GB machine is still 54.3 GB private.
* 4 files, full pipeline: default 19:09 (PerFileScoring 16:04), peak private 54.3 / 36.1 / 20.8 / 18.7 GB by
  stage; `DOTNET_GCConserveMemory=9` 20:22 (+6.4%), peaks 34.3 / 18.4 / 15.6 / 13.2 GB
  (`...-defaultperf-default-20261212_114749`, `...-defaultperf-conserve9-20261212_120659`). Not adopted.
* `DOTNET_GCTotalPhysicalMemory` (hex bytes) tells the collector the machine is smaller. 2 files, PerFileScoring:
  128 GB (actual) 8:36 and 54 GB peak; told 64 GB 8:32 and 36.8 GB; told 32 GB 8:48 and 24.5 GB
  (`...-defaultgcram64-20261212_123651`, `...-defaultgcram32-20261212_122802`).
* 6 files told 64 GB, by lanes: 1 lane 23:24 / 47.8 GB, 2 lanes 19:31 / 48.6 GB, 3 lanes 18:58 / 48.6 GB
  (`...-defaultgcram64-{1,2,3}lane-*`). Two or three lanes fit and gain 17-19%; three adds 33 s over two.
* **What the setting is (inferred from the numbers, not confirmed in the .NET documentation):** it appears to
  cap the managed heap at 75% of the stated memory. Peaks sit on it (24.5-24.6 GB at "32 GB", 48.6 GB at
  "64 GB"), and one 6-file arm told 32 GB failed with OutOfMemoryException in `ScoreCompetition.Scratch`
  (about 90 MB of arrays on each of 30 threads) at 25 GB private, on file 5, where a real machine would page.
  So a peak under this setting is the cap, not the need. The reading that stands: the model phase needs close
  to 24 GB of managed heap at its worst (passed in two runs, failed in one).
* A real hold on UW25 (32 of 64 GB locked, the #5127 build, 4 files; in the #5127 TODO) pages heavily, with the
  stalls in the end-of-file training step that fc9a62b3f7 reduced. Repeating that hold with this branch is the
  test that counts.

## The reader's budget (a defect in fc9a62b3f7, fixed in 88058d6dd7)

* fc9a62b3f7 gives a file's spectra back right after scoring. The reader held back only while a lane held
  spectra, so through the model phase (about 105 s) nothing held it: 6 files at one lane had 17.70 GB of
  spectra resident against a 4.06 GB budget (every remaining file), 4 files 11.65 GB. On a cohort it would grow
  without bound. #5127 itself was never affected (2.80 GB of a 2.59 GB budget at 12 CHS files; 4.48 of 4.06 at
  8 SEA-AD files).
* 88058d6dd7: the reader waits on a lane still working on a file (`_laneFiles`), not on the bytes it holds;
  `ReleaseSpectra` gives the bytes back without ending the lane's hold. Also `OSPREY_READ_DEFER=1` (off by
  default): a file's read starts only once fewer files hold spectra than the budget counts, so with one lane it
  starts when scoring ends and runs while the model trains.
* 6 files, one lane, PerFileScoring (`...-defaultgcram{64,32}-{fix,defer}-*`):

  | Collector told | Deferred start | Wall | Peak private | Spectra resident peak |
  |---|---|---|---|---|
  | 64 GB | before the fix | 23:24 | 47.8 GB | 17.70 GB |
  | 64 GB | off | 23:38 | 40.0 GB | 4.48 GB |
  | 64 GB | on | 23:34 | 37.8 GB | 4.48 GB |
  | 32 GB | off | 24:18 | 24.6 GB | 4.48 GB |
  | 32 GB | on | failed on file 5 (out of memory, above) | | 4.48 GB |

  The deferred start saves about 2 GB for no time on the HDD. Not yet measured on SSD, and no read-ahead on/off
  pair on SSD exists in the earlier TODOs (asked 2026-12-12: the cost of turning read-ahead off on SSD should be
  known before any switch). SSD-staged CHS inputs are in `C:\proj\ai\.tmp\ssd-test\raw`.
* Gates on 88058d6dd7 / b6f0196c05: 669/669 tests, inspection clean, `regression.ps1 -Dataset Stellar` passed.

## Read start on SSD (CHS 12 files, full pipeline, `phase-mem6-vendor`)

Logs `ai/.tmp/sessions/20261129-tdp43-uw8/run-ssd-defer{0,1,2}.out`; runs in `C:\proj\ai\.tmp\ssd-test\runs`.

| `OSPREY_READ_DEFER` | Stage 1-4 | Peak private |
|---|---|---|
| 0, start when there is room | 2540 s | 33.6 GB |
| 1, start when the lane finishes scoring | 2514 s | 32.3 GB |
| 2, no read-ahead | 2658 s (+4.6%) | 31.5 GB |

* Mode 1 costs nothing on SSD or HDD (23:34 vs 23:38): a candidate for the default.
* No read-ahead costs about 5% on SSD for about 2 GB. The HDD arm of mode 2 was not run (set aside 2026-12-12
  in favor of the held-memory work); arm 2 here was stopped in its last stage, so it has no pipeline total.

## What one file holds (HeapReport, e5ab76e95e)

`pwiz_tools/Skyline/Executables/DevTools/HeapReport` reads a running process through ClrMD and writes its
managed heap by type and by holding field. Build: `Build-Skyline.ps1 -Target HeapReport -Configuration Release`.
Osprey calls it at the retention snapshot points when `OSPREY_HEAP_REPORT_EXE` is set (`_DIR` for the output,
`_AT` to filter labels). One SEA-AD file, reports in `D:\test\osprey-runs\sea-ad\heapreport\r1`:

| Holder | post-calibration | perfile-scoring-peak | perfile-model-start |
|---|---|---|---|
| Library: `LibraryFragment[]` | 2.83 GB | 2.83 | 2.83 |
| Library: entries, strings, mods, id lookup | 1.6 GB | 1.6 | 1.6 |
| This file's spectra (m/z 2.69, intensity 1.35) | 4.05 GB | released | released |
| `FdrEntry.Features` | none | 3.67 GB (109 each) | 2.40 GB (70 each) |
| `FdrEntry` objects (4.4M) | none | 0.79 GB | 0.79 GB |
| Top-6 fragment m/z cache (`FragmentMath`) | 0.02 GB | 0.73 GB | 0.73 GB |
| Total | 8.33 GB | 9.46 GB | 8.42 GB |

* The library is half of what is held and is the same for every lane. A fragment is about 36 bytes, 8 of them
  a custom-loss mass that is nearly always unused; a 16-byte layout would save about 1.4 GB.
* The top-6 cache is 6.2M small arrays in a dictionary. The callers already compute an entry's windows once
  per pass, so the cache only saved a selection among a dozen fragments; replaced by an allocation-free
  selection (in progress, gates running).
* Each report took 5-10 minutes on 28-49M objects (the run 28:36 instead of 9): the by-holder pass is the cost.
* Only the three direct snapshot points reported; the model-training and safeguard phases are not covered yet.

## Reductions made from the reports (2026-12-12 evening; each: 669/669 tests, inspection clean, Stellar regression passed)

| Commit | Change | Effect |
|---|---|---|
| bee843b2dd | Removed the top-6 fragment m/z cache; the prefilter selects its six without allocating | -0.73 GB for the whole run; two SEA-AD files 8:39 against 8:36 |
| 7a908910e3 | Training candidates share the model's feature rows instead of cloning them | Model train peak live 11.14 -> 9.21 GB, private peak 16.85 -> 14.53 GB (one file, `run-noclone.out`) |
| 05db13d1f0 | `LibraryFragment` 32 -> 16 bytes: `IonType` a byte, custom loss mass in a table the annotation indexes | Expected -1.3 GB for the whole run; measured in the 82-file run below |

* `OSPREY_HEAP_REPORT_DELAY` (7a908910e3) writes a report that many seconds into a memory phase, which is how
  the second copy was found: 15 s into `model train` the heap held `Double[][] -> Double[]` 2.44 GB (the
  model's rows) and `PercolatorEntry.Features -> Double[]` 2.40 GB (a clone per candidate, and with one run
  every row is a candidate). Report: `D:\test\osprey-runs\sea-ad\heapreport\r2-train`.
* The same report shows the gradient-boosted trees' working arrays at about 2-3 GB (`TreeWorkspace` `srcOrdered`
  / `dstOrdered` byte arrays 1.0 GB each, `ordered` 0.77 GB, gradient arrays 0.8 GB). Not looked at yet.
* The safeguard phase lasts 2.6 s, so a report 5 s in missed it; its probe line gives 3.3 GB allocated in it.
* `HeapReporter` (Osprey.Core) now launches the tool; `ProfilerHooks` and `MemoryPhases` call it.

## The 82-file run on 05db13d1f0 (launched 2026-12-12 21:27, BRENDANX-UW8)

`Run-SeaAd.ps1` at its defaults (one lane, 30 threads, no `--spectra-cache`, model diagnostics on) on mzML with
no cache beside it (`D:\test\osprey-runs\sea-ad\mzml-nocache`, 82 hard links), exe
`D:\test\osprey-runs\_bin\phase-mem11-vendor`. The arm of #5127's UW25 run (7h31m, private peak 54.3 GB), on a
128 GB machine. Run directory `D:\test\osprey-runs\sea-ad\runs\phasemem\seaad-82files-libdecoy-r1.0-defaultphasemem11-20261212_212759`.
Night log `ai/.tmp/night-session-budget-20261212.md`.

**Result: exit 0, the same counts as the run before this branch** (102,767 of 2,990,424 target precursors at 1%
experiment-level FDR, 6,753 protein groups, 102,676 library spectra in `out.blib`).

Windows Update rebooted the machine at 23:30, 2h01m in with 31 files scored. The run was resumed at 04:22 on
12/13 (`-Resume -OutDir <run directory>`, the same exe) and finished at 08:16. So there are two logs in the run
directory: `run.part1-before-reboot.log` (files 1-31, plot `perfviz-part1-files1-31.png`) and `run.log` (files
32-82 and every later stage, plot `perfviz-part2-files32-82-and-later-stages.png`, interactive `perfviz-part2.html`).

| Stage | Before (#5127 tip, UW25, 64 GB) | This branch (UW8, 128 GB) |
|---|---|---|
| PerFileScoring time | 6h32m | 4h59m (2h01m for 31 files + 2h58m for 51) |
| PerFileScoring managed p10 / p50 / peak | 14.5 / 22.9 / 46.3 GB | 11.6 / 15.6 / 28.8 and 9.8 / 14.7 / 30.2 GB |
| PerFileScoring private peak | about 54 GB | 36.2 GB |
| FirstPassFDR | 13m, private 50.0 GB | 10m, private 42.2 GB (managed 3.9 / 18.3 / 30.9) |
| PerFileRescoring | 35m, private 27.2 GB | 36m, private 27.0 GB (managed 9.3 / 12.7 / 24.4) |
| SecondPassFDR | 10m, private 21.6 GB | 10m, private 22.4 GB (managed 3.5 / 4.5 / 7.1) |

* The two runs are on different machines, so the times are not a clean comparison (UW8 is the faster machine);
  the memory figures are, and UW8's 128 GB gives the collector less reason to collect than UW25's 64 GB did.
* PerFileScoring is level in both parts: private memory is a per-file sawtooth of about 21-35 GB with no trend
  (read from the plots; perfviz's text line called the private floor "rising" in part 1 because its first floor
  sample falls in library load). No reporting gap reached 30 s.
* The overall peak is now FirstPassFDR, a burst of a few minutes to 42.2 GB private with a managed floor of
  3.9 GB. Nothing on this branch changed that stage.
* The managed spikes to 25-30 GB in PerFileScoring are uncollected garbage ahead of a collection, not live
  data: 31 of 44 fall at the start of the run's own model (rows rebuilt 109 to 70 wide on top of scoring's
  garbage) and 12 in calibration scoring of the next file; each drops to 9-13 GB within seconds.

## Open

- [x] Held memory at the phase boundaries, as text (HeapReport, above)
- [x] A report inside a phase (`OSPREY_HEAP_REPORT_DELAY`)
- [x] A fast mode for HeapReport (`--types-only`; built 2026-12-13, to commit with the next gate)
- [x] Fragment layout: 16-byte `LibraryFragment` (05db13d1f0)
- [x] The gradient-boosted trees' working arrays: NOT 2-3 GB. That figure counted shared arrays once per
      closure (294 closures referencing a few arrays); model training's live peak is about 1.4 GB above its
      start. HeapReport now credits a large object once per holder. Nothing to do here.
- [x] The scored entries: rows hold only the recorded features (70 of 109 by default), about 1.4 GB per file,
      and the model takes the rows without a copy. Edited 2026-12-13 (`PinFeatureSelection.SlotsOf`,
      `VectorLength`); one row shape per search, a wrong size throws `ArgumentException`; tests state rows
      through `Osprey.Test/TestFeatureRows.cs`. Gated and measured (see "Compact feature rows, measured").
- [x] SSD arms: read-ahead as it is, deferred start, and off (above)
- [ ] Read start default. Mode 1 is free only as measured: 12 CHS `.raw` files (18 s reads) on SSD and HDD.
      Mode 0 is the reader's design from #5127, built to hide a cold HDD read behind scoring (TODO-20261207),
      and was never compared with a deferred start, which did not exist then. To measure: mode 0 against 1 on
      SEA-AD from `.raw` (first priority) and mzML, HDD and SSD, reading the lane wait. Likely outcome a
      memory-aware `auto` (eager when memory allows, deferred when short), decided at startup and logged.
- [x] (hold done 12/14: 29.5 min, about 1 GB paged, see "PR #5146 on a real 64 GB machine"; the laptop run is
      carried in the follow-up TODO) Repeat UW25's 32 GB hold with this branch; Brendan will also run a real 32 GB laptop (8 logical
      processors) once there is a PR. Baseline to beat: TODO-20261207, 4 SEA-AD `.raw` files with 32 GB held
      completed but paged (46 min against 29), managed peak 34-36 GB in end-of-file model training.

## PR #5146 on a real 64 GB machine: SEA-AD 82 files on BRENDANX-UW25 (started 12/13)

Build `516b252e5d` (Release, vendor readers) at `D:\test\osprey-runs\_bin\pr5146-516b252e5d-vendor`, the same
three arms, runner (`Run-SeaAd.ps1`) and defaults as the #5127 runs in TODO-20261207 ("A real 64 GB machine"),
one after another: `.raw`, mzML with no cache, mzML with `.spectra.bin`. Chain log
`ai/.tmp/sessions/20261210-01RYVSWa/chain-5146.log`; runs under `D:\test\osprey-runs\sea-ad\runs\pr5146\`.

* **`.raw` arm: exit 0 in 7h 24m (12:50 to 20:15 on 12/13), peak private 32.8 GB where #5127 reached 51.3 GB,
  no paging, identical counts** (102,767 precursors at 1% experiment FDR, 6,753 protein groups, 102,676 library
  spectra). `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5146\seaad-raw-82files-libdecoy-r1.0-defaultuw25-raw-20261213_125025\run.log`
  (plot `perfviz-raw-82.png` beside it):

  | Stage | #5146 | #5127 | #5146 managed p10 / p50 / peak | #5146 private peak | #5127 private peak |
  |---|---|---|---|---|---|
  | PerFileScoring | 6h 8m | 6h 39m | 9.6 / 14.3 / 25.0 GB | 32.8 GB | 51.3 GB |
  | FirstPassFDR | 12m | 13m | 3.9 / 10.1 / 17.9 GB | 24.8 GB | 48.9 GB |
  | PerFileRescoring | 55m | 55m | 7.8 / 11.0 / 19.9 GB | 23.8 GB | 23.9 GB |
  | SecondPassFDR | 10m | 11m | 3.4 / 4.9 / 7.1 GB | 16.5 GB | 17.6 GB |
  | Total | 7h 24m | 7h 58m | | | |

  PerFileScoring is 31m faster as well as 18.5 GB lower. FirstPassFDR's private peak halves because it no
  longer starts with the scoring stage's uncollected heap. The later stages are unchanged, as the PR says.
  The managed floor is level through scoring (7.3 to 7.8 GB) and the total floor falls over the run
  (-112 MB/file); 8 reporting gaps of 30-33 s.
* **mzML arm (no cache beside the files): exit 0 in 7h 0m (20:15 on 12/13 to 03:15 on 12/14), peak private
  35.7 GB where #5127 reached 54.3 GB, no paging at any check-in, identical counts** (102,767 precursors,
  6,753 protein groups, 102,676 library spectra). `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5146\seaad-82files-libdecoy-r1.0-defaultuw25-mzml-20261213_201529\run.log`
  (plot `perfviz-mzml-82.png` beside it):

  | Stage | #5146 | #5127 | #5146 managed p10 / p50 / peak | #5146 private peak | #5127 private peak |
  |---|---|---|---|---|---|
  | PerFileScoring | 6h 5m | 6h 32m | 10.3 / 14.8 / 29.7 GB | 35.7 GB | 54.3 GB |
  | FirstPassFDR | 12m | 13m | 3.9 / 10.2 / 17.8 GB | 26.7 GB | 50.0 GB |
  | PerFileRescoring | 34m | 35m | 9.8 / 13.3 / 23.5 GB | 26.6 GB | 27.2 GB |
  | SecondPassFDR | 9m | 10m | 3.5 / 4.2 / 7.1 GB | 18.9 GB | 21.6 GB |
  | Total | 7h 0m | 7h 31m | | | |

  The same shape as the `.raw` arm: PerFileScoring 27m faster and 18.6 GB lower, FirstPassFDR's private peak
  nearly halved, later stages unchanged. Both floors fall over the run (managed -58 MB/file, total
  -92 MB/file); 14 reporting gaps of 30-31 s.
* **Cache arm (mzML with `.spectra.bin` beside the files, all 82 read with `Streaming spectra from cache`): exit 0
  in 7h 31m (03:15 to 10:46 on 12/14), peak private 25.6 GB where #5127 reached 55.4 GB, no paging at any
  check-in, identical counts** (102,767 precursors, 6,753 protein groups, 102,676 library spectra).
  `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5146\seaad-82files-libdecoy-r1.0-defaultuw25-cache-20261214_031529\run.log`
  (plot `perfviz-cache-82.png` beside it):

  | Stage | #5146 | #5127 | #5146 managed p10 / p50 / peak | #5146 private peak | #5127 private peak |
  |---|---|---|---|---|---|
  | PerFileScoring | 6h 21m | 6h 48m | 4.9 / 8.0 / 15.7 GB | 25.6 GB | 55.4 GB |
  | FirstPassFDR | 12m | 13m | 3.9 / 11.5 / 16.7 GB | 24.0 GB | 50.4 GB |
  | PerFileRescoring | 48m | 49m | 5.0 / 6.1 / 14.1 GB | 16.9 GB | 19.6 GB |
  | SecondPassFDR | 9m | 10m | 3.5 / 4.4 / 6.8 GB | 12.5 GB | 13.8 GB |
  | Total | 7h 31m | 7h 59m | | | |

  The cache arm has the lowest memory of the three (PerFileScoring 29.8 GB below #5127, and 7 to 10 GB below
  this build's `.raw` and mzML arms) and is still the slowest: per-file scoring is 16m slower than mzML and
  re-scoring 14m slower, the same differences as on #5127. Floors fall over the run (managed -6 MB/file, total
  -40 MB/file); 7 reporting gaps of 30-38 s.
* **Summary for a 64 GB machine on #5146: the three input routes complete SEA-AD 82 files in 7h 0m to 7h 31m
  (27 to 34 minutes faster than #5127) with private peaks of 25.6 to 35.7 GB where #5127 reached 51 to 55 GB,
  and the same results.**
* **32 GB machine, emulated (4 SEA-AD `.raw` files, whole pipeline, 32 GB locked by `Hold-Memory.ps1`, 10:47 to
  11:17 on 12/14): exit 0 in 29.5 min, the time of the unheld run on #5127 (29 min), where #5127 with the hold
  took 46 min. About 1 GB written to the pagefile where #5127 wrote about 120 GB.** Same counts as #5127
  (83,274 precursors, 6,377 protein groups). Run:
  `D:\test\osprey-runs\sea-ad\runs\pr5146\seaad-raw-4files-libdecoy-r1.0-defaultuw25-hold32-20261214_104735\run.log`
  (plot `perfviz-hold32.png` beside it); 15 s samples in `ai/.tmp/sessions/20261210-01RYVSWa/mem-5146-hold32.csv`.

  | 4 `.raw` files, 32 GB held | #5146 | #5127 |
  |---|---|---|
  | Wall | 29.5 min | 46 min |
  | Managed peak | 18.2 GB | 35.7 GB |
  | Private peak (log / 15 s samples) | 20.8 / 20.6 GB | 37.8 / 41.4 GB |
  | Samples with page output (above 1,000 pages/s) | 13 of 126 (2) | 92 of 198 (78) |
  | Written to the pagefile | about 1 GB | about 120 GB |
  | Pagefile use, peak | 7.1% | 50% |
  | Longest reporting gap | 33 s | 251 s (stalls of 251, 235 and 166 s) |

  PerFileScoring 24m 25s (private peak 20.8 GB), FirstPassFDR 1m 53s (16.4), PerFileRescoring 2m 36s (16.7),
  SecondPassFDR 36s (16.1). Available memory fell to 1.1 GB at its lowest and page input was steady (median
  2,000 pages/s), which is the `.raw` files being read with little room left for the file cache, not Osprey's
  own memory being paged: private minus working set never exceeded 4.5 GB (18 GB on #5127). The stalls in
  end-of-file model training are gone.
* A `--parallel-files` sweep on this machine followed (results in TODO-20261213_osprey_memory_followup.md).

## Compact feature rows, measured (4ba9f4d6c7; two SEA-AD mzML files, `-LogMemory`, PerFileScoring only)

Gates: 669/669 tests, inspection clean, `regression-parallel.ps1 -Dataset All` 49 PASS / 0 FAIL. Committed
locally with the ion types (fcbece7914) and HeapReport (0e4552ef98). Runs
`D:\test\osprey-runs\sea-ad\runs\seaad-2files-libdecoy-r1.0-defaultprobe2f-phasemem12` (this build,
`_bin\phase-mem12-vendor`) and `...-phasemem11` (05db13d1f0). File 1 / file 2:

| Probe | 05db13d1f0 | 4ba9f4d6c7 |
|---|---|---|
| Model rows: live at start | 11.52 / 7.71 GB | 10.25 / 6.39 GB |
| Model rows: peak allocated | 14.33 / 10.59 GB | 10.65 / 6.80 GB |
| Model rows: time | 2.4 / 2.3 s | 0.8 / 1.1 s |
| Score: peak live | 13.01 / 10.45 GB | 12.56 / 10.59 GB |
| Score: private peak | 21.10 / 18.51 GB | 19.81 / 19.04 GB |
| Model train onward | identical | identical |

So: 1.3 GB less live at the end of scoring and 3.7 GB less allocated at model start (the rows are taken in
place, no 70-wide copy beside the 109-wide one). Nothing changes from model training on, because the old
code had already dropped the wide rows by then. The scoring phase's own peak is within run-to-run noise.
Coelution scoring time is unchanged (108-109 s and 105 s). With the probes' forced collections the whole
phase peaks at 20 GB private on a file that peaks at 30-36 GB in the 82-file run without them: the
difference is uncollected garbage, as the spike analysis said.

## Review before the PR (`/code-review medium`, 2026-12-13, on the branch with master merged in)

Master (#5140) merged in locally; re-gated: 669/669, inspection clean, Stellar regression passed. Two findings,
both checked against the code and dropped:

* "More than 251 distinct numeric loss masses aborts the library load." True and by design: the limit was
  reviewed on 2026-12-13 (above), it fails loudly, and the route past it is recorded. No library in use
  carries numeric losses in that number.
* "A resumed non-stub scores parquet assigns FDR vectors to `FdrEntry.Features`, which `SlotsOf` would refuse."
  Not reachable: `ScoreOrLoadForFile`'s three callers test the returned list only for null and discard it,
  so those rows reach neither the writer nor `RunModelScorer`.

## One unexplained test host crash (2026-12-13 08:26), recorded rather than dismissed

The Debug test run of the compact-row changes died after 630 passing tests, just after
`TestSubsetResolutionDetection` (the subset pipeline tests were next): `testhost.exe`, 0xC0000005, fault
address outside any module, reported by Windows as BEX64 (WER `AppCrash_testhost.exe_8a53157d...`, Application
log). The same code then passed 669/669 nine times in a row, and the four-dataset regression passed 49/49. One
in ten; not attributed to this branch and not ruled out.

This is the third record of a transient access violation in Osprey:

* TODO-20260731_osprey_bounded_stage5_handoff (completed/2026/07): one 0xC0000005 in a straight-through leg,
  passed on the next invocation. "If it recurs, it is real."
* TODO-20260826_osprey_stage7_stream_pool (completed/2026/08, "It is INTERMITTENT - roughly 1 in 26"):
  `Osprey --task PerFileRescoring` in StellarLibDecoy mode 3, `AccessViolationException` with an empty stack,
  0 in 20 in a soak. Suspect named and never proven: `ModelDiagnosticsData.Accumulator`'s dictionaries, fed
  from two sites with no lock; only the arm without `--model-diagnostics` was clean. Left at "re-run once and
  move on". That file has a 29 s repro rig. The accumulator still takes no lock (checked 2026-12-13; whether
  its callers now serialize it was not checked).
* TODO-20260901_osprey_stage5_reload_materialization (completed/2026/09): a 446-file run died at file 391 with
  a native `AccessViolationException` in `ParquetScoreCache.LoadFdrStubsFromParquet`; the relaunch passed it.
  (A fourth, in the stage 7 TODO at 257 files, was memory exhaustion and is a different thing.)

Four events in five months on different branches says a real low-rate defect. The subset pipeline tests run
model diagnostics, so today's fits the unproven suspect. Worth its own short investigation: audit how the
model-diagnostics accumulator is fed in parallel, and soak the subset pipeline tests.

## Follow-up PR, before memory is called optimized for a first release (agreed 2026-12-13)

First release is 4-6 weeks out. After this branch merges:

- [ ] `FdrEntry` slimming by a base class: the base holds what scoring produces, `FdrEntry` derives from it and
      adds the six experiment-level fields (experiment precursor, peptide and protein q-values, both posterior
      error values, the aggregate score), which only the experiment-level stages and sidecar loaders write.
      About 0.21 GB per file (0.28 GB if the two run q-values also leave the row). The re-score stage mixes
      freshly scored rows with loaded entries, so there the scorer must create the derived type.
- [ ] Library, at load, no change to results (about 0.45 GB off every phase and shared across lanes): share
      protein id arrays between entries with the same list (0.18 GB); replace the id dictionary with a sorted
      array or direct index (0.19 GB); share identical modification lists (about 0.1 GB).
- [ ] Transient garbage for small effort: the safeguard's per-thread arrays (3.3 GB allocated in 2.6 s), the
      calibration scoring burst at the start of each file.
- Not doing: sequences as bytes (adds code and risks reads allocating; the library stays read-only with no
  objects created by reading it); spectra m/z as float (not acceptable to mass spectrometrists); streaming
  spectra by window (that is `--spectra-cache on`, the user's lever when memory is short - worth a line in the
  documentation and a log hint).
- Its own sprint, results change: feature rows as float (about 1.2 GB per file).

## Reviewed with Brendan 2026-12-13: the 4-byte fragment annotation

- Custom losses: a static (per-process) table of up to 252 masses; a misuse throws. Glyco libraries will
  exceed it (hundreds to thousands of glycan remnant masses, and charged losses are not neutral losses). Route
  that keeps 4 bytes: ion type in 4 bits and charge in 4 bits frees a byte for a 16-bit loss index. Also not
  expressible today: two losses on one fragment (only as a summed custom mass) and internal ions (one ordinal).
- z ions: `ZH` and `ZHH` added with Skyline's names (`z.`, `z*`; `z'`, `z"`). A bare `z` is ambiguous (Skyline
  changed its meaning once and broke a user); when c/z masses are computed, settle which z a library means from
  its own m/z, as the load already checks stated b and y types. Expected first need: EThcD libraries built by
  transfer learning. Then: c and z masses for decoys, and a setting for the ion types to consider. Osprey
  writes no fragment annotations to a blib for proteomics (TODO-20260929), so nothing there depends on this.
- Cross-linked peptides: not covered by Osprey's entry model; unrelated to this struct.

## Progress Log

### 2026-12-12 - Started

Branch created from the #5127 tip while #5127 waits on UW25. Step 1, the phase tracker and the safeguard
committed locally as fc9a62b3f7 after the gates. Session files: `ai/.tmp/sessions/20261129-tdp43-uw8/`.

### 2026-12-13 - Merged

PR #5146 merged as commit 1a89d7c8e4. Shipped: less held by PerFileScoring while a run's model trains, the
reader's budget fix, the 16-byte library fragment with its 4-byte annotation (zh and zhh ion types), scored
feature rows that hold only the recorded features and reach the model without a copy, and the HeapReport
developer tool. Gates: 669 unit tests, inspection clean, 49 regression legs locally and 49 on TeamCity (build
4307919). Measured on 82 SEA-AD files: UW8 (128 GB) scoring private peak 36 GB where it was about 54 GB; UW25
(64 GB, `.raw`) 7h24m at 32.8 GB where #5127 took 7h58m at 51.3 GB, identical counts.

Master gained #5142, #5145 and #5148 between the tested head (516b252e5d) and the merge; the merge was clean
and those three were not part of this PR's TeamCity runs.

Deferred to TODO-20261213_osprey_memory_followup.md (branch `Skyline/work/20261213_osprey_memory_followup`):
the `FdrEntry` base class, the three library reductions, transient garbage, the `--parallel-files` memory
estimate, the read start default, and the 32 GB runs (the laptop run waits for that branch). Still open and
not carried: the review of PerFileRescoring's model phase and the under-20 GB target for the scoring phase.
The UW25 session's remaining arms for this PR (mzML, spectra cache, the 4-file 32 GB hold) report into this
file at its completed path. The transient test host access violation is recorded above and needs its own
investigation.

## --parallel-files sweep on the PR #5146 code, 2026-12-13 (BRENDANX-UW8, 32 threads, 128 GB)

PerFileScoring only, `--threads 30`, no spectra cache, inputs pre-read into the OS file cache
before the first arm. Runs in `D:/test/osprey-runs/sea-ad/runs/parallelfiles/` (one folder per
arm, `perfviz.png` in each); summaries in `ai/.tmp/sessions/20261129-tdp43-uw8/parallelfiles-sweep.out`
and `parallelfiles-sweep-raw.out`. The raw arms used `_bin/phase-mem12-vendor`, one commit behind
the PR head (before the merge of master).

| Files at once | mzML, 12 files: wall / private peak | raw, 8 files: wall / private peak |
|---|---|---|
| 1 | 40.8 min / 32.4 GB | 28.6 min / 31.0 GB |
| 2 | 35.5 min / 48.1 GB | 24.0 min / 44.8 GB |
| auto (chose 3 both times) | 33.5 min / 63.2 GB | 24.0 min / 57.1 GB |
| 4 | 33.8 min / 76.1 GB | 23.3 min / 66.9 GB |

- Speed gain over one file at a time tops out at 16-19% for both formats; raw gains no more than mzML.
  Most of it arrives at 2 files. The 8-threads-per-file floor (3 files here) still picks a count on
  the plateau.
- Memory: about 12-15 GB of private peak per added file on a base of about 17-19 GB. Managed p10
  stays at 5.5-8.4 GB in every arm, so much of each peak is garbage not yet collected.
- Auto's memory side: it estimated 12.9 GB per file for mzML (6 fit by RAM) and 18.8 GB for raw
  (4 fit). It has no term for the fixed base, so on a 64 GB machine with about 55 GB free and 24+
  threads it would choose 3 files, which peaked at 57-63 GB here. Not changed yet; open question
  is whether auto should weigh the small speed gain against the memory, for example stopping at 2.
- Only 8 raw files are on this machine, so the 3- and 4-file raw arms ran uneven rounds.

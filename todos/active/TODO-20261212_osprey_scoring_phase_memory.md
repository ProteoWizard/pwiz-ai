# TODO: Release per-file scoring's memory between its phases, then reduce what the run's model needs

## Branch Information
- **Branch**: `Skyline/work/20261212_osprey_scoring_phase_memory` (`C:\proj\pwiz` on BRENDANX-UW8; local only)
- **Base**: `master` at 4293c73038 (#5127, merged 2026-12-12; master merged into the branch as b6f0196c05)
- **Created**: 2026-12-12
- **Status**: In progress
- **PR**: none yet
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
Night log `ai/.tmp/night-session-budget-20261212.md`. Results to follow here.

## Open

- [x] Held memory at the phase boundaries, as text (HeapReport, above)
- [x] A report inside a phase (`OSPREY_HEAP_REPORT_DELAY`)
- [ ] A fast mode for HeapReport (types only): each report takes 5-10 minutes
- [x] Fragment layout: 16-byte `LibraryFragment` (05db13d1f0)
- [ ] The gradient-boosted trees' working arrays during model training (2-3 GB)
- [ ] The safeguard's working arrays: 30 threads each hold their own; fewer threads or shared arrays
- [ ] The scored entries: 4.4 million rows carry 109 features, the run's model trains on 70
- [x] SSD arms: read-ahead as it is, deferred start, and off (above)
- [ ] Decide the default read start (mode 1 is free on both disks)
- [ ] Repeat UW25's 32 GB hold with this branch

## Progress Log

### 2026-12-12 - Started

Branch created from the #5127 tip while #5127 waits on UW25. Step 1, the phase tracker and the safeguard
committed locally as fc9a62b3f7 after the gates. Session files: `ai/.tmp/sessions/20261129-tdp43-uw8/`.

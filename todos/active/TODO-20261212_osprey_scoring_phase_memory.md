# TODO: Release per-file scoring's memory between its phases, then reduce what the run's model needs

## Branch Information
- **Branch**: `Skyline/work/20261212_osprey_scoring_phase_memory` (`C:\proj\pwiz` on BRENDANX-UW8; local only)
- **Base**: the tip of `Skyline/work/20261207_osprey_raw_read_warm` (2936cbb95f, PR #5127); becomes `master` once
  #5127 merges (`git merge origin/master`)
- **Created**: 2026-12-12
- **Status**: In progress
- **PR**: none yet (not before #5127 merges)
- **Module**: `osprey`
- **Follows**: `TODO-20261207_osprey_raw_read_warm.md` (#5127), whose follow-up list holds the first read of this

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

## Progress Log

### 2026-12-12 - Started

Branch created from the #5127 tip while #5127 waits on UW25. Step 1, the phase tracker and the safeguard
committed locally as fc9a62b3f7 after the gates. Session files: `ai/.tmp/sessions/20261129-tdp43-uw8/`.

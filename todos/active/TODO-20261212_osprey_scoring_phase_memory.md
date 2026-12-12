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

- [x] Step 1 (in the working tree, not committed): free the scoring phase before the model
  - `ProcessFile` calls a new `ScoreSpectra` (pure code motion of the load, calibration, scoring and dedup), so
    the phase's locals are out of scope, then `ReleasePrefetched`
  - `TrainOwnModelFromEntries` drops each entry's `Features` and reference XIC as it copies the row
  - the stub writer takes the coelution sum from `FdrEntry.CoelutionSum` when the entry has no features
    (`ParquetScoreCache.BuildFdrEntryColumns`, stub writes only)
  - forced-GC probes under `OSPREY_LOG_MEMORY`: `perfile-scoring-done`, `perfile-model-start`,
    `perfile-model-trained`
- [ ] Gates on step 1: unit tests, inspection, `regression.ps1 -Dataset Stellar` (output must not change)
- [ ] Measure step 1: SEA-AD first 3-4 files from `.raw` with `-LogMemory`, before (snapshot of 2936cbb95f) and
      after; the three new probes and `phase_mem.py`
- [ ] Step 2: do not compute the reference XIC when nothing will read it (scorer flag from
      `WritesReferenceXic`), so scoring does not hold it either
- [ ] Step 3: the model phase itself. Likely first target, not yet measured:
      `PerFileFirstPassModel.ChooseFallbackFeature` runs all features on the model's threads, each with a
      `double[rows]` and the arrays and dictionary of `PercolatorQValues.CountPassingConservative`
- [ ] The same review of PerFileRescoring (its own model phase, `PerFileRescoreTask.cs` near line 1832)
- [ ] Re-measure on a 64 GB machine, and revisit `--parallel-files` (auto mode's 3x-input footprint and
      threads / 8 rule were sized before the direct read; see the 12/12 note in the #5127 TODO)

## Progress Log

### 2026-12-12 - Started

Branch created from the #5127 tip while #5127 waits on UW25. Step 1 written; gates running.

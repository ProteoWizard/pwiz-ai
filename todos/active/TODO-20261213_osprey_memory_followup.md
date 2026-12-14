# Osprey memory follow-up: entry and library slimming before a first release

## Branch Information

- **Branch**: `Skyline/work/20261213_osprey_memory_followup` (`C:\proj\pwiz` on BRENDANX-UW8; local only, created
  from the head of #5146, `516b252e5d`, before that PR merged)
- **Base**: `master` (merge `origin/master` in once #5146 lands; no PR exists yet, so nothing is public)
- **Created**: 2026-12-13
- **Status**: In progress
- **PR**: none yet
- **Module**: `osprey`
- **Predecessor**: TODO-20261212_osprey_scoring_phase_memory.md (PR #5146), section "Follow-up PR, before memory
  is called optimized for a first release"

## Goal

The last memory reductions planned before Osprey's first release (4-6 weeks from 2026-12-13): one file
comfortable on 32 GB, two or three at once on 64 GB, no slower, no explicit collections in product code.

Why now: #5146 on a real 64 GB machine (UW25, 82 SEA-AD `.raw` files) ran in 7h24m at a 32.8 GB private peak
where #5127 took 7h58m at 51.3 GB, with identical results. PerFileScoring is now the highest stage of the run,
so what one file holds there decides how many files fit at once.

## Tasks

- [ ] Library, at load, no change to results (about 0.45 GB off every phase, shared across lanes):
  - [ ] share protein id arrays between entries with the same list (0.18 GB)
  - [ ] replace the id dictionary with a direct index (0.19 GB)
  - [ ] share identical modification lists (about 0.1 GB)
- [ ] `FdrEntry` slimming by a base class: the base holds what scoring produces; `FdrEntry` derives and adds the
      six experiment-level fields. About 0.21 GB per file. The re-score stage mixes freshly scored rows with
      loaded entries, so there the scorer must create the derived type.
- [ ] Transient garbage for small effort: the safeguard's per-thread arrays (3.3 GB allocated in 2.6 s), the
      calibration scoring burst at the start of each file.
- [ ] `--parallel-files` automatic choice: its memory estimate has no term for the fixed base (about 17-19 GB)
      and its per-file figure for mzML (12.9 GB) is below the 15 GB measured. See the sweep in the predecessor
      TODO. Decide after a 64 GB measurement whether to stop at 2.
- [ ] FirstPassFDR peak: 24.8 GB on 64 GB (UW25), no longer the run's highest point. Look only if cheap.
- [ ] Read start `auto` after an A/B of mode 0 against 1 on SEA-AD `.raw`, then mzML.

Not doing (decided 2026-12-13): sequences as bytes (the library stays read-only, with no objects created by
reading it); spectra m/z as float; streaming spectra by window (that is `--spectra-cache on`). Its own sprint,
because results change: feature rows as float.

Separate short investigation, not this branch: the transient access violation in the test host (four events
since July; see the predecessor TODO).

## Gates for each step

`Build-Osprey.ps1 -Configuration Debug -RunTests -RunInspection`, then `regression.ps1 -Dataset Stellar`; all
four datasets (`regression-parallel.ps1 -Dataset All`) before the PR. Measure with `-LogMemory` on two SEA-AD
files against `_bin\phase-mem13` (the #5146 head).

## Progress Log

### 2026-12-13

Branch and TODO created. Design read from the code:

- Protein ids: `LibraryStringInterner.InternToArray` returns a fresh array per entry at every call site
  (`DecoyPairingManifest`, `DiannTsvLoader`, `LibraryDeduplicator`, `CarafeProteinIdNormalizer`), and
  `BlibLoader.LoadProteinMappings` builds its own. Entries never mutate the array after assignment (documented
  in the `LibraryEntry` constructor), so one array per distinct list can be shared.
- Id lookup: `PerFileScoringTask` builds `Dictionary<uint, LibraryEntry>` over the whole library and every
  consumer takes `IReadOnlyDictionary<uint, LibraryEntry>`. Several enumerate `.Values`, so a replacement must
  enumerate in the library's order, as the dictionary does today.

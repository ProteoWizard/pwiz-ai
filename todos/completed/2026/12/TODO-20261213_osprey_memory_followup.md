# Osprey memory follow-up: entry and library slimming before a first release

## Branch Information

- **Branch**: `Skyline/work/20261213_osprey_memory_followup` (`C:\proj\pwiz` on BRENDANX-UW8; local only)
- **Base**: `master` at 1a89d7c8e4 (#5146, merged 2026-12-13; master merged into the branch as c34e82e936)
- **Created**: 2026-12-13
- **Status**: Completed
- **PR**: [#5152](https://github.com/ProteoWizard/pwiz/pull/5152) (merged 2026-12-14)
- **Module**: `osprey`
- **Predecessor**: `todos/completed/2026/12/TODO-20261212_osprey_scoring_phase_memory.md` (PR #5146), section "Follow-up PR, before memory
  is called optimized for a first release"

## Goal

The last memory reductions planned before Osprey's first release (4-6 weeks from 2026-12-13): one file
comfortable on 32 GB, two or three at once on 64 GB, no slower, no explicit collections in product code.

Why now: #5146 on a real 64 GB machine (UW25, 82 SEA-AD `.raw` files) ran in 7h24m at a 32.8 GB private peak
where #5127 took 7h58m at 51.3 GB, with identical results. PerFileScoring is now the highest stage of the run,
so what one file holds there decides how many files fit at once.

## Tasks

- [x] Library, at load, no change to results (about 0.45 GB off every phase, shared across lanes):
  - [x] share protein id arrays between entries with the same list (0.18 GB)
  - [x] replace the id dictionary with a direct index (0.19 GB)
  - [x] share identical modification lists (about 0.1 GB)
- [ ] `FdrEntry` slimming by a base class: the base holds what scoring produces; `FdrEntry` derives and adds the
      six experiment-level fields. About 0.21 GB per file. The re-score stage mixes freshly scored rows with
      loaded entries, so there the scorer must create the derived type.
- [ ] Transient garbage for small effort: the safeguard's per-thread arrays (3.3 GB allocated in 2.6 s), the
      calibration scoring burst at the start of each file.
- [x] `--parallel-files` automatic choice: its memory estimate has no term for the fixed base (about 17-19 GB)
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

### 2026-12-13 22:35 - Spectra-cache sweep, library step committed, struct question raised

`--parallel-files` on UW8 (128 GB, 30 threads, PerFileScoring only, #5146 code), all three inputs,
as minutes per file and private peak (perfviz "total"):

| Files at once | mzML (12 files) | raw (8 files) | spectra cache (12 files) |
|---|---|---|---|
| 1 | 3.40 min/file, 32.4 GB | 3.58, 31.0 GB | 3.39, 24.8 GB |
| 2 | 2.96, 48.1 GB | 3.00, 44.8 GB | 2.84, 32.9 GB |
| auto (3) | 2.79, 63.2 GB | 3.00, 57.1 GB | 2.71, 41.3 GB |
| 4 | 2.82, 76.1 GB | 2.91, 66.9 GB | 2.68, 48.1 GB |

The spectra cache is no faster than mzML or raw per file, but its peak is 7-28 GB lower: about
8 GB per added file instead of 12-15 GB. Logs and plots: `D:\test\osprey-runs\sea-ad\runs\parallelfiles\`
(`...defaultbinpf{1,2,auto,4}`), summary `ai/.tmp/sessions/20261129-tdp43-uw8/parallelfiles-sweep-bin.out`.

Library step (LibraryIndex, shared protein and modification arrays) committed locally as 90c9237e21:
673 tests pass, inspection clean. Not yet measured.

Question raised during the session: whether millions of small class instances (LibraryEntry, FdrEntry,
per-row `double[] Features`, per-entry fragment arrays) should be arrays of structs, as Skyline does with
`BlockedArray<T>` (`pwiz_tools/Skyline/Util/Util.cs`). `LibraryFragment`, `FragmentAnnotation` and
`CwtCandidate` are already structs. Decision for the night: take a heap type histogram
(`run-heap-histogram.ps1`, dotnet-gcdump) before applying the FdrEntry / ExperimentFdrEntry split,
because a struct layout would replace that split with a parallel array. The patch stays unapplied
(`followup_patch3.py`) until the histogram is read.

### 2026-12-13 23:10 - Heap type histogram: where structs help and where they do not

Method: one SEA-AD raw file, PerFileScoring, full process dump when the first per-run model iteration
starts (all 4.4M rows scored, library loaded), `dotnet-dump analyze -c "dumpheap -stat"` with and
without `-live`. `dotnet-gcdump` is not usable at this size (it stops at 10M objects). Scripts:
`ai/.tmp/sessions/20261129-tdp43-uw8/run-heap-dump.ps1`. Reports:
`D:\test\osprey-runs\sea-ad\runs\heap\seaad-raw-1files-libdecoy-r1.0-default-cacheoffheap3\C-scored.report.txt`
(all objects) and `...heap4live\C-scored.report.txt` (reachable only). Tools in `ai/.tmp/tools`.

The managed heap at that moment is 20.2 GB: **7.5 GB reachable, 5.0 GB dead and not yet collected,
7.7 GB free space inside the heap (6.3M free blocks)**. So 63% of the heap is not live data.

Reachable (7.5 GB, 34.1M objects):

| Type | GB | Objects | What it is |
|---|---|---|---|
| `double[]` | 3.22 | 4.65M | one 70-feature array per scored row (2.57 GB) plus reference XICs and spectra |
| `LibraryFragment[]` | 1.59 | 6.18M | one array per library entry, 16 B per fragment |
| `FdrEntry` | 0.85 | 4.40M | 192 B each |
| `LibraryEntry` | 0.59 | 6.18M | 96 B each |
| `String` | 0.32 | 5.75M | interned library strings |
| `PercolatorEntry` | 0.28 | 4.40M | 64 B view of each row for the per-run model |
| `Int32[]` | 0.16 | 2.26M | not yet identified |
| `String[]` | 0.11 | 0.12M | protein lists, shared after 90c9237e21 (2.38M arrays before sharing, counting dead) |

Dead but present (the larger items): `Dictionary<uint, KeyValuePair<int,double>>` entries 1.46 GB in
1,026 arrays and `Tuple<int,double,bool,uint>` 0.54 GB in 13.5M objects plus 0.27 GB of arrays, both
from `TargetDecoyCompetition`; `double[]` 1.0 GB; `Int32[]` 0.54 GB.

Reading against the struct question:

* The class tuple per competition winner was the clear case and is fixed (b-commit after 90c9237e21:
  a `Winner` struct in one list). The same method runs the experiment-level competitions, where the
  log comment cites ~344M rows at 82 files, so the saving there is larger than per file.
* `LibraryEntry` as a struct saves the 16 B header and 8 B reference: 0.15 GB of 0.59. One flat
  fragment block with offsets instead of 6.18M arrays saves another 0.20 GB. Together 0.35 GB of the
  ~2.75 GB library (13%), and 12M fewer objects for the collector to trace.
* Scored rows as structs: `FdrEntry` header and reference 0.11 GB, one flat feature matrix instead of
  4.4M `double[]` 0.14 GB, `PercolatorEntry` as a struct 0.11 GB. Together 0.35 GB of ~4.6 GB per
  file (8%), and 13M fewer objects. Float features would save 1.2 GB on their own.
* The class-to-struct work is therefore worth about 0.7 GB reachable per file-at-once plus tracing
  cost, against 12.7 GB of dead and free space in the same heap. The collector's behavior is the
  larger target; `GCConserveMemory` (runtime configuration, no explicit GC call) is being measured.

Proposed design for review, not started: `FdrEntry` (about 400 references in 35 non-test files, mutable,
held in `List<FdrEntry>` and sorted) becomes a struct row in a blocked array with the feature matrix,
reference XICs and the six experiment-level values as parallel arrays allocated only by the stages that
use them. That replaces the `ExperimentFdrEntry` subclass split in `followup_patch3.py`, which is why
that patch is held and not in this PR.

### 2026-12-14 01:10 - Collector setting: System.GC.ConserveMemory

The histogram showed 12.7 GB of the 20.2 GB heap was dead or free, so the collector was measured
directly. Four SEA-AD raw files, PerFileScoring, one file at a time, 30 threads, snapshot
`D:\test\osprey-runs\_bin\followup2-vendor` (library sharing + winner struct), settings by environment
variable. Runs: `D:\test\osprey-runs\sea-ad\runs\gcconserve\` (each has `run.log`, `perfviz.png`).

| Setting | Time | Private peak | Managed peak |
|---|---|---|---|
| none (today) | 14.4 min | 29.5 GB | 20.6 GB |
| GCgen0MaxBudget 64 MB | 14.3 | 30.8 | 21.6 |
| GCgen0MaxBudget 256 MB | 14.2 | 30.0 | 21.9 |
| GCConserveMemory 7 | 14.2 | 25.7 | 18.0 |
| GCConserveMemory 7 + gen0 256 MB | 14.5 | 25.8 | 18.7 |
| GCConserveMemory 8 | 14.5 | 21.2 | 16.5 |
| GCConserveMemory 9 | 15.0 | 20.3 | 15.7 |

The gen0 budget has no effect; the conserve setting does. Level 8 was chosen: 8.3 GB (28%) off the
private peak for 0.7% more time. Committed as `System.GC.ConserveMemory=8` in
`pwiz_tools/Osprey/Directory.Build.props` (a `RuntimeHostConfigurationOption`, so it lands in
`Osprey.runtimeconfig.json`; `DOTNET_GCConserveMemory` still overrides it). Both names were checked
against the .NET 10 runtime source (`src/coreclr/gc/gcconfig.h`). Not yet measured: several files at
once, the experiment-level stages, and Stellar-size inputs for time.

### 2026-12-14 02:08 - Gates on the three commits

`regression-parallel.ps1 -Dataset All` on 99702e4cf9: 49 PASS / 0 FAIL in 51:51 (earlier runs on this
machine 50:34 to 59:26), log `ai/.tmp/sessions/20261129-tdp43-uw8/regression-all1.log`. Debug gates:
673 tests, inspection zero warnings. `/code-review medium` on the branch returned no findings.
TeamCity Osprey Perf/Regression build 4308272 on `pull/5152` (99702e4cf9): SUCCESS, 49 PASS / 0 FAIL /
0 SKIP in 01:18:38 wall. The two builds before it on other branches took 01:18:42 and 01:20:19, so
the collector setting did not slow the 16-thread agent.

The 32 GB and 64 GB emulation arms (`run-parallelfiles-hold.ps1`, which locks 96 or 64 GB) did not
run. The 96 GB arm was 8 minutes in (file 1 at 47% of scoring, 17.3 GB free after the lock) when
Claude Code stopped the chain because the system was critically low on memory, which is the state the
test creates on purpose. The lock was released and the arms were not restarted; they need a session
started with `CLAUDE_CODE_DISABLE_BG_SHELL_PRESSURE_REAP=1`, or a real 32/64 GB machine.

### 2026-12-14 04:05 - `--parallel-files` on the new build, and the recommendation

Same 8 SEA-AD raw files, PerFileScoring only, 30 threads, no memory locked, snapshot
`followup3-vendor` (PR #5152 head). Runs: `D:\test\osprey-runs\sea-ad\runs\parallelfiles\*f3rawpf*`.

| `--parallel-files` | Time, #5146 | Time, #5152 | Private peak, #5146 | Private peak, #5152 | Managed peak, #5152 |
|---|---|---|---|---|---|
| 1 | 28.6 min | 28.8 min | 31.0 GB | 22.7 GB | 16.5 GB |
| 2 | 24.0 | 24.4 | 44.8 | 34.4 | 23.9 |
| auto (3) | 24.0 | 24.5 | 57.1 | 44.0 | 32.8 |
| 4 | 23.3 | 23.8 | 66.9 | 54.1 | 43.4 |

* Private peak is 8 to 13 GB lower at every count, for 1 to 2% more time.
* Each added file now costs 10 to 12 GB (was 12 to 14). The first file costs about 13 GB above the
  loaded library (private ~9.5 GB when the count is resolved).
* Speed: 2 files is 15% faster than 1; 3 and 4 add nothing measurable (24.4, 24.5, 23.8 min).
* The automatic count logged `108.5 GB free x 80% / ~18.8 GB est per file -> 4 by RAM, capped to 3 by
  30 threads`. The estimate is 3.0 x the largest input (6.27 GB raw) = 18.8 GB, against a measured 13 GB
  for the first file and 10 to 12 GB for each further one. It is conservative on this input.

Recommendation:

1. No change to `FileParallelism` in PR #5152. The estimate errs high everywhere measured, and a
   fixed first-file term (proposed from the #5146 numbers) is no longer needed: the first file now
   costs less than the estimate.
2. On a 64 GB machine the arithmetic gives about 46 GB free at resolve time, x 80% = 37 GB, / 18.8 =
   1.98, so auto will probably choose 1 file although 2 files peaked at 34.4 GB private here. Lowering
   `FOOTPRINT_MULTIPLIER` from 3.0 to about 2.0 would let it choose 2, which is where all of the speed
   gain is. That should wait for (a) the mzML sweep on this build (running, larger files and a
   larger estimate) and (b) one real 64 GB run with `--parallel-files 2`, since a machine with less
   free memory also has less file cache and the collector behaves differently under pressure.
   **Withdrawn 06:35 after the mzML sweep below: do not lower the multiplier.**
3. Until then, `--parallel-files 2` given explicitly is the setting to test on 64 GB, and the
   default (1 by arithmetic) on 32 GB, where the single-file peak of 22.7 GB private leaves about
   9 GB for the OS and file cache.

### 2026-12-14 06:35 - mzML sweep on the new build; direction changed to measured experiments

12 SEA-AD mzML files, otherwise as the raw sweep. Runs:
`D:\test\osprey-runs\sea-ad\runs\parallelfiles\seaad-12files-libdecoy-r1.0-defaultf3pf*`.

| `--parallel-files` | Time, #5146 | Time, #5152 | Private peak, #5146 | Private peak, #5152 |
|---|---|---|---|---|
| 1 | 40.8 min | 41.2 min | 32.4 GB | 21.0 GB |
| 2 | 35.5 | 35.8 | 48.1 | 35.0 |
| auto (3) | 33.5 | 33.7 | 63.2 | 46.9 |
| 4 | 33.8 | 34.1 | 76.1 | 59.8 |

The automatic count logged `~12.9 GB est per file` for mzML (these files are smaller on disk than
the raw ones, 4.3 against 6.3 GB), while each added file measured 12 to 14 GB. So on mzML the estimate
is at the measured cost, not above it, and `FOOTPRINT_MULTIPLIER` should stay at 3.0. On 64 GB the
arithmetic gives 46 GB x 80% / 12.9 = 2 files (35.0 GB peak here).

Direction after review with the developer (2026-12-14 morning):

* The collector setting lowers what the process holds, not what Osprey allocates, and the default
  collector is slightly faster. It is treated as information; whether it ships is undecided.
* Struct arrays, `BlockedArray`-style storage and float features are to be built on experimental
  branches and measured, not ruled out by estimate. An earlier note here said no array was near the
  size `BlockedArray` exists for; that is wrong for a flat per-file feature matrix (4.4M x 70 doubles
  = 2.5 GB in one block).
* Each experiment reports, with default collector settings: time, private and managed peak, live
  bytes and object count after one file, bytes allocated, collection counts and pause time
  (`dotnet-counters`, `run-exp-measure.ps1`, runs under `D:\test\osprey-runs\sea-ad\runs\experiments`).
* Order: 0 baseline and allocation sources; 1 scored rows (`FdrEntry`, `PercolatorEntry`, feature
  rows) as structs in blocked storage; 2 library as a struct array with a blocked fragment store;
  3 float features on top of 1; 4 transient allocations found in 0.

### 2026-12-14 07:20 - Experiment 0: allocation volume and its sources

Tools: `dotnet-counters` and `dotnet-trace` in `ai/.tmp/tools`; `run-exp-measure.ps1`,
`run-alloc-trace.ps1`, `summarize-counters.py` in `ai/.tmp/sessions/20261129-tdp43-uw8`;
`ai/.tmp/tools/alloctop/alloctop.ps1` reads a `.nettrace` and totals the sampled allocation by type
and by first Osprey frame. Runs: `D:\test\osprey-runs\sea-ad\runs\experiments`.

Baseline (`followup2-vendor`: library sharing + winner struct, default collector), 4 SEA-AD raw files,
PerFileScoring, 30 threads, 14.7 min: **2,750 GB allocated (about 690 GB a file)** against about 7.5 GB
live; 1,759 gen0 / 1,092 gen1 / 60 gen2 collections; 41.5 s paused (4.7% of wall); peak gen2 14.8 GB
with 7.1 GB fragmentation, large-object heap 6.1 GB with 2.2 GB fragmentation; private peak 31.6 GB.

Allocation sampled for 45 s of one file's scoring (238 GB, 5.3 GB/s, 87% `double[]`, 0.2%
large-object), by first Osprey frame:

| Site | Share |
|---|---|
| `PeakDataExtractor.ExtractXicsScanMajor` (the XIC arrays of a block of candidates) | 32.0% |
| `ReferenceCorrelations.RunningMinimum` (a filtered copy of every XIC, whole length) | 23.7% |
| `CwtPeakDetector.Convolve` (a convolved array per fragment XIC) | 13.5% |
| `TukeyMedianPolish.Compute` | 3.6% |
| `TimeCorrelations.Compute` | 3.0% |
| `PeakDetector.ComputeSnr` | 2.7% |
| `FragmentMath.TopIndicesByIntensity` (LINQ ordering) | 2.4% |
| `LibraryAgreement.Compute` | 2.2% |
| all others, none above 1.5% | 17% |

The per-row objects the struct work targets (feature rows 2.5 GB a file) are under half a percent of
the allocation. They matter for object count, gen2 size and fragmentation, not allocation volume.
`ReferenceCorrelations.Compute` runs twice a candidate by design (normal and wider-tolerance XICs).
Also seen: each scored row allocates two reference-XIC arrays that are dropped before the model
trains, and `PerFileFirstPassModel` builds an extended copy of every row for out-of-fold scoring when
the run has a protein-best column.

### 2026-12-14 07:20 - Experiment 1a: feature rows in blocks

Branch `Skyline/work/20261214_osprey_feature_store_experiment` (local only), commit `0bee32940d`, on
top of the PR #5152 branch. `FeatureRow` is a 16-byte struct (array, offset, length) that reads as the
`double[]` it replaces; `FeatureRowStore` hands out rows from blocks of 4,096 rows (2.3 MB at 70
values; only this store is blocked, since values = rows x features is the count within two doublings
of the array limit). `FdrEntry.Features`, `PercolatorEntry.Features` and the row signatures take
`FeatureRow`; rows read back from a parquet are still an array each. 673 tests pass, inspection clean.

| Measure (4 raw files, default collector, one run each) | Baseline | Blocked rows |
|---|---|---|
| Wall time | 14.7 min | 14.3 min |
| Private peak | 31.6 GB (29.5 in an earlier run of the same binary) | 28.2 GB |
| Managed peak | 20.7 GB | 19.5 GB |
| gen2 peak | 14.8 GB | 12.7 GB |
| Large-object heap peak | 6.1 GB | 8.2 GB |
| Collection pause | 41.5 s | 38.3 s |
| Allocated | 2,750 GB | 2,748 GB |
| Lock contentions | 12,395 | 39,737 (the store's one lock) |

A modest gain at the edge of run-to-run spread; a repeat is needed before it is claimed.

### 2026-12-14 08:35 - Experiments 4a and 4b (transient arrays), and where the peak is

Stacked on 1a on the local experiment branch: `4a2980635a` (running minimum over the peak's range
only, into a thread's scratch; every fragment's wavelet convolution into one scratch array) and
`ddffe07bbe` (`XicArrayPool`: a candidate's XIC arrays go back to a per-thread pool of arrays by exact
length once it is scored; cleared at each window's end; off under a diagnostics sink). Each: 673
tests pass, inspection clean. 1a passed `regression.ps1 -Dataset Stellar`; the three together are in
`regression-parallel.ps1 -Dataset All` (log `regression-exp4b-all.log`).

| Measure (4 raw files, default collector, one run each) | Baseline | + 1a | + 4a | + 4b |
|---|---|---|---|---|
| Wall time | 14.7 min | 14.3 | 13.5 | 13.1 |
| Coelution scoring, file 1 | 110.1 s | 109.7 | 103.1 | 100.5 |
| Allocated | 2,750 GB | 2,748 | 1,950 | 1,338 |
| gen0 / gen1 / gen2 collections | 1,759 / 1,092 / 60 | 1,725 / 1,133 / 66 | 1,618 / 648 / 67 | 1,115 / 348 / 70 |
| Collection pause | 41.5 s | 38.3 | 33.1 | 25.5 |
| Private peak | 31.6 GB | 28.2 | 28.7 | 29.2 |
| Managed peak | 20.7 GB | 19.5 | 19.2 | 19.0 |
| gen2 fragmentation peak | 7.1 GB | 6.7 | 7.3 | 7.7 |

Allocation pressure and time move together (51% less allocated, 11% faster); the peak does not move
with them. A second trace (`alloc4bscore.nettrace`) has no dominant site left: `TukeyMedianPolish.Compute`
10.5%, the rest of `ExtractXicsScanMajor` 9.5%, `TimeCorrelations.Compute` 9.1%, `PeakDetector.ComputeSnr`
8.2%, `FragmentMath.TopIndicesByIntensity` 7.1%, `LibraryAgreement.Compute` 6.8%.

The peak of each file is in the 15 s after its model trains, through the write of its rows (managed
12.7 GB after the folds, 16.8 after out-of-fold scoring and the safeguard, 19.2 at the write), not in
scoring. A heap dump there with 4b (`runs\heap\seaad-raw-2files-...heappeak4b\P-peak.all.txt`,
`P-peak.report.txt`): heap 19.0 GB = **7.7 GB free in 4.98M blocks**, 8.2 GB live, 3.1 GB dead (the
feature blocks just released). Live: the next file's spectra read ahead 4.4 GB (`double[]` m/z 2.96,
`float[]` 1.46), library fragments 1.59, `FdrEntry` 0.88 (4.4M), library entries 0.59, strings and
`int[]` 0.48. Committed 25.5 GB.

Hypothesis: the free blocks (4.98M) are the holes around the rows (4.4M `FdrEntry`), each allocated
among its candidate's scoring arrays and promoted with them; one live row then keeps a region that
would otherwise be released whole. A struct array would matter for that layout far more than for its
0.35 GB of headers. Probe before the refactor: copy each row to a new object once scoring ends
(`FdrEntry.CopyTogether`), so the rows are allocated together, and see whether free space and the
peak fall.

### 2026-12-14 09:45 - Row-gathering probe, free space by generation, and the collector setting on top

**Probe (rows copied together after scoring, `exp1cprobe`, reverted):** private peak 29.4 GB against
29.2, managed 19.1 against 19.0; gen2 fragmentation peak 6.0 GB against 7.7, large-object
fragmentation 3.05 against 2.3. The rows pin about 1.7 GB of gen2 holes and the peak does not follow.
The row-layout hypothesis above is withdrawn: `FdrEntry` as a struct array would not lower the peak
on this evidence.

**Free space by generation at the peak** (`runs\heap\seaad-raw-2files-...heappeak4c\P-peak.all.txt`,
`gcheapstat`; 26.5 GB committed): gen0+gen1 2.1 GB, all of it allocation budget; gen2 13.7 GB of which
5.8 GB free; large-object heap 5.5 GB of which 1.8 GB free, with 10.4 GB committed. About 12.5 GB of
the commit holds no live data. Reading: each file's spectra (4.4 GB in ~330K arrays of a few KB to
tens of KB) live for minutes, are promoted to gen2 and die window by window, so gen2 carries one
file of live spectra plus the previous file's holes; the default collector does not compact gen2.
The large-object excess is the per-file feature blocks, training matrices and score arrays.

**The three experiments with `DOTNET_GCConserveMemory=8` (`exp4bgc8`, same binary as 4b):**

| Measure | 4b, default | 4b, conserve 8 |
|---|---|---|
| Wall time | 13.1 min | 13.4 |
| Private peak | 29.2 GB | 22.2 |
| Managed peak | 19.0 GB | 16.5 |
| Committed peak after a collection | 25.5 GB | 20.2 |
| gen2 size / fragmentation peak | 12.9 / 7.7 GB | 12.2 / 4.4 |
| Large-object size / fragmentation peak | 8.0 / 2.3 GB | 7.0 / 1.7 |
| gen0 / gen1 / gen2 collections | 1,115 / 348 / 70 | 863 / 430 / 144 |
| Collection pause | 25.5 s | 33.6 |

The setting takes 7.0 GB off the private peak for 2% of wall time; with the transient changes under
it the run is still 9% faster than the baseline without the setting (14.7 min). 4.4 GB of gen2
fragmentation remains with the setting on, which is the most a spectra-in-blocks change could add to it.

### 2026-12-14 11:10 - Spectra probe (arrays kept out of gen2), with and without the collector setting

Decision recorded: the collector setting stays in PR #5152 (agreed 2026-12-14); the three experiments
are to become the next PR once #5152 is merged; no `FdrEntry` struct refactor for memory.

Probe, reverted, not for merge: `SpectrumBuilder.CreateMs2Spectrum` copied each spectrum's m/z and
intensity arrays to the pinned object heap, so a file's spectra never enter gen2. Same 4 raw files,
on top of 4b.

| Measure | 4b, default | Probe, default | 4b, conserve 8 | Probe, conserve 8 |
|---|---|---|---|---|
| Wall time | 13.1 min | 13.7 | 13.4 | 14.0 |
| Private peak | 29.2 GB | 26.9 | 22.2 | 23.9 |
| Managed peak | 19.0 GB | 18.0 | 16.5 | 16.2 |
| gen2 size / fragmentation peak | 12.9 / 7.7 GB | 9.4 / 4.2 | 12.2 / 4.4 | 7.3 / 3.2 |
| Pinned heap size / free peak | 0 | 5.9 / 5.5 | 0 | 5.7 / 5.3 |
| Collection pause | 25.5 s | 24.0 | 33.6 | 34.4 |

With the default collector the spectra account for 3.5 GB of the gen2 holes and taking them out
lowers the peak 2.3 GB; the pinned heap reuses its space file after file (5.9 GB over four files).
With the setting on, the probe is 1.7 GB higher, not lower: the collector already compacts the holes
the spectra leave, and a heap that cannot be compacted keeps its own free space instead. So a
spectra-in-blocks store has no measured case while the setting ships; its ceiling would be the
difference between one file's spectra held exactly (4.4 GB) and what gen2 holds for them now.
One run per arm; the baseline has varied by 2 GB between runs of one binary.

### 2026-12-14 12:10 - UW25 (64 GB): #5146 82-file arms and the 32 GB hold

From the BRENDANX-UW25 session, on the merged #5146 build (`516b252e5d`), not this branch. Detail and tables
in `todos/completed/2026/12/TODO-20261212_osprey_scoring_phase_memory.md` ("PR #5146 on a real 64 GB machine").

* SEA-AD 82 files, whole pipeline: `.raw` 7h 24m / private peak 32.8 GB, mzML 7h 0m / 35.7 GB, spectra cache
  7h 31m / 25.6 GB (#5127: 7h 58m / 51.3, 7h 31m / 54.3, 7h 59m / 55.4). Identical counts, no paging.
* 4 `.raw` files with 32 GB of the machine locked: 29.5 min (the unheld time), about 1 GB written to the
  pagefile, managed peak 18.2 GB, private peak 20.8 GB, longest reporting gap 33 s. #5127 took 46 min, wrote
  about 120 GB and stalled three times for 166 to 251 s. The base for a real 32 GB laptop run is now sound.
* A `--parallel-files` sweep on UW25 (1 / 2 / auto, 12 files, mzML then `.raw`, PerFileScoring only) started
  11:17; it answers the "64 GB measurement" task above. Runs in `D:\test\osprey-runs\sea-ad\runs\parallelfiles\`
  on UW25.

### 2026-12-14 - Merged

PR #5152 merged as commit bde0dd78cb. Shipped: `System.GC.ConserveMemory=8`, target-decoy winners as a
struct list, `LibraryIndex`, and shared protein and modification arrays in the library. The
`--parallel-files` analysis is complete with no change to `FileParallelism` recommended.

Deferred or dropped, with the reason recorded above:
- `FdrEntry` slimming by a base class and `FdrEntry` as a struct array: not done. The row-gathering
  probe showed the row layout does not set the peak.
- Spectra held in blocks: not done. The probe gained 2.3 GB with the default collector and nothing
  with the collector setting on.
- 64 GB and 32 GB memory-limited runs with several files at once: not run on this machine; the PR
  test-plan box is unticked.
- FirstPassFDR peak and read start `auto`: not looked at.

Carried to `TODO-20261214_osprey_scoring_allocation.md`: the three experiments measured here (feature
rows held in blocks, per-thread scratch for the running minimum and wavelet convolution, XIC array
reuse) as the next PR; the float feature probe; the remaining transient allocation sites.

### 2026-12-14 19:10 - `--parallel-files` sweep on UW25 (64 GB, 32 logical processors), the "64 GB measurement"

From the BRENDANX-UW25 session, merged #5146 build (`516b252e5d`, `D:\test\osprey-runs\_bin\pr5146-516b252e5d-vendor`),
not this branch. SEA-AD first 12 files, `--task PerFileScoring`, `--threads 30`, no spectra cache, through
`Run-SeaAd.ps1`, standby cache cleared before each arm (inputs NOT pre-read: 12 files are about 50 GB and do
not fit beside Osprey, so reads from D:, a hard disk, are part of the measurement). All eight arms exit 0.
Runs in `D:\test\osprey-runs\sea-ad\runs\parallelfiles\` on UW25 (`*uw25-pf<N>-<fmt>-*`, `perfviz.png` in
each); arm times in `ai/.tmp/sessions/20261210-01RYVSWa/after-5146.log` and `after-5146-pf3.log`; 15 s memory
samples in `mem-5146-pf<N>-<fmt>.csv` beside them.

Wall is the whole process, which includes about 5 min of library load before the first file; "scoring" is
from the `File parallelism:` line to the end. Private peak is perfviz "total"; the 15 s samples agree within 2 GB.

| Files at once | mzML wall | mzML scoring (per file) | mzML private peak | mzML least available | raw wall | raw scoring (per file) | raw private peak | raw least available |
|---|---|---|---|---|---|---|---|---|
| 1 | 57.0 min | 52.2 min (4.35) | 33.0 GB | 21.7 GB | 58.1 min | 53.1 min (4.42) | 30.0 GB | 19.2 GB |
| 2 | 52.2 min | 47.3 min (3.94) | 48.9 GB | 7.0 GB | 52.9 min | 47.9 min (3.99) | 42.8 GB | 7.2 GB |
| 3 | 50.3 min | 45.3 min (3.78) | 52.0 GB | 6.2 GB | 53.0 min | 47.9 min (3.99) | 47.5 GB | 4.9 GB |
| auto | 51.9 min (chose 2) | 46.9 min (3.91) | 46.7 GB | 8.5 GB | 58.4 min (chose 1) | 53.3 min (4.44) | 29.7 GB | 19.0 GB |

* **Parallel files help a little here: about 10% of scoring time at 2 files for both formats (mzML 9.4%, raw
  9.7%).** A third file adds 4% more for mzML (13.2% in all) and nothing for raw. UW8 (128 GB) measured 13% and
  16% at 2 and 18% and 16% at 3 on whole-process wall. The two auto arms repeat the 1- and 2-file arms within
  0.4 min, so differences under about 1% are noise.
* **No arm paged in any way that mattered**: at most 1 GB written to the pagefile (3-file mzML), page output in
  at most 8 of about 220 samples. But 3 files leave 5-6 GB available, and 2 files leave 7 GB.
* The 3-file peaks (52.0 and 47.5 GB) are well below UW8's (63.2 and 57.1 GB) and only 3-5 GB above this
  machine's 2-file peaks, where UW8 added 12-15 GB per file. The collector is working harder as memory runs
  short; that is probably why the third file gains so little here. Not verified with collection counts.
* **Auto's choices on 64 GB**: mzML 2 (`45.2 GB free x 80% / ~12.9 GB est per file -> 2 by RAM`), raw 1
  (`45.9 GB free x 80% / ~19.5 GB est per file -> 1 by RAM`). It does not choose 3 on this machine, contrary
  to the prediction in the UW8 entry, because free memory is measured after the library is loaded (about 45 GB,
  not 55).
* **Answer to "should auto stop at 2": on 64 GB it already does, and 2 is the right ceiling here.** 3 is not
  worth 4% for 6 GB of headroom on a machine someone else may be using. The miss is raw: auto picks 1 and
  gives up the 10% that 2 files deliver in the same memory as mzML's 2 (42.8 GB peak, 7.2 GB least available).
  Raw's 19.5 GB per-file estimate is high against the measured step from 1 to 2 files (12.8 GB for raw, 15.9 GB
  for mzML); mzML's 12.9 GB is low. This confirms the 04:05 entry's prediction that auto chooses 1 for raw on
  64 GB, and is the "one real 64 GB run with `--parallel-files 2`" that entry asked for. It does not by itself
  overturn the decision recorded at the merge (no change to `FileParallelism`): this build predates #5152's
  `System.GC.ConserveMemory=8`, under which UW8's 2-file raw peak fell to 34.4 GB, so on current master 2 raw
  files should leave more than the 7 GB measured here. Whether to let auto choose 2 for raw on 64 GB is a
  judgement for Brendan; the measurement says it fits and is worth 10%.
* Per file, UW25 is slower than UW8 at every count (4.35 against about 3.4 min for mzML at 1 file, whole-wall
  basis 4.75), so the absolute times are not comparable across the machines, only the ratios.

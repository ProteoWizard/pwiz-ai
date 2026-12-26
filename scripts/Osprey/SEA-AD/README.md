# SEA-AD Pilot-MTG (82-file Astral DIA)

The large-scale Osprey test set. Not a published Perftests zip and **not downloaded
automatically** - it is ~340 GB of source data, so every script here takes the location
as a parameter or an environment variable and hard-fails with a useful message when it
cannot find it. Nothing in this folder hardcodes a path.

This is the pattern for a new dataset: one subfolder under `ai/scripts/Osprey/`, a README
that says where the data actually lives, and scripts that resolve it rather than assume it.

## Quick start on a new machine

```powershell
setx OSPREYDEV_SEAAD_DIR  "M:\home\brendanx\data\MacCoss\SEA-AD\Astral-DIA\mzml"
setx OSPREYDEV_SEAAD_LIB  "D:\test\osprey-runs\sea-ad\lib"
# new shell, then prove the wiring before committing to a multi-hour run
.\Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0 -NumFiles 2 -WhatIf
.\Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0 -NumFiles 2          # ~minutes, real run
.\Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0                      # the real thing, ~8.5 h
```

The variables are `OSPREYDEV_*`, not `OSPREY_*`: Osprey refuses to start when an `OSPREY_*`
variable it does not read is set. A machine with the old names must rename them - see
"Dataset location variables are OSPREYDEV_*" in `ai/docs/osprey-large-datasets.md`.

`-WhatIf` prints the resolved exe, mzML directory, library variant, output directory and
the exact command line. Read it. Every trap in this folder is a path resolving to
something you did not intend.

## Where the data is

**Fastest: the pre-converted lab share.** mzML AND `.spectra.bin` caches, so a first run
skips both msconvert and the spectra-cache build (which otherwise dominate a cold run):

```
M:\home\brendanx\data\MacCoss\SEA-AD\Astral-DIA\mzml      (\\gs-ddn2\maccoss-vol1)
```

**Source .raw files** (only if you need to re-convert - see `Convert-SeaAdRaw.ps1`):

```
https://panoramaweb.org/_webdav/MacCoss/Collaborations/SEA-AD_2.0/Pilot-MTG-Tissue-May2026/DIA_Data/%40files/RawFiles/
```

**Entrapment libraries** (target+decoy+entrapment, the r=1.0 set - every other variant is
derived from it locally):

```
https://panoramaweb.org/_webdav/MacCoss/maccoss/Shared_w_lab/%40files/RawFiles/osprey-testfiles/astral/AstralTest-TargetDecoyLibraries
```

Copying the mzML + `.spectra.bin` pair to a local SSD is worth it for repeated runs; the
share is fine for a one-off.

## Telling the scripts where it is

In precedence order - first one that resolves wins:

1. `-DataDir` / `-LibraryDir` / `-Exe` parameters
2. `$env:OSPREYDEV_SEAAD_DIR` / `$env:OSPREYDEV_SEAAD_LIB` / `$env:OSPREYDEV_EXE`
3. The lab share (mzML) and the sibling pwiz checkout's Release build (exe)

A location you NAME must exist. An explicit `-DataDir` or `$env:OSPREYDEV_SEAAD_DIR` that
does not resolve is an error, not a quiet fall-through to the next candidate - a typo
there would otherwise spend 8.5 h searching the wrong data and still report success.

`$env:OSPREYDEV_SEAAD_LIB` points at the directory that HOLDS the library variants, not at
one library. The runner picks the variant from `-DecoyMode` and `-Ratio`.

## The library variants

Only the r=1.0 set is downloaded. `New-SeaAdLibrary.ps1` derives the rest and owns the
naming convention `Run-SeaAd.ps1` resolves, so both sides stay in step. The derivation itself
is the dataset-agnostic
[`../Library/Build-EntrapmentVariant.py`](../Library/Build-EntrapmentVariant.py); the wrapper
only maps the folder names onto its arguments:

| folder | arm | built by |
|---|---|---|
| `target+decoy+entrapment` | r=1.0 libdecoy | downloaded |
| `target+decoy+entrapment-r<ratio>` | fractional libdecoy | `build --ratio <ratio>` |
| `target+entrapment-r<ratio>-gendecoy` | gendecoy | `build --ratio <ratio> --gendecoy` |

```powershell
.\New-SeaAdLibrary.ps1 -Ratio 0.1 -DecoyMode libdecoy   # subset of the 1:1 set
.\New-SeaAdLibrary.ps1 -Ratio 0.1 -DecoyMode gendecoy   # same subset, decoy rows stripped
```

**The canonical library is `target+decoy+entrapment-20260817`, and since 2026-10-07 it is the
runner's default** (`-LibraryBuild 20260817`). It is a later rebuild shared as
`M:\home\brendanx\data\MacCoss\Osprey\AstralLib\target+decoy+entrapment-20260817.zip`; extract it
into the library root. Every machine in a cross-machine comparison must use it. The unsuffixed
`target+decoy+entrapment` is Mike's original 2026-07-27 delivery, reachable with
`-LibraryBuild ''`. `target+decoy+entrapment-20260817-ungated` is a different library (our own
Carafe rebuild of the same FASTA, built for the decoy-similarity-gate investigation) even though
its precursor count is within 0.02% of the canonical one - pass it by `-LibraryDir` only on purpose.

**Its prediction basis is HeLa, not SEA-AD.** The canonical library is our own rebuild of 2026-08-17,
made after the Carafe fixes of that month (NoCut N-terminal methionine clip, maccoss/Carafe#10; predictor
pinned to a commit, Carafe#13) and with the decoy similarity gate; the record is the 2026-08-18 entries of
`todos/completed/2026/08/TODO-20260801_decoy_similarity_gate.md` and its `-library-comparison.html`
(steps: `ai/docs/osprey-library-generation-guide.md`). Its RT and MS2 models were fine-tuned on one
regression-set run, `Ast-2024-12-05_HeLa_3mzDIA_6mIIT_400-900_55` (RT R² 0.9978, MS2 median cosine
0.9777); its predictions match Mike's delivered library at cosine 0.9987. Re-predicting every precursor with a model fine-tuned on SEA-AD A01_005
(Osprey `--fasta --training-input`, then `--task PredictLibrary`) kept the entrapment calibration (0.85% vs
0.83% FDP at q 1%) and added **5.1%** precursors at measured FDP 1% over 82 files (91,656 vs 87,235,
protein boost off; arm E-rev in `TODO-20261225_osprey_decoy_strategy_mutated.md`). Counts from the
canonical library therefore understate what a cohort-tuned library gives, for every tool searched with it.

`-LibraryBuild` applies to the derived variants too, with `New-SeaAdLibrary.ps1 -Build`'s
naming, so `-Ratio 0.1` now resolves `target+decoy+entrapment-20260817-r0.1` and the gendecoy
arm `target+entrapment-r1.0-20260817-gendecoy`. Build them from the canonical set:

```powershell
.\New-SeaAdLibrary.ps1 -Ratio 1.0 -DecoyMode gendecoy -Build 20260817   # its gendecoy arm
.\New-SeaAdLibrary.ps1 -Ratio 0.1 -DecoyMode libdecoy -Build 20260817
```

The banner and the run.log `LibraryFile:` line record the library file's size and write time.
Compare that line across machines before comparing any ID count.

The 07-27 delivery also carries at least one decoy row merged with an identical target
(`AQLKDTR`, ProteinID `decoy_...LZTR1...;sp|Q9Y250|LZTS1`) whose reversed decoy `TDKLQAR` is
also present. Both load as the same decoy entry_id, and on the current build first-pass FDR
aborts at 82 files with "Experiment-scope values disagree across observations of entry_id
2147809020". The 08-17 rebuild does not have that row.

Selection is a stable hash of each `peptide_pair_index` (blake2b of salt + index, kept when
below the ratio), so it is deterministic across machines and **nested**: r=0.1 is a subset of
r=0.25 is a subset of r=0.5. A gendecoy variant therefore carries exactly the entrapment of the
libdecoy variant at the same ratio, and the two arms differ only in where the decoys come
from; both are built straight from the r=1.0 set. `-Salt b` draws an independent subset at the
same ratio - that is how `target+decoy+entrapment-r0.5b` was built.

The ratio variants on BRENDANX-UW25 (r0.5, r0.25, r0.1, r0.5b, r0.1-gendecoy, r1.0-gendecoy,
2026-07-30) were built by this hash rule. On 2026-10-05 the current script rebuilt r0.1,
r0.1-gendecoy and r0.5b byte for byte (SHA256 of all three files) and its selection matched the
manifests of all six; it also rebuilt `target+entrapment-r1.0-20260817-gendecoy`'s library
byte for byte (that folder holds an unfiltered copy of the source manifest instead, which
Osprey does not read in gendecoy mode). Before 2026-10-05 `New-SeaAdLibrary.ps1` instead called a seeded-shuffle tool
(`tools/subset-entrapment-ratio.py`, now removed) that picks an unrelated subset at the same
ratio; a fractional variant built by it on another machine is not comparable with these and
should be rebuilt. Each variant built since carries a `PROVENANCE.txt` (source, ratio, salt,
tool revision).

Budget for it: the source library is ~13 GB and each variant is a full streamed copy. A
fresh variant has no derived `<lib>.blib`, so Osprey builds one on its first use.

## Running

```powershell
# one arm
.\Run-SeaAd.ps1 -DecoyMode libdecoy -Ratio 1.0 -Pass2Mode protein-compact

# a comparison: arms run back to back, because only one Osprey fits on a 64 GB box
.\Invoke-SeaAdChain.ps1 -DecoyModes libdecoy,gendecoy -Ratios 0.1
.\Invoke-SeaAdChain.ps1 -Pass2Modes protein-compact,transfer

# detached, so a harness reap cannot kill an 8.5 h run
Start-Process pwsh -ArgumentList '-NoProfile','-File',"$PWD\Invoke-SeaAdChain.ps1",
  '-DecoyModes','libdecoy,gendecoy','-Ratios','0.1' -WindowStyle Hidden
```

`Invoke-SeaAdChain.ps1` waits for any Osprey already running to exit, then walks the
cross-product of the arms you gave it. It does not stop on a failed arm - a failure is
visible in that arm's `run.log` and in the chain log.

Output lands in `<dataset root>\runs\seaad-<N>files-<arm>-r<ratio>-<pass2>[<tag>]\`,
matching the layout of the runs already there.

### Reading the .raw files directly (`--spectra-cache off`, #5067)

```powershell
.\Clear-StandbyCache.ps1
.\Run-SeaAd.ps1 -InputFormat raw -SpectraCache off                  # read-ahead 1 (Osprey's default)
.\Run-SeaAd.ps1 -InputFormat raw -SpectraCache off -ReadAhead 0
.\Run-SeaAd.ps1 -InputFormat raw -SpectraCache off -ReadThreads 1
```

`-InputFormat raw` searches the vendor files (`$env:OSPREYDEV_SEAAD_RAW_DIR`, else `raw\` beside
the mzML directory) into `runs\seaad-raw-...`. It needs a `-VendorReader` build. `off` only
exercises the direct read on inputs with NO `.spectra.bin` beside them - an existing cache is
read either way, and the banner says how many inputs have one. `-ReadAhead` / `-ReadThreads`
set `OSPREY_READ_AHEAD` / `OSPREY_READ_THREADS` (an exe without them refuses to start) and land
in the directory name as `-ra<N>` / `-rt<N>`.

## Where everything lives

**Every run goes under `<dataset root>\runs\`.** One place, so someone on another machine
finds a run without being told where to look. `Measure-Stage6Rescore.ps1` uses the same root
(`runs\stage6-<N>files\`); pass `-WorkRoot` or `-PhaseDir` to override, e.g. to reuse an
existing prep.

The dataset root is the data directory's **parent**, and the runner now derives it that way.
(It previously walked two levels up, which contradicted this README and, on a
`<root>\<dataset>\<data>` layout, resolved to a `runs\` OUTSIDE the dataset root. Pass
`-RunsRoot` to override.)

```
<dataset root>\                       # $env:OSPREYDEV_SEAAD_DIR's parent
  mzml\                               # the 82 .mzML + their .spectra.bin caches
  lib\<variant>\                      # library variants, see "The library variants"
  runs\<run name>\                    # ALL run output and logs
  runs\<group>\<run name>\            # ...grouped when a set of runs belong together,
                                     #    e.g. runs\stage6\stage6-82files\
```

A related SET of runs gets a grouping subfolder INSIDE `runs\` - never a new sibling of it.
`Measure-Stage6Rescore.ps1` defaults to `runs\stage6\`. The rule: someone on another machine
finds every run under `runs\` without having to know which experiment invented which
top-level directory name.

**The lab share is the FALLBACK when `$env:OSPREYDEV_SEAAD_DIR` is unset**, so a machine with no
env var reads every spectrum over SMB - correct, but I/O-bound on the network and markedly
slower than local disk, with nothing in the output saying so. `Run-SeaAd.ps1` now warns when
the resolved data directory is a network path. Set the env var to a local copy for real work.

A Stage-6 phase dir under `runs\` hard-links the mzML and caches rather than copying them,
so its apparent size double-counts the data - `du`-style totals will look far larger than
the disk actually consumed.

**Say which build you mean.** By default the runner takes `Osprey.exe` from the shared
`pwiz` worktree's `Release/net10.0` output - whatever happens to be built there right now.
On a machine where someone is actively developing, that couples two sessions in both
directions: the run measures their in-progress branch instead of master, and it holds
those DLLs so their next build fails to relink. Both halves are silent. The runner prints
the build time and branch and warns when it is not master; pass `-SourceRoot <checkout>`
(or `-Exe`) to pin a tree nobody is building in, the same reasoning behind the pinned
`pwiz-perfbase` worktree used by the perf gate.

**Repeating an arm needs `-Fresh`.** Osprey adopts per-file caches it finds in the output
directory, so re-running into an existing one silently resumes and skips stages - fine for
continuing a crashed run, fatal to a from-scratch memory or timing measurement, and
invisible either way in the output. The runner refuses a non-empty output directory unless
you say which you meant: `-Fresh` (timestamped new directory) or `-Resume` (continue this
one). `-LinkFrom <completed run>` is the deliberate version: hard-link only the Stage 1-4
caches so Stage 5 onward - the part usually under test - always regenerates.

## Reading the results

`tools/` holds the readers. They take run directories and are path-clean:

| script | answers |
|---|---|
| `pass1_fdp.py <run_dir|mdiag.html>...` | every view (pass 1/2 x run/experiment) from `--model-diagnostics`: count at 1% nominal q, the true FDP there, and counts at MATCHED true FDP |
| `compute_pass2_fdp.py <run_dir>...` | entrapment FDP at reported q, from the pass-2 `fdrbench.tsv` |
| `fdp_at_count.py <run_dir>...` | FDP against accepted target COUNT, overlaying pass 1 and pass 2 |
| `runcount_fdp.py <run_dir>` | FDP by number-of-runs-identified (needs `--model-diagnostics`) |
| `Compare-Pass2AB.py <a> <b> <out.html>` | two `--model-diagnostics` runs side by side |
| `split_calibration.py --lib-dir <split lib> --osprey <run dir>... [--diann <report.parquet>]` | on a #5011 split library: kept and on-target FDP at reported q, and the count at true FDP 0.5% / 1%, for Osprey and DIA-NN arms |
| `split_calibration.py ... --agree <DIA-NN report.parquet> [--agree-global] [--reference <run dir> [--lost-hist]]` | **tool agreement**: of each arm's real targets at true FDP 1%, how many DIA-NN identifies (run Q.Value <= 1%) in the same runs; with `--reference`, every other arm's lost and gained precursors split by whether DIA-NN identifies them; `--lost-hist` shows where the lost precursors both tools agreed on sat on each q scale (marginal or confident). A count that moves toward DIA-NN's only means something if the moved precursors are ones DIA-NN finds |

Osprey names its FDRBench output by how the run was launched - `fdrbench.tsv` from
`--fdrbench-pass 2`, `fdrbench.pass2.tsv` from `--fdrbench-pass both` (the runner's
default). The readers accept either, so a run launched one way is not reported as missing
by a tool expecting the other.

**Quote Pass 1, not Pass 2.** Pass-2 recalibration inflates FDP; that is a known open
issue, not a property of your run.

**Pass-1 FDP: two sources, and they were not always both available.** Runs from before
pwiz #4507 (fixed 2026-09-12) have NO pass-1 TSV even though the runner asked for `both`:
Osprey gated the pre-compaction pool on `FdrBenchPass == 1` exactly, so the `both` bitmask
(3) missed the test and only pass 2 was emitted, silently (verified on three runs including
one with `--model-diagnostics`). For those runs the pass-1 numbers come from the
`--model-diagnostics` report's `fdpViews` (they carry an explicit `pass` field - select on
it) via `fdp_at_count.py` / `runcount_fdp.py`, and that is what every SEA-AD comparison to
date was read on. Runs from a fixed exe write `fdrbench.pass1.tsv` too, streamed off the
per-file 1st-pass sidecars with no resident pool, so the external oracle covers pass 1 at
cohort scale for the first time; the file set in the run dir says which kind of run you have.

## Harvest every long run - it is too expensive not to

A full 82-file run costs ~8.5 h and a substantial part of a machine, so in practice one
happens every few days to once a week. **Treat each one as a measurement of the whole
system, not just of whatever you started it for.** Anything the run reveals that violates
our goals gets filed the same day, while the log and the output directory are still on disk;
a finding you notice and do not record is one you will pay for the run again to rediscover.

Run all of these against every completed run:

| check | command | what it must show |
|---|---|---|
| memory + reporting cadence | `python ai/scripts/perfviz.py <run>/run.log` | peak fits the box; **no gap >= 30 s**; per-phase floor not growing with file count |
| entrapment FDP | `tools/pass1_fdp.py <run dir>` | Pass 1 in line with the recorded comparator. **Quote the matched-true-FDP count, not the count at 1% nominal q** - an arm can always report more by spending more error |
| FDP vs count | `tools/fdp_at_count.py <run dir>` | pass 1 and pass 2 overlaid on the same count axis |
| FDP at reported q | `tools/compute_pass2_fdp.py <run dir>` | pass-2 inflation no worse than the known figure |
| reproducibility | `tools/runcount_fdp.py <run dir>` | high-run-count peptides stay clean |
| DIA-NN agreement | `tools/split_calibration.py ... --agree <report.parquet>` | the share of Osprey's real targets DIA-NN also identifies, and what a change gains or loses, judged against DIA-NN as well as by count |

`perfviz.py` prints `gaps >= 30s : N  <-- OVER THRESHOLD` precisely so this is a gate on a
real run rather than a review judgement. **Use `<run dir>/run.log`, not a redirected console
log** - a log captured through `Start-Process -RedirectStandardOutput` from a colorized host
carries ANSI escapes, and `perfviz.py` parses 0 memstamp samples from it and tells you the
run had none.

Worked example, 2026-08-12: the run met its memory goal (82 files inside 52.1 GB private on a
64 GB box) but showed five reporting gaps >= 30 s totalling 523 s. They were split by owner
the same day - the 138 s experiment-level co-assignment gap onto the open PR that introduced
it, the other four as **#4571**. Neither was what the run was started for.

Two things that recur, worth checking explicitly because a run that meets its headline goal
can still fail them:

* **A gap is an observability failure, not a throughput one.** 523 s is 1.7% of the run. The
  cost is that nobody can tell "working" from "hung", and no watchdog can be tuned below the
  largest gap.
* **Peak is not the scaling number - the floor is.** A run can peak comfortably and still be
  unable to scale, because what blocks more files is the level a GC *cannot* reclaim.
  `perfviz.py`'s per-phase `p10` and its `sustained` line are the ones to read for that
  (see #4486).

## Facts worth knowing before you start a run

Measured, not guessed - these cost real time to learn:

* **Full 82-file run, port branch at 490a4d3825 (2026-10-06): 4 h 12 m** at `--threads 30`, files
  sequential, `.spectra.bin` present - half the 2026-08 figure below, after the PerFileScoring speedups
  (#4768, #4770, #4779, #4781) and FirstPassFDR's ordered file lanes (#4765). Stages: PerFileScoring
  2 h 00 m, FirstPassFDR 29 m, PerFileRescoring 1 h 20 m, SecondPassFDR 23 m; peak private 46.5 GB (in
  FirstPassFDR), memory floor falling across files. Run dir
  `runs\seaad-82files-libdecoy-r1.0-protein-compact-port490a4d-20261006_115333`. The 2026-08 numbers
  that follow are kept as the before picture.
* **Full 82-file run from scratch (2026-08): ~8.5 h** at `--threads 30` **with** `.spectra.bin`
  present. Without the caches, add the parse time (~4.5 min/file uncached from HDD).
  This said ~7.5 h and that under-stated it by an hour, which matters when you are
  deciding whether a run fits before a deadline. Two independent runs, six weeks and two
  different libraries apart, agree closely - 2026-08-04 finished in **510 min** (8 h 29 m)
  and 2026-08-12 tracked it to within minutes at every stage:

  | stage | 2026-08-04 (`-gated-no-il` lib) | 2026-08-12 (`target+decoy+entrapment`) |
  |---|---|---|
  | PerFileScoring | 4 h 14 m | 4 h 11 m |
  | FirstPassFDR | 1 h 09 m | 1 h 16 m |
  | PerFileRescoring | 2 h 39 m | 2 h 42 m |
  | SecondPassFDR | 28 m | ~28 m |

  Two things follow. **PerFileScoring is half the run**, so that is the only stage worth
  optimizing for wall time. And **the library variant barely moves it** - the gated and
  ungated libraries differ by ~30% in IDs but by minutes in wall time, so you cannot buy
  time by searching a smaller library.
* **~150 GB of parquets**, peak ~49 GB private working set. Check free space first.
* **Run at full threads.** The old `--threads 8` cap was a workaround for a memory problem
  fixed 2026-07-25; it is obsolete and just makes runs slower. Results are
  thread-independent - determinism is a project invariant - so threads never change a
  comparison, only its wall time.
* **Decoys are marked by the `decoy_` ProteinID PREFIX, not the `Decoy` column**, which is
  0 on every row of these Carafe entrapment libraries. Filtering on the column is a silent
  no-op. Never "fix" the column. (`Build-EntrapmentVariant.py --gendecoy` hard-fails when it
  drops nothing, precisely so this cannot pass unnoticed.)
* **Arms only compare on ID counts at the same entrapment ratio.** Yield rises as the
  ratio shrinks - a 1:1 marker library perturbs the search and suppresses detections -
  while the ratio-corrected FDP estimator stays valid at any r.
* **Read the COMBINED FDP when r != 1.** The paired estimator needs r=1 AND shuffled
  twins, so Osprey correctly suppresses the paired curve on a non-1:1 library.
* SEA-AD entrapment is **shuffle** (target anagrams), which reads higher than
  foreign-species entrapment because anagrams share the target's composition. Fine for
  arm-vs-arm; do not cite these as absolute error rates.
* `--model-diagnostics` is **on by default** here, and the warning that it OOMs a 64 GB
  box at 82 files is **obsolete**. It now streams its pass-1 report off the projection
  path rather than holding the whole-run pool resident; an 82-file mdiag run completed in
  448 min at ~43 GB peak private on 2026-07-26. It does still force the resident pool on a
  **full resume** (every `.1st-pass` sidecar already on disk) - that is the case to avoid
  at scale. `-NoModelDiagnostics` turns it off.
* Runs use `--output-dir`, not `--work-dir`: `--work-dir` would relocate the `.spectra.bin`
  cache too, so a directory that already has the caches would rebuild all 82. Pass
  `-CacheDir` when the input directory is genuinely read-only and has no caches.
  The mechanism, since the resulting error points somewhere else entirely: `--work-dir`
  sets **both** `OutputDir` and `CacheDir` (`OspreyCommandArgs.cs`,
  `_config.CacheDir = _cacheDir ?? _workDir`), and an explicit `CacheDir` wins outright in
  `ArtifactPaths.ResolveCacheDir` - the "beside the data file if writable" preference below
  it is only reached when `CacheDir` is empty. On a vendor-raw dataset the symptom is a hard
  failure on file 1 naming `/p:OspreyVendorReader=true`, which reads as "you need a vendor
  build" when it actually means "the cache is not where Osprey looked".
* **The peak-pick model is nowhere in Osprey's log.** The runner prints it in the banner,
  writes it to the `run.log` START line, and tags the run directory when the arm is the
  non-default one. It exports `OSPREY_PICK_LDA` explicitly in BOTH directions - `1` by
  default, `0` under `-PickProduct`. Without that a finished run cannot be attributed after
  the fact, and clearing the variable is not enough because an inherited value is invisible.
* **The default is now the LEARNED model, matching Osprey's own default.** The switch used to
  be `-PickLda`, defaulting OFF, which meant every run that did not opt in silently pinned the
  LEGACY product form - the opposite of an unadorned `Osprey.exe`, and its Stage 1-4 parquets
  keyed differently, so neither run could adopt the other's output. Use `-PickProduct` for the
  legacy arm. The recorded 82-file runs predate this and all used the product-form pick, so
  they are NOT comparable to a current default run.
* Every run gets `--timestamp --memstamp` teed to one `run.log`; the memstamp trace is what
  `ai/scripts/perfviz.html` renders.
* `Clear-StandbyCache.ps1` before a timing run - otherwise the OS file cache makes a cold
  read look warm.

## Dataset caveats

* **Acquisition drift confounds cohort size with cohort quality.** Instrument response
  degrades badly across this dataset's acquisition series: the 7 pooled QC injections are
  the same sample run 7 times through the series, and their passing targets fall
  monotonically from ~23,500 to ~10,900 (more than 2x), so it is the instrument/column,
  not biology. Files 1-40 pass a median ~27,000 targets against ~19,000 for files 41-82
  (-29%, with or without the pools). File NAME order tracks acquisition order, and the
  pools sort LAST (positions 76-82). So a "first N files" cohort (`Run-SeaAd.ps1
  -NumFiles N`) is also the EARLIEST and best N files, and only the 82-file cohort
  contains the pools and the most degraded donors. Any size-vs-effect trend on this
  dataset is partly a quality trend; verify with matched-size, different-content cohorts
  using `-SkipFirstFiles`, `-EveryNthFile` and `-ExcludePattern pool`. This is what broke
  an apparent "benefit grows with run count" result: F=4..60 was flat and only F=82 was
  high.
* **Per-file ID counts are not comparable across cohort sizes.** The trained first-pass
  model's target-decoy separation varies ~3x and NON-monotonically with cohort size here,
  and per-file run-level passing tracks it (going from 40 to 60 files cost every file
  ~13.6%). Compare arms at the same cohort, never per-file counts across cohorts.
* **Convert at `-Throttle 4`, not higher.** `Convert-SeaAdRaw.ps1` defaults to 4 for a
  reason: the data lives on a SATA HDD, and msconvert buffers each full indexed mzML in
  RAM (~4-7 GB each; the `.partial` stays at 0 bytes, then flushes in one burst). At
  throttle 8 on a 64 GB box the workers held ~41 GB and pushed toward paging while 8-way
  HDD seeks thrashed, and throughput dropped BELOW throttle 4. Expect ~7-10 min/file
  4-wide.

## Scripts here

| script | purpose |
|---|---|
| `../Common/OspreyDatasetRun.psm1` | the shared runner engine, also used by `../TDP43/` |
| `Run-SeaAd.ps1` | the runner: decoy arm x ratio x pass-2 mode x pick model, `-WhatIf` |
| `Invoke-SeaAdChain.ps1` | queue several arms one at a time on a single box |
| `New-SeaAdLibrary.ps1` | derive ratio-subset and gendecoy library variants (wraps `../Library/Build-EntrapmentVariant.py`) |
| `Convert-SeaAdRaw.ps1` | .raw -> mzML (only if not using the pre-converted share) |
| `convert-one.cmd` | the msconvert command line, verbatim; cmd-specific quoting |
| `Clear-StandbyCache.ps1` | evict the OS file cache before a timing run |
| `Test-SpectraCache.ps1` | verify `.spectra.bin` are complete and will actually be USED |
| `Measure-Stage6Rescore.ps1` | measure one stage's resident memory vs file count (#4472) |
| `tools/*.py` | the FDP readers |

### Copying caches between machines

`.spectra.bin` are portable - a cache built on one box streams on another, with no
re-parse. Nothing in the format is machine- or path-specific, and it is
**settings-independent**, so one cache per mzML serves every arm/ratio/pass-2 mode. Two
conditions, and both fail SILENTLY (Osprey logs `Spectra cache stale or invalid;
re-parsing mzML` and carries on, so you see a slow run, not an error):

1. **Format version must match exactly.** v4 landed 2026-07-16; a cache written before
   that bump is rejected outright regardless of anything else.
2. **The mzML's size AND last-write-time must match** what the writing machine saw.
   Size survives any copy; mtime only survives a timestamp-preserving one
   (`robocopy /COPY:DAT`). A plain stream download does not preserve it.

`Test-SpectraCache.ps1` answers both in seconds - it reads only the header plus the
footer, and verifies the exact v4 size identity
(`fileLength == indexOffset + nMs2*40 + 16`), so a truncated or still-uploading cache
reads as INCOMPLETE rather than being copied and trusted. Run it against the SHARE
before pulling hundreds of GB:

```powershell
.\Test-SpectraCache.ps1 -CacheDir M:\...\mzml   # vet in place, then copy the good ones
.\Test-SpectraCache.ps1 -Quiet                  # after copying: only non-ACCEPT is printed
```

**Copy mzML with timestamps preserved.** A file copied while its upload was still in
flight keeps the in-progress mtime, and the uploader then stamps the ORIGINAL time on the
source when it finishes - leaving the local copy NEWER than the source, which
`robocopy /XO` would then skip forever. If it happens, the repair is free: when the size
matches, only the timestamp is wrong, so restamping it from the source fixes every cache
without re-transferring a byte.

### Provenance

These replace the one-off harnesses that produced the runs under
`D:\test\osprey-runs\sea-ad\runs` on the original machine, which lived in the
gitignored `ai/.tmp/` and so did not travel: `run-82file-decoyarm.ps1`,
`run-82file-gendecoy.ps1`, `run-pass2ab-82.ps1` and `chain-82file-libdecoy-r01.ps1`. They
differed only in which arm, ratio and pass-2 mode they selected, so those are parameters
here rather than four near-identical scripts. If you find the originals, prefer these.

`OSPREY_DECOY_SAME_ION_MAP` appears in the originals as the gendecoy arm's b<->y intensity
swap fix. The swap was removed from both implementations on 2026-07-27 (pwiz #4480 /
osprey #58), so on any build from that day forward the variable is a no-op and the runner
leaves it unset. Set it yourself only when reproducing a pre-fix build.

## Related

* `ai/docs/osprey-development-guide.md` - FDRBench entrapment validation, the oracle that
  outranks parity for anything that moves the discovery set
* `pwiz_tools/Osprey/docs/fractional-entrapment.md` - the ratio-corrected FDP estimators
* `pwiz_tools/Osprey/regression.ps1` - the small published datasets and the CI gate; this
  set is the scale complement to that, not a replacement

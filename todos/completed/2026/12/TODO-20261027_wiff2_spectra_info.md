# TODO-20261027_wiff2_spectra_info.md

## Branch Information
- **Branch**: `Skyline/work/20261027_wiff2_spectra_info`
- **Checkout**: `C:\Dev\Sciex`
- **Base**: `master`
- **Created**: 2026-10-27
- **Status**: Closed without merging (2026-12-01)
- **GitHub Issue**: (none - from support thread https://skyline.ms/home/support/announcements-thread.view?rowId=74951)
- **Module**: `pwiz`
- **Other labels**: `performance`
- **PR**: [#5095](https://github.com/ProteoWizard/pwiz/pull/5095) (closed, not merged; branch left on origin)

## Objective

A user importing HRMRM data from a ZenoTOF 8600 reported a ~21.5 GB wiff2 only a third imported
after 2 hours. Under `acceptZeroLengthSpectra` (Skyline's default), `SpectrumList_Sciex.CreateIndex`
keeps an MS2 cycle only if it has precursor info, and on wiff2 it answers that by reading each
cycle's spectrum - one SDK `GetSpectra` request per MS2 cycle, just to build the index.

The SDK has `GetSpectraInfo` ("spectrum information without X/Y data arrays"), which streams
each spectrum's precursor for a whole experiment in one request.

## Tasks

- [x] `AbstractWiffExperiment.GetCyclesHavePrecursorInfo()` (default null = no cheap answer)
- [x] `Wiff2Experiment` override: one `GetSpectraInfo` over the experiment's first-to-last cycle RT;
      trusted only when the stream holds exactly one info per cycle, else null (fallback)
- [x] `SpectrumList_Sciex.CreateIndex` uses it for Product experiments, per-cycle read otherwise
- [x] `Wiff2Spectrum.HasPrecursorInfoFor` shared by both paths so the answers cannot drift
- [x] Test `Sciex_Wiff2CyclePrecursorInfo_MatchesSpectra` (3 wiff2 fixtures, cycle for cycle)
- [x] Waited for #4921 (lazy metadata) to merge; merged master 2026-12-01
- [x] Re-time on the reporter's 9-sample ZenoTOF 8600 file against master
- [x] CI-equivalent inspection (repo-root `tcinspect.ps1`): clean
- [x] /code-review medium (6 findings: 1 fixed, 5 dropped - see log)
- [x] PR #5095 opened 2026-12-01
- [x] Skyline reimport comparison (master_clean vs branch, Release)
- [x] Closed #5095 unmerged - gain too small for the added code path

## Progress Log

### 2026-10-27 - Prototype

Commit ed4edd66d5, on top of a local copy of the #4921 change. Reporter's 9-sample ZenoTOF 8600
wiff2: index build 217-223 s -> 200-203 s, identical output. Held until #4921 merged.

### 2026-12-01 - Merged master, re-timed, reviewed

#4921 merged 2026-10-28 (406fd374c0); #4945 and #5062 changed the same files after it. Merge
384578aba2 took master's versions and reapplied the spectra-info diff, which applied cleanly.
Master still reads one plain spectrum per MS2 cycle for `HasPrecursorInfo`
(`Wiff2Spectrum.MetadataSpectrum`), so the change is not superseded.

Timing, C# msconvert `--acceptZeroLengthSpectra --filter "index [0,0]"`, all 9 samples, one
warm-up then 3 alternating rounds (`C:\Dev\Sciex\_perf\csharp\bench-20261201.log`):
master 212.0 / 219.6 / 215.0 s (mean 215.5), branch 194.9 / 195.1 / 194.4 s (mean 194.8),
~10% faster. Output mzML sizes identical.

Sciex.Tests 13/13. Inspection: "Core code inspection: success - No build warnings and no
inspections at WARNING or above".

/code-review medium:
- Fixed (62e932a159): require `Cycles.Length == RetentionTimes.Length`, so the answer always has
  `CycleCount` entries.
- Dropped, positional matching could mis-assign a cycle / keep a cycle the point read dropped:
  a temporary test (not committed) compared the bulk answer with the per-cycle read for every
  MS2 cycle in all 9 samples of the reporter's file - zero mismatches, every experiment answered.
- Dropped, undisposed reader: `ISpectrumInfoReader` has only MoveNext/GetCurrent, and master's
  `FetchSpectrum` abandons its `ISpectraReader` after one item on every call.
- Dropped (nits): silent fallback logging; lazy bulk request (0.1-0.2 s per sample).

Remaining cost is SDK-side (TIC read, first touch per experiment); out of scope here.

### 2026-12-01 - Skyline reimport, closed

Reimport of `D:\Data\Jiny\20260210-Pitera POOL Screening.sky` (PRM; replicate MPA from the legacy
.wiff, MPA2 from the .wiff2, same acquisition) with SkylineCmd, opening a copy with no .skyd.
Master = Release build in `C:\Dev\master_clean` (master @ 63087163d1, includes #4921/#5062);
branch = Release build of this branch. Warm cache, 3 alternating rounds
(`D:\Data\Jiny\reimport\bench.log`, per-run logs in `run-*\skylinecmd.log`):
- whole reimport: master 52.7 / 55.6 / 54.9 s, branch 54.5 / 53.6 / 52.7 s - no difference
- MPA2 (.wiff2) done after open: master 18.4 / 18.6 / 18.4 s, branch 17.4 / 18.5 / 16.9 s (~1 s)
- MPA (.wiff) dominates at ~50 s; the wiff2 imports ~3x faster than the legacy .wiff
- cold cache first run: 141 s, of which the .wiff replicate 131 s - disk reads dominate

Re-reading the support thread: the user asked how to import more than ~10 files at once (40% CPU
on "many"); "slow wiff2 reader" was our interpretation. It was reported against the C++ reader;
the C# port (78dec00eca) already skips the full-read emptiness probe on wiff2, and the files in
D:\Data\Jiny (230 MB wiff2, dated 2026-05-15) are not the 21.5 GB set from the post. Whether
that size of import is still slow on current master is untested - needs a file that large.

Closed #5095: ~2 s per wiff2 sample open and ~1 s on a real reimport does not justify a second,
position-matched way of answering precursor info in the reader. If GetSpectraInfo is revisited,
start from these numbers.

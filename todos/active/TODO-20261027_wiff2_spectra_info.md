# TODO-20261027_wiff2_spectra_info.md

## Branch Information
- **Branch**: `Skyline/work/20261027_wiff2_spectra_info`
- **Checkout**: `C:\Dev\Sciex`
- **Base**: `master`
- **Created**: 2026-10-27
- **Status**: In Progress
- **GitHub Issue**: (none - from support thread https://skyline.ms/home/support/announcements-thread.view?rowId=74951)
- **Module**: `pwiz`
- **Other labels**: `performance`
- **PR**: [#5095](https://github.com/ProteoWizard/pwiz/pull/5095)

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

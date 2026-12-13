# TODO: Read each raw file into the file cache ahead of its decode, so `--spectra-cache off` costs no time

## Branch Information
- **Branch**: `Skyline/work/20261207_osprey_raw_read_warm` (`C:\proj\pwiz` on BRENDANX-UW8; pushed 2026-12-10)
- **Base**: `master` (15790a4bb6)
- **Created**: 2026-12-07
- **Status**: Completed
- **PR**: [#5127](https://github.com/ProteoWizard/pwiz/pull/5127) (merged 2026-12-12)
- **Module**: `osprey`
- **Follows**: `todos/completed/2026/11/TODO-20261119_osprey_direct_raw_read.md` (#5067, `--spectra-cache off`)

**Summary for readers**: `TODO-20261207_osprey_raw_read_warm-report.html` beside this file presents the testing and
the case for the change (charts and tables, not a log). This file is the working record behind it.

## Goal

Brendan, 2026-12-07: DIA-NN needs no spectra cache, and Osprey defaulting to `.spectra.bin` (CHS: 1,171 GB of
caches beside 1,774 GB of `.raw`) is a distinguishing negative; it is also unclear that other vendors' formats fit
the spectra-cache model as well. Show that the whole-file-in-memory read can be made fast enough that the cache no
longer needs to be the default.

#5067 left the direct read as an option because it cost time (+7.6% to +9.8% on SEA-AD 82 on UW25, most of it in
the re-score) and memory (whole-file residency during per-run training). This TODO addresses the time.

## The finding it starts from

DIA-NN 2.7.0 on the CHS cohort (UW8 and DEV6, `TODO-20261030_osprey_scoring_library.md`, 2026-12-04 to 12-07):
* A vendor reader pages a `.raw` in through a memory map. On a spinning disk that runs well below the disk's
  sequential rate: DIA-NN loads a contiguous 4 GB file in 47-51 s on UW8 (142 MB/s disk) and 39-45 s on DEV6
  (243 MB/s disk); a front-to-back `ReadFile` of the same file takes 29 s and 17 s.
* Reading the next file front to back into the file cache while the current one is processed (DEV6's sidecar)
  cut DIA-NN's loads to 6-9 s with no change to its output. The bytes are file cache, not process memory.
* The #5067 notes recorded the same pattern for Osprey ("slow ~264 KB page-in", D: 43% busy at ~26 MB/s), and a
  warm pre-read tried then (`OSPREY_DIRECT_READ_WARM_MB`, MACS2 RAID-5, several lanes) measured slower in a
  confounded arm and was dropped.

## Measurements (UW8: i9-14900K, 32 logical processors, 128 GB, 7.3 TB HDD)

12 CHS files (plate 0059, first 12 by name; `.raw` 3.2-4.1 GB each, 1-2 extents), sequential, 30 threads, library
`target+decoy+entrapment-20260817`, exe `D:\test\osprey-runs\_bin\master-15790a4bb6-vendor`. Runner:
`Run-Chs.ps1 -NumFiles 12 -LibraryBuild 20260817 [-SpectraCache off]` through
`ai/.tmp/sessions/20261129-tdp43-uw8/Run-RawReadArm.ps1`, which also runs `Keep-InputsCold.ps1`: on a 128 GB machine
12 files stay in the file cache, so the sidecar drops each input from it (an unbuffered open and close, checked by
`Test-CachePurge.ps1`: 38 s, 0.6 s cached, 29 s after the purge) every 15 s. Runs in
`D:\test\osprey-runs\chs-seer\rawread\`; summary script `summarize_rawread.py`. Single runs.

| Arm | Total | PerFileScoring | PerFileRescoring | Peak private |
|---|---|---|---|---|
| `.spectra.bin` inputs (default path), purged every 15 s | 51.0 min | 2,551 s | 365 s | 54.7 GB |
| `.raw`, `--spectra-cache off` | 54.5 min | 2,616 s | 512 s | 54.8 GB |
| `.raw`, off, sidecar reads 1 file ahead | 49.8 min | 2,424 s | 415 s | 57.4 GB |
| `.raw`, off, sidecar reads 2 files ahead | 48.1 min | 2,466 s | 278 s | 55.9 GB |

* Output is the same size in all four (`out.blib` 72,368,128 bytes; 710,289 peaks at the experiment-level step).
  Not yet compared by hash.
* A cold read through the vendor reader with an idle CPU: 91 s and 98 s (first file of each stage, no sidecar).
  The same read with the bytes already in the file cache: 11-17 s. So about 80 s of a cold read is the disk
  reached through the reader's page-ins, and about 12 s is decode. The sidecar's own front-to-back read: 155-223 MB/s.
* PerFileScoring hides the read either way: the reader starts the next file as soon as it hands one over and is
  held back by the spectra budget, so lanes waited 15.5 s per file cold and 5-8 s with the sidecar, of about 210 s.
* PerFileRescoring is where the cold read costs: about 30 s of work per file, lanes waiting 14-45 s per file cold
  (mean 32 s), 24 s with one file ahead, 12 s with two. With one file ahead the sidecar and Osprey's reader read the
  same file at once, since the reader moves on the moment it finishes a file.
* With two ahead the re-score reads still take 42-52 s although the bytes are cached, because the next file's
  decode is held back by the spectra budget (one file per lane) until the current file releases memory; the last
  part of each read happens after the lane is free. That wait is structural, not disk.
* Peak private memory is the same with and without the cache at this size (54.7 vs 54.8 GB). Which stage sets it
  here has not been looked at; SEA-AD in November showed +15 to +21 GB for the direct read.
* The first cache arm purged the `.spectra.bin` being streamed every 15 s, which may evict its read-ahead pages.
  A second cache arm purging only at the start and when PerFileScoring ends is the fair baseline (in progress).

### Fair cache baseline and the in-process prototype (same 12 files, purge only at start and between stages)

| Arm | Exe | Total | PerFileScoring | PerFileRescoring | Peak private |
|---|---|---|---|---|---|
| `.spectra.bin` inputs (default path) | master | 49.0 min | 2,500 s | 294 s | 51.6 GB |
| `.raw`, off, `OSPREY_READ_WARM=0` | prototype | 53.2 min | 2,540 s | 508 s | 54.2 GB |
| `.raw`, off, `OSPREY_READ_WARM=1` | prototype | 47.9 min | 2,443 s | 284 s | 52.7 GB |
| `.raw`, off, `OSPREY_READ_WARM=2` (default) | prototype | 49.4 min | 2,534 s | 284 s | 55.4 GB |

* The stage-only purge matters for the cache arm: 365 s -> 294 s of re-score. The every-15-s purge had slowed it.
* `OSPREY_READ_WARM=0` reproduces the plain direct read (53.2 vs 54.5 min; re-score 508 vs 512 s), so the two purge
  modes agree for `.raw` inputs and the prototype build costs nothing when off.
* With the warm read the direct read matches the cache path: 47.9 and 49.4 min against 49.0, re-score 284 s
  against 294 s. Against the plain direct read that is -10% total and -44% in the re-score. PerFileScoring varies
  2,443-2,540 s across arms with no pattern, so about 2% is run-to-run noise.
* Per file with the warm read: first file of each stage 32-36 s (about 22 s into the cache, 12 s to decode)
  against 90-94 s; re-score reads 38-57 s with lanes waiting 6-16 s (mean 13.5 s) against 32 s. 1 and 2 are the
  same in the re-score: with two reader threads, 1 already keeps the next file ahead.
* **Output identical in all eight arms**: every data table of `out.blib` (RefSpectra 59,330, RefSpectraPeaks,
  RetentionTimes 710,289, Modifications, Proteins, RefSpectraProteins, ScoreTypes) has the same content digest
  (`blib_digest.py`); only LibInfo, LibMetadata and SpectrumSourceFiles differ (time stamps and source paths).
* First prototype build started one warm thread per file; with two reader threads three files were read at once
  and each took 76-78 s. The second build reads them on one thread, in input order: 19-24 s each.

### One CHS plate, 85 files, `.raw`, `--spectra-cache off`, warm read 2 (second prototype build), 16:21-22:56 on 12/07

Total 6 h 35 min. PerFileScoring 18,127 s (213 s per file), FirstPassFDR 504 s, PerFileRescoring 4,711 s (55 s per
file), SecondPassFDR 379 s. Peak private 57.5 GB (PerFileScoring; the re-score peaks at 26.3 GB). Disk +17.9 GB.
The `.spectra.bin` baseline on the same 85 files is queued last on the night of 12/07.
* Scoring: lanes waited 12.0 s per file for spectra. Warm reads 26.7 s each.
* **Re-score: lanes waited 33.6 s per file, 2,856 s of the stage's 4,711 s.** Warm reads there took 30 s (20 s
  at 12 files) and each file's read spanned 110 s. At 12 files the wait was 13.5 s per file.
* Cause (code, not yet confirmed by an arm): only PerFileScoring calls `SpectraWindowIndex.ReleaseWindowsAsLoaded`
  (`PerFileScoringTask.cs:2274`). The re-score gives a file's spectra back only when its lane finishes the file
  (`SpectraPrefetcher.Release`), and the spectra budget is one file per lane, so the next file's decode cannot
  start before then and the lane waits for all of it.

### A 64 GB machine (night of 12/07): 64 GB of UW8's 128 locked by `hold_memory.py` (VirtualLock), same 12 files

Osprey's private bytes peak at 47-52 GB here, so the file cache is left a few GB, as on DEV6 or UW25. The commit
limit stays UW8's (147 GB), so this emulates the squeeze on the file cache, not paging.

| Arm | Exe | Total | PerFileScoring | PerFileRescoring |
|---|---|---|---|---|
| `.spectra.bin` inputs | proto3 | 50.8 min | 2,583 s | 296 s |
| `.raw`, off, warm 0 | proto3 | 56.5 min | 2,680 s | 527 s |
| `.raw`, off, warm 2, bytes left to the file cache | proto3 | 55.6 min | 2,746 s | 414 s |
| `.raw`, off, warm 2, **held in a mapped view** | proto5 | 51.8 min | 2,561 s | 373 s |
| `.raw`, off, warm 1, held in a mapped view | proto5 | 52.5 min | 2,573 s | 399 s |

* Left to the file cache, the warm read loses most of its gain: three decodes found the file they had just
  warmed gone (reads of 162 s for the first file of scoring, then 119 and 127 s in the re-score, against 34-45 s).
* Held (fifth prototype: after the front-to-back read the file is mapped and every page touched, and the view is
  released when the decode ends), the first file reads in 37 s, scoring equals the cache arm, and the total is
  within 2% of it (51.8 vs 50.8 min) where the plain direct read is 11% behind.
* The re-score is still 77 s behind the cache arm: lanes waited 5-12 s for most files and 28-33 s for the last
  three. With about 10 s of re-score work per file and one thread reading 4 GB per file at about 180 MB/s (22 s),
  the re-score from `.raw` is bound by the disk; the cache arm reads 2.6 GB per file.
* The cache arm is no slower with 64 GB than with 128 (50.8 vs 49.0 min, inside run-to-run spread).
* During these arms the Claude Code harness stopped this session's background waiters for low memory; the detached
  runs were not affected.

### Fifth prototype at full memory, and the default path on a first run (12 files, morning of 12/08)

| Arm | Total | PerFileScoring | PerFileRescoring | Peak private | Caches written |
|---|---|---|---|---|---|
| `.raw`, off, warm 2 held (proto5) | 49.0 min | 2,499 s | 295 s | 53.8 GB | none |
| `.raw`, cache ON (first run), warm 0 | 60.6 min | 3,156 s | 332 s | 54.7 GB | 36.4 GB |
| `.raw`, cache ON (first run), warm 2 | 62.9 min | 3,292 s | 332 s | 54.1 GB | 36.4 GB |
| (`.spectra.bin` inputs, a later run, from above) | 49.0 min | 2,500 s | 294 s | 51.6 GB | |

* **A first run today costs 24% more time than the direct read with the warm read** (60.6 vs 49.0 min) and
  writes 36 GB of caches for 48 GB of `.raw`. The time is in scoring (+657 s, 55 s per file): the first-run path
  reads each file, writes its cache and reads the cache back, none of it overlapping the previous file's scoring.
* **A single reader reads a cold `.raw` at the disk's sequential rate.** On the first-run path `EnsureSpectraCache`
  took 27-33 s per file for the read plus the cache write (`[TIMING] mzML parsing: 29.1s (145.2 MB/s)`), against
  the 90-98 s of the `--spectra-cache off` reader's cold reads. So the vendor reader's page-ins are not what makes
  those slow. The off path's reader runs two threads (`OSPREY_READ_THREADS=2`), and its first two files are both
  read in about 90 s: two files read at once on one spinning disk. The warm read's gain is then, at least in
  part, that one thread does the disk reads in order. Arms with `OSPREY_READ_THREADS=1`, with and without the warm
  read, are queued to separate the two.
* The warm read does not belong on the first-run path: it added 19 s per file there (the file is read twice).
  `ScoringTaskShared.WarmBeforeRead` (third prototype) should come out, or apply only where reads overlap.
* The re-score's read-ahead of one more file (fourth prototype) changes nothing at 12 files: lanes still waited
  14 s per file, because with about 10 s of re-score work per file the 22 s front-to-back read sets the pace.
  The re-score alone of the 85-file run is being repeated with the fifth prototype to test it at plate scale.

### The re-score alone at 85 files with the fifth prototype (06:17-07:00 on 12/08)

`Run-Chs.ps1 -NumFiles 85 -Task PerFileRescoring -LinkFrom <the 85-file raw run>`, `--spectra-cache off`, proto5
at its defaults (warm 2 held, `OSPREY_RESCORE_READ_AHEAD=1`), inputs purged from the file cache at the start.

| | Second prototype, inside the full run | Fifth prototype, stage alone |
|---|---|---|
| PerFileRescoring | 4,711 s (55 s per file) | **2,564 s** (30 s per file) |
| Lanes waiting for spectra | 2,856 s (33.6 s per file) | 758 s (8.9 s per file) |
| Peak private | 26.3 GB | 16.8 GB |

* Letting the re-score's reader hold one more file removes three quarters of the wait, confirming the cause above.
  Applied to the full run that is about 6 h 35 min -> 6 h 00 min.
* perfviz classes the private floor as rising (9.9 -> 12.1 GB over the stage); the managed floor is level. The
  re-score keeps no per-file structures (Brendan), so this needs a look only if it shows at larger scale.
* Not like for like in one respect: the first column's stage followed FirstPassFDR in one process.

### Skyline's raw file prefetch (#5092, #5100) beside this prototype

`pwiz_tools/Skyline/Model/Results/RawFilePrefetcher.cs` (Brian, merged 12/02; follow-up by Nick, 12/05):
* A below-normal-priority thread reads the data file front to back, staying 256 MB ahead of the vendor reader's
  position IN THE SAME FILE (estimated from the fraction of spectra read), while the reader decodes. It holds about
  256 MB of file cache per file, where this prototype holds whole files (4-12 GB) and needed a mapped view to keep
  them on a 64 GB machine.
* It chooses files by vendor layout (.wiff + .wiff.scan, Waters _FUNC*.DAT / .CDT, Bruker .tdf_bin, Agilent
  MSProfile.bin or MSPeak.bin by centroiding). This prototype handles single-file formats only.
* #5100: on an SMB share without leasing (gs-ddn2, which is U:), a second open of the file keeps the reader's pages
  out of the cache and every byte crosses the network twice (288 s against 221-232 s). `Kernel32.SharesPageCache`
  (Shared/CommonUtil) checks the folder first. This prototype has no such check and must not ship without one.
* #5100: with 1.7 GB of 64 GB free, a reader had to re-read 61% of each file after a prefetch opened with
  `FileOptions.SequentialScan`, and none after one opened with `FileOptions.None`. This prototype uses
  SequentialScan; an arm with `OSPREY_READ_WARM_SEQUENTIAL=0` and no mapped view under the 64 GB hold is queued.
* Its premise (the vendor reader seeks for nearly every spectrum) is not what Osprey's own read shows: one reader
  reads a cold Thermo file at 145 MB/s here. Osprey's cost is two files being read at once.
* Direction to test: one file read at a time, the re-score's reader one file ahead, and, if a prefetch is still
  worth having, Skyline's windowed prefetcher moved to shared code in place of the whole-file warm read.

### One reader thread (morning of 12/08): the simplest design matches the cache path

12 files, proto5/proto6 builds (so the re-score's reader is one file ahead in every row), stage-only purge.

| Arm | Memory | Total | PerFileScoring | PerFileRescoring |
|---|---|---|---|---|
| `.spectra.bin` inputs | 128 GB | 49.0 min | 2,500 s | 294 s |
| `.raw`, off, 2 reader threads, warm 0 | 128 GB | 53.2 min | 2,540 s | 508 s |
| `.raw`, off, 2 reader threads, warm 2 held | 128 GB | 49.0 min | 2,499 s | 295 s |
| `.raw`, off, **1 reader thread, warm 0** | 128 GB | 48.4 min | 2,406 s | 354 s |
| `.raw`, off, 1 reader thread, warm 2 held | 128 GB | 47.8 min | 2,427 s | 293 s |
| `.spectra.bin` inputs | 64 GB hold | 50.8 min | 2,583 s | 296 s |
| `.raw`, off, 2 reader threads, warm 0 | 64 GB hold | 56.5 min | 2,680 s | 527 s |
| `.raw`, off, 2 threads, warm 2, SequentialScan, not held | 64 GB hold | 55.6 min | 2,746 s | 414 s |
| `.raw`, off, 2 threads, warm 2, SequentialScan, held | 64 GB hold | 51.8 min | 2,561 s | 373 s |
| `.raw`, off, 2 threads, warm 2, **FileOptions.None, not held** | 64 GB hold | 51.5 min | 2,606 s | 306 s |
| `.raw`, off, **1 reader thread, warm 0** | 64 GB hold | 51.2 min | 2,528 s | 372 s |

* **`OSPREY_READ_THREADS=1` alone closes the gap to the cache path**, at full memory (48.4 vs 49.0 min) and under
  the 64 GB hold (51.2 vs 50.8 min). The first cold file reads in 27-28 s; re-score reads are 26-35 s each.
  The shipped default of 2 reads two files at once on one disk: about 90 s each.
* What the warm read adds on top is the re-score only: about 60 s at 12 files (354 -> 293 s), from the disk read
  (22 s) and the decode (12 s) overlapping. Scoring is the same with and without it, within the 2-4% spread.
* Skyline #5100's finding holds here: opened with `FileOptions.None`, the warmed pages survived the 64 GB hold
  with no mapped view (first read 36 s, no read over 57 s), where `SequentialScan` lost three files. So the fifth
  prototype's mapped-view hold is unnecessary; FileOptions.None replaces it.
* The 2 reader threads date from #5067's MACS2 arms (72 threads, 4 scoring lanes, RAID-5), where one decode thread
  fell behind four lanes. So the default should follow the lane count rather than be a fixed 1; `--parallel-files 2`
  arms with 2 threads + warm and with 1 thread are running.

### The plate from caches (85 files, `.spectra.bin` inputs, 12:27-19:02 on 12/08)

| 85 files, one at a time | From caches (12/08) | From raw, second prototype (12/07) |
|---|---|---|
| Total | 6 h 35.6 min | 6 h 35.4 min |
| PerFileScoring | 19,931 s (234 s per file) | 18,127 s (213 s per file) |
| FirstPassFDR | 564 s | 504 s |
| PerFileRescoring | 2,792 s | 4,711 s (2,564 s with the re-score reader one ahead, stage alone) |
| SecondPassFDR | 452 s | 379 s |
| Peak private | 55.5 GB | 57.5 GB |

* The totals are equal, with the raw run still carrying the re-score wait since removed. Substituting the
  stage-alone re-score puts the raw run near 6 h 00 min.
* The two runs are a day apart and the machine was not equally quiet: the two FDR stages, which read no spectra,
  are 12% and 19% slower in the cache run (builds, a sub-agent and report rendering ran during it). So the 10%
  scoring difference in raw's favour is not evidence; the candidate build's own 85-file run (queued) is the
  comparison to trust, and it should be read against the FDR stages as a control.
* Peak memory is the same within 2 GB.

### mzML, raw and cache for the same runs (SEA-AD, first 8 runs, 19:03-23:10 on 12/08)

Candidate build `_bin\cache-auto-candidate1-vendor` (pwiz cca03b89da: one reader thread, re-score reader one
ahead), `Run-SeaAd.ps1` through `ai/.tmp/sessions/20261129-tdp43-uw8/Run-MzmlArm.ps1`, one file at a time, 30
threads, all inputs on D: (mzML 30.2 GB, `.spectra.bin` 31.8 GB, `.raw` 44.5 GB), stage-only purge. Runs in
`D:\test\osprey-runs\sea-ad\ioarms\`.

| Arm | Total | PerFileScoring | PerFileRescoring | Peak private | Caches written |
|---|---|---|---|---|---|
| `.spectra.bin` inputs (a later run) | 42.3 min | 2,054 s | 287 s | 54.0 GB | |
| `.raw`, `--spectra-cache off` | 42.5 min | 1,986 s | 377 s | 62.3 GB | none |
| mzML, `--spectra-cache off` | 44.2 min | 1,952 s | 510 s | 64.8 GB | none |
| `.raw`, cache on (a first run) | 54.3 min | 2,716 s | 340 s | 61.4 GB | 37.2 GB |
| mzML, cache on (a first run) | 57.0 min | 2,887 s | 335 s | 58.2 GB | 37.2 GB |

* Direct read against a later run from caches: `.raw` +0.5%, mzML +4.5%. Against a first run: -22% for both.
  (The test gate ran for 7 minutes beside the `.raw` direct arm.)
* An mzML reads in 53-69 s (66 s for the first file with the CPU idle, so decode-bound, on 8 decode threads);
  the same runs' `.raw` read in 40-56 s. In the re-score, with about 14 s of work per file, lanes waited 47.5 s
  per file for mzML and 31 s for `.raw`. So the gap to the cache is the re-score, and it is the reader's rate.
  Arms with two reader threads for mzML and for `.raw` are queued.
* **Memory is the cost that remains**: the direct read peaks 8-11 GB above the cached run at these file sizes
  (62-65 vs 54 GB), in PerFileScoring, where a whole file's spectra are resident through calibration and per-run
  training. Over the line for a 64 GB machine, as UW25 showed in November.
* **So the mzML exception is not justified**: the default should be no cache for every format (Brendan, 12/08:
  mzML reads well sequentially; measure it). The committed candidate still has `auto`; to change to plain `off`.
* The machine rebooted at 23:32 on 12/08 during the mzML two-reader arm. The chain was restarted at 06:42 on
  12/09 from that arm (`arms-20261209j.txt`): mzML and raw with two reader threads, the CHS candidate at 12 and
  85 files, the SSD arms, the three-lane arms.

### After the restart (12/09): two reader threads by format, and the candidate at 12 and 85 files

| SEA-AD, 8 runs, `--spectra-cache off` | Total | PerFileScoring | PerFileRescoring | Peak private |
|---|---|---|---|---|
| mzML, 1 reader thread (12/08) | 44.2 min | 1,952 s | 510 s | 64.8 GB |
| mzML, **2 reader threads** | 40.3 min | 1,921 s | 337 s | 63.8 GB |
| `.raw`, 1 reader thread (12/08) | 42.5 min | 1,986 s | 377 s | 62.3 GB |
| `.raw`, 2 reader threads | 45.7 min | 1,994 s | 584 s | 59.8 GB |
| (`.spectra.bin` inputs, 12/08) | 42.3 min | 2,054 s | 287 s | 54.0 GB |

* **The right reader-thread count depends on the format.** mzML is bound by decoding, so a second reader helps
  (re-score 510 -> 337 s; the arm is then 5% FASTER than the cached run). A `.raw` is bound by the disk, so a second
  reader hurts (377 -> 584 s), as on CHS. Default to implement: 1 for vendor files, 2 for mzML (or measure the
  storage).

| CHS, candidate build (cca03b89da), raw in, no switches | Total | PerFileScoring | FirstPassFDR | PerFileRescoring | SecondPassFDR | Peak private |
|---|---|---|---|---|---|---|
| 12 files (08:08-09:03) | 54.3 min | 2,754 s | 95 s | 356 s | 51 s | 56.4 GB |
| **85 files** (09:03-15:11) | **6 h 08.7 min** | 18,125 s | 506 s | 3,099 s | 391 s | 54.4 GB |
| 85 files from caches (12/08) | 6 h 35.6 min | 19,931 s | 564 s | 2,792 s | 452 s | 55.5 GB |
| 85 files from raw, second prototype (12/07) | 6 h 35.4 min | 18,127 s | 504 s | 4,711 s | 379 s | 57.5 GB |

* The candidate's cache folder held one 3.1 GB file after each run (the library cache, to confirm) and no
  `.spectra.bin`: the default wrote no spectra cache for raw input.
* **85 files: the candidate is 27 minutes (7%) faster than the run from caches**, but that cached run had a busier
  machine (its FDR stages are 11-16% slower than the candidate's, which match the 12/07 raw run's). On equal FDR
  stages the fair reading is "about equal, re-score 3,099 vs 2,792 s". Peak memory equal.
* The candidate's re-score (3,099 s, lanes waiting 18.5 s per file) is slower than the fifth prototype's stage-alone
  2,564 s (8.9 s wait), which had two reader threads plus the warm read: with one reader and no warm, a 28 s read
  meets 20 s of re-score work per file.
* The 12-file candidate arm's scoring (2,754 s) is about 10% above the other 12-file raw arms (2,406-2,540 s).
  Cause found 12/10: its empty `--cache-dir` made it parse the library `.tsv` again (about 300 s); see
  "CHS 12 files at the defaults" below.

### Two files at once (`--parallel-files 2`, 12 files, 128 GB, 10:20-12:27 on 12/08)

| Arm | Total | PerFileScoring | PerFileRescoring | Peak private |
|---|---|---|---|---|
| `.spectra.bin` inputs | 40.4 min | 2,096 s | 203 s | 62.8 GB |
| `.raw`, off, 2 reader threads, warm 2 held | 44.0 min | 2,221 s | 289 s | 65.6 GB |
| `.raw`, off, 1 reader thread, warm 0 | 42.8 min | 2,101 s | 342 s | 73.3 GB |

* With two lanes the direct read is 6% behind the cache path (42.8 vs 40.4 min) and all of it is the re-score
  (342 vs 203 s); scoring is the same (2,101 vs 2,096 s).
* The re-score is bound by the disk in every arm: about 10 s of work per file per lane, against 17 s to read a
  2.6 GB cache file and 22-28 s to read a 4 GB `.raw`. A `.raw` is 1.5 times its cache, so on a spinning disk the
  re-score from `.raw` cannot match the cache once lanes outrun the disk. On an SSD this bound is not there
  (not measured).
* One reader thread is no worse than two with the warm read at two lanes, and better in scoring.
* Peak private is higher for the direct read with two lanes (73.3 vs 62.8 GB for one reader thread; 65.6 GB with
  two threads and the warm read). Which stage sets it has not been looked at.

### SSD, and three lanes (12 files, 128 GB, 15:11-22:15 on 12/09; build `warm-proto5-vendor`, warm read off)

Inputs for the SSD rows staged on C: (`C:\proj\ai\.tmp\ssd-test`); HDD rows from D: as before.
Summaries: `summarize_rawread.py C:/proj/ai/.tmp/ssd-test/runs` and `... D:/test/osprey-runs/chs-seer/rawread`.

| Disk | Lanes | Arm | Total | PerFileScoring | PerFileRescoring | Peak private / managed |
|---|---|---|---|---|---|---|
| SSD | 1 | `.spectra.bin` inputs | 46.0 min | 2,456 s | 151 s | 50.9 / 37.3 GB |
| SSD | 1 | `.raw`, 1 reader | 46.6 min | 2,439 s | 207 s | 54.5 / 34.9 GB |
| SSD | 2 | `.spectra.bin` inputs | 37.8 min | 2,036 s | 105 s | 74.5 / 49.6 GB |
| SSD | 2 | `.raw`, 1 reader | 40.5 min | 2,107 s | 192 s | 69.4 / 49.9 GB |
| SSD | 2 | `.raw`, 2 readers | 40.6 min | 2,166 s | 143 s | 69.1 / 54.6 GB |
| SSD | 3 | `.spectra.bin` inputs | 36.1 min | 1,950 s | 96 s | 70.7 / 55.2 GB |
| SSD | 3 | `.raw`, 1 reader | 39.6 min | 2,054 s | 198 s | 100.6 / 65.6 GB |
| HDD | 3 | `.spectra.bin` inputs | 40.0 min | 2,076 s | 205 s | 69.1 / 49.7 GB |
| HDD | 3 | `.raw`, 1 reader | 42.2 min | 2,059 s | 349 s | 83.9 / 63.5 GB |
| HDD | 3 | `.raw`, 2 readers | 48.6 min | 2,281 s | 509 s | 73.6 / 57.9 GB |

* One lane on SSD is at parity (46.6 vs 46.0 min), as on HDD (48.4 vs 49.0).
* With lanes the direct read is 5-10% behind existing caches on both disks (SSD +2.7 min at two lanes, +3.5 at
  three; HDD +2.4 at two, +2.2 at three). On SSD the gap is in both stages (scoring +71 to +104 s, re-score
  +87 to +102 s), so it is not only a disk bound: one reader decodes one `.raw` in about 16 s on SSD, and the
  re-score needs a file every 8-10 s per lane.
* A second reader at two lanes on SSD moved time from the re-score (192 -> 143 s) to scoring (2,107 -> 2,166 s)
  and left the total where it was.
* Two readers at three lanes on HDD cost 6.4 min (48.6 vs 42.2): scoring +222 s, re-score +160 s. One reader
  stays the default for vendor formats at every lane count measured.
* Lanes gain little past two on this machine from either source (SSD caches: 46.0 -> 37.8 -> 36.1 min).
* Peak private at three lanes was 100.6 GB (SSD) and 83.9 GB (HDD) for the direct read against 70.7 and 69.1 GB
  from caches. Managed peaks differ less (65.6 and 63.5 vs 55.2 and 49.7 GB). One run each; see the memory
  section below for what the peaks are made of.

### What the memory peaks are made of (perfviz on the SEA-AD one-lane logs, 12/09 night)

`perfviz.py <run.log> --files 8` on the three 8-file SEA-AD arms (`D:\test\osprey-runs\sea-ad\ioarms\...`):

| Arm | Peak private | PerFileScoring managed p10 / p50 / peak | Sustained private |
|---|---|---|---|
| `.spectra.bin` inputs | 54.0 GB | 7.3 / 14.7 / 43.1 GB | 30.3 GB |
| `.raw` direct | 62.3 GB | 11.9 / 20.6 / 52.3 GB | 32.2 GB |
| mzML direct | 64.8 GB | 13.4 / 25.2 / 47.1 GB | 42.2 GB |

* The peak is in PerFileScoring in every arm, including from caches (54 GB), and is mostly reclaimable: the
  managed floor (p10) is 7-13 GB and the median 15-25 GB on a machine with 128 GB, where the collector has no
  reason to run sooner. The peaks are not what the run needs.
* The direct read raises the floor by 4.6-6.1 GB and the median by 6-10 GB, which is one file's spectra held
  resident while it is scored (a SEA-AD file's peaks are about 6 GB) in place of windows streamed from the cache.
* So a 64 GB machine is expected to fit one lane (as the 64 GB hold showed for CHS: 51.2 min direct vs 50.8
  from caches). To be confirmed on a real 64 GB machine, and with `OSPREY_LOG_MEMORY=1` post-GC probes.

### The final build at its defaults, SEA-AD 8 files, one lane, with and without a 64 GB hold (00:04-03:28 on 12/10)

Build `cache-off-candidate3-vendor` (= cc121b7799, the tip of PR #5127), no `--spectra-cache` switch and no reader
variables; HDD; inputs purged before each stage. `perfviz.py <run.log> --files 8` on
`D:/test/osprey-runs/sea-ad/ioarms/seaad-*cand3*`. No arm wrote a `.spectra.bin`.

| Input | Memory | Total | PerFileScoring | PerFileRescoring | Peak private | Scoring managed p10 / p50 / peak |
|---|---|---|---|---|---|---|
| `.raw` (one reader) | 128 GB | 40.0 min | 31:29 | 5:50 | 58.2 GB | 12.6 / 21.6 / 38.8 GB |
| mzML (two readers) | 128 GB | 39.5 min | 31:11 | 5:35 | 64.2 GB | 15.9 / 25.5 / 51.4 GB |
| `.raw` (one reader) | 64 GB held | 40.7 min | 31:18 | 6:08 | 51.7 GB | 13.7 / 22.6 / 41.8 GB |
| mzML (two readers) | 64 GB held | 41.9 min | 32:59 | 5:48 | 51.4 GB | 14.5 / 23.2 / 42.4 GB |
| `.spectra.bin` inputs | 64 GB held | 40.2 min | 32:32 | 4:30 | 50.2 GB | 7.1 / 14.0 / 43.7 GB |

* At the defaults both formats beat the 12/08 cache baseline at 128 GB (42.3 min): `.raw` 40.0, mzML 39.5.
  The format default chose two readers for mzML without being told.
* With 64 GB of the machine locked away, the direct read is within 0.5 min (`.raw`) and 1.7 min (mzML) of the
  cache inputs under the same hold, and within 0.7 and 2.4 min of its own unconstrained run. Peak private
  falls to 51-52 GB in all three held arms: the collector runs sooner when memory is short, as expected from
  the floor and median levels.
* Scoring is as fast or faster from the data files (31:18 and 32:59 against 32:32); the difference is the
  re-score (6:08 and 5:48 against 4:30), where the cache streams windows and the data file is read whole.
* This is an emulation (VirtualLock of 64 GB in another process); a real 64 GB machine is still to run.
* A third `.raw` run at the defaults (04:22-05:02, tag `cand3-logmem`) took 39.8 min, peak private 58.7 GB:
  the three unconstrained and held `.raw` runs span 39.8-40.7 min. It was meant to carry the post-GC `[MEM]`
  probes, but the SEA-AD runner sets `OSPREY_LOG_MEMORY` from its own `-LogMemory` switch and overrode the
  variable (the log's "Environment switches" line shows `OSPREY_LOG_MEMORY=0`). Probes still to collect.
* Probes collected 06:28-07:07 with the runner's `-LogMemory` (PR tip, `.raw`, defaults; 39.0 min; run folder
  `D:/test/osprey-runs/sea-ad/ioarms/seaad-raw-8files-libdecoy-r1.0-default-iorawcand3-logmem2-20261210_062810`).
  Managed heap at each `[MEM]` probe:

  | Probe | n | min | median | max |
  |---|---|---|---|---|
  | `library-resident` | 1 | 4.3 GB | | |
  | `scored file N/8` (end of each file's scoring) | 8 | 15.4 | 28.8 | 32.8 GB |
  | `post-calibration` (next file calibrated) | 8 | 12.8 | 17.8 | 34.8 GB |
  | `first-pass-fdr-live` | 1 | 7.3 GB | | |
  | `perfile-rescore-live` (post-GC) | 8 | 7.9 | 8.5 | 8.9 GB |
  | `perfile-rescore-peak (pre-GC)` | 8 | 9.4 | 15.7 | 17.2 GB |
  | Stage 7 probes | | 2.8 | | 4.0 GB |

  The re-score needs under 9 GB live from a `.raw` (its own file plus the one read ahead). The scoring
  probes read 15-35 GB; whether those two labels force a collection first was not checked in the code, so
  read them as an upper bound on what scoring needs live, not as the floor. Either way one lane is well
  inside 64 GB, which agrees with the held runs.

### CHS 12 files at the defaults, and why the two candidate arms read 54 min (03:28-04:22 on 12/10)

`D:/test/osprey-runs/chs-seer/rawread/chs-12files-libdecoy-r1.0-default-rawcacheoff-candidate3-20261210_032806`:
54.8 min, PerFileScoring 46:10, PerFileRescoring 6:05, peak private 52.8 GB, no `.spectra.bin` written.

* Both candidate arms (54.3 min on 12/09, 54.8 min on 12/10) ran with `--cache-dir` pointing at a new empty
  folder. The library's derived `.blib` therefore did not exist there and the 12.4 GB library `.tsv` was parsed
  and written again: `[TIMING] Library loading + decoys: 325.2s`, against 26.4 s in the arms that had no
  `--cache-dir` and loaded the existing `.blib` beside the library.
* That is 299 s (5.0 min) of library work unrelated to spectra. Without it the arm is 49.8 min with 2,471 s of
  scoring, in line with the one-reader prototype (48.4 min, 2,406 s) and the cache inputs (49.0 min, 2,500 s).
  The "10% above, cause not known" note on the 12/09 candidate arm is this, not machine load.
* The SEA-AD arms have no `--cache-dir`, so they are not affected.

## Direction (2026-12-09 night): default `--spectra-cache off` for every format

Brendan, 12/09: a default that writes `.spectra.bin` is hard to keep when DIA-NN needs no extra file. The branch
now makes `off` the default with a plain `on | off` switch (the `auto` mode is dropped: mzML measured no need for
an exception), and reader threads by format (2 for mzML, 1 otherwise). Known cost: 5-10% against existing caches
with `--parallel-files` 2-3. HPC: a `--task PerFileRescoring` node needs the data file or a cache
(`--spectra-cache on` on the scoring node, or `--task SpectraCache`).

### Test on a 64 GB machine (for DEV6 / UW25, after PR #5127)

What to show: at the defaults (no `--spectra-cache` switch) a one-lane run from `.raw` (or mzML) finishes on a
real 64 GB machine in about the time a run from existing `.spectra.bin` takes, without paging.

1. Check out `Skyline/work/20261207_osprey_raw_read_warm`, build with
   `ai/scripts/Osprey/Build-Osprey.ps1 -Configuration Release -VendorReader -SourceRoot <checkout>`, and copy
   `Osprey\bin\x64\Release\net10.0` to `D:\test\osprey-runs\_bin\<tag>`.
2. Pick 8-12 files the machine has as `.raw` (or mzML) and, for the comparison arm, as `.spectra.bin`.
3. Arm A (the new default): the cohort runner with `-Fresh`, no `-SpectraCache`, inputs = the `.raw` folder.
   Arm B (existing caches): the same with inputs = the `.spectra.bin` folder.
   Optional arm C (the old default's first run): `-SpectraCache on -CacheDir <empty folder>` from `.raw`.
   The runners pass `--timestamp --memstamp`; add `OSPREY_LOG_MEMORY=1` on a repeat of A for post-GC levels.
4. For a cold-read comparison, restart or otherwise make sure the inputs are not in the file cache before each
   arm (here: `Keep-InputsCold.ps1` in `ai/.tmp/sessions/20261129-tdp43-uw8`, an unbuffered open of each input).
5. Read each `run.log` with `ai/scripts/perfviz.py <run.log> --files N`: total time, per-phase managed
   p10 / p50 / peak, peak private bytes, and any reporting gap over 30 s (paging shows as gaps and a slow
   PerFileScoring). Watch Available MBytes and Pages/sec if the run looks slow.
6. Then the same pair with `--parallel-files 2` (`-ParallelFiles 2`), where the lanes hold two files' spectra.

UW8's emulation of this (64 of 128 GB locked) is in the tables above (CHS 12 files) and in the 12/09 night
chain (SEA-AD 8 files).

## A real 64 GB machine: SEA-AD 82 files on BRENDANX-UW25 (started 2026-12-11 night)

BRENDANX-UW25 (i9-14900, 64 GB, D: HDD), PR tip 663501057c built Release with vendor readers
(`D:\test\osprey-runs\_bin\pr5127-663501057c-vendor`), `Run-SeaAd.ps1` at its defaults (no `--spectra-cache`
switch, no reader variables, one lane, 30 threads, library `target+decoy+entrapment-20260817`), standby cache
cleared before each arm. Three arms back to back: `.raw`; mzML with no cache beside it
(`D:\test\osprey-runs\sea-ad\mzml-nocache`, 82 hard links); mzML with its `.spectra.bin` (82 of 82 ACCEPT by
`Test-SpectraCache.ps1`). Runs in `D:\test\osprey-runs\sea-ad\runs\pr5127\`. Night log
`ai/.tmp/night-session-budget-20261211.md`.

* 2-file smoke, raw and mzML, 20:34-21:07 on 12/11: both exit 0 in 16.7 and 16.3 min with identical counts
  (76,786 precursors at 1% experiment-level FDR, 6,095 protein groups), no `.spectra.bin` written, peak private
  46.0 and 48.5 GB in PerFileScoring.
* Seen in passing: the library load from the derived `.blib` took 284 s and 276 s on this machine
  (`[TIMING] Library parse`, 8 threads), against 26 s recorded on UW8 above. Same in every arm; not looked at.
* 82-file chain launched 21:07 on 12/11 (raw, then mzML, then cache). All three arms finished with exit 0 and identical counts.
* **`.raw` arm, 82 files: exit 0 in 7h 58m (21:07 to 05:05), peak private 51.3 GB, no paging, no
  `.spectra.bin` written.** `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5127\seaad-raw-82files-libdecoy-r1.0-defaultuw25-raw-20261211_210737\run.log`:

  | Stage | Time | Managed p10 / p50 / peak | Private peak |
  |---|---|---|---|
  | PerFileScoring | 6h 39m | 13.2 / 20.9 / 41.0 GB | 51.3 GB |
  | FirstPassFDR | 13m | 6.0 / 12.5 / 20.7 GB | 48.9 GB |
  | PerFileRescoring | 55m | 8.0 / 11.1 / 20.8 GB | 23.9 GB |
  | SecondPassFDR | 11m | 3.6 / 4.7 / 10.0 GB | 17.6 GB |

  Memory floor falls across the run (managed -76 MB/file, total -179 MB/file), so nothing accumulates per file.
  Ten reporting gaps of 30-33 s (gradient-boosted trees, isolation-window scoring), none longer. Counts: 102,767
  of 2,990,424 target precursors at 1% experiment-level FDR, 6,753 protein groups, 102,676 library spectra in
  `out.blib`.
* Hourly samples during the `.raw` arm (`ai/.tmp/sessions/20261210-01RYVSWa/Check-Chain.ps1`): Osprey private
  27.6-37.5 GB, available memory 9.4-22.8 GB, pagefile usage flat at 8.8% with zero page output (the page
  input bursts are the read-ahead). Scoring ran 4.7-4.9 min per file; the read-ahead took 146-418 s per file
  and a lane waited 0-14 s on it. All 32 logical processors were at 80-100% inside window scoring, but three of
  six samples fell in the end-of-file step (deduplication, Percolator prefilter) where about half are in use -
  the share of each file spent there is not yet measured.
* PerFileRescoring on `.raw` is limited by the HDD, not the CPU: each read took about 43 s with the lane waiting
  about 20 s of it, and the processors sat at 58-79%.
* **mzML arm (no cache beside the files), 82 files: exit 0 in 7h 31m (05:05 to 12:36 on 12/12), peak private
  54.3 GB, no paging, no `.spectra.bin` written, counts identical to `.raw`** (102,767 precursors, 6,753 protein
  groups, 102,676 library spectra). `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5127\seaad-82files-libdecoy-r1.0-defaultuw25-mzml-20261212_050520\run.log`:

  | Stage | mzML | `.raw` | mzML managed p10 / p50 / peak | mzML private peak | `.raw` private peak |
  |---|---|---|---|---|---|
  | PerFileScoring | 6h 32m | 6h 39m | 14.5 / 22.9 / 46.3 GB | 54.3 GB | 51.3 GB |
  | FirstPassFDR | 13m | 13m | 6.0 / 14.3 / 21.7 GB | 50.0 GB | 48.9 GB |
  | PerFileRescoring | 35m | 55m | 10.0 / 13.8 / 24.7 GB | 27.2 GB | 23.9 GB |
  | SecondPassFDR | 10m | 11m | 3.7 / 5.0 / 12.1 GB | 21.6 GB | 17.6 GB |
  | Total | 7h 31m | 7h 58m | | | |

  mzML spikes run about 3 GB above `.raw` in every stage; the floor falls across the run (total -197 MB/file).
  22 reporting gaps of 30-36 s. Scoring ran 4.7 min per file on both; mzML re-score reads are faster than `.raw`
  on this HDD (about 25 s per file against 43 s), which is the whole of the 27 min difference.
  Plots: `perfviz-raw-82.png` and `perfviz-mzml-82.png` in the two run directories.
* Brendan's reading (12/12 morning): every PerFileScoring iteration completes inside 64 GB with a level band on
  both formats, and that stage is the high-water mark, so neither `.raw` nor mzML is a problem for a 64 GB
  machine.

* **Cache arm (mzML with `.spectra.bin` beside the files, all 82 read with `Streaming spectra from cache`), 82
  files: exit 0 in 7h 59m (13:52 to 21:51 on 12/12), peak private 55.4 GB, no paging, counts identical to the
  other two arms** (102,767 precursors, 6,753 protein groups, 102,676 library spectra).
  `perfviz.py --files 82` on
  `D:\test\osprey-runs\sea-ad\runs\pr5127\seaad-82files-libdecoy-r1.0-defaultuw25-cache-20261212_135212\run.log`
  (plot `perfviz-cache-82.png` beside it):

  | Stage | cache | mzML | `.raw` | cache managed p10 / p50 / peak | cache private peak | mzML | `.raw` |
  |---|---|---|---|---|---|---|---|
  | PerFileScoring | 6h 48m | 6h 32m | 6h 39m | 8.0 / 14.9 / 45.4 GB | 55.4 GB | 54.3 GB | 51.3 GB |
  | FirstPassFDR | 13m | 13m | 13m | 6.0 / 12.1 / 22.5 GB | 50.4 GB | 50.0 GB | 48.9 GB |
  | PerFileRescoring | 49m | 35m | 55m | 5.0 / 6.1 / 13.2 GB | 19.6 GB | 27.2 GB | 23.9 GB |
  | SecondPassFDR | 10m | 10m | 11m | 3.6 / 4.3 / 7.2 GB | 13.8 GB | 21.6 GB | 17.6 GB |
  | Total | 7h 59m | 7h 31m | 7h 58m | | | | |

  The floor falls across the run (total -126 MB/file); 10 reporting gaps of 30-37 s. The cache did not make the
  run faster on this machine: per-file scoring is processor-bound at about 4.9 min per file on all three arms, and
  the cache arm was 16m slower there and 14m slower than mzML in re-scoring, although its re-scoring parquet reads
  took 265 s against 723 s. Why re-scoring from the cache is slower than from mzML on this HDD is not
  investigated. Re-scoring and second-pass memory is lower with the cache (private peak 19.6 and 13.8 GB against
  27.2 and 21.6 GB for mzML).
* **Summary for a 64 GB machine: all three input routes complete SEA-AD 82 files in 7.5 to 8 hours with private
  peaks of 51 to 55 GB, no paging, and the same results.**

### A 32 GB machine, emulated: SEA-AD `.raw` 4 files with 32 GB locked (12/12, 12:36-13:23)

Brendan asked how much of the spikes is held and how much the collector gives back under pressure, ahead of
trying a 32 GB laptop. 32 GB of UW25's 64 locked in another process
(`ai/.tmp/sessions/20261210-01RYVSWa/Hold-Memory.ps1`, VirtualAlloc + VirtualLock), Osprey at its defaults,
memory counters sampled every 15 s (`ai/.tmp/sessions/20261210-01RYVSWa/mem-hold32.csv`). Run:
`D:\test\osprey-runs\sea-ad\runs\pr5127\seaad-raw-4files-libdecoy-r1.0-defaultuw25-hold32-20261212_123643\run.log`
(plot `perfviz-hold32.png` beside it).

* **It completes (exit 0, 46m, the same counts as the unheld 4-file run below: 83,274 precursors, 6,377 protein
  groups) but it pages.** Page output in 92 of 198 samples (78 above 1,000 pages/s, peak 116,717), about 120 GB
  written to the pagefile over the run, pagefile use up to 50%, available memory down to 0.0 GB.
* The collector does give some back: private peak 37.8 GB in the log (41.4 GB in the 15 s samples) and managed
  peak 35.7 GB, against 46-51 GB private and 41 GB managed for the same files with all 64 GB. But Osprey's working
  set never exceeded 23.1 GB, so up to 18 GB of what it had committed was in the pagefile at the peaks.
* The time goes to three stalls of 251 s, 235 s and 166 s, each after the `Gradient-boosted trees` line of a
  file's first-pass prefilter training, with managed memory climbing from about 20 GB to 30-36 GB while nothing
  is logged. That end-of-file training step, not the isolation-window scoring, is what does not fit.
  PerFileScoring took 41m for 4 files against 24m unheld (below).
* Limits of the emulation: the commit limit is still this machine's, so Osprey pages where a machine with a
  small pagefile would fail; and the .NET GC still sees 64 GB of total memory (its load percentage does rise
  with the hold).
* **The same 4 files with nothing held and `OSPREY_LOG_MEMORY=1` post-GC probes (13:23-13:52, exit 0, 29m,
  PerFileScoring 24m):**
  `D:\test\osprey-runs\sea-ad\runs\pr5127\seaad-raw-4files-libdecoy-r1.0-defaultuw25-probes-20261212_132325\run.log`
  (50 `[MEM ...]` lines, plot `perfviz-probes.png`).

  | Probe | Managed heap | Heap after last GC | GC committed | Private |
  |---|---|---|---|---|
  | library resident | 4.3 GB | | | 10.1 GB |
  | scored file 1/4 | 30.6 GB | 24.2 GB | 30.2 GB | 38.1 GB |
  | scored file 2/4 | 17.0 GB | 20.6 GB | 34.7 GB | 40.7 GB |
  | scored file 3/4 | 21.0 GB | 22.5 GB | 39.8 GB | 43.5 GB |
  | scored file 4/4 | 14.6 GB | 21.8 GB | 38.1 GB | 49.8 GB |
  | Stage 5 start, live | 5.3 GB | | | 48.8 GB, 6.0 GB two seconds later |
  | after first-pass FDR | 14.1 GB | 14.5 GB | 17.3 GB | 21.6 GB |
  | rescore peak (4 files) | 11.5-17.8 GB | 12.1-17.4 GB | 14.1-18.0 GB | 17.0-20.1 GB |

  * At file boundaries 17-26 GB is live after a collection (library 4.3 GB, the file's results, the next file's
    read-ahead). Private bytes run 15-35 GB above the managed heap there: the collector keeps freed heap
    committed when nothing presses on it (GC committed 30-40 GB against 21-24 GB in use), and it all goes back
    at once at the Stage 5 handover (48.8 GB private to 6.0 GB in two seconds).
  * So of a 50 GB private spike, roughly 12-15 GB is collector slack that pressure takes back: held and unheld
    have the same managed peak (35.7 and 34.2 GB), while private above managed fell from 15 GB to 2 GB under
    the hold.
  * What is left is the managed peak itself, 34-36 GB, reached inside the end-of-file first-pass prefilter
    training (no probe lands inside it; under the hold it is where the three stalls are). That step has to come
    down by 10 GB or more before a 32 GB machine runs SEA-AD without paging. Not investigated: what that step
    holds beyond the 200,000-row training subsample (4.4 million candidates per file feed it).
* The 82-file cache arm restarted 13:52 on 12/12 and finished 21:51 (above).

## A real 64 GB machine: CHS 12 files on SKYLINE-DEV6 (2026-12-11, 16:31-22:38)

SKYLINE-DEV6 (32 logical processors, 63.7 GB, D: HDD), PR tip 663501057c built Release with vendor readers
(`D:\test\osprey-runs\_bin\pr5127-663501057c`), `Run-Chs.ps1` on plate 0059's first 12 files, 30 threads, library
`target+decoy+entrapment-20260817-single-peptide`, `-NoModelDiagnostics`, `-Fresh`. Before each arm every `.raw`
and `.spectra.bin` was opened unbuffered to drop it from the file cache (Available 55.7-56.9 GB at each start).
No caches existed on this machine, so arm C ran first and wrote them (`D:\test\osprey-runs\chs-seer\cache-5127`,
35 GB for 12 files). Chain script and logs: `ai\.tmp\sessions\20261210-stubdisk\chain-5127-64gb.{ps1,log,counters.tsv}`;
runs `D:\test\osprey-runs\chs-seer\runs\chs-12files-libdecoy-r1.0-default-*5127-*`. All six arms exit 0.

| Arm | Input | Lanes | Wall | PerFileScoring | PerFileRescoring | Peak private | Min Available | Disk written |
|---|---|---|---|---|---|---|---|---|
| C: `--spectra-cache on`, first run | `.raw` | 1 | 68.6 min | 62:58 | 3:48 | 50.3 GB | 7.5 GB | 35.7 GB |
| A: the default | `.raw` | 1 | 65.2 min | 57:19 | 5:54 | 51.9 GB | 6.8 GB | 1.6 GB |
| B: from caches | `.spectra.bin` | 1 | 59.7 min | 54:34 | 3:23 | 50.6 GB | 10.3 GB | 1.6 GB |
| A2: the default | `.raw` | 2 | 55.6 min | 48:50 | 5:08 | 54.7 GB | 4.4 GB | 1.6 GB |
| B2: from caches | `.spectra.bin` | 2 | 52.5 min | 48:15 | 2:44 | 54.3 GB | 5.0 GB | 1.6 GB |
| A with `OSPREY_LOG_MEMORY=1` | `.raw` | 1 | 65.1 min | 56:31 | 6:20 | 53.7 GB | 4.6 GB | 1.6 GB |

* **The default against today's first run (A vs C):** 3.4 min faster (5%) and 34 GB less written.
* **The default against a run from existing caches (A vs B):** 5.5 min slower (9%) with one lane, 3.1 min (6%)
  with two. UW8's emulation had these equal (51.2 vs 50.8 min). The gap here is 2:45 in PerFileScoring and 2:31
  in PerFileRescoring with one lane; with two lanes PerFileScoring is level (48:50 vs 48:15) and the re-score
  holds the whole gap (5:08 vs 2:44).
* **Memory:** every arm fits. Available never fell below 4 GB in any arm (lowest 4.4 GB, A2); peak private
  50-55 GB, all in PerFileScoring. Pages/sec is high in bursts in every arm, the cache arms included (p95
  29,000-45,000), and its median is 3,600-4,400 in the `.raw` arms against 1 in the cache arms; that counter
  includes mapped-file reads, so it does not by itself show paging to the page file. Reporting gaps stayed at
  65 s or less (arm A: 16 gaps of 30 s or more, the longest 64 s after `[PATH] score-file: 1/12`; arm B: 7,
  longest 37 s).
* **Post-GC levels (last arm):** managed heap 13.4-30.8 GB (median 25.1) at `scored file N`, 10.5-17.0 GB at
  `post-calibration`, 24.2 GB at Stage 5 start before the stubs are released then 5.6 GB, 6.3-7.5 GB through the
  re-score, 3.2-3.3 GB in Stage 7. This arm shared the machine with a unit-test run and a Stellar regression
  from about 22:05 to 22:36, so its times are not clean; its memory probes are.
* Brendan, 2026-12-11: "over 5% faster on a first sequential run and better on a 2-file parallel run. I doubt
  many people would choose the disk cost for the small savings on subsequent runs."

## Direction (2026-12-08, superseded by the section above)

1. Read one file at a time per lane by default (the reader-thread default follows the lanes).
2. Keep the re-score's reader one file ahead (`OSPREY_RESCORE_READ_AHEAD`, fourth prototype): -46% of the
   re-score at 85 files.
3. The whole-file warm read is optional on top: it buys the re-score about 17% at 12 files and needs
   FileOptions.None, the SMB lease check from #5100 before any network read, and vendor-layout knowledge that
   Skyline's `RawFilePrefetcher` already has. If kept, share that class rather than grow a second one.
4. Drop: the mapped-view hold (fifth prototype) and the warm read on the first-run path (third prototype).
5. Then the default question: a first run with `--spectra-cache off` is 20% faster than today's first run (48.4 vs
   60.6 min) and writes no cache; a later run from caches is the same speed as from `.raw`. Open: memory at
   SEA-AD file sizes, `--parallel-files`, and a real 64 GB machine.

## Prototype

`SpectraPrefetcher` (the reader `--spectra-cache off` uses): before a file is decoded, it and the file after it
(`OSPREY_READ_WARM`, default 2, 0 = off) are read front to back into the file cache, each once, by one thread in
input order (`FileWarm`, `WarmFiles`); the decode waits for its own file's read. No spectra are held and the spectra budget is
untouched. Applies to single-file vendor formats; mzML and folder formats are skipped. Each read logs
`[TIMING] Read ahead <file>: N GB into the file cache in S s`.

## Tasks

- [x] Fair cache baseline (stage-only purge)
- [x] Prototype arms (warm read 0, 1, 2); outputs identical across arms
- [x] The re-score's structural wait: its reader holds one file ahead (`OSPREY_RESCORE_READ_AHEAD`)
- [x] The first-run path: no warm read; the default writes no cache instead
- [x] Larger run (CHS plate, 85 files)
- [x] `--parallel-files` 2 and 3, HDD and SSD
- [x] mzML against raw and cache inputs (SEA-AD 8 files); reader threads by format
- [x] Default `--spectra-cache off`; gates; `/code-review medium`; PR #5127
- [x] Memory under a 64 GB hold (CHS 12 files); SEA-AD under the hold in the 12/09 night chain
- [x] A real 64 GB machine, recipe above: DEV6 done 2026-12-11 (CHS 12 files, section above); UW25 done 2026-12-12
  (SEA-AD 82 files, `.raw` and mzML arms, section above; its from-cache arm was still running at the merge)
- [ ] Four or more lanes (MACS2); network storage (deferred: not measured before the merge)
- [x] TeamCity Perf/Regression on the PR: build 4303898 on f8fefb0131, 49 PASS / 0 FAIL / 0 SKIP
- [x] `regression-parallel.ps1 -Dataset All` on the PR tip 663501057c (after #5131 merged and master was merged
  in), UW8, 2026-12-11 night: 49 PASS / 0 FAIL / 0 SKIP in 57:10
  (`ai/.tmp/sessions/20261129-tdp43-uw8/regression-all-663501057c.log`; lane logs
  `D:/test/osprey-runs/regression-logs/pr5127-663501057c`)
- [x] Merged master again 2026-12-12 (2936cbb95f): #5109 conflicted in `PerFileScoringTask.cs`; kept master's
  bonus-reuse path with the release of the prefetched file. 668/668 tests, inspection clean
  (`ai/.tmp/sessions/20261129-tdp43-uw8/build-merge4.log`)
- [x] TeamCity Perf/Regression on 2936cbb95f: build 4307494, started 07:57 on 12/12,
  finished SUCCESS; the other PR checks on that commit pass too

## Follow-up list (beyond this branch)

- [ ] **Memory in PerFileScoring by phase: the peak is in the run's own model, not in the spectra**
      (Brendan, 2026-12-12: profile the task, it may hold memory it could release between phases, such as the
      spectra before modeling). First read, from the `--memstamp` columns of the 12/10 probe run (SEA-AD 8 files,
      `.raw`, one lane, 128 GB; `python ai/.tmp/sessions/20261129-tdp43-uw8/phase_mem.py <run.log>` on
      `D:/test/osprey-runs/sea-ad/ioarms/seaad-raw-8files-libdecoy-r1.0-default-iorawcand3-logmem2-20261210_062810/run.log`).
      Managed (no forced collection) / private GB, ranges over the 8 files:

      | Boundary | Managed | Private |
      |---|---|---|
      | Coelution scoring done | 15.9-26.3 | 26.9-33.0 |
      | Dedup done | 15.1-20.7 | 25.4-29.7 |
      | Round 2 of the run's model trained | 18.7-26.4 | 32.9-37.5 |
      | Out-of-fold scoring and safeguard done (16-19 s later) | 23.2-38.8 | 50.3-58.2 |
      | Stub written | 15.4-32.8 | 52.9-61.8 |

      * Private rises 16-22 GB in every file between "round 2 trained" and the safeguard line, and that step sets
        the file's peak (56-62 GB). Scoring itself ends at 27-33 GB.
      * Likely source, from the code and not yet measured: `PerFileFirstPassModel.ChooseFallbackFeature` runs
        all 70 features on the model's threads (30), each allocating a `double[rows]` and the arrays and
        dictionary of `PercolatorQValues.CountPassingConservative` over 4.5 million rows.
      * `PerFileScoringTask.TrainOwnModelFromEntries` copies every entry's features into `OwnModelRows` while
        the entries still hold `Features` and the reference XIC arrays, which are only nulled after the stub is
        written. With the features checkpoint written first they could be dropped before training.
      * The spectra: the scored file's MS2 windows are released as they are scored
        (`SpectraWindowIndex.ReleaseWindowsAsLoaded`); what is resident in the model phase is the next file's
        read-ahead (about 4 GB here), by design.
      * Not post-GC numbers. `[MEM post-calibration]` and `[MEM scored file N]` do not force a collection, so
        there is no live-set figure inside the task yet. Next: forced-GC probes at these boundaries
        (`LogManagedHeapAfterGcIfEnabled`), then the two changes above, on a branch after #5127.

- [ ] **Parallel XML parsing in ProteoWizard's mzML reader** (Brendan, 2026-12-09). One mzML read is bound by the
      XML parse, which is serial: on a 6 GB Astral mzML, 1 decode thread 83.4 s, 8 threads 54.6 s, and 16-32
      within a second of 8 (`OspreyEnvironment.MzmlDecodeThreads` comment); here an idle-CPU read of a 3.8 GB
      mzML took 66 s (58 MB/s on a 145 MB/s disk). A second Osprey reader thread recovers this by parsing a
      second file on another core (re-score 510 -> 337 s), which is a workaround. mzML is well suited to parsing
      in parallel: it is highly repetitive, an indexed mzML carries each spectrum's byte offset, and spectra can
      be parsed scan by scan. Nick may have done the equivalent for loading Skyline's `.sky` XML; look there
      first. Benefits every caller (Skyline, msconvert), and would shrink the gain of a second reader.
      Measurement queued for the end of the 12/09 chain: `Measure-MzmlRead.ps1` reads one SEA-AD mzML alone at
      1, 4, 8 and 16 decode threads and records wall time and average cores busy
      (`D:\test\osprey-runs\sea-ad\ioarms\mzml-read-sweep\sweep.tsv`).
      **Measured 12/09 22:18-22:22** (`sweep.tsv`, one 3.85 GB SEA-AD mzML read alone and cold from the HDD,
      `--task SpectraCache`, read part = start to the cache-write log line):

      | Decode threads | Read wall | Process CPU | Average cores busy |
      |---|---|---|---|
      | 1 | 47.0 s | 26.5 s | 0.56 |
      | 4 | 34.4 s | 27.8 s | 0.81 |
      | 8 | 34.3 s | 28.7 s | 0.84 |
      | 16 | 33.8 s | 28.2 s | 0.83 |

      Past 4 decode threads the read is one thread's work: about 28 s of CPU in 34 s of wall, under one core
      busy on a 32-thread machine, on a disk that needs about 27 s to deliver the bytes. So on this HDD a
      parallel parse could take the read from 34 s toward the disk's 27 s, and on fast storage toward the
      28 s of CPU divided by the cores used. The script's read/write split is approximate (it polls the log
      every 0.5 s), and the 1-thread row's CPU being lower than the others is unexplained.
      **Code survey (12/10, read-only; line numbers at master 15790a4bb6 plus this branch):**
      * Precedent: e7c48f99cc "Load peptides in parallel when reading .sky files (#2837)", Nick, 2024-01-26,
        `pwiz_tools/Skyline/Model/Serialization/DocumentReader.cs`. One `XmlReader` walks the document serially
        and turns each `<peptide>` into an in-memory element (`XNode.ReadFrom`); a `QueueWorker` with
        `ParallelEx.GetThreadCount()` threads parses each element with its own reader; an order number per item
        restores document order. The one shared object made thread-safe was `StringPool`. No timing is recorded
        in the commit.
      * Osprey's mzML path: `SpectrumFileReader.LoadAllSpectra` -> `MsDataFileImpl.GetSpectrum` ->
        `SpectrumList_Mzml.GetSpectrum` (`pwiz/data/msdata/Mzml/SpectrumList_Mzml.cs`). For an indexed mzML the
        index footer gives every spectrum's byte offset. `FillBatch` parses the next 64 spectra one after another
        (`ReadOne`: seek, new fragment `XmlReader`, `MzmlReader.ReadOneSpectrum`), then `DecodeInParallel` runs
        the base64 decode, zlib inflate and numeric conversion on up to `OSPREY_MZML_DECODE_THREADS` threads.
        The XML walk, including copying each base64 text into a string, is the serial part.
      * A parallel parse there: one sequential reader takes the bytes of each `<spectrum>` (offset i to offset
        i+1), which keeps the forward read a spinning disk wants; workers parse their own slice and decode
        inline; results land in the existing index-keyed batch, so order needs nothing new.
      * In the way: `MzmlReader` keeps per-call state in instance fields (`_skipBinaryData`, `PendingDecodes`),
        which must become per-call; a non-indexed mzML has no offsets and would need a serial splitter (as
        #2837 does); `.mzML.gz` cannot use offsets; batch memory (64 raw slices plus decoded arrays).
      * Functions to change: `SpectrumList_Mzml.FillBatch` and `ReadOne`; `MzmlReader.ReadOneSpectrum` and
        `ReadBinaryDataArray`.
      * **Measured 12/10 05:05-05:12: the mzML reader's `FileOptions.RandomAccess` was the limit on a cold read.**
        `SpectrumList_Mzml` (`pwiz/data/msdata/Mzml/SpectrumList_Mzml.cs`) opens the file with
        `FileOptions.RandomAccess`, which turns off the Windows cache manager's read-ahead, and sets `Position`
        before every spectrum. Changing that one flag to `FileOptions.SequentialScan`:

        | Build (3.85 GB SEA-AD mzML, cold, HDD, 8 decode threads) | Read, run 1 | Read, run 2 | Cores busy | Cache SHA-256 |
        |---|---|---|---|---|
        | PR #5127 tip (`RandomAccess`, 64 KB buffer) | 37.0 s | 34.2 s | 0.77-0.87 | DB59A5C1DA9222B2 |
        | `SequentialScan`, 64 KB buffer | 19.3 s | 19.5 s | 1.45 | DB59A5C1DA9222B2 |
        | `SequentialScan`, 1 MB buffer | 19.6 s | 19.3 s | 1.42-1.51 | DB59A5C1DA9222B2 |

        Runs alternated between builds; "read" is process start to the "Writing spectra cache" line of
        `--task SpectraCache`; the `.spectra.bin` each wrote is byte-identical. CPU time is unchanged (28-30 s):
        the parse thread was waiting for the disk, and with read-ahead the disk runs ahead of it. The larger
        buffer adds nothing. Script `ai/.tmp/sessions/20261129-tdp43-uw8/Compare-MzmlReadBuilds.ps1`, results
        `D:/test/osprey-runs/sea-ad/ioarms/mzml-read-builds/builds.tsv`, patch
        `ai/.tmp/sessions/20261129-tdp43-uw8/mzml-sequentialscan-trial.patch`, snapshot
        `D:/test/osprey-runs/_bin/mzml-seqscan64k-trial-vendor`.
      * Not in PR #5127: the file is in the `pwiz` module and is shared with Skyline and msconvert, whose
        access may not be a forward walk. Open questions before a `pwiz:` PR: a random-access caller (seeks
        with `SequentialScan` still work, but read-ahead is wasted); SSD and warm-cache reads (expected neutral);
        whether the hint should follow the access pattern (the forward-walk batch path only).
      * **End to end (SEA-AD 8 mzML, one lane, HDD, defaults otherwise, 05:15-06:28 on 12/10):**

        | mzML arm | Total | PerFileScoring | PerFileRescoring | Peak private |
        |---|---|---|---|---|
        | PR #5127 tip, two readers (its mzML default) | 39.5 min | 31:11 | 5:35 | 64.2 GB |
        | `SequentialScan` trial, two readers | 37.3 min | 30:23 | 4:15 | 64.8 GB |
        | `SequentialScan` trial, **one reader** (`OSPREY_READ_THREADS=1`) | **35.3 min** | 29:27 | 3:08 | 64.1 GB |
        | for reference: `.raw`, PR tip, one reader | 40.0 min | 31:29 | 5:50 | 58.2 GB |
        | for reference: `.spectra.bin` inputs (12/08, 128 GB) | 42.3 min | | | |

        With read-ahead on, mzML is fastest with ONE reader, as `.raw` is: two readers were only a way round a
        reader that waited on the disk. The re-score (3:08) is then faster than from caches (4:30 under the
        hold, the nearest cache figure on this build), and the whole run is 7 min (17%) under the cache run.
        Run folders `D:/test/osprey-runs/sea-ad/ioarms/seaad-8files-*iomzmlseqscan*`.
      * Consequence for PR #5127: its "two readers for mzML" default (`OspreyEnvironment.ReadThreadsFor`) is
        right for the reader as it is on master and becomes wrong (2 min slower than one) once the
        `SequentialScan` change lands. Two ways to sequence it, for Brendan to choose:
        (a) put the one-line reader change in #5127 and drop the per-format default (one reader for everything,
        less code); or (b) merge #5127 as is and follow with a `pwiz:` PR that changes the flag and removes the
        per-format default together. My recommendation is (a) if the reader's owner is content with the flag
        change, since it deletes the special case before it ships.
      * A sturdier form of the same fix, for the `pwiz:` PR: `GetSpectrum` already knows when the caller is
        walking forward (`_nextSequential`), so `FillBatch` could read the batch's whole byte range
        (offset[start] to offset[start+64]) in one read and parse from memory. That does not depend on the
        operating system's read-ahead, leaves random-access callers alone, and is the first half of the
        parallel parse described above. `SpectrumList_Mzxml.cs:95` and `Fasta.cs:117` carry the same flag.
- [x] Reader threads by format in Osprey: 2 for mzML, 1 for vendor and index-driven formats (mz5 and other HDF5
      formats saw no gain or losses from parallel reads on HDD, per Brendan).
- [ ] The direct read's memory at SEA-AD file sizes (+8 to +11 GB in PerFileScoring).

## Progress Log

### 2026-12-07 - Planned, sidecar arms measured, prototype written

Table and findings above. `Run-Chs.ps1` gained `-SpectraCache`, `-ReadAhead`, `-ReadThreads`, `-CacheDir` and
`-LibraryBuild` (pwiz-ai 322fc190); the runner's default library set is refused by current Osprey (35 merged decoy
rows listed as targets in its pairing manifest), so CHS runs on master need `-LibraryBuild 20260817`.

### 2026-12-09 night - Default off, review, PR

Night log: `ai/.tmp/night-session-budget-20261209.md`.

* Branch changed from `auto` to a plain `on | off` switch with `off` the default, reader threads by format
  (62785a7ba6), then seven fixes from `/code-review medium` (cc121b7799): the re-score reads the data file
  whenever no usable cache exists and the file is there; the read-ahead reader takes only inputs whose source is
  present and releases a file retrained from its features; `--task-files` and the export / mass-error validity
  keys follow the data file when there is no cache; the mzML reader default applies only when every input is
  mzML; the window-reads log line records the re-score read-ahead.
* Two behaviours the default would otherwise have changed, found by the tests: rescoring a multiplexed run under
  `--demux auto` with no cache read it as acquired (now the missing-demultiplexed-cache error), and
  `--model-diagnostics` reported a run with no cache as not measurable (now measured from the data file).
* Review findings not taken: under `--demux auto` a non-multiplexed run with no cache is re-read inside each
  re-score lane without the read-ahead reader or its budget (demux is not the default); the missing-cache
  error text still says the cache is what PerFileScoring writes (its remedy already names `--task SpectraCache`).
* Gates: 668/668 tests and inspection clean on both commits; `regression-parallel.ps1 -Dataset All` 49/49 on
  62785a7ba6 (`ai/.tmp/sessions/20261129-tdp43-uw8/regression-all-off.log`); `regression.ps1 -Dataset Stellar`
  PASSED on cc121b7799 (`regression-stellar-off2.log`).
* Snapshot of cc121b7799 with vendor readers: `D:\test\osprey-runs\_bin\cache-off-candidate3-vendor`.
* Timing chain on that snapshot with no `--spectra-cache` switch, started 00:04 12/10
  (`arms-night-20261209.txt`): SEA-AD 8 files raw and mzML at 128 GB and under a 64 GB hold, the cache baseline
  under the same hold, CHS 12 files, and SEA-AD raw with `OSPREY_LOG_MEMORY=1`.

### 2026-12-12 - Merged

PR #5127 merged as commit 4293c73038. The `--spectra-cache` default is now `off`: a search writes no
`.spectra.bin` unless asked, scoring and the re-score read each data file through the read-ahead reader (one
file at a time, the re-score one file ahead), and the re-score reads the data file whenever the run has no
usable cache. Gates at the merge: 17 of 17 PR checks green, TeamCity Perf/Regression build 4307494 on the tip
2936cbb95f, and both real 64 GB machines (DEV6, CHS 12 files; UW25, SEA-AD 82 files as `.raw` and as mzML)
completed inside memory with no paging. Deferred: four or more lanes, network storage, and the items in the
follow-up list. Memory in PerFileScoring by phase, including the end-of-file training step that pages under
a 32 GB hold, continues in `TODO-20261212_osprey_scoring_phase_memory.md` on branch
`Skyline/work/20261212_osprey_scoring_phase_memory`.

## Stacked on PR #5131 (2026-12-10)

PR #5127's branch merged `Skyline/work/20261210_mzml_parallel_parse` (PR #5131, the mzML parse-ahead reader) and
its base was set to that branch; GitHub moves the base back to master when #5131 merges. Then:

* Removed `OspreyEnvironment.ReadThreadsFor`: `OSPREY_READ_THREADS` defaults to 1 for every format
  (`READ_THREADS_DEFAULT`, `ReadThreadsInEffect`). Updated the `OSPREY_MZML_DECODE_THREADS` comments.
* 8 SEA-AD Astral files as mzML, one lane, HDD, defaults, one reader: **35.1 min**, against 39.5-40.3 min for the
  old reader with two readers and 42.3 min from existing caches. Same counts per run, 86,579 precursors and 6,547
  protein groups. Run: `D:/test/osprey-runs/sea-ad/ioarms/seaad-8files-libdecoy-r1.0-default-iomzmlstack1-20261210_122237/run.log`.
* Osprey build, 668 of 668 tests, inspection clean on the stacked branch.
* `regression-parallel.ps1 -Dataset All` on the stacked branch: 49 PASS / 0 FAIL / 0 SKIP in 51:40
  (`D:/test/osprey-runs/regression-parallel-stack1.log`).
* TeamCity Perf/Regression, build 4303898 on `pull/5127` at f8fefb0131: success, 49 PASS / 0 FAIL / 0 SKIP in
  1:19:48 regression wall, perf leg passed. https://teamcity.labkey.org/build/4303898
* Merged master (with the `System.Text.Json` 10.0.16 update, #5129) through the #5131 branch (9e4d8054d4);
  `MsData.Tests` 125 pass. PR checks 10 of 10 green. The TeamCity build above predates this merge, which
  brought in no Osprey pipeline changes.
* 2026-12-11: #5131 gained an automatic thread default in review (`min(8, ProcessorCount / 2)`); merged that in
  and corrected two Osprey comments that said the library defaults to one thread (82e9532ba9). Osprey still
  passes its own count.
* 2026-12-11: #5131 merged to master as 3d92609b62. Set this PR's base to master, merged `origin/master`
  (663501057c), Osprey 668 of 668 with inspection. The PR diff against master is Osprey only. Its TODO is
  `todos/completed/2026/12/TODO-20261210_mzml_parallel_parse.md`.
* Ask before any further TeamCity Perf/Regression run; the last one (4303898) was on f8fefb0131.

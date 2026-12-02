# One raw file prefetch thread per drive for parallel imports

## Branch Information
- **Branch**: `Skyline/work/20261202_shared_raw_prefetch_queue`
- **Checkout**: `C:\Dev\cmdline`
- **Base**: `master` (`1ec8b0475b`, the #5092 merge)
- **Created**: 2026-12-02
- **Status**: In Progress
- **Module**: `skyline`
- **PR**: (none yet)
- **Related**: follows TODO-20261129_raw_file_prefetch_only.md (completed/2026/11), deferred item
  "One shared prefetch queue per drive for parallel imports".

## Objective

#5092 gives each imported file its own prefetch thread. With several files imported in parallel from one
hard drive, those threads alternate 1 MB reads between files and the drive seeks between them again.
Measured on thermo-mikeb (39 files, 8.1 GB, D:): in-process prefetch 67 s even with a window larger than
any file (`D:\bench\nonim-ab\prefetch-tests\results.csv`, arms w64/w256/whole all ~67 s), while one
external thread reading the files in import order, 8 MB at a time, alongside the import gave 48 s
(`D:\bench\nonim-ab\seek-tests\results.csv`, prefetch-along). Master: ~145 s.

## Design (`Model/Results/RawFilePrefetcher.cs`)

- `RawFilePrefetcher` keeps its public surface (Create / ReadingSpectrum / BytesRead / Dispose), so
  `SpectraChromDataProvider` is unchanged.
- A static `DriveQueue` per `Path.GetPathRoot` (drive letter or `\\server\share`) owns at most one thread,
  started by the first prefetch and exiting when the last is removed.
- The thread serves sources in the order they started (the order imports finish in), staying with the
  current source until its window is full, then moving to the first source whose window has at least
  `REFILL_BYTES` (64 MB, a quarter of the window) of room, or whose remaining file is inside its window.
  So the drive moves between files in long runs instead of 1 MB alternation.
- Files are opened on the queue's thread, as before (after the reader has opened the data). Dispose
  stops the source and waits up to 1 s for the thread to close its files (same contract as before).
- Within one source (Waters functions, Agilent profile + peak), files still advance together a chunk
  at a time, as before.

## Results (hard drive D:, cold cache, SkylineCmd, seconds; reports identical in every run)

`master` = master_clean Release at 1ec8b0475b (one prefetch thread per file, #5092). Scripts and logs in
`ai/.tmp/sessions/20261202-a3da7ba3/` (`Run-SharedQueueAB.ps1`, `Launch-*.ps1`).

First version (`eff910fe5d`), `D:\bench\nonim-ab\shared-queue-D\results.csv`:

| Data set | master | branch |
|---|---|---|
| thermo-mikeb (39 files) | 89.4 / 86.0 / 71.1 | 65.6 / 67.7 / 64.7 |
| thermo-labelfree (6 files) | 169.0 / 139.5 / 139.6 | 133.2 / 141.6 / 137.0 |
| waters-mse (1 source) | 56.3 / 56.4 / 56.2 | **66.0 / 66.9 / 66.3** |
| sciex-stoyan | 85.4 / 83.0 / 80.0 | 83.5 / 82.5 / 76.0 |

Waters regression, root cause: `Run` set `current = ChooseSource(current)`, so a wait nulled it and the
single source then needed REFILL_BYTES (64 MB) of room before being read again. Its lead over the
estimate dropped to 192 MB, and the reader runs up to 145 MB ahead of the estimate on Waters functions,
so it caught the prefetch. A first guess (pulse storm from per-spectrum signals while waiting) was
wrong: the wake-index change alone left Waters at 65.6 / 65.5 / 65.6
(`D:\bench\nonim-ab\shared-queue-D-wakefix\results.csv`); kept, since it is still cheaper.

Fixed (`3c50a8a806`: the last source read stays current across waits and is refilled from 1 byte),
`D:\bench\nonim-ab\shared-queue-D-keepcurrent\results.csv`:

| Data set | master | branch |
|---|---|---|
| thermo-mikeb | 72.6 / 71.9 / 72.7 | 66.1 / 66.8 / 65.4 (-9%) |
| waters-mse | 55.8 / 56.3 / 56.6 | 56.0 / 56.6 / 56.1 (even) |
| thermo-labelfree | 156.1 / 129.2 / 129.0 | 125.3 / 132.3 / 121.9 (even to -4%) |
| sciex-stoyan | 73.8 / 78.6 / 74.6 | 72.6 / 72.9 / 72.6 (-3%) |

(labelfree and sciex: `D:\bench\nonim-ab\shared-queue-D-final-rest\results.csv`)

Master's mikeb time varies run to run (71-89 s across the rounds); the branch held 65-68 s in all.
Still short of the 48 s of a single external stream that also reads files not yet opened.

## Tasks

- [x] DriveQueue in RawFilePrefetcher
- [x] TestRawFilePrefetchFiles: two prefetches on one drive; the second reads nothing until the
      first's window is full; no handle left open after Dispose
- [x] Build, TestRawFilePrefetchFiles (committed `eff910fe5d`, not pushed)
- [x] Measure on D: (see Results); Waters regression found and fixed (`3c50a8a806`), test extended
      (red on `eff910fe5d`: stuck at 268435456 bytes; green with the fix)
- [x] Re-run labelfree and sciex on D: with the fixed code: no case slower than master
- [ ] Network share and NVMe (the NVMe data copy `C:\ABRunsNvme\nonim-data` is gone)
- [ ] CodeInspection + tcinspect
- [ ] /code-review medium
- [ ] PR

## Open questions

- Does one thread per share cost anything on a network share or NVMe, where parallel streams were not
  the problem? Measure.
- Prefetching files not yet opened (queued imports) is what the external stream also did; not done
  here, since it would need the import list and would read files before their reader opens them.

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

## Tasks

- [x] DriveQueue in RawFilePrefetcher
- [x] TestRawFilePrefetchFiles: two prefetches on one drive; the second reads nothing until the
      first's window is full; no handle left open after Dispose
- [x] Build, TestRawFilePrefetchFiles (committed `eff910fe5d`, not pushed)
- [ ] Measure thermo-mikeb on D: (master vs branch), also labelfree, sciex, waters; network share.
      D: run launched 2026-12-02 10:33: `ai/.tmp/sessions/20261202-a3da7ba3/Launch-SharedQueueAB.ps1`,
      log `shared-queue-ab.log` there, results `D:\bench\nonim-ab\shared-queue-D\results.csv`
      (arm `off` = master_clean Release at 1ec8b0475b, `shared` = this branch). The NVMe data copy
      (`C:\ABRunsNvme\nonim-data`) is gone; NVMe and network not run yet.
- [ ] CodeInspection + tcinspect
- [ ] /code-review medium
- [ ] PR

## Open questions

- Does one thread per share cost anything on a network share or NVMe, where parallel streams were not
  the problem? Measure.
- Prefetching files not yet opened (queued imports) is what the external stream also did; not done
  here, since it would need the import list and would read files before their reader opens them.

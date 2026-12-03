# Skip the raw file prefetch on network shares whose page cache is not shared between handles

## Branch Information
- **Branch**: `Skyline/work/20261202_prefetch_lease_check`
- **Checkout**: `E:\Users\nicksh\git_e\sky_prefetch`
- **Base**: `master` (`0e59f73bdf`, includes #5092)
- **Created**: 2026-12-02
- **Status**: PR open
- **Module**: `skyline`
- **PR**: #5100
- **Related**: PR #5092 (RawFilePrefetcher), TODO-20261129_raw_file_prefetch_only.md

## Problem

On `\\gs-ddn2\maccoss-vol6` (U:), the #5092 prefetch made MikeB imports slower: .raw 33% (2.08x the file
bytes received), .mzML about 2.3x (3.09x the bytes). Removing `FileOptions.SequentialScan` changed nothing
there, because without a lease the cache was lost whatever the flag. The flag matters on a server that
does share the cache (see "SequentialScan" below).

Cause, measured with plain FileStreams: two handles on one file with identical access and sharing share the
client cache; with different sharing (Read vs ReadWrite|Delete), cached pages are dropped and every read on
every handle goes to the server. `GetFileInformationByHandleEx(FileRemoteProtocolInfo)`: gs-ddn2 is SMB
3.1.1 without SMB2_GLOBAL_CAP_LEASING and its share is SCALEOUT (clustered); BSPRATT-UW3 offers leasing.
Without a lease, the client caches only under an oplock, which a second open with different sharing breaks.

## Change

- `Kernel32.SharesPageCache(string folderPath)`: true for a local folder, and for a network folder only over
  SMB 2+ to a server that offers leasing. It opens the folder with `CreateFile` (FILE_READ_ATTRIBUTES,
  FILE_FLAG_BACKUP_SEMANTICS), which breaks no oplock on the files in it. The protocol details and the
  `CreateFile` and `GetFileInformationByHandleEx` imports are private to Kernel32 (CodeInspection allows
  P/Invoke only under SystemUtil\PInvoke; Kernel32 count 10 -> 12).
- `RawFilePrefetcher.Run` checks the folder holding the data once, before opening any file, and stops when
  it is false (`3fd0398226`). The first version (`ad7088ce61`) checked each data file after opening it,
  which could itself break the reader's oplock; my review and Copilot's on #5100 both raised it.
- `FileOptions.SequentialScan` is kept. Removing it was tried and passed the tests, but left out by decision
  (2026-12-02); a "Consider:" comment at the `FileStream` in `PrefetchFile.TryOpen` (`6ae2a213f3`) and the
  PR description mention it as a possible change (see below).
- Brian's review on #5100 (`304493aa73`):
  - The check runs only on Windows (`RuntimeInformation.IsOSPlatform(OSPlatform.Windows)`), since other
    operating systems always share the page cache. Without it, once #5078 moves Model into SkylineCore, the
    P/Invoke would throw `DllNotFoundException` on Linux and `Run()`'s catch would silently turn the prefetch
    off. #5078 also marks `Kernel32` `[SupportedOSPlatform("windows")]` and makes CA1416 an error in
    SkylineCore, so the unguarded call would fail that build after it merges master; the analyzer accepts
    this guard. #5078 leaves the Kernel32 count in CodeInspectionTest at 10, so no conflict is expected there.
  - `TestLocalFolderSharesPageCache` (DataSourceUtilTest) asserts `SharesPageCache(Path.GetTempPath())`, so
    a local folder never turns the prefetch off. It uses the temp folder, not the test results folder,
    because a checkout on a share without leasing would rightly return false there. Test.dll only, Windows.

## SequentialScan (nicksh9, `Z:` = `\\192.168.8.1\disk1_part1`)

`Z:` is a USB disk on a GL.iNet GL-MT6000 router: SMB 3.1.1, encrypted, server capabilities 0x4F
(DFS, LEASING, LARGE_MTU, MULTI_CHANNEL, ENCRYPTION), so the lease check keeps the prefetch on. Bytes from the
per-share `SMB Client Shares` counters (readable without admin); every file read cold through a server-side
alias (`Z:\test1`..`test8` all point at `Z:\test`; the client caches per path, verified).

- Different sharing on the two handles (reader `Read` or `ReadWrite`, prefetch `ReadWrite|Delete`): the reader
  got every page from the cache, 6 of 6 files, also after the prefetch handle closed. This server keeps the
  cache across differently-opened handles, unlike gs-ddn2.
- Identical sharing, prefetch handle with vs without `SequentialScan`, 6 files each, alternating:

| Memory available | With SequentialScan: reader re-read | Without |
|---|---|---|
| 1.7 GB of 64 (Visual Studio and MSBuild open) | 196, 219, 163, 70, 66, 84 MB of 212-231 MB (61%) | 0.0 MB, 6 of 6 |
| 24 GB free + 4.4 GB standby | 0.0 MB, 6 of 6 | 0.0 MB, 6 of 6 |

  Under memory pressure, pages read through a `SequentialScan` handle were lost within the 1-2 s before the
  reader read them, and the prefetch's own read over-read up to 5%. In an import the reader trails the
  prefetch by up to 256 MB, much longer. Earlier, noisier runs also showed a `SequentialScan` read evicting
  pages that were already cached. Nothing here is specific to SMB: on a local drive the loss costs a seek
  instead of a transfer. The #5092 timings were all taken with the flag on, likely with ample free memory.
- Results and scripts: `I:\git_i\ai\.tmp\sessions\20261202-a94f3e8e\` on nicksh9
  (`smbcache-seqscan-lowmem.txt`, `smbcache-seqscan-freemem.txt`, `smbcache-sharemismatch.txt`,
  `Test-SmbCache.ps1`; `Get-SmbFileProtocol.ps1` reports dialect and server capabilities without admin).

## Results (MikeB, 40 .raw, 8.5 GB, SkylineCmd, every run through a path not read before on this machine)

| Server | Build | Seconds | Received / file bytes |
|---|---|---|---|
| BSPRATT-UW3 | master | 490.9 (first read of the files from the server's disk) | 1.01 |
| BSPRATT-UW3 | lease check | 166.6 | 1.04 |
| BSPRATT-UW3 | lease check | 152.5 | 1.04 |
| BSPRATT-UW3 | master | 179.1 | 1.01 |
| gs-ddn2 | lease check | 258.6 | 1.04 (was 2.08 with the #5092 prefetch) |
| gs-ddn2 | master | 232.1 | 1.01 |
| gs-ddn2 | folder check (`3fd0398226`), test4 | 204.8 | 1.04 |
| gs-ddn2 | master, test5 | 220.9 | 1.01 |

The folder check never opens a data file for the prefetch on gs-ddn2, yet bytes stayed at 1.04x, so the
extra ~370 MB is not from the prefetch. Unexplained; likely the older `sky_master` baseline build
(`41da3b3dee`) or other traffic counted by the adapter totals. One run per build.

Results: `E:\Users\nicksh\test\prefetch\bench\` (`mzml`, `net`, `noss`, `lease`, each with `results.csv`
and per-run logs; also `folder`). Scripts: `ai/.tmp/sessions/20261202-d23bf70a/` (`bench-*.ps1`, `two-handles.ps1`,
`open-variants.ps1`). Fresh, uncached paths for U: are the `U:\test1`..`test5` symlinks, combined with
`\\128.208.8.65\...` and `\\gs-ddn2.gs.washington.edu\...` server names.

## Tasks

- [x] Kernel32.SharesPageCache and the prefetcher check
- [x] Release build; CodeInspection and TestRawFilePrefetchFiles pass
- [x] Benchmark on gs-ddn2 and BSPRATT-UW3
- [x] Check the folder instead of each data file (`3fd0398226`); build, both tests and gs-ddn2 benchmark
- [x] Commit and push (`ad7088ce61`)
- [x] In the PR description, mention removing `FileOptions.SequentialScan` as a possible change, with the
      memory-pressure result above (not changed in this branch, by decision)
- [x] Open the PR (#5100)
- [x] Brian's review: Windows-only check and TestLocalFolderSharesPageCache (`304493aa73`); build,
      CodeInspection and both prefetch tests pass; pushed and both threads answered (left for Brian to resolve)

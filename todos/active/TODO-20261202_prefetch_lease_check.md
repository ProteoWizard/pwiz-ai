# Skip the raw file prefetch on network shares whose page cache is not shared between handles

## Branch Information
- **Branch**: `Skyline/work/20261202_prefetch_lease_check`
- **Checkout**: `E:\Users\nicksh\git_e\sky_prefetch`
- **Base**: `master` (`0e59f73bdf`, includes #5092)
- **Created**: 2026-12-02
- **Status**: In Progress - branch pushed (`ad7088ce61`), PR not yet opened
- **Module**: `skyline`
- **Related**: PR #5092 (RawFilePrefetcher), TODO-20261129_raw_file_prefetch_only.md

## Problem

On `\\gs-ddn2\maccoss-vol6` (U:), the #5092 prefetch made MikeB imports slower: .raw 33% (2.08x the file
bytes received), .mzML about 2.3x (3.09x the bytes). Removing `FileOptions.SequentialScan` changed nothing.

Cause, measured with plain FileStreams: two handles on one file with identical access and sharing share the
client cache; with different sharing (Read vs ReadWrite|Delete), cached pages are dropped and every read on
every handle goes to the server. `GetFileInformationByHandleEx(FileRemoteProtocolInfo)`: gs-ddn2 is SMB
3.1.1 without SMB2_GLOBAL_CAP_LEASING and its share is SCALEOUT (clustered); BSPRATT-UW3 offers leasing.
Without a lease, the client caches only under an oplock, which a second open with different sharing breaks.

## Change

- `Kernel32.SharesPageCache(FileStream)`: true for a local file, and for a network file only over SMB 2+
  to a server that offers leasing. The protocol details and the `GetFileInformationByHandleEx` import are
  private to Kernel32 (CodeInspection allows P/Invoke only under SystemUtil\PInvoke; Kernel32 count 10 -> 11).
- `RawFilePrefetcher.PrefetchFile.TryOpen` returns null (no prefetch of that file) when it is false.

## Results (MikeB, 40 .raw, 8.5 GB, SkylineCmd, every run through a path not read before on this machine)

| Server | Build | Seconds | Received / file bytes |
|---|---|---|---|
| BSPRATT-UW3 | master | 490.9 (first read of the files from the server's disk) | 1.01 |
| BSPRATT-UW3 | lease check | 166.6 | 1.04 |
| BSPRATT-UW3 | lease check | 152.5 | 1.04 |
| BSPRATT-UW3 | master | 179.1 | 1.01 |
| gs-ddn2 | lease check | 258.6 | 1.04 (was 2.08 with the #5092 prefetch) |
| gs-ddn2 | master | 232.1 | 1.01 |

Results: `E:\Users\nicksh\test\prefetch\bench\` (`mzml`, `net`, `noss`, `lease`, each with `results.csv`
and per-run logs). Scripts: `ai/.tmp/sessions/20261202-d23bf70a/` (`bench-*.ps1`, `two-handles.ps1`,
`open-variants.ps1`). Fresh, uncached paths for U: are the `U:\test1`..`test5` symlinks, combined with
`\\128.208.8.65\...` and `\\gs-ddn2.gs.washington.edu\...` server names.

## Tasks

- [x] Kernel32.SharesPageCache and the prefetcher check
- [x] Release build; CodeInspection and TestRawFilePrefetchFiles pass
- [x] Benchmark on gs-ddn2 and BSPRATT-UW3
- [ ] Decide on the remaining ~1.04x on gs-ddn2: the check opens the data file with different sharing, which
      likely drops the reader's cached pages there (unverified). A check on a directory handle would avoid it
      (one more Kernel32 import).
- [x] Commit and push (`ad7088ce61`)
- [ ] Open the PR

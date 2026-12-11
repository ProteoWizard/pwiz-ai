# TODO-20261210_mzml_parallel_parse.md

## Branch Information
- **Branch**: `Skyline/work/20261210_mzml_parallel_parse` (from master fe25b091e2; merged, squash 3d92609b62)
- **Module**: `pwiz`
- **PR**: [#5131](https://github.com/ProteoWizard/pwiz/pull/5131) (merged 2026-12-11)
- **Status**: Completed
- **Created**: 2026-12-10
- **Follows from**: [TODO-20261207_osprey_raw_read_warm.md](../../../active/TODO-20261207_osprey_raw_read_warm.md) (PR #5127), whose
  follow-up list and "mzML read-ahead" measurements are the reason for this branch.

## Objective

Make the C# mzML reader (`pwiz/data/msdata/Mzml/SpectrumList_Mzml.cs`) read a forward walk as fast as the
hardware allows, for every host: one forward read per run of spectra, fewer copies of each peak array, and the
XML parse as well as the decode on several threads when a host asks for them. Sequence agreed with Brendan on
2026-12-10: this PR first, reviewed by Matt; then PR #5127 on top of it with its "two readers for mzML" special
case removed. mzXML is left alone (a legacy format).

## What master does

* The list opens the file with `FileOptions.RandomAccess` (no operating-system read-ahead) and seeks to each
  spectrum. On a cold file the parse waits for the disk: 34-43 s for a 3.85 GB Astral mzML at under one core busy.
* Each peak array is copied about six times on its way in: XML text to a `string` (through the reader's value
  builder), base64 to a `byte[]`, zlib through a growing `MemoryStream` and its `ToArray`, then the `double[]`.
  Reading the 3.85 GB file allocates **38 GB** (about 218 KB per spectrum for 35 KB of peaks).
* With `ReaderConfig.MzmlDecodeThreads` above 1 (only Osprey sets it, to 8) it parses 64 spectra one after another
  with the base64 payloads set aside, then decodes those on a thread pool. The XML walk stays serial.

## The change (three parts, each measured on its own)

1. **Window.** When a caller is walking forward and wants peaks, the list reads the bytes of a run of consecutive
   spectra in one read, through a second handle opened with `FileOptions.SequentialScan`, and parses from memory.
   The index gives each spectrum's start; a slice ends where the next starts, and the last at the end of the
   spectrum list (the adapter now passes that offset). At one thread the
   window is 64 spectra and each is parsed from it as it is asked for; only encoded bytes are held.
2. **Fewer copies.** The base64 text is read into a pooled `char[]` (`MzmlXml.ReadElementChars`, standing in for
   `ReadElementContentAsString`), decoded into a pooled `byte[]`, inflated into a pooled `byte[]`, and the only
   array allocated is the `double[]` returned; little-endian 64-bit data is one block copy. The same base64
   decoder as before (`Convert.TryFromBase64Chars`), so the same inputs are accepted and refused. Numpress and
   zstd arrays keep the old path. Allocation for the file: 38 GB -> 10.5 GB.
3. **Workers that parse ahead** (`SpectrumList_Mzml.ParseAhead`), when `MzmlDecodeThreads` is above 1. Each worker
   in turn takes a read lock, reads the next window of 16 spectra into its own buffer, releases the lock and
   parses, while the next worker reads the window after; the caller takes windows in order. Reads are therefore
   serial and in file order, and the parsing runs on every worker.
   * Bounded: workers stay within `2 x threads x 16` spectra and 32 MB of encoded bytes of the caller.
   * They start on the third forward read in a row; follow a caller that passes over up to four spectra (MS2
     only) or reads metadata before peaks; sit out up to three reads elsewhere (a filter looking back at an MS1
     scan); stop when the caller leaves the walk, on Dispose, at the end of the spectra, and after 5 s in which
     nothing is taken from them (so an undisposed list does not keep threads). A resumed walk starts them again.
   * A spectrum that cannot be windowed (larger than 64 MB, say) is read on the original path and the workers
     start again after it; three failed starts in a row and windows are given up for the list.
   * Nothing escapes a worker thread. A spectrum a worker cannot parse is left out and read by the caller on the
     original path, which is where its exception is thrown.
   * `MzmlReader.ReadOneSpectrum` is safe to call concurrently: "skip the binary data" travels as an argument
     instead of the instance field `_skipBinaryData`; the deferred-decode collector (`PendingDecodes`) is gone.

Unchanged paths: backward, permuted, strided and metadata-only reads, and mzMLb (arrays in HDF5), take the
original seek-and-parse path. A slice is trusted only as far as it parses: one that fails is re-read on the
original path, and if that succeeds (index and slices disagree) windows are not used again for that list.

### Why workers rather than `Parallel.For` per window

The first version of part 3 parsed each 64-spectrum window with `Parallel.For`. Measured reader-only it reached
7.9 s at 8 threads against 18.4 s at one: 2.3x. The causes, in the order found:
* not size imbalance (slices are uniform: top 1% hold 2.2% of bytes) and not lock contention (11 contentions);
* larger windows were slower (256 spectra: 13.5 s; 16 or 32: 6.6 s), which pointed at the garbage collector;
* `GC.GetTotalAllocatedBytes`: 35.6 GB for the file, and 2.9 s of GC pause in an 8 s run at 8 threads. Part 2
  came from this. With it, `Parallel.For` reached 5.8 s and the workers 4.2 s.
Instrumented runs: `D:/test/osprey-runs/sea-ad/ioarms/mzml-reader-only/instrumented.tsv`, `decode1.tsv`,
`decode1-ahead.tsv`.

## Measurements (2026-12-10, UW8 i9-14900K, 3.85 GB SEA-AD Astral mzML, 163,594 spectra)

**Reader only** (`ai/.tmp/sessions/20261129-tdp43-uw8/Measure-MzmlReaderOnly.ps1`: loads `Pwiz.Data.MsData.dll`
from a build directory, walks every spectrum with peaks, sums lengths and m/z as a checksum). File in the
operating system's cache. Every run: 362,845,901 points, checksum 298013132.0854492. Results
`D:/test/osprey-runs/sea-ad/ioarms/mzml-reader-only/final-warm.tsv`.

| Threads | 1 | 2 | 4 | 8 | 16 |
|---|---|---|---|---|---|
| master | 16.8-17.9 s | 15.4 s | 14.2 s | 12.8-13.4 s | 13.0 s |
| this branch (final, `final2-warm.tsv`) | 14.8-15.4 s | 8.4 s | 5.5 s | 4.0-4.4 s | 4.8 s |

* One thread: about 15% faster; allocation 38.0 -> 10.5 GB.
* Eight threads: 3.1x faster than master, 6.4 cores busy against 1.8. With server GC (which Osprey uses) 3.6 s.

Other files and storage, reader only, same checksums on both builds:

| | master 1 / 8 threads | this branch 1 / 8 threads |
|---|---|---|
| Same file, cold from NVMe SSD (`ssd-cold.tsv`) | 20.7 / 16.3 s | 15.4 / 3.9 s |
| Stellar mzML, 1.4 GB, 98,280 spectra (`stellar.tsv`; taken beside a conversion, approximate) | 8.0 / 5.9 s | 6.5 / 2.0 s |
| Same run written by the C# msconvert, zlib, 4.09 GB (`profile.tsv`) | 17.9 / 13.3 s | 15.4 / 4.2 s |

No profile-mode file was available (the Astral raw stores centroids); multi-megabyte spectra are covered by a
synthetic test instead.

**Through Osprey** (`--task SpectraCache`; "read" is process start to the "Writing spectra cache" line; every run
wrote a byte-identical `.spectra.bin`, SHA-256 `DB59A5C1DA9222B2...`). Script `Compare-MzmlReadBuilds.ps1` in the
same folder; results under `D:/test/osprey-runs/sea-ad/ioarms/mzml-read-ahead1-*`; build
`D:/test/osprey-runs/_bin/mzml-ahead1-vendor`.

| | master | windows + `Parallel.For` (first version) | this branch |
|---|---|---|---|
| In memory, 8 threads | 14.0-16.3 s | 9.4-12.3 s | 4.6-4.8 s (final build 4.6 s) |
| In memory, 1 thread | 21.4-21.5 s | | 18.3-19.4 s |
| Cold, hard drive, 8 threads | 33.9-34.2 s | 17.8-18.0 s | 17.5-17.7 s |
| Cold, hard drive, 1 thread | 43.1 s | 22.4 s | 18.8 s |

At 17.7 s the file is arriving at 217 MB/s, which is the drive: the cold read is disk-bound.

## Tests

* `pwiz/data/msdata/test/Mzml/MzmlWindowReadTests.cs`, against the eager whole-document parse as an independent
  reference, at 1 and 8 threads: a forward walk of 150 spectra is identical and loads the expected number of
  windows; metadata-only and backward walks stay off the windows; index offsets that cut slices short still give
  correct spectra and windows are abandoned; a corrupt payload throws `FormatException` from that spectrum only.
  For the workers: an MS2-only walk with metadata reads in between, a repeated read (fresh object), going back
  (workers stop) and resuming (they restart); Dispose mid-walk releases the file.
* `MzmlBinaryTextTests.cs` (new): `ReadElementChars` returns the same text and leaves the reader on the same node
  as `ReadElementContentAsString` for plain, whitespace, CDATA, comment, entity, empty and 70,000-char content,
  and refuses what it refuses.
* `BinaryDataEncoderTests.DecodeFromCharSpan_MatchesDecodeFromString`: every compression x precision x byte order,
  data that makes the inflate buffer grow, numpress, integers, and the two failure cases.
* `Window_LargeSpectraAreReadOnePerWorkerWindow`: 12 spectra of 3-5 MB each.
* `MsData.Tests`: 115 pass, 15 runs in a row on the final code (the threaded tests 40 of 40 before the review).
* Osprey on the final code: `Build-Osprey.ps1 -Configuration Debug -RunTests -RunInspection`, 668 of 668 pass.
* Full core run on the final code: `build.bat Release --i-agree-to-the-vendor-licenses`, 22 test projects, 821
  tests, none failed (`D:/test/pwiz-core-tests/build-ahead2.log`).

## Code review (`/code-review high`, 2026-12-10)

Ten findings, each checked against the code. Fixed in 155a8ee2a9: a failed one-thread window read left the old
window describing new bytes; one unwindowable spectrum turned parse-ahead off for the rest of the file; the
`encodedLength` attribute was used unchecked as an allocation size; window reads filled the whole buffer rather
than the window; the forward-run rule never restarted the workers for a caller skipping MS1 scans in short
cycles; one look-back stopped the workers; a single random read loaded a 64-spectrum window; integer overflow
inflating past 1 GiB; tests assumed more than one processor. Not fixed here: Osprey's own comments about
`OSPREY_MZML_DECODE_THREADS` still describe the old design; they change with PR #5127's follow-up, which edits
the same file.

## Tasks

- [x] Window read and parse from memory (one thread)
- [x] Parallel parse; `ReadOneSpectrum` reentrant
- [x] Reader-only timing; found where the time goes (allocation, then `Parallel.For` dispatch)
- [x] Pooled decode path
- [x] Workers that parse ahead, replacing `Parallel.For`
- [x] Tests; `MsData.Tests` green; Osprey tests and inspection green
- [x] Cold and warm timings, reader-only and through Osprey
- [x] Full pwiz C# test run with vendor readers (`build.bat Release --i-agree-to-the-vendor-licenses`)
- [x] SSD timing; large spectra (synthetic test); an mzML from another writer (C# msconvert) and instrument
- [x] `/code-review high` and fixes
- [x] Push the branch and open PR `pwiz: ...` (#5131)
- [x] Review comment from Matt addressed (the default thread count); TeamCity checks green, 19 of 19
- [x] PR #5127 stacked on this branch: `ReadThreadsFor` removed (one reader for every format), Osprey's
      `OSPREY_MZML_DECODE_THREADS` comments updated, end-to-end SEA-AD mzML arm run there (35.1 min)
- Not done, by decision: a Skyline import or msconvert conversion timed before and after. Both use one thread,
  which the reader-only timing measures directly.

## Follow-ups (not this PR)

* One thread is now bounded by the XML reader itself (UTF-8 to UTF-16 of the base64 text, then base64, then
  inflate): about 95 microseconds per spectrum. Decoding base64 straight from the window's UTF-8 bytes would skip
  the widening, at the cost of locating `<binary>` outside `XmlReader`.
* A new `XmlReader` per spectrum allocates its buffers each time; that is most of the remaining 10.5 GB that is
  not peak arrays.
* msconvert could set `MzmlDecodeThreads` when it converts one file at a time.

## Progress Log

### 2026-12-10

Branch created from master. Implemented the window and a `Parallel.For` parse of it, wrote the tests, measured
cold and warm, committed locally (c59cefa490).

Reader-only timing then showed the parallel parse reaching 2.3x on 8 threads. Traced it to allocation (38 GB for
a 3.85 GB file) and to per-window dispatch; added the pooled decode path and replaced `Parallel.For` with
workers that parse ahead. Reader-only at 8 threads: 13.3 s on master, 4.3 s here; identical output throughout.

Code review at `high`: ten findings, nine fixed (155a8ee2a9). Final gates on that commit: `MsData.Tests` 115,
Osprey 668 with inspection, full core run 821 tests in 22 projects. Timings repeated on the final build.

PR #5131 opened, review requested from Matt. Core code inspection reported an empty general catch clause in the
worker parse loop and a loop variable captured by a lambda in `MzmlWindowReadTests`; fixed both (49d2a92927),
verified with `tcinspect.ps1 -IAgreeToVendorLicenses` at the repository root, which is worth running before
pushing core C# changes. Skyline code inspection failed on NU1903 (`System.Text.Json` 10.0.0), the same as on
master; merged master with the 10.0.16 update, #5129 (cd89b19644). After the merge: `MsData.Tests` 125, PR
checks 15 of 16 green with the Skyline Windows build still running.

### 2026-12-11

Review round on PR #5131 (c76594c22b):

* Requested in review: a default that gives the best performance on a typical machine, scaled by cores.
  `ReaderConfig.MzmlDecodeThreads` now defaults to 0, meaning `min(8, ProcessorCount / 2)`, at least 1
  (`ReaderConfig.DefaultMzmlDecodeThreads`); a null config means the same. `MsDataFileImpl` defaults to 0 too,
  so Skyline and msconvert get the workers. Decided with Brendan: no per-file scaling for Skyline in this PR;
  measuring imports and scaling by the simultaneous-file count is issue #5137.
* Copilot finding, verified: `_aheadMisses` was reset only when a new worker window was taken, so four
  look-backs within one window stopped the workers though never consecutive. A hit in the window now resets it.
* Gates: `MsData.Tests` 126, core inspection clean, full core run 843 tests 0 failed
  (`D:/test/pwiz-core-tests/build-review2.log`), Osprey 668 with inspection. Reader only at the default (8 on
  UW8) 4.3-4.4 s, 1 thread 14.7 s (`D:/test/osprey-runs/sea-ad/ioarms/mzml-reader-only/review2-warm.tsv`).
* Merged into PR #5127 (82e9532ba9) with two Osprey comments corrected; Osprey still passes its own count.

### 2026-12-11 - Merged

PR #5131 merged as commit 3d92609b62. Shipped: forward window reads through a sequential handle, the pooled
decode path, and parse-ahead worker threads with a default of `min(8, ProcessorCount / 2)` for every caller.
The PR carried no formal approval; the one review comment (the default) and the Copilot finding were addressed
in c76594c22b. Deferred: timing Skyline imports and scaling the per-file count by the number of files imported
at once, issue #5137. The items under "Follow-ups (not this PR)" stand as written. PR #5127 (Osprey) is stacked
on this branch and continues in TODO-20261207_osprey_raw_read_warm.md.

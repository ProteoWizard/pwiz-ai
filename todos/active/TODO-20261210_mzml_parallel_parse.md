# TODO-20261210_mzml_parallel_parse.md

## Branch Information
- **Branch**: `Skyline/work/20261210_mzml_parallel_parse` (from master fe25b091e2; local, not pushed)
- **Module**: `pwiz`
- **PR**: (pending)
- **Status**: In Progress
- **Created**: 2026-12-10
- **Follows from**: [TODO-20261207_osprey_raw_read_warm.md](TODO-20261207_osprey_raw_read_warm.md) (PR #5127), whose
  follow-up list and "mzML read-ahead" measurements are the reason for this branch.

## Objective

Make the C# mzML reader (`pwiz/data/msdata/Mzml/SpectrumList_Mzml.cs`) read a forward walk as fast as the
hardware allows, for every host: one forward read per run of spectra, and the XML parse as well as the decode on
several threads when a host asks for them. Sequence agreed with Brendan on 2026-12-10: this PR first, reviewed by
Matt; then PR #5127 on top of it with its "two readers for mzML" special case removed. mzXML is left alone (a
legacy format).

## What master does

* The list opens the file with `FileOptions.RandomAccess` (no operating-system read-ahead) and seeks to each
  spectrum. On a cold file the parse waits for the disk: 34-40 s for a 3.85 GB Astral mzML at under one core busy.
* With `ReaderConfig.MzmlDecodeThreads` above 1 (only Osprey sets it, to 8) it parses 64 spectra one after another
  with the base64 payloads set aside, then decodes those on a thread pool. The XML walk stays serial.

## The change

* **Window.** When a caller is walking forward and wants peaks, the list reads the bytes of the next 64 spectra
  (bounded at 64 MB) in one read, through a second handle opened with `FileOptions.SequentialScan`, and parses
  from memory. The index gives each spectrum's start; a slice ends where the next starts, and the last at the end
  of the spectrum list (the adapter now passes that offset).
* **One thread (the default, so Skyline and msconvert):** each spectrum is parsed from the window as it is asked
  for. Only the encoded bytes are held.
* **More than one thread:** the whole window is parsed and decoded with `Parallel.For`, one spectrum per work item,
  each with its own `XmlReader` over its slice. The deferred-decode collector (`PendingDecodes`) is removed: the
  decode now runs inline on the worker that parsed the spectrum.
* **`MzmlReader.ReadOneSpectrum` is safe to call concurrently:** "skip the binary data" travels as an argument
  instead of as the instance field `_skipBinaryData`. The reference maps it reads are written only while the
  header is read.
* **Unchanged paths:** backward, permuted, strided and metadata-only reads, and mzMLb (arrays in HDF5), take the
  original seek-and-parse path.
* **A slice is trusted only as far as it parses.** A slice that fails is re-read on the original path: if that
  throws, the spectrum is broken and the caller gets the exception a sequential read always gave (and the spectra
  around it are still served); if it reads, the index and the slices disagree and the window is not used again for
  that list.

## Measurements (2026-12-10, UW8, 3.85 GB SEA-AD Astral mzML, through `Osprey --task SpectraCache`)

"Read" is process start to the "Writing spectra cache" log line. Every run wrote a byte-identical `.spectra.bin`
(SHA-256 `DB59A5C1DA9222B2...`). Script `ai/.tmp/sessions/20261129-tdp43-uw8/Compare-MzmlReadBuilds.ps1`; results
under `D:/test/osprey-runs/sea-ad/ioarms/mzml-read-window1*`; build `D:/test/osprey-runs/_bin/mzml-window1-vendor`.

Cold, hard drive:

| Reader | 1 thread | 8 threads | 16 threads |
|---|---|---|---|
| master (`RandomAccess`, serial parse) | 43.5 s | 35.0-40.2 s | |
| flag only (`SequentialScan`, serial parse) | 22.8 s | 19.6-23.1 s | |
| this branch | 22.4 s | 17.8-18.0 s | 17.8 s |

At 17.8 s the file is arriving at 216 MB/s, which is the drive: the cold read is disk-bound.

Already in the operating system's cache (the parse without the disk):

| Reader | 1 | 2 | 4 | 8 | 16 threads |
|---|---|---|---|---|---|
| master | 21.7-22.7 s | 17.6 s | 15.0 s | 13.8 s | 14.0 s |
| this branch | 21.9-23.2 s | 15.5 s | 11.7 s | 9.7 s | 9.2 s |

* One thread is unchanged warm (three alternating pairs: 22.2-22.7 against 21.9-22.7 s) and twice as fast cold.
* Eight threads: 30% faster warm, and it keeps 4.2 cores busy against 2.1.
* What is left at 8 threads is not all parse: the figure includes Osprey's start-up and its own per-spectrum work
  on the calling thread, during which nothing is being parsed. Not yet separated.

## Tests

`pwiz/data/msdata/test/Mzml/MzmlWindowReadTests.cs` (new), each at 1 and 8 threads against the eager whole-document
parse as an independent reference:
* forward walk of 150 spectra (three windows, varied sizes, integer arrays, an empty spectrum) is identical;
* a metadata-only walk loads no window, a backward walk at most one;
* index offsets that land inside the previous closing tag: every spectrum still correct, window abandoned;
* a corrupt base64 payload throws `FormatException` from that spectrum only.

The whole `MsData.Tests` project passes (110 tests), including the existing `MzmlParallelDecodeTests`.

## Tasks

- [x] Window read and parse from memory (one thread)
- [x] Parallel parse of a window (several threads); `ReadOneSpectrum` reentrant
- [x] Tests; `MsData.Tests` green
- [x] Cold and warm timings against master and the flag-only trial
- [ ] Separate the reader's own time from Osprey's (a reader-only timing) to see what the parse still costs
- [ ] Decide on parsing the next window in the background while the caller works through the current one
- [ ] SSD timing; a profile-mode mzML (large spectra, the 64 MB bound); an mzML from another writer
- [ ] Skyline and msconvert: build, and one import / conversion timed before and after (they run at one thread)
- [ ] Full pwiz C# test run and inspection; `/code-review medium`; PR `pwiz: ...` for Matt
- [ ] Then: merge master into PR #5127 and remove `ReadThreadsFor` (one reader for every format)

## Progress Log

### 2026-12-10

Branch created from master. Implemented the window and the parallel parse, wrote the tests (two of them failed
first and led to changes: a broken spectrum used to fail its whole window, and the offsets test needed offsets
that really cut a slice short). Measured cold and warm. Committed locally; nothing pushed.

# Native Linux/.NET Thermo reader omits spectrumRef for SPS-MS3 precursors, breaking TMT quantification

## Branch Information
- **Branch**: `Skyline/work/20261207_thermo_sps_ms3_spectrumref`
- **Worktree**: `C:\dev\pwiz-sharebuild` - created 2026-11-30 for PR #5090 (merged) without asking, contrary to the checkout rule in CRITICAL-RULES.md. Reused here rather than making another. **Remove with `git worktree remove` when this branch is done**, unless the developer wants it kept.
- **Base**: `master` (15790a4bb6)
- **Created**: 2026-12-07
- **Status**: In Progress
- **GitHub Issue**: [#5104](https://github.com/ProteoWizard/pwiz/issues/5104)
- **Module**: `pwiz`
- **PR**: [#5115](https://github.com/ProteoWizard/pwiz/pull/5115)
- **Reporter**: Mariia (filed #5104; no commits or PRs in the repo, so outside the development team - credit line applies)

## Objective

The C# Thermo reader emits SPS-MS3 spectra with no `spectrumRef` on any precursor, so an MS3
spectrum cannot be linked back to the MS2 that produced it. TMT/TMTpro SPS-MS3 quantification
depends on that link. Reported against native Linux msconvert 4.0.26327: Windows ProteoWizard
3.0.26118 writes the reference for all 21,742 MS3 spectra of a file, the C# reader for none.
Spectrum IDs, order, MS levels, retention times and profile/centroid flags all match.

## Root cause (initial reading, to confirm)

`pwiz/data/vendor_readers/Thermo/SpectrumList_Thermo.cs` has two precursor paths:

(Line numbers are master's, 15790a4bb6. The net8 branch has the same shape at different lines.)

- `PopulatePrecursor` (single precursor) calls `FindPrecursorIndex(...)` and sets
  `precursor.SpectrumId`, plus `MS_peak_intensity`, for the primary precursor (line 1243-1247).
- `PopulateMultiPrecursor` (MSX or SPS, line 815) never calls `FindPrecursorIndex` and never
  sets `SpectrumId` on any precursor it emits.

An SPS scan routes to the multi-precursor path on the `hasSpsTrailer` test around line 772, so
it loses the link. This agrees with the reporter's reading of 4.0.26337.

## Ground truth from cpp (settled 2026-12-07)

Measured on `D:\test\Thermo\HOWA-846_SPS-MS3_Eclipse.raw` (505 MB, supplied by the developer),
scans 1-2000, converted twice: installed cpp ProteoWizard 3.0.26085 vs the C# msconvert.
Scripts and both mzMLs under `D:\test\Thermo\sps-ms3-5104`.

| level | spectra | with precursor spectrumRef (cpp) | (C#) | precursors |
|---|---:|---:|---:|---:|
| ms1 | 814 | 0 | 0 | 0 |
| ms2 | 595 | 595 | 595 | 595 |
| ms3 | 591 | **591** | **4** | 6044 |

The issue understates it: cpp sets `spectrumRef` on **every** precursor of an SPS-MS3, not just
the first, and at two different levels. For MS3 `scan=8` (10 precursors): the nine at
`ms level 2` all reference `scan=5`, and the one at `ms level 1` references `scan=2`. So each
precursor points at a spectrum of its OWN ms level.

**The level-2 refs do not come from scan-range matching.** `scan=6` -> `scan=3`,
`scan=7` -> `scan=4`, `scan=8` -> `scan=5`: a 1:1 pairing in acquisition order. The nearest
preceding MS2 before `scan=6` is `scan=5`, not `scan=3`, so "most recent preceding spectrum at
that level" gives the wrong answer. It is the `"Master Scan Number:"` trailer - which
`FindPrecursorIndex` already prefers when present. Scan-range matching would also fail on its
own terms, since an SPS mass (e.g. 1400.26) is a FRAGMENT selected from the MS2, and the MS2's
isolation window covers only its own precursor (1172.5).

Nothing else differs: the cpp SPS precursors carry no `peak intensity` and no `charge state`,
so `spectrumRef` is the only missing field.

## Tasks

- [x] Explain why `Reader_Thermo_IT_HCD_SPS` is green today - done, see Regression Test
- [x] A small fixture - `FT-SPS-MS3.raw` (440K) and `FT-MSX-DIA.raw` (62K), cut and validated
- [x] Establish from cpp which precursors carry the spectrumRef, and whether other fields ride along
- [x] Set `SpectrumId` on every precursor in `PopulateMultiPrecursor`, resolved at its own `e.Level`
- [x] Emit the `master scan number` userParam, missing on this path for the same reason
- [x] A committed regression test - both fixtures run the harness, red on master and green with the fix
- [x] Re-run the cpp-vs-C# comparison after the fix; ms3 with-ref went 4 -> 591
- [ ] Check whether the other re-baselined vendor references hide similar one-scan blind spots

## Regression Test

- **Test name**: `Reader_Thermo_IT_HCD_SPS` (exists already) - to be extended or re-baselined
- **Test project**: `pwiz/data/vendor_readers/Thermo/test` (Thermo.Tests, built by CoreWindowsNet)
- **Fails on master**: (unverified)
- **Passes on fix**: (unverified)

**ANSWERED 2026-12-07: the existing fixtures cannot exercise this, and the reference is not
at fault.** `Reader_Thermo_IT_HCD_SPS` is honestly green:

- `Reader_Thermo_Test.data/IT-HCD-SPS.mzML` (the cpp-authored reference) is
  `<spectrumList count="1">` - a single MS3 scan at `scan=1`, with no MS2 anywhere in the file.
  cpp has nothing to point at either, so it emits no `spectrumRef` and neither does C#. The
  file contains zero `spectrumRef` attributes in total.
- `FT-HCD-MSX.mzML`, the other fixture on the multi-precursor path, is likewise a single
  spectrum (one MS2 whose four precursors carry only `ms level` userParams).

So the re-baseline worry does not apply here: Thermo has no tracked `test/Reference/` override,
so it compares against cpp output, and that cpp output legitimately has no refs for these
one-scan extracts.

The consequence is worse than a bad reference, though: **the parent-link behaviour of the
multi-precursor path has no test coverage at all**, which is exactly why this reached a user.
A regression test needs a fixture holding at least one MS2 and the SPS-MS3 that descends from
it. Obtaining one is the open question - see Tasks.

## The fix (2026-12-08)

`pwiz/data/vendor_readers/Thermo/SpectrumList_Thermo.cs`, +29 lines in `PopulateMultiPrecursor`:

- Call `FindPrecursorIndex(ie.Index, e.Level, e.Mass, 0, ie.Scan, out ...)` for EVERY emitted
  precursor and assign `precursor.SpectrumId`. Resolving at the precursor's own `e.Level` is what
  makes the SPS masses point at the MS2 and the nested entry at the MS1. The outer isolation m/z
  is 0 because an SPS entry has no outer filter mass to chain through - the MS2 link comes from
  the master-scan trailer, which `FindPrecursorIndex` already prefers, and the MS1 link from the
  scan-range walk it falls back to once the master scan turns out to be at another ms level.
- Emit the `master scan number` userParam once per spectrum. cpp writes one per SPS-MS3 and the
  C# reader wrote none; it falls out of the same `FindPrecursorIndex` call, so it was the same gap.

**MSX had the SAME bug, now verified (2026-12-08).** It shares `PopulateMultiPrecursor`. On
`DIA_MSX_01_8Dec15_Gandalf_Mclass.raw` scans 1-1500, the pre-fix reader differed from cpp on
**1363 of 1500** spectra - every multiplexed precursor missing its spectrumRef - and after the fix
the per-spectrum diff is ZERO. So this fixes DIA MSX files as well as SPS-MS3, which is wider than
#5104 reports.

The old `FT-HCD-MSX` fixture could not have caught it: one spectrum, no parent in the file. A
54 KB `FT-MSX-DIA.raw` was cut from the same source (MS1, ten 4-plex MS2, next MS1) and verified
the same way - cpp reads it and its 12 spectra match the original's first 12; pre-fix the reader
emits 0 of 10 MS2 refs over 40 precursors, cpp 10 of 10.

### Verification

- `Reader_Thermo_SpsMs3_PrecursorsReferenceTheirParentScans` on `FT-SPS-MS3.raw`: red on master
  ("scan 6: 11 of 11 precursors have no spectrumRef"), green with the fix.
- Full `Thermo.Tests`: 17/17 pass, so the existing reference mzMLs are unchanged.
- Real data, `HOWA-846_SPS-MS3_Eclipse.raw` scans 1-2000, fixed C# vs cpp 3.0.26085: ms3 with a
  spectrumRef went 4 -> 591 of 591, and a per-spectrum diff over all 2000 spectra reports ZERO
  differences in precursor spectrumRefs and zero in master scan numbers. No surplus either way.

Build and test both need `-p:IAgreeToVendorLicenses=true`; without it the Thermo project compiles
in NO_VENDOR_SUPPORT mode and `Thermo.Tests` does not even build.

## Raw cutter - WORKING (2026-12-08, after two wrong turns)

A prefix cut is now bit-exact for every centroid scan. Measured value by value against cpp
3.0.26085 on both files: MSX scans 2-11 and SPS-MS3 scans 3-12 have identical m/z AND intensity
arrays (max difference 0), identical precursor spectrumRefs and master scan numbers, and vendor
peak picking works. The only loss is the profile survey MS1 scans, which are stored centroided
because `GenerateFrequencyTable()` returns empty and an FT profile packet cannot be rebuilt
without it.

**The bug was one missing call.** The device writer appends packets from wherever the file
currently ends, and `SaveRawFile` writes its header AT THE START afterwards. With no header in
place, packets began at offset 0 and the save overwrote them: walking the packet chain showed
exactly 4 of 12 packets surviving (13, 17, 37 and 387 centroids = scans 9-12), the earlier 8
buried under a 3,964-byte header. Calling `fileWriter.SaveRawFile(partialSave: true)` BEFORE the
device opens its stream lays the header down first and fixes it.

That single change fixed both symptoms that had been chased separately: empty spectra, and the
"Error while retrieving centroid peaks ... capacity of the accessor" failure under vendor
centroiding. They were never two problems.

**Two wrong turns worth not repeating.**

1. The cut was first declared faithful on the strength of matching precursor spectrumRefs and
   master scan numbers. Those are metadata; the binary arrays were never looked at and were
   entirely empty. Harness references generated from such a file encode the emptiness, so the
   suite compares empty to empty and passes while proving nothing - the same failure mode as a
   reference regenerated from the implementation it is meant to check. **Compare the arrays.**
2. The centroiding failure was blamed on the profile-to-centroid conversion of the MS1 scans.
   It was not: natively centroid MS2 scans failed too. Chasing that cost hours.

Two further fidelity bugs surfaced only once the data was actually present:

- A scan read back one peak short (42 of 43). The packer sizes the centroid block from
  `ScanData` and the label block from `CentroidData`, so the two must describe the same peaks;
  mixing `GetSegmentedScanFromScanNumber` (which omits reference peaks) with a
  reference-inclusive centroid stream loses one. Both blocks now come from one stream.
- Ion-trap centroid scans have NO label peaks - `CentroidStream.ToSegmentedScan()` throws on
  them. Those fall back to the segmented scan with no centroid data.

### Where the peak data goes

`DataStreamWriters[4]`, the scan-data stream, writes DIRECTLY INTO THE OUTPUT .raw; the other
eleven streams are temp files under `C:\ProgramData\Thermo Scientific\Temp\`. So the device
writer and the file-level `RawFileWriter` both manage the same file independently. The run header
ends up correct (`SpectraCount`, `MaxIntegratedIntensity` non-zero) and the scan index chains
correctly by packet size, but the reader finds no peaks.

Ruled out by measurement: elevation; `PacketCount`; reader-backed `CentroidStream`,
`SegmentLengths` and `MassRanges`; a writer/reader layout disagreement (both use 12 bytes per
centroid); flushing and closing the data streams before saving; and save-before-dispose versus
save-after-dispose, which fail in different ways.

Reading: the `BinaryConversion*` device path and `RawFileWriter` are not meant to be combined
from outside. The device writes scan data into the file while the file writer independently
stitches and saves it, and there is no public way to have the file writer create or own the
device. Confirming that needs more reverse engineering than it looked.

A diagnostic trap met on the way: searching a .raw for m/z values taken from an mzML gives false
negatives, because the stored masses are pre-calibration.

Recipe, in order; each step was a separate failure before it was understood:

1. `RawFileWriterAdapter.GetRawFileWriter(path, true, true)` **first** - internal, so by
   reflection. It creates the .raw and owns the RawFileInfo registry the device writer registers
   into. Without it the device cannot start, and whatever it writes has no header.
2. Hand-built `IScanStatisticsAccess` and `ISegmentedScanAccess`: the reader's own are wrappers
   over the source file, and setting `ScanEventNumber` on one does not stick.
3. Build the scan-event table from the scans being written (`ScanEventsBuilder.AddSegment`): a
   data-dependent acquisition registers NO method scan events, so `PrepareForRun` would register
   an empty table. Number the scans into it **0-based**.
4. Do NOT call `WriteInstScanIndex`: `WriteInstData` already ends with it, and calling it again
   makes the run header claim twice as many spectra as the file holds.
5. For a profile scan, `Scan.ToCentroid` AND set `stats.PacketType = SpectrumPacketType.FtCentroid`
   - the packet is chosen from `PacketType`, not from `IsCentroidScan` or the scan event.
   `GenerateFrequencyTable()` returns empty for this file, so FT profile packets cannot be
   rebuilt; only the two survey MS1 scans are affected.
6. Clear in-acquisition on BOTH the file writer's RawFileInfo and the device run header
   (`RunHeaderExtension.SaveIsInAcquisition`), then `SaveRawFile(false)` **before** disposing the
   device writer. Dispose closes the memory-mapped views the save reads; saving after it fails
   with "The memory mapped file doesn't exist" and renames the output `_CORRUPTED`.

Known deviation from the source, to state wherever this fixture lands: the two MS1 survey scans
are centroided rather than profile, because the frequency table is not recoverable. The MS2 and
MS3 scans, which are what the test is about, are carried through unchanged.

**No elevation needed.** Running elevated was tried and changed nothing; the holder-process trick
also became unnecessary once step 1 was in place.

## Diagnostic history (how the above was found)

Source: `ai/.tmp/sessions/20261207-44814fec/RawCut/` (scratch, not committed). Reads with
`RawFileReaderAdapter`, writes with `BinaryConversionMsWriter` over `ReceivedMsDataWriter`.
Deliberately a PREFIX cut, so scan numbers - and the `Master Scan Number:` trailers - stay valid.

Reached: file opens, `PrepareForRun` returns true, all per-scan data is readable. The trailer
dump confirms the fixture content is exactly what is wanted: scan 6 has `Master Scan Number: = 3`
(the scan cpp points its `spectrumRef` at) and ten `SPS Masses:`.

**ROOT CAUSE (decompiled with `ilspycmd`, 2026-12-07).** The device never reaches a writable
state, and two layers hide it:

1. `MassSpecDeviceWriter`'s constructor fails and swallows the exception into `DevErrors`,
   leaving `DeviceAcqStatus` in its initial `DeviceStatusNew`. Reflecting the device out of
   `ReceivedMsDataWriter._writer` gives the real message:
   **"Unable to access the RawFileInfo shared memory object."**
2. `BinaryConversionMsWriter.PrepareForRun` **discards** `Receiver.ReceivePrepareForRun`'s return
   value and sets `IsPreparedForRun = true` regardless. So a device-level failure reports success,
   and every later `WriteInstData` returns false through `CannotAcquire` with no message at all.

`SharedMemHelper.CreateSharedBufferAccessor` chooses its namespace from the library's own
`Utilities.IsAdministrator()`: Local when false, `Global\` when true. Measured here: that method
returns **False**, so it takes the Local path - and a plain named `Local\` memory-mapped file
creates fine in this session, while `Global\` is denied. So the obvious privilege explanation
does NOT fit, and the failure is inside
`MemoryMappedRawFileManager.Instance.GetRandomAccessViewer`.

Reading: `RawFileInfo` shared memory is how Thermo's device writers coordinate during a real
acquisition, so this writer expects to run inside that environment.

Next, cheapest first:
- Run the tool from an ELEVATED prompt. `IsAdministrator()` then returns true and the code takes
  the `Global\` branch, which an elevated process may create successfully. One command, settles it.
- Otherwise reflect `MemoryMappedRawFileManager.Instance.GetErrors(streamId)` for the inner
  message behind the canned one.

Earlier findings, all still true:

- The `FtProfilePacket.CompressProfiles` IndexOutOfRange was a red herring; it only masked the
  same rejection. `Scan.GenerateFrequencyTable()` returns an empty array for this file, so an FT
  profile packet cannot be rebuilt faithfully anyway - but only the two survey MS1 scans are
  profile, and they could be written centroided.
- The one concrete signal is `ScanStatistics.ScanEventNumber == -1` for these data-dependent
  scans. The property is settable, but setting it on a deep copy does not stick (still reads -1),
  so `ScanStatistics` looks like a wrapper over the source file's structures, not a POCO.
- Reading: the `BinaryConversion*` writers are meant to be fed FRESHLY CONSTRUCTED data objects
  when converting a foreign format into .raw, not reader-backed wrappers from an existing file.
  Going further means building `IMsInstrumentData` / `IScanStatisticsAccess` implementations of
  our own, which is a materially bigger job with no guarantee the result is instrument-faithful.

A hand-built .raw must not be trusted without the check below, whichever route is taken: convert
the cut file with cpp msconvert and compare against the first N spectra of
`D:\test\Thermo\sps-ms3-5104\cpp-subset.mzML`. If they do not match, discard the fixture.

Cheaper alternative, if the developer has instrument access: a ~12-scan SPS-MS3 acquisition with
the same method is a genuine instrument file and carries no reconstruction risk at all.

## Progress Log

### 2026-12-07 - Session Start

Started from issue #5104. Read the reader and confirmed the asymmetry the reporter describes:
`PopulatePrecursor` sets `SpectrumId` via `FindPrecursorIndex`, `PopulateMultiPrecursor` never
does, and SPS routes to the latter. Found the existing `IT-HCD-SPS.raw` fixture and its green
reference-comparison test, which is the first thing to explain.

### 2026-12-08 - Core code inspection, and a build-script bug it exposed

PR #5115 went red on `Core code inspection` with three `MSB3270` processor-architecture
warnings in `Thermo.csproj` and `Bruker.csproj` - files the branch does not touch. Re-running
the SAME commit went green, which is the intermittency the developer says has been seen on
bt83 before.

The warning is TRUE. Reading the PE headers directly (NOT
`AssemblyName.ProcessorArchitecture`, which always returns `None` on .NET Core+ and is useless
here - it cost an hour of wrong conclusions):

    AMD64  ThermoFisher.CommonCore.RawFileReader.dll
    AMD64  ThermoFisher.CommonCore.MassPrecisionEstimator.dll
    AMD64  Interop.EDAL.dll
    I386   ThermoFisher.CommonCore.Data.dll / BackgroundSubtraction.dll / OpenMcdf.dll

Exactly the three AMD64 assemblies warned, and only those.

Root cause: `build.bat:110` sets `-p:Platform=x64`; `tcinspect.ps1` passed only
`Configuration`, so its pre-build compiled an AnyCPU tree. Its own parameter comment forbids
that ("Keep the two in step"), and `pwiz_tools/Skyline/tcinspect.ps1` already takes
`-Platform x64` with the reasoning written out. The pwiz-sharp copy never got it. Intermittent
because the check only emits warnings for projects that actually recompile ("an up-to-date
project re-emits none").

Fixed by adding `[string] $Platform = 'x64'` and putting it in `$properties`. Verified by
running `tcinspect.ps1 -IAgreeToVendorLicenses` locally: no build warnings, and ReSharper
reports nothing at WARNING or above under `Platform=x64` - the real risk, since Skyline's
comment records 2347 spurious warnings from getting the inspection's platform wrong.

NOT verified: the red state never reproduced locally. Local SDK is 10.0.401, the agent's is
10.0.204 (`global.json` pins `10.0.100` with `rollForward: latestFeature`, so bands drift per
machine), and no 10.0.2xx SDK was available to test against. The cure is reasoned from the
source divergence, not demonstrated red-to-green.

Also considered and rejected: demoting `MSB3270` with `NoWarn`. The repo already does this in
`pwiz_tools/Directory.Build.props` (`MSBuildWarningsAsMessages`), `ProteowizardWrapper.csproj`
and six `BuildMethod` projects, so there is precedent - but the developer chose the platform
fix over suppression.

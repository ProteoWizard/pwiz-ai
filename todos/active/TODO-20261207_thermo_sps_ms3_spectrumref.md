# Native Linux/.NET Thermo reader omits spectrumRef for SPS-MS3 precursors, breaking TMT quantification

## Branch Information
- **Branch**: `Skyline/work/20261207_thermo_sps_ms3_spectrumref`
- **Base**: `master` (15790a4bb6)
- **Created**: 2026-12-07
- **Status**: In Progress
- **GitHub Issue**: [#5104](https://github.com/ProteoWizard/pwiz/issues/5104)
- **Module**: `pwiz`
- **PR**: (pending)
- **Reporter**: Mariia (filed #5104; no commits or PRs in the repo, so outside the development team - credit line applies)

## Objective

The C# Thermo reader emits SPS-MS3 spectra with no `spectrumRef` on any precursor, so an MS3
spectrum cannot be linked back to the MS2 that produced it. TMT/TMTpro SPS-MS3 quantification
depends on that link. Reported against native Linux msconvert 4.0.26327: Windows ProteoWizard
3.0.26118 writes the reference for all 21,742 MS3 spectra of a file, the C# reader for none.
Spectrum IDs, order, MS levels, retention times and profile/centroid flags all match.

## Root cause (initial reading, to confirm)

`pwiz/data/vendor_readers/Thermo/SpectrumList_Thermo.cs` has two precursor paths:

- `PopulatePrecursor` (single precursor) calls `FindPrecursorIndex(...)` and sets
  `precursor.SpectrumId`, plus `MS_peak_intensity`, for the primary precursor (around line 1150).
- `PopulateMultiPrecursor` (MSX or SPS, line 757) never calls `FindPrecursorIndex` and never
  sets `SpectrumId` on any precursor it emits.

An SPS scan routes to the multi-precursor path on the `hasSpsTrailer` test around line 716, so
it loses the link. This agrees with the reporter's reading of 4.0.26337.

## Open questions

- Which precursor carries the ref? The issue shows the FIRST precursor of the MS3 carrying it
  on Windows. `PopulateMultiPrecursor` emits in reverse (highest ms level first) and appends
  the SPS extras at `msLevel-1`, so "first emitted" is not obviously the innermost filter mass.
  Settle against cpp before choosing.
- Does `MS_peak_intensity` ride along, as it does on the single-precursor path?
- Is the MSX (non-SPS) path affected the same way, and did cpp set a ref there too?

## Tasks

- [ ] Establish from cpp which precursor of an SPS-MS3 scan carries the spectrumRef, and whether peak intensity comes with it
- [ ] Explain why `Reader_Thermo_IT_HCD_SPS` is green today before changing any code (see below)
- [ ] Set `SpectrumId` in `PopulateMultiPrecursor` for the correct precursor
- [ ] Decide deliberately whether the MSX path changes too
- [ ] Verify on an SPS-MS3 file that the MS3 count equals the MS3-with-spectrumRef count

## Regression Test

- **Test name**: `Reader_Thermo_IT_HCD_SPS` (exists already) - to be extended or re-baselined
- **Test project**: `pwiz/data/vendor_readers/Thermo/test` (Thermo.Tests, built by CoreWindowsNet)
- **Fails on master**: (unverified)
- **Passes on fix**: (unverified)

**Resolve this before writing the fix.** `IT-HCD-SPS.raw` is already a fixture and
`Reader_Thermo_IT_HCD_SPS` compares output against a reference mzML, yet the suite is green.
Only two explanations fit:

1. the fixture has no MS3 scans, so this was never exercised; or
2. the reference mzML was re-baselined from C# output and is itself missing the spectrumRef,
   in which case the test has been certifying the bug.

If it is (2), the fix has to correct the reference as well, and the same question should be
asked of the other vendor references that were re-baselined during the port - a reference
regenerated from the implementation it is meant to check cannot catch that implementation
drifting from cpp.

## Progress Log

### 2026-12-07 - Session Start

Started from issue #5104. Read the reader and confirmed the asymmetry the reporter describes:
`PopulatePrecursor` sets `SpectrumId` via `FindPrecursorIndex`, `PopulateMultiPrecursor` never
does, and SPS routes to the latter. Found the existing `IT-HCD-SPS.raw` fixture and its green
reference-comparison test, which is the first thing to explain.

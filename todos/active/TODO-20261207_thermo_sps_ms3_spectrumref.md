# Native Linux/.NET Thermo reader omits spectrumRef for SPS-MS3 precursors, breaking TMT quantification

## Branch Information
- **Branch**: `Skyline/work/20261207_thermo_sps_ms3_spectrumref`
- **Worktree**: `C:\dev\pwiz-sharebuild` - created 2026-11-30 for PR #5090 (merged) without asking, contrary to the checkout rule in CRITICAL-RULES.md. Reused here rather than making another. **Remove with `git worktree remove` when this branch is done**, unless the developer wants it kept.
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

(Line numbers are master's, 15790a4bb6. The net8 branch has the same shape at different lines.)

- `PopulatePrecursor` (single precursor) calls `FindPrecursorIndex(...)` and sets
  `precursor.SpectrumId`, plus `MS_peak_intensity`, for the primary precursor (line 1243-1247).
- `PopulateMultiPrecursor` (MSX or SPS, line 815) never calls `FindPrecursorIndex` and never
  sets `SpectrumId` on any precursor it emits.

An SPS scan routes to the multi-precursor path on the `hasSpsTrailer` test around line 772, so
it loses the link. This agrees with the reporter's reading of 4.0.26337.

## Open questions

- Which precursor carries the ref? The issue shows the FIRST precursor of the MS3 carrying it
  on Windows. `PopulateMultiPrecursor` emits in reverse (highest ms level first) and appends
  the SPS extras at `msLevel-1`, so "first emitted" is not obviously the innermost filter mass.
  Settle against cpp before choosing.
- Does `MS_peak_intensity` ride along, as it does on the single-precursor path?
- Is the MSX (non-SPS) path affected the same way, and did cpp set a ref there too?

## Tasks

- [x] Explain why `Reader_Thermo_IT_HCD_SPS` is green today - done, see Regression Test
- [ ] **Decide where a multi-scan SPS-MS3 fixture comes from** (blocked on the developer). None of
      the six Thermo fixtures has one: all are 77K-343K single- or few-scan extracts, and both
      multi-precursor ones hold a single spectrum. Options: ask the reporter of #5104 for a small
      excerpt of their file, cut one from a lab SPS-MS3 acquisition, or accept a narrower test.
- [ ] Establish from cpp which precursor of an SPS-MS3 scan carries the spectrumRef, and whether peak intensity comes with it
- [ ] Set `SpectrumId` in `PopulateMultiPrecursor` for the correct precursor
- [ ] Decide deliberately whether the MSX path changes too
- [ ] Verify on an SPS-MS3 file that the MS3 count equals the MS3-with-spectrumRef count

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

## Progress Log

### 2026-12-07 - Session Start

Started from issue #5104. Read the reader and confirmed the asymmetry the reporter describes:
`PopulatePrecursor` sets `SpectrumId` via `FindPrecursorIndex`, `PopulateMultiPrecursor` never
does, and SPS routes to the latter. Found the existing `IT-HCD-SPS.raw` fixture and its green
reference-comparison test, which is the first thing to explain.

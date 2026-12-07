# TODO-20261203_agilentmse_leak_check.md

## Branch Information
- **Branch**: `Skyline/work/20261203_agilentmse_leak_check`
- **Base**: `master`
- **Created**: 2026-12-03
- **Status**: Completed
- **Module**: `skyline`
- **Checkout**: `C:\Dev\testissues`
- **PR**: [#5103](https://github.com/ProteoWizard/pwiz/pull/5103) (merged 2026-12-07)

## Objective

Stop the false-positive "LEAKED ~40 KB Heap bytes" reports for the four
`AgilentMseChromatogramTest*` tests in the pass-1 leak check (Nightly x64 Leak Detection,
Integration Leak Detection), by giving them the expanded leak check (up to 48 iterations),
the same remedy #4835 applied to TestTicChromatogram.

## Evidence

- Nightly x64 Leak Detection (records start 2026-10-10): 16 of 21 memory-leak rows are this
  family, 24-66 KB "Heap" (native committed memory), about one night in ten, on DT1, DEV4,
  DEV6, UW2. Integration Leak Detection (records start 2026-09-19): leaked from its second
  night. Nightly x64 has older reports for the family (e.g. 2026-02-24), so not new with .NET 10.
- The test imports `AgilentMse\BSA-AI-0-10-25-41_first_100_scans.mzML` (mzML, not the Agilent
  vendor reader).
- dotMemory, 20 warmup + 50 analysis iterations: managed heap flat at 11.80 MB.
- 60-iteration loop, tiered JIT on: native heap climbs ~50-60 KB/iteration for 15-25
  iterations, then drops back (20.5 -> 21.3, 12.8 -> 14.0, 11.3, 7.7 MB). With
  `DOTNET_TieredCompilation=0`: flat at 4.11 MB after one early drop.
- The pass-1 check (`TestRunner/Program.cs`) flags a mean heap delta >= 20 KB over 7
  trailing deltas within 24 iterations; a run whose 24 iterations sit inside one climb
  never sees the drop.

## Tasks

- [x] Diagnose (above)
- [x] Add the four tests to `LeakCheckIterationsOverrideByTestName` with `new ExpandedLeakCheck()`
- [x] Baseline: pass-1 leak check on master, repeated, count LEAKED reports
- [x] After: same runs with the change, expect no LEAKED reports
- [x] CodeInspection
- [x] /code-review (no findings), PR

## Progress Log

### 2026-12-03
- Diagnosis complete; branch created in C:\Dev\testissues (moved off #5065's branch, which
  was clean and fully pushed).
- Baseline on master: 15 sweeps x 4 tests = 60 checks, 2 LEAKED (AsSmallMolecules, 47,567
  and 25,342 bytes).
- With the change: 42 sweeps = 168 checks, 0 LEAKED; 4 checks needed 25-28 iterations
  (AsSmallMolecules x3, AsNegativeSmallMolecules x1) and passed.
- CodeInspection passed; /code-review medium found nothing in the diff.

### 2026-12-07 - Merged

PR #5103 merged as commit 3bcb1a1. The four AgilentMseChromatogramTest* tests now get
ExpandedLeakCheck() (up to 48 iterations). The check still stops at the first passing
window, so the added nightly time is near zero (each run is under a second; worst case
about 24 extra runs per test, only for a test still climbing at 24). Nothing deferred;
no follow-up issues.

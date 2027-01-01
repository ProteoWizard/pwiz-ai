# Loader trace: name the loader behind a stale progress status

## Branch Information
- **Branch**: `Skyline/work/20261230_convert_library_race` (in `C:\Dev\WebStuff`)
- **Base**: `master` (`4c4164a632`)
- **Created**: 2026-12-30
- **Status**: Completed
- **GitHub Issue**: none (nightly failure)
- **Module**: `skyline`
- **PR**: [#5212](https://github.com/ProteoWizard/pwiz/pull/5212) (merged 2026-12-31)

## Objective

Make the next occurrence of last night's RefineConvertToSmallMoleculeMassesAndNamesTest failure
(BSPRATT-UW3, Nightly x64 run 87677, pass 0, French) diagnosable. Diagnostics only: the cause is not
established and the failure does not reproduce.

The failure: `ResultsTestDocumentContainer.AssertComplete` in `ConvertToSmallMolecules` found the
last progress status still "running at 1%, Reading entries from worm.1.1.blib library", while the
document was loaded. The message blamed "a superseded document", but the trace shows only one
document (817044).

## Findings

- History: the only failure of this test since 2026-09-01.
- First theory (the wait returns before the libraries load, so call `WaitForLibrariesLoaded`
  first) was disproved by a probe, 170 local runs: the CommandLine document starts unloaded, and
  after the wait it is always fully loaded with libraries, last status "complete". 0 failures.
- `BiblioSpecLiteLibrary.ReadFromDatabase` posts percent updates under a lock and Complete after
  all workers finish, so it cannot post "running" after its own Complete from that path.
- The failing trace shows the chromatogram manager loading twice (threads 308 and 387) and the
  library manager "SKIPPED, already processing" twice, unlike a normal run.

## Change

- `MemoryDocumentContainer.UpdateProgress` records in the loader trace each status that changes
  `LastProgress` and is a new operation or a new state for its loader, via
  `BackgroundLoader.TraceProgress`: loader, thread, status id, state, percent. Never percent steps
  (Brian asked whether it would bloat logs: passing tests write nothing, and the trace is a fixed
  8,192-entry ring printed only in a failure message, so the concern is evicting lifecycle
  entries, not log size).
- `DescribeLoadState` prints the reported status's id to match the trace, and no longer says
  the stale status must come from a superseded document.

## Tasks

- [x] Probe the theory (disproved) and try to reproduce (0 of 170)
- [x] Trace progress takeovers; id in the failure message; fix the wording
- [x] Verify the message and trace with a forced failure (then reverted)
- [x] Tests: CodeInspection, RefineConvertToSmallMolecule*, ConsoleImport*, ThermoFormatsTest,
      WatersCacheTest, TestPeakBoundaryCompare
- [x] tcinspect, `/code-review`, PR (no reviewers)

## Progress Log

### 2026-12-30 - Started

Investigated, disproved the first theory, added the diagnostics (see above).

`/code-review medium` found two real gaps in the "loader changed" rule, both fixed:
- A loader starting a new operation in the same state (a restart on a newer document) was not
  traced, so the failure message could name an id missing from the trace.
- Two loaders posting at once alternate at `LastProgress`, so every percent step counted as a
  change of loader and was traced.
The rule is now per loader: trace when the status id or state differs from the last status traced
for that loader. Each operation gives a few entries (begin, running, final; parallel threads can
post begin and running out of order), never one per percent. `begin` is printed as its own state.

Copilot review (one comment, fixed in `abafc47567`): the bookkeeping ran in the shipping command
line too and kept each loader's last full status (per-file data for a `MultiProgressStatus`). It
now runs only when `ProgramContext.UnitTest`, and keeps only each loader's status id and state.

### 2026-12-31 - Merged

PR #5212 merged as commit `44e121dee1`. Diagnostics only: the next stale-progress failure in a
test will name the loader and operation behind the reported status in the loader trace. The race
behind the 12-29 RefineConvertToSmallMoleculeMassesAndNamesTest failure is still not understood;
the next occurrence's trace is the way forward.

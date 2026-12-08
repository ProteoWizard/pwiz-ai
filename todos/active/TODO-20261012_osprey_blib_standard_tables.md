# TODO-20261012_osprey_blib_standard_tables.md

## Branch Information
- **Branch**: `Skyline/work/20261012_osprey_blib_standard_tables`
- **Base**: `master` (a4e036a7f1)
- **Created**: 2026-10-12
- **Status**: In Progress - implemented, unit tests green, regression gates pending
- **Module**: `pwiz_tools/Osprey`
- **PR**: (pending)
- **Checkout**: `I:\git_i\sky_osprey_blib_tables`
- **Related**: `TODO-20261009_blib_protein_fdr_pep.md` (`I:\git_i\sky_proteinfdr`) has uncommitted
  changes to the same two files (`BlibWriter`, `BlibOutputWriter`) adding the optional
  `RefSpectra.PrecursorQValue` / `Proteins.QValue` columns. Whichever lands second merges.

## Objective

Make the Osprey output .blib a standard BiblioSpec library: drop the five Osprey extension
tables (`OspreyMetadata`, `OspreyPeakBoundaries`, `OspreyRunScores`, `OspreyExperimentScores`,
`OspreyCoefficients`). Nothing read them; most of their columns duplicated `RefSpectra`, three
were 0.0 placeholders, and `OspreyCoefficients` was always empty.

The one load-bearing row was `OspreyMetadata.osprey.validity`, the stamp `SecondPassFDR`'s resume
check reads. It moves to `<output>.blib.validity.json` beside the blib.

## Design decisions (from Nick, 2026-10-12)
- **Sidecar, not a run manifest.** Every other artifact keeps its embedded stamp; a manifest would
  be a separate redesign.
- **The sidecar holds a SHA-256 of the whole blib (plus its length), not `LibInfo.libLSID`.**
  Nick does not trust the LSID column. The hash also catches anything that edits a finished blib,
  which Osprey never does.
- **A blib that no longer matches its sidecar: warn, then regenerate** (not an error).
- No sidecar, or a missing blib: not current, regenerated silently (nothing says what it should be).
- Commit order: delete old sidecar, rename blib into place, write new sidecar - a stop in between
  leaves an unstamped blib, never a new blib under an old sidecar (which would warn falsely).
- Not done: marking the blib read-only on disk (would need Skyline/BlibBuild checked first).

## Done
- [x] `BlibWriter`: five tables, their prepared statements, indices, `AddStamp`/`ReadStamp`/
      `AddMetadata` and the four `Add*` row methods removed. `LibraryBlibWriter` writes no metadata.
- [x] `Osprey.IO/BlibValiditySidecar.cs` (new): `ForContent` (hash the closed temp file), `Save`,
      `Load`, `ReadStamp`, `IsModified`, `Describes`. `ArtifactValidity` reads the blib through it.
- [x] `BlibOutputWriter.Write`: warns via `ctx.LogWarning` when `IsModified`, commits blib + sidecar.
      New resource `BlibOutputWriter_Write_The_library__0__has_changed_since_Osprey_wrote_it__It_is_being_replaced_`
      (English only; ja/zh-Hans left for the translation pass).
- [x] Goldens: 20 `tables/Osprey*.tsv` deleted, Osprey rows removed from the four `blib_summary.tsv`;
      `BlibGolden.ps1` and `BlibComparer.cs` projections dropped.
- [x] `regression.ps1`: removed the `OSPREY_VERSION_OVERRIDE = '26.1.1.0'` pin - it existed only
      for the golden's `osprey_version` cell, and no golden records the version now. The Stellar
      gate running without it is the proof.
- [x] `Invoke-ResumeInvalidation` also removes `output.blib.validity.json`.
- [x] Tests: `TestCreateBlib` asserts the exact standard table set; the stamp test covers the
      sidecar (written, edited blib -> null + IsModified, no sidecar -> null, not modified);
      `TestSubsetStraightThroughAndReruns` gains an edited-library leg (warning logged, only
      SecondPassFDR re-runs, blib equals the straight-through one).
- [x] Docs: 00, 13, 14, 16, 19, DIVERGENCES; ai/ scripts (`Compare-Blib-Crossimpl.ps1` no longer
      queries the five tables, `Compare-StraightThroughResume-CSharp.ps1`, CHS/Entrapment READMEs,
      DIAGNOSTICS.md, Restamp-OspreyVersion.py, osprey-development-guide.md).
- [x] `Build-Osprey.ps1 -RunTests -RunInspection`: 648 tests pass, inspection clean.

## Remaining
- [ ] `regression.ps1 -Dataset Stellar`, then `regression-parallel.ps1 -Dataset All`
- [ ] Commit, PR (label osprey), then TeamCity Perf/Regression gate (ask first)
- [ ] Rust osprey still writes the five tables; whether it should follow is Mike's call

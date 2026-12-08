# TODO-20261208_cmdline_saveas_doclib.md

## Branch Information
- **Branch**: `Skyline/work/20261208_cmdline_saveas_doclib`
- **Base**: `master` (76351c2ef3)
- **Created**: 2026-12-08
- **Status**: In Progress
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: (pending)
- **Checkout**: `I:\git_i\sky_cmdsaveas` (fresh clone made for this night session; remove once the PR merges)

## Objective

SkylineCmd "Save As" (`--in=X.sky --out=Y.sky`) copied the document library to `Y.blib` but wrote
`Y.sky` still naming the library `X` on every precursor's spectrum header info
(`bibliospec_spectrum_info library_name`). Opening `Y.sky` then needed a slow settings update until
it was saved again. The GUI Save As already handled this through the private `RenamedDocumentLibrary`
class in `SkylineFiles.cs`. Make the command line do the same.

The fix was first made on the Avalonia line (`I:\skygit_core\sky_avalonia`, commit c917d12eab, where
`CommandLine.cs` lives in SkylineCore). This branch ports only its Save As library rename part to
master; the TestPortable/staging changes in that commit are out of scope.

## What was done

- [x] Moved `RenamedDocumentLibrary` (with `CopyForSaveAs` and `ChangeDocumentLibraryName`) out of
      `SkylineFiles.cs` into `pwiz_tools/Skyline/Model/Lib/RenamedDocumentLibrary.cs` as a public class
- [x] `SkylineFiles.SaveDocument` calls the moved class; behavior unchanged
- [x] `CommandLine.SaveDocument` serializes the renamed document, commits the copied `.blib`/`.redundant.blib`
      only after the `.sky` is written (deleted otherwise), and returns the document it saved;
      the old `SaveDocumentLibraryAs` is gone
- [x] `CommandLine`'s `IDocumentOperations.SaveDocument` keeps the returned document in `_doc`, so commands
      after a Save As in the same run refer to the renamed library (the GUI does `SetDocument` likewise;
      c917d12eab returned the document but dropped it at the caller)
- [x] Added `ConsoleSaveAsDocumentLibraryTest` to `TestData/CommandLineTest.cs`, reusing
      `TestFunctional\ManageLibraryRunsTest.zip`

## Test plan / results

- `ConsoleSaveAsDocumentLibraryTest` FAILS without the CommandLine.cs change (master's CommandLine.cs with
  the new test): `Expected:<Renamed>. Actual:<ManageLibraryRunsTest>` on the saved `Renamed.sky`
  (log: `ai/.tmp/sessions/20261208-cmdsaveas/test-before-fix.log`)
- With the fix: `ConsoleSaveAsDocumentLibraryTest`, `TestSaveDocumentLibraryAs`,
  `TestSaveDocumentLibraryAsLocked`, `TestSaveAsAlignmentTarget`, `ConsoleReplicateOutTest` all pass
  (`test-after-fix.log`)
- Whole `CommandLineTest` class: 49 tests pass (`CommandLineTest-class.log`)
- `CodeInspection` passes
- Not run: ReSharper inspection (`-RunInspection` / `tcinspect.ps1`), other languages

## Notes

- The `.sky` does not store the document library spec's name or path, only `document_library="true"`;
  the spec is derived from the `.sky` path at load. So the persisted stale reference is the precursor
  `LibInfo` library name (and an explicit "align to library" target, which the GUI test covers).
- The `.blib` file is copied byte for byte by both GUI and CLI; nothing inside it is renamed.

# Edit iRT Calculator adds spurious history entries for unedited peptides in a redundant iRT database

## Branch Information
- **Branch**: `Skyline/work/20261229_irt_spurious_history`
- **Base**: `master`
- **Created**: 2026-12-29
- **Status**: Complete
- **GitHub Issue**: [#5204](https://github.com/ProteoWizard/pwiz/issues/5204)
- **Module**: `skyline`
- **PR**: [#5209](https://github.com/ProteoWizard/pwiz/pull/5209) (approved by nickshulman; squash-merged 2026-12-30 as 7caad3c482)

## Objective

In a redundant iRT database, clicking OK in Edit iRT Calculator after editing any peptide also
appended a history entry for every unedited library peptide whose current iRT (the median of its
history) differed from its latest history entry. `LibraryGridViewDriver.GetHistoriesToAdd`
compared the unedited peptide's median against its latest history entry instead of against the
iRT the database had saved for it.

## Tasks

- [x] Regression test step in IrtRedundantDbTest (edit only PEP after PE has history [-50, -75, -150])
- [x] Watch it fail on master
- [x] Fix GetHistoriesToAdd: an unedited peptide whose iRT matches OriginalDb's saved iRT adds no history
- [x] Other iRT functional tests pass
- [x] CodeInspection
- [x] tcinspect.ps1
- [x] /code-review medium - one finding (compared against the last-opened database, not the target); fixed
- [x] PR #5209

## Regression Test

- **Test name**: IrtRedundantDbFunctionalTest (new step after "Change some more iRT values")
- **Test project**: TestFunctional
- **Fails on master**: yes - `Peptide PE history in database [-50, -75, -150, -75], expected [-50, -75, -150]`
- **Passes on fix**: yes - bin\staging\Debug\IrtRedundantDbFunctionalTest.log in C:\Dev\Leaks

## Progress Log

### 2026-12-29 - Session Start

* Every real change to a peptide that already has history (grid edit, AddLibraryIrt, paste and
  results import via AddToLibrary when redundant) goes through AddIrt, which records it in
  _newHistories. So a peptide not in _newHistories whose iRT still equals OriginalDb.ScoreSequence
  is unedited; other untracked changes keep the previous behavior.
* Red then green on IrtRedundantDbFunctionalTest; IrtFunctionalTest,
  IrtImportResultsFunctionalTest, IrtRemoveDuplicatesFunctionalTest, IrtDocumentFunctionalTest pass.

### 2026-12-30 - Merged

* Nick approved; all CI green; squash-merged as 7caad3c482. Closes #5204.

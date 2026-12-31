# Osprey Library Model page: fill the model list when shown, and fine-tune from a saved model

## Branch Information
- **Branch**: `Skyline/work/20261230_osprey_tune_saved_model` (in `C:\proj\pwiz`)
- **Base**: `master` (`36eaed8526`, the merge of #5196)
- **Created**: 2026-12-30
- **Status**: Completed
- **GitHub Issue**: none (found by the developer while testing #5196)
- **Module**: `skyline`
- **PR**: [#5214](https://github.com/ProteoWizard/pwiz/pull/5214) (merged 2026-12-31)

## Objective

Two defects on the Library Model page of File > Search > Osprey, reported by the developer:

1. The model combo was empty (one blank row) when the page was first shown, instead of
   "Default (AlphaPeptDeep)" with Add..., Edit current... and Edit list....
2. Choosing "Fine-tune a new model on these runs" set the combo to the default and disabled it, so a saved
   model could not be the start of a new fine-tune. Mike's team tunes from an existing model, including one
   that was itself fine-tuned.

## Root cause

- `CarafeModelCombo` fills its list on first use (each saved model's display name reads its file).
  `BuildLibraryDlg` calls `Load()` when the Carafe source is chosen; the Osprey wizard never called
  `OspreyLibraryModelControl.LoadModels()`. Tests did not see it because reading `Model` fills the list.
- `CarafeModelCombo.SetTuning` forced the default and disabled the combo by design ("chaining fine-tunes
  compounds their drift, so it is not offered"). Osprey and the command line already support it:
  `--model` with `--training-input` starts the tuning from that model (`OspreyHelpers.BuildCommandLine`,
  `Osprey/docs/20-command-line.md`), and `CarafeLibraryBuilder.GetTuningCommand` already passes the model.

## Tasks

- [x] `RunPeptideSearchDlg.EnterLibraryModelPage` calls `LoadModels()`
- [x] Removed `CarafeModelCombo.SetTuning`; the combo stays enabled and keeps its model while tuning
      (Osprey wizard and Build Library)
- [x] `RunPeptideSearchDlg.GetOspreyConfig` passes the chosen model when tuning too
- [x] Build Library's tuning page label says "the chosen model is tuned" (was "the pretrained models")
- [x] `TestOspreySearchTuning`: the combo is filled on page entry (4 items, default shown); with a saved
      model chosen, a fine-tune keeps it, the combo stays enabled, and the command line carries `--model`
      with `--training-input`. The search that runs still tunes the pretrained models, so scenario 2's
      tensors still match scenario 1's.
- [x] A fine-tune is refused when the chosen model is a file the run writes (`OspreyLibraryModelControl.
      ValidateTuningModel`): the document's `<doc>.model.zip` or the working folder's model in the wizard,
      `CarafeLibraryBuilder.WrittenModelPaths` in Build Library. From `/code-review medium`: three of its
      four findings were this one cause. `TestOspreySearchTuning` covers the wizard refusal.
- [x] Build, `TestOspreySearchTuning`, `TestBuildLibraryCarafeWizard`, `TestOspreySearch`, `CodeInspection`
      and full ReSharper inspection, zero warnings (`ai/.tmp/sessions/20261210-stubdisk/
      tune-saved-model-build3.log`, `tune-saved-model-inspect3.log`)
- [x] Training type check (`OspreyLibraryModelControl.ValidateTrainingType`, `OspreyAdditionalSettings.
      TRAINING_TYPE`): a fine-tune of a saved model is stopped with Skyline's message when the additional
      setting `tf` names one model. Called from `LeaveLibraryModelPage`, `PrepareRun` (a preset chosen later
      can change the setting; from the second `/code-review medium`) and `BuildLibraryDlg.CreateCarafeBuilder`.
      The developer chose this over enabling a choice that errors; making it work in CarafeSharp is #5215.
- [x] Model list made conventional (developer's direction): `CarafeModelList.GetDisplayName` is the assigned
      name with no file read (as spectral libraries, proteomes, iRT databases and isolation schemes do; only
      the enzyme list decorates names), `CarafeModelChoice.GetDisplayName`/`Summary` and their two resources
      removed, `CarafeModelCombo` creates its driver and loads the list in its constructor, `Load()` and
      `LoadModels()` removed. Both forms' selection-changed handlers check the combo field, since the first
      fill fires the event before it is assigned. The Edit list grid still reads each file for its columns.
- [x] PR #5214 opened

## Not done

- No run of Osprey tuning from a saved model in a Skyline test (it would add a second tuning run to the
  test); the Skyline side is checked at the command line.
- The Build Library refusals and the `PrepareRun` (preset) path of the training type check have no test.
- Full ReSharper inspection was last run before the unused-using removal and the `PrepareRun` check.

## Progress Log

### 2026-12-30 - Session Start

Changes made as listed above; build and tests running
(`ai/.tmp/sessions/20261210-stubdisk/tune-saved-model-build.log`).

### 2026-12-30 - PR opened

Commits `14fe938915`, `6fcc609e61`, `1ff651d47c`. Build 0 warnings; `TestOspreySearchTuning`,
`TestBuildLibraryCarafeWizard`, `TestOspreySearch`, `TestOspreyAdditionalSettings`, `CodeInspection` pass
(`ai/.tmp/sessions/20261210-stubdisk/tune-saved-model-build6.log`, `-build7.log`, `-build8.log`).
Follow-up issue #5215 filed for one-model tuning from a saved model in CarafeSharp.

### 2026-12-31 - Merged

PR #5214 merged as commit d48d755ad4. Shipped: the Library Model page's model list is filled when its form
is created and shows only assigned names; a fine-tune can start from a saved model in the search wizard and
Build Library; refusals for a model the run itself writes and for a one-model training type with a saved
model. Deferred: one-model tuning from a saved model in CarafeSharp (#5215). Not tested: the Build Library
refusals, the preset path of the training type check, and anything by hand in the UI.

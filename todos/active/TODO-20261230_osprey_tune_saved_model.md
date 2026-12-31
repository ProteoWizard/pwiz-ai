# Osprey Library Model page: fill the model list when shown, and fine-tune from a saved model

## Branch Information
- **Branch**: `Skyline/work/20261230_osprey_tune_saved_model` (in `C:\proj\pwiz`)
- **Base**: `master` (`36eaed8526`, the merge of #5196)
- **Created**: 2026-12-30
- **Status**: In Progress
- **GitHub Issue**: none (found by the developer while testing #5196)
- **Module**: `skyline`
- **PR**: (pending)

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
- [ ] PR

## Not done

- No run of Osprey tuning from a saved model in a Skyline test (it would add a second tuning run to the
  test); the Skyline side is checked at the command line.
- Review finding dropped: a training type of `ms2` or `rt` in the additional settings with a saved model
  fails when Osprey starts, with Osprey's own usage error. An advanced setting with an immediate, specific
  error; no page check added.
- The Build Library refusal has no test of its own.

## Progress Log

### 2026-12-30 - Session Start

Changes made as listed above; build and tests running
(`ai/.tmp/sessions/20261210-stubdisk/tune-saved-model-build.log`).

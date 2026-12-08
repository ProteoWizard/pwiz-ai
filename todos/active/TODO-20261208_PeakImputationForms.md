# Peak Imputation forms and a useful Impute Peak command

## Branch Information
- **Checkout**: `E:\Users\nicksh\git_e\sky_juan`
- **Branch**: `Skyline/work/20261208_PeakImputationForms` (from `master` @ `3bcb1a1472`)
- **Created**: 2026-12-08
- **Status**: Built, related tests pass; not committed
- **PR**: (none yet)
- **Module**: `skyline`

## Goal

Requested by Juan (support thread https://skyline.ms/home/support/announcements-thread.view?rowId=76340):
bring back a way to see what peak imputation does and to choose, per molecule and per replicate,
between the picked peak and the imputed peak, and to pick a different exemplary peak without
clicking every chromatogram.

The forms in the special build Juan used (`PeakImputationForm` in EditUI, on Nick's fork branches
up to `Skyline/work/20250311_PeakImputationWithMemoryImprovements`) were written for an earlier
imputation engine (`Model/Results/Imputation`, `PeakImputer`, `ConsensusAlignment`) that never
reached master. The new forms are written on today's `PeakBoundaryImputer`.

## Design

- **View > Live Reports > Peak Imputation** (`PeakImputationForm`): one row per molecule with
  results - exemplary peak, and counts of replicates whose peak is picked / imputed / user set /
  missing, plus how many picked peaks are outside the imputation tolerances.
- **View > Live Reports > Peak Imputation Replicates** (`PeakImputationReplicatesForm`): one row
  per data file of the molecule selected in the Targets tree - status, exemplary, picked peak and
  score, whether the picked peak is acceptable, imputed peak, current peak.
- Both are databound grids (customizable views, exportable) with buttons above:
  Use Picked Peaks, Use Imputed Peaks (both mark the peaks they change user-set so reintegration
  keeps them; Use Picked Peaks leaves peaks that are already the picked peak alone, so they can
  still be exemplary), Automatic Imputation (back to what import/reintegrate would choose, not
  user-set: puts back the picked peaks first, then imputes from the exemplary peak chosen among
  them, so peaks the user set earlier do not decide the exemplary peak).
  The replicates form also has Impute From This Replicate.
- **Edit > Integration > Impute Peak to All** (was "Impute Peak Boundaries", which re-ran the
  automatic imputation that import and reintegrate now always apply): uses the peak in the selected
  replicate as the exemplary peak for the selected molecules and sets every other replicate to its
  boundaries aligned with the imputation alignment. Peaks set are user-set.
- No document format change: choices are recorded as peak boundaries and UserSet.

## Code

- `Model/RetentionTimes/PeakImputation/ReplicatePeakImputation.cs` - per data file summary and status
- `Model/RetentionTimes/PeakImputation/PeakImputationEditor.cs` - applies choices; old
  `PeakBoundaryImputer.ImputePeak`/`ImputePeakBoundaries` removed
- `PeakBoundaryImputer`: caches best-scored peaks per molecule and batch (was recomputed for
  every data file, O(replicates^2) per molecule); public `AlignPeakBounds`, `IsAcceptable(PeakBounds, ...)`
- `Controls/Databinding/PeakImputationFormBase.cs`, `PeakImputationForm.cs`,
  `PeakImputationReplicatesForm.cs`, `PeakImputationActions.cs`
- Entities `MoleculePeakImputation`, `PeakImputationResult`; captions/tooltips added
- New audit log message types (appended to the end of `MessageType`)
- `ChangePeak` keeps the old UserSet when the new boundaries are equivalent (TRUE does not override
  REINTEGRATED), so the editor removes a peak before setting it when its UserSet has to change
- Fixed `SourcedPeakValue.FromSourcedPeak` never setting `Score` (ExemplaryScore column was always blank)

## Not done / possible follow-ups

- Chromatogram right-click menu item for Impute Peak to All (left out to avoid changing tutorial
  screenshots of that menu)
- ja / zh-Hans translations of the new strings
- Juan's q-value question (q-values are not recomputed for imputed peaks) - answer on the support board

## Testing

- `TestPeakImputationImport` extended to drive both forms and the Edit menu command
  (TestPeakImputation's data has no imputed peaks)
- `TestAllColumnCaptionsAreLocalized`, `TestAllColumnsHaveTooltips`, other `TestPeakImputation*`, CodeInspection

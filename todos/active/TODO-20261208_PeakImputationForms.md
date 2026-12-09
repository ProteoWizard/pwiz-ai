# Peak Imputation forms and a useful Impute Peak command

## Branch Information
- **Checkout**: `E:\Users\nicksh\git_e\sky_juan`
- **Branch**: `Skyline/work/20261208_PeakImputationForms` (from `master` @ `3bcb1a1472`)
- **Created**: 2026-12-08
- **Status**: Committed and pushed (`1978ddfab4`); no PR yet. Waiting for Juan to say which old feature he wants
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

## Handoff (2026-12-09)

### Done
- Branch pushed to origin: `Skyline/work/20261208_PeakImputationForms` @ `1978ddfab4`
  ("skyline: Added Peak Imputation forms and changed Impute Peak to use the selected replicate").
  No PR opened; `/code-review medium` not run yet.
- Feature preview installer published, version 26.1.2.342 built from `1978ddfab4`:
  https://proteome.gs.washington.edu/~nicksh/SpecialSkylines/FeaturePreviews/Skyline%20Peak%20Imputation.html
  (files `U:\public_html\SpecialSkylines\FeaturePreviews\Skyline Peak Imputation*`). Unsigned.
  Made by temporarily setting `ProductName` = "Skyline Peak Imputation" and `InstallUrl` =
  `https://proteome.gs.washington.edu/~nicksh/SpecialSkylines/FeaturePreviews/` in
  `pwiz_tools/Skyline/app.config`, running `pwsh -File pwiz_tools/Skyline/Executables/Installer/build.ps1`,
  copying the 5 output files from `pwiz_tools/Skyline/bin/installer`, then reverting app.config.
  Repeat the same steps for a new version (copy the .json last).
- Nick has not tested the build yet.

### Open question: which old feature does Juan want?
Juan's post names build 24.1.1.445 (34793db5c), but the screenshot he sent Nick earlier shows a
Peak Imputation form with Scoring model, Exemplary Cutoff (Score / P-value / Library q-value /
Percentile), Retention time alignment (Peak Apexes), Max peak width variation and Document-wide
statistics. That form is older than 445:
- Source: `pwiz_tools/Skyline/EditUI/PeakImputationForm.*` on nickshulman/pwiz branch
  `Skyline/work/20240517_SimplerPeakImputation` (built on the old `Model/Results/Imputation` engine:
  `PeakImputer`, `RatedPeak`, `ConsensusAlignment`, never merged to master).
- fa09ac2ed1 (2024-11-14) "Remove cutoff score types options" removed the Exemplary Cutoff choices;
  376bbc3ef6 (2025-01-29) "Remove document statistics" removed Document-wide statistics and Scoring model.
- Builds in `U:\public_html\SpecialSkylines\PeakImputation\Application Files` (git hash from the exe's
  ProductVersion): 23.1.1.505 through **24.1.1.311** (e124ed885, 2024-11-06) have the screenshot's form;
  24.1.1.325 and later lack the cutoff choices; 445 still has Results counts, Align all graphs,
  Overwrite manual peaks, Scope and Impute Boundaries.
- What that form did: the scoring model + cutoff decided which peaks were "accepted" (eligible to be
  exemplary); it previewed per-peptide counts (exemplary / accepted / need adjustment / need removal)
  before changing anything; Impute Boundaries applied to the selection or the whole document, or to one
  replicate from the grid.
- The new forms cover the counts, the picked-vs-imputed choice and choosing a different exemplary peak,
  but NOT a user-chosen score cutoff for exemplary eligibility. If that is what Juan wants, it could
  likely be added to the new Peak Imputation form on today's `PeakBoundaryImputer` (no old engine needed).

Nick is asking Juan for a screenshot of the specific old feature he wants.

### Support reply
A draft reply (download link, description of the new windows, q-value answer) was written in the
session but NOT posted: hold it until Juan answers, since its opening assumes the new forms are what he
wanted. Thread: https://skyline.ms/home/support/announcements-thread.view?rowId=76340
q-value answer, from the code: after Reintegrate, Detection Q Value / Z Score stay those of the model's
best peak in that replicate (`SetReintegratedPeak` in `TransitionGroupDocNode.cs`), even when imputation
replaces the peak; with "impute missing peaks only" + a q-value cutoff, a q-value above the cutoff means
"not detected in this run, imputed area is a measurement at the expected time".

### Local-only state on the original machine (E:\Users\nicksh\git_e)
- Fork branches fetched into private refs `refs/nick/*` in the sky_juan repo (delete with
  `git for-each-ref --format='%(refname)' refs/nick/ | xargs -n1 git update-ref -d`).
  On another machine fetch from https://github.com/nickshulman/pwiz instead.
- Old form source saved at `ai/.tmp/sessions/20261208-imputeforms/PeakImputationForm_e124ed885.cs`
  (not pushed; recreate with `git show e124ed885:pwiz_tools/Skyline/EditUI/PeakImputationForm.cs`
  after fetching the fork).

### Next steps
1. Wait for Juan's screenshot / answer; then decide whether to add an exemplary score cutoff
   (or other old-form features) to the new forms.
2. Nick to test the 26.1.2.342 preview build.
3. Post the support reply, revised to fit Juan's answer.
4. `/code-review medium`, then open the PR (title `skyline: Added Peak Imputation forms ...`,
   label `skyline`, "Requested by Juan.").
5. Follow-ups listed above (chromatogram context menu item, ja/zh-Hans translations).

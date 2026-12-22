# Peak Imputation forms and a useful Impute Peak command

## Branch Information
- **Checkout**: `E:\Users\nicksh\git_e\sky_juan`
- **Branch**: `Skyline/work/20261208_PeakImputationForms` (from `master` @ `3bcb1a1472`)
- **Created**: 2026-12-08
- **Status**: Committed and pushed (`c489b568a3`); no PR yet. Preview 26.1.2.356 published 2026-12-22 for Juan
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

<!-- BEGIN uncommitted notes found 2026-12-22 -->
> **Note added 2026-12-22:** everything from here to "End of the notes found uncommitted" was found as an
> uncommitted edit to this file. The session on 2026-12-22 did not write it and has not rechecked it. It
> appears to come from the 2026-12-10 session which made `c4eae0cd57`, `71dd207a9e` and preview 344. Where it
> says "uncommitted" or "not pushed", that is out of date: both commits are now merged and pushed.

## Session 2026-12-10: tried the forms on Juan's document

Juan's document is private: keep its name, run names, peptides and numbers out of this TODO,
commits and PRs. A PDF for Juan (screenshots, ideas, questions) is in Nick's local bug folder.

### Fixed (local, uncommitted until Nick approves)
- `ReplicatePeakImputation.GetStatus` called a peak "picked" when there was no picked peak. A replicate
  whose best peak fails the Reintegrate q value cutoff has no ReintegratedPeak; with "impute missing"
  Reintegrate gives it the imputed peak (`ReintegrateResultsHandler.GetBestPeak`), but the forms showed it as
  Picked and counted it as an "unacceptable picked peak". Now: a current peak without a picked peak is
  imputed (or user set). `UnacceptablePickedPeakCount` counts only replicates that have a picked peak, and
  `PeakImputationResult.PickedPeakAcceptable` is `bool?`, null without a picked peak (side effect: the grid
  shows it as True/False text instead of a checkbox).
- Existing tests pass in Release: TestPeakImputation, TestPeakImputationImport, TestPeakImputationRescore,
  TestPeakImputationWithBatches, TestDiaNnPeakImputation, TestAllColumnsHaveTooltips,
  TestAllColumnCaptionsAreLocalized.

### Found, not fixed (ideas sent to Juan as questions)
- **Molecules with no peak passing the cutoff in any replicate**: the document keeps no ReintegratedPeak
  for them, so `PeakBoundaryImputer.GetScoredPeaks` / `GetReplicatePeakImputations` fall back to
  OriginalPeak (import-time scores on a different scale). The forms then show a different exemplary and
  imputed peak than the one Reintegrate used (which came from `GetReintegratedPeaks`, the model's best peak
  regardless of q value), and Automatic Imputation would move those peaks. Options: keep the model's best
  peak (with its q value) in the document, or decide "picked" per document (model present) rather than per
  molecule. Also an option to not impute molecules detected in fewer than N runs.
- **Glycoforms are indistinguishable** in the Peptide column (unmodified sequence display); show the
  modified sequence by default in both forms.
- **Runs with a poor RT alignment** put the imputed peak outside the extracted chromatogram, so the
  replicate ends up Missing. Ideas: flag poor alignments, skip those runs, or fall back to the predicted RT.
- **AI connector grid ids (not a broken grid; usability, separate from this branch)**: grid verbs work with
  an empty grid id. But `get_controls` lists a databound grid as Type `DataboundGridControl` / Name
  `databoundGridControl`, and neither is accepted by `FindGrid` (`ToolsUI/UiElement.cs`), which matches only the
  inner `BoundDataGridView`; its error always names 'set_grid_text' (it looks the grid up by that action) even
  for get_grid_text / set_current_cell_address; and the MCP description "or null when the form has a single
  grid" leads callers to send the string "null". All from #4313 (a840067e8d).

### Session 2026-12-10 (later): Juan's answers, follow-up fixes
Committed locally (not pushed): `c4eae0cd57` (imputed peaks shown as picked) and `71dd207a9e`:
- A molecule whose best peak fails the q value cutoff in every replicate has no exemplary peak
  (`PeakBoundaryImputer.GetReintegratedPeaks` skips peaks over the cutoff; `GetScoredPeaks` returns null when
  `IsNotDetected`: q values present but no ReintegratedPeak). `ReintegrateResultsHandler.GetBestPeak` keeps the
  import-time best peak for such a molecule when imputing missing peaks (Juan's request).
- New `ImputationWarning` column on both forms: not detected, or N replicates where automatic imputation calls
  for the imputed peak but there is no peak (`ReplicatePeakImputation.ImputedPeakNotIntegrated`).
- Impute From This Replicate names the source replicate in the audit log
  (`imputed_boundaries_from_replicate`, `imputed_boundaries_peptides_from_replicate`).
- Tests passed (Release): TestPeakImputation*, TestDiaNnPeakImputation, TestAllColumnsHaveTooltips,
  TestAllColumnCaptionsAreLocalized, TestAuditLogLocalization, CodeInspection. The Reintegrate change was not
  exercised on Juan's data (his scoring model needs retraining) and has no test of its own.
- Preview 26.1.2.344 (`71dd207a9e`) published to the FeaturePreviews folder, same recipe as 342.

Cause of the poorly aligned runs (general, not dataset-specific): library alignment to an iRT calculator uses
`BiblioSpecLiteLibrary.GetAllRetentionTimes`, which takes the EARLIEST identification time per target per run,
then a non-robust least-squares line (`AlignmentTarget.PerformAlignment`, linear) over the standards. One early
identification of a standard skews the whole run. Open decision for Nick: make this robust (median time per
target, or outlier rejection in the linear fit) - it affects all library alignments, not just imputation.

Open question to Juan: an option for Automatic Imputation to choose the best candidate peak inside the imputed
boundaries before forcing them (he assumed it already did).

> **End of the notes found uncommitted.**
<!-- END uncommitted notes found 2026-12-22 -->

## Session 2026-12-21 / 22: merged the two lines, translations, two fixes, preview 356

### Merges (pushed)
- Previews 343 (`ef0b83cbab`) and 344 (`71dd207a9e`) were built from different lines. `d9a1399419` merges them:
  - from 343: one Peak Imputation window showing molecules or replicates (`PeakImputationReplicatesForm` is
    gone), the saved Exemplary choice, and document format 26.12. This replaces "No document format change" and
    the two-form description under Design.
  - from 344: the Imputation Warning columns, the "not detected" change, and the replicate name in the audit log.
    "Not detected" is not shown for a molecule which has an exemplary peak.
- **Do not give Juan 344**: it uses format 26.11 and cannot open documents saved by 343 or later.
- `e5307a2e6c` merges PR #5157 (Russian, German, French, Spanish) so that the previews are translated. #5157 is
  an open draft based on `Skyline/work/20261116_language_independent_audit_logs`, so this branch now also has that
  branch's audit log change and newer master commits. Merge later #5157 updates here too.
- The 81 imputation strings #5157 does not have were translated as drafts in de / fr / es / ru, marked for review.
  Most are still English in ja / zh-Hans.

### Fixed (pushed)
- `4da327213a`: opening a document without saved alignments recalculated every molecule's results once per library.
  `DocumentRetentionTimes.Equivalent` now ignores libraries in which nothing could be aligned and the median
  retention times. Also fixed the inverted null check in `AnyAlignments`.
- `c489b568a3`: Automatic Imputation needed two clicks when all of a molecule's peaks were user set.
  `ChangePeak` changes only the transitions while settings changes are deferred, so the exemplary peak was chosen
  from out of date precursor results. The same fix covers a chosen exemplary peak which had been moved.
  Reproduced and checked on real data; no permanent test covers it.

### Checked
- Release: TestPeakImputation, TestPeakImputationImport, TestPeakImputationRescore, TestPeakImputationWithBatches,
  TestDiaNnPeakImputation and CodeInspection pass with both fixes. TestPeakImputation, TestPeakImputationImport and
  TestKeyboardShortcutHelp passed in de, fr, es and ru after the merges, before `c489b568a3`.
- Not run: the full test suite, tutorial tests, and a look at the window in the new languages (labels may be cut off).
- The Perf and Tutorial tests fail on #5157 itself; cause not investigated.

### Preview 26.1.2.356 (published 2026-12-22, built from `c489b568a3`, unsigned)
- Same recipe as 342, but there are now 6 files to copy (a NoNetRuntime zip was added), .json last.
  `Test-Installer.ps1` passed on the main installer.

### Open
- Decision for Nick: should Impute From This Replicate also set the exemplary peak, so that the other replicates
  show Imputed instead of User set? Reintegrating could then replace those peaks.
- The buttons say nothing when there is nothing to change.
- Clicking Automatic Imputation again can change the document (probably adding undo and audit log entries)
  although no peak changes.
- Opening a document without saved alignments is still slow the first time; it is faster once saved.
- The reply to Juan's latest questions has not been sent.

### Next steps
1. Nick to decide the open question above, then reply to Juan with the link to preview 356.
2. Review the draft translations and look at the window in the new languages.
3. Decide how this branch reaches master, given that it contains #5157 and its base branch.
4. `/code-review medium`, then open the PR (title `skyline: Added Peak Imputation forms ...`,
   label `skyline`, "Requested by Juan.").
5. Follow-ups listed above (chromatogram context menu item, ja/zh-Hans translations).
6. Still undecided from before: an exemplary score cutoff, or other features of the old form.

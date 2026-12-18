# Osprey model diagnostics: Model tab for per-run first-pass models

## Branch Information

- **Branch**: `Skyline/work/20261215_osprey_model_tab_per_run` (`C:\proj\pwiz` on BRENDANX-UW8), local
- **Base**: `master` at 5d9eedd4c6 (#5153, merged 2026-12-14)
- **Created**: 2026-12-15
- **Status**: Completed
- **PR**: [#5162](https://github.com/ProteoWizard/pwiz/pull/5162) (merged 2026-12-18)
- **Module**: `osprey`

## Goal

The Model tab of the `--model-diagnostics` report was written for one analysis-wide linear SVM. The
pipeline now trains one first-pass model per run (gradient-boosted trees by default) in PerFileScoring,
and the tab is empty: "0 features", "Model table unavailable", training-set cards n/a. Screenshot of the
tab before this work: `C:\proj\ai\.tmp\sessions\20261129-tdp43-uw8\model-slide-float82.png`.

Wanted: a run selector showing one model per run, and a summary over all runs.

## Root cause

`FirstPassFdrTask` scores with `scoresPrecomputed: true`, so nothing is trained there, the captured
`FeatureContributions` is always null, and `ModelView` is null in both the in-flight report and
`FoldDiagnosticsOnly`. The analysis-wide model file was removed when models became per-run. Feature
vectors are not on disk after PerFileScoring (the scores parquet is a stub), so a later process cannot
recompute anything about a run's model from its rows.

## Design

Follows doc 00 P16 (the report is a derived view over durable artifacts, the same whether the flag was
given up front or later) and P17 rule 1 (a per-run product belongs to the fan-out).

- Each run saves a `RunModelSummary` inside its `<stem>.1st-pass.model.json`, with or without
  `--model-diagnostics`: the run's `FeatureSums` (rows standardized by the run's own model, protein-best
  column included; about 34 KB binary, base64 in the JSON beside a ~5 MB model), the model's passing
  target count, and each feature's targets-passing-alone count. The two counts are what the safeguard
  (`ChooseFallbackFeature`) already computed and discarded. Optional additive field; no schema bump;
  an older or damaged summary loads as null and never fails the model's load.
- The feature sums are reduced in fixed 65,536-row chunks merged in chunk order, so the floating-point
  sums do not depend on the thread count.
- `ModelDiagnosticsData.ModelView.FromRunModels` builds the tab from the run model files alone: pooled
  feature rows and distributions, plus one `RunModelRow` per run (`modelRuns` in the report JSON). Runs
  are loaded one at a time. All-or-nothing: if any run lacks a summary the tab keeps its note, because
  a tab over some runs would describe another population.
- Tree importance is split share: the fraction of the fold ensembles' splits made on the feature. The
  saved ensemble carries no split gains. Linear models show contribution percent and coefficient.
- Page: a Run dropdown with Prev/Next on the Model card ("All runs (summary of N)" then each run). A
  run's table: feature, split share, targets alone (count and share of the model's count), mean gap; red
  where a feature alone passes more than the model. Summary: median with range across runs, the models'
  median passing count, and how many runs were scored by a single fallback feature.

## Limits

- Per-feature distribution plots: pooled in the Summary view, the run's own when a run is selected. Above
  100 runs (`MAX_RUNS_WITH_HISTOGRAMS`) the per-run ones are left out of the page and every view shows the
  pooled plot (page size at 446 runs). The plots come from the saved summaries, not the feature Parquet.
- Training-set analysis (fold ROC, permutation importance, correlation) stays off for per-run models;
  the page now says so in place of "written by a build that did not record its training sets".
- Model files written before this change have no summary; the tab needs the runs scored again.

## Files

- New: `Osprey.FDR/RunModelSummary.cs`, `Osprey.FDR/ModelDiagnostics/ModelDiagnosticsData.RunModels.cs`
- Changed: `Osprey.FDR/PerFileFirstPassModel.cs`, `Osprey.FDR/RunFirstPassModel.cs`,
  `Osprey.Tasks/FirstPassModelIO.cs`, `Osprey.Tasks/FirstPassFdrTask.cs`,
  `Osprey.Tasks/ModelDiagnostics/ModelDiagnosticsReport.cs`, `model-diagnostics-template.html`,
  `Osprey.FDR/ModelDiagnostics/ModelDiagnosticsData.ModelView.cs`, `Osprey.Test/FirstPassModelIoTest.cs`

## Remaining

- [x] Build, tests, inspection (`Build-Osprey.ps1 -RunTests -RunInspection`): 679/679, inspection clean
- [x] Run a small real dataset with `--model-diagnostics` under both classifiers (below)
- [ ] Render the single-run view and a run's own feature distribution in a browser (only Summary was rendered)
- [ ] Exercise the fallback marking and the over-100-runs path on real data (mock data only so far)
- [x] Commit: `d1b271c579` (Model tab), `913e6653b1` (placement estimators), merge of master `acd0022714`
- [ ] Check the SubsetPipelineTest report comparisons between the up-front and later arms (P16)
- [ ] Measure the cost of the feature-sums pass per file (one standardize pass over the run's rows)
- [x] `/code-review medium`, then PR (`osprey: ` prefix, label `osprey`)

## Progress Log

### 2026-12-15

Root cause identified, design agreed, code and tests written on the branch. Nothing compiled yet.

### 2026-12-15 - Built and run on Stellar, GBDT and SVM

The tab opens on "Summary (N runs)" and each run is chosen from the Run list, as asked. Per-run feature
distributions added (100-run cap). Gate: 679/679 tests, inspection clean. Stellar, 3 mzML, 8 threads,
snapshot `D:\test\osprey-runs\_bin\modeltab2`, script `ai/.tmp/sessions/20261129-tdp43-uw8/run-model-tab.ps1`:

| `OSPREY_FDR_MODEL` | Report | Model targets at 1% per run | Wall |
|---|---|---|---|
| `gbdt` | `D:\test\osprey-runs\model-tab-20261215\gbdt\output.model-diagnostics.html` | 37,059 / 37,120 / 37,484 | 761 s |
| `svm` | `D:\test\osprey-runs\model-tab-20261215\svm\output.model-diagnostics.html` | 33,956 / 33,844 / 34,111 | 1039 s |

Both exit 0, no script errors in headless Chrome, no run on the fallback feature, split shares and
contributions sum to 1, each run's histograms sum to the pooled one (724,036 targets). Wall times were
taken while an 82-file run shared the machine. "Targets alone" is 0 for 56 of 66 features: it is the
safeguard's own count (higher taken as better, at 1%), and the page says so.

### 2026-12-17 - Prepared for a PR

82-file SEA-AD run with the standard library: 82 per-run models in the tab, none on the fallback feature
(`D:\test\osprey-runs\sea-ad\runs\mdiag\seaad-82files-libdecoy-r1.0-default-mdiag-std\out.model-diagnostics.html`).
Master (00dc9fbc19, no Osprey changes) merged in; gate rerun on the merge: 679/679, inspection clean.

Known gaps carried past this PR: the "Final training set - ROC" and "Feature correlation and grouped
contribution" cards never show data (training-set analysis is collected only for the analysis-wide SVM
path, `PercolatorEngine.cs`; `PerFileFirstPassModel.cs` forces it off) - collect for one representative
run or remove the cards, undecided. The Summary tab null-alignment check declines on SEA-AD GBDT scores
(Ashman's D 1.93 / 1.82 against a floor of 2.0); a decline, not an alarm.

### 2026-12-18 - TeamCity build 4315541 failed on the diagnostics regression data; fixed

Osprey Perf/Regression on `pull/5162` at `d8238f9abe`: 3 legs failed (reported as 46 PASS / 9 FAIL because
each is counted three times), all "mode1b (diagnostics vs golden)" with 1 issue, on StellarLibDecoy,
StellarGenDecoyEntrap and Astral. Every other leg passed, including every blib comparison and the FDR
sanity bounds. Cause: the three `osprey-regression.data/*/diagnostics.tsv` files pinned `featureCount` at
0, which recorded the empty Model tab this branch fixes. Set to 66 (Stellar, both) and 71 (Astral) in
`cd5becf251`, pushed.

The TeamCity log does not print the issue text and the lane logs are not artifacts, so the cause and the
values are inferred: `featureCount` is the only model-derived metric, 66 is what the Stellar GBDT run of
2026-12-15 reported on the same three mzML, and 71 is what the 82-file SEA-AD (Astral, HRAM) run reported.
Unit resolution has no MS1 features, which accounts for the 5. Not yet confirmed by a rerun.

### 2026-12-18 - Merged

PR #5162 merged as commit a3a3da21c9. TeamCity Osprey Perf/Regression build 4316700 passed on `cd5becf251`,
which confirms the `featureCount` values of 66 (Stellar) and 71 (Astral). Shipped: the per-run Model tab
(Summary plus run selector, per-run feature distributions up to 100 runs), the run model summary saved in
each `<stem>.1st-pass.model.json`, and the protein-placement FDP estimators of the protein boost TODO
(scope 1 and 2), which shared the branch.

Deferred, not done in this PR (the unchecked items above): rendering the single-run view in a browser,
the fallback marking and over-100-runs path on real data, the SubsetPipelineTest comparison of the
up-front and later arms, and the cost of the feature-sums pass. Also open: the "Final training set - ROC"
and "Feature correlation and grouped contribution" cards show no data for per-run models (collect for one
representative run, or remove the cards - undecided), and the Summary tab null-alignment check declines on
SEA-AD GBDT scores. The protein boost TODO stays active for its scope 3-7.

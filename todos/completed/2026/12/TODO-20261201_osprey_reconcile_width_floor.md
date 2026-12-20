# TODO-20261201_osprey_reconcile_width_floor.md

## Branch Information
- **Branch**: `Skyline/work/20261201_osprey_reconcile_width_floor`
- **Base**: `master`
- **Created**: 2026-12-01
- **Status**: Completed
- **Module**: `osprey`
- **PR**: [#5099](https://github.com/ProteoWizard/pwiz/pull/5099) (merged 2026-12-20)

## Objective

Stage 6 reconciliation keeps a peak whose apex is at the consensus RT whatever its boundaries. On weak
signal the CWT boundary walk often stops early (narrow zero-crossings of the median wavelet response, or
the valley guard), so the kept peak can be much narrower than the same peptide's peak in other runs.
Skyline subtracts background at the window edges, so a window with its edges on the peak loses 25-40%
of its area, and the extra variance shows up as higher peptide CVs than DIA-NN on the same data.

Fix: a width floor. Any reconciled peak (kept or re-picked) narrower than the consensus median peak
width is widened around its own apex, on the short side(s) only:
`start = min(start, apex - w/2)`, `end = max(end, apex + w/2)`, w = consensus MedianPeakWidth.

## Evidence (multi-batch CSF EV experiment, 127 runs, Osprey a9ce22cf5 vs DIA-NN 2.6.1)

Simulated in Skyline by re-integrating the original osprey.blib boundaries with the floor applied, then
PRISM. Control-sample median CV %, corrected (raw in the logs):

| | Peptide Ref | Peptide QC | Protein Ref | Protein QC |
|---|---|---|---|---|
| DIA-NN | 29.9 | 30.8 | 17.2 | 18.8 |
| Osprey | 36.8 | 38.3 | 18.4 | 20.9 |
| floor 0.6 | 32.7 | 33.9 | 16.6 | 18.5 |
| floor 0.8 | 30.2 | 31.4 | 15.3 | 17.4 |
| floor 1.0 | 29.6 | 30.8 | 14.9 | 17.0 |
| **Osprey rerun with this branch** | **28.3** | **29.7** | **14.6** | **16.3** |

The rerun row is a real Stage 6-7 rerun (PerFileRescoring + SecondPassFDR from the original
Stage 1-5 artifacts), its blib boundaries imported into the experiment's Skyline documents, then PRISM.
Identifications: 39,424 peptides (was 39,425), 3,519 protein groups (same), 47,287 precursors
(was 47,295). Run-level detections -2.2% (3,467,838 -> 3,392,847 of 6,003,920 run x precursor pairs).
Precursor CVs on the 43,970 precursors shared with DIA-NN: Osprey's CV is at or below DIA-NN's for
48-52% of precursors (was 36-37%). The precursors Osprey detects in at most 2 of the runs are still
2.6-5.6 CV points worse than DIA-NN (originally 12-14).

Chosen fraction: 1.0 (`ReconciliationPlanner.MIN_PEAK_WIDTH_FRACTION`).
Scripts and logs are on the developer's machine with the (unpublished) experiment.

## Implementation

- `ReconcileAction.WidenPeak` - a kept peak with widened boundaries; decided in planning (no CWT
  candidate needed), so it is not a move and skips `CwtCandidateRecompute`.
- `ReconciliationPlanner.SelectMoves` collects widenings; `DetermineAction` widens a narrow re-pick.
- `ReconciliationFile` v5: `widen_peak_actions`. Hydrated back into the rescore targets on resume.
- `RunReconciliationPlanner`: `RescorePlan.Widenings`, written in both the partial and complete plan.

## Progress

- [x] C# change, unit tests (`TestReconciliationWidthFloor`, round-trip of `widen_peak_actions`)
- [x] Full Osprey test suite (668 passed, net10.0 Debug, `dotnet test`)
- [x] CSF EV experiment rerun from Stage 6, Skyline
      docs, PRISM, compare with DIA-NN
- [x] Standard datasets, old vs new (`ai/scripts/Osprey/QuantPrecision/`):
      precursors -0.3 to -0.8%, peptides and protein groups unchanged, entrapment FDP unchanged
      (StellarLibDecoy 0.17%, GenDecoyEntrap 0.29% at q 1%). PRISM peptide CV Stellar 12.9 -> 12.1%,
      Astral 15.6 -> 12.6% (MS2 only, window = Osprey calibrated |mean| + 3 SD)
- [x] regression.ps1 on all four datasets: only the golden comparisons fail (pass-2 differences);
      resume, HPC chain, warm, FDRBench and fragment-release legs pass
- [x] Refresh goldens (`regression.ps1 -CreateGolden`)
- [x] PR [#5099](https://github.com/ProteoWizard/pwiz/pull/5099)
- [ ] Rust companion PR in maccoss/osprey (parity rule)

## Notes

- First run of the rerun: 22,467 widened peaks besides 1,154 re-picks and 4,738 imputations;
  rescored peaks per run go from ~5,900 to ~28,400.

## Progress Log

### 2026-12-20 - Merged

PR #5099 merged as commit ff05119e42. Shipped: the consensus peak-width floor (`ReconcileAction.WidenPeak`,
`widen_peak_actions` in reconciliation.json v5), with goldens refreshed. Before merge the branch was
updated from master and three review points were settled:

- A widened peak is rescored on its assigned range, as forced integration is, so its apex is the most
  intense point of the reference XIC inside the widened boundaries and can move by up to one consensus
  half-width. No apex pinning. Docs 10 and 11 and the `WidenPeak.ApexRt` comment were corrected.
- The reconciliation file format version is now a term (`;reconfile=`) of the PerFileRescoring and
  SecondPassFDR validity keys, so a run rescored under an older plan is redone on resume.
- `Regression/BlibGolden.ps1` suppresses CS1701 in its `Add-Type` call. Without it the Perf/Regression
  gate stopped at staging on TeamCity agents whose PowerShell runs on .NET 9 or later.

Gates on the merged head 9923b3533c: 680 unit tests, local `regression-parallel.ps1 -Dataset All`
49 PASS / 0 FAIL, TeamCity Perf/Regression build 4319195 green.

Deferred: the Rust companion PR in maccoss/osprey (the width floor is C#-only, recorded in
DIVERGENCES.md). Not done, optional: a Stage 7 log count of widened rows whose apex moved.

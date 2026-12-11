# Remove the run-level peptide q-value from Osprey

**Status**: Active since 2026-12-10 (SKYLINE-DEV6, Brendan). Committed 2026-12-11 as 289bd82966, with
master (the #5133 squash bd4c35432a) merged in as 74f7e77e39. All local gates green; PR not yet opened.
**Branch**: `Skyline/work/20261210_osprey_run_precursor_q` (was stacked on #5133, which merged
2026-12-11; the PR now targets master), checkout `C:\proj\pwiz`
**Module**: `osprey`
**Related**: [TODO-20261210_osprey_stub_disk.md](../completed/2026/12/TODO-20261210_osprey_stub_disk.md) (the disk-space work
this came out of; the run peptide q was ~11 MB of a ~100 MB CHS stub).

## Why

Osprey kept five q-values per library entry: run precursor, run peptide, experiment precursor,
experiment peptide and experiment protein. Brendan's reasoning (2026-12-10):

- Experiment-wide and protein-level q-values answer real FDR accumulation (more runs, longer proteins),
  and DIA-NN and Spectronaut both compute them.
- Precursor-to-peptide roll-up is a very limited dimension in bottom-up data: charge 2 dominates and
  charges other than 2 and 3 are rare. Neither DIA-NN nor Spectronaut reports a run-level peptide q, and
  EncyclopeDIA keys its per-run q on sequence + charge + file.
- At the experiment level a peptide q is fine, since it does not scale with run count. At the run level
  there is no reason to keep a second one.
- The blib's single per-run q being max(run precursor q, run peptide q) "seems odd and wrong": it is not
  a calibrated value and not what the column advertises.

## What the run peptide q was used for, and what replaces it

| Use | Before | After |
|---|---|---|
| Per-run pass counts in the log | run q at `--fdr-level` | run precursor q |
| First-pass protein FDR detected peptides | run peptide q <= run FDR | any precursor of the peptide with run precursor q <= run FDR |
| Protein FDR peptide "best q" | min run peptide q over rows | min run precursor q over the peptide's rows |
| First-pass retained set | run peptide q <= compaction FDR, or protein q | run precursor q <= compaction FDR, or protein q |
| Consensus RT voting | run precursor q AND (run peptide q OR protein q) | run precursor q (the protein-rescue parameter is gone) |
| Gap-fill targets, reconciliation moves | min of 4 q-values | min of run precursor, experiment precursor, experiment peptide |
| Experiment q floor | min over runs of max(precursor, peptide) | min over runs of run precursor q |
| Blib per-run q and ID line | max(precursor, peptide) | run precursor q |
| Pass-2 transfer | two score-to-q tables per run | one |
| Single-file experiment peptide q | clone of the run peptide q | the experiment peptide competition's own value |
| `--fdr-level` | selected at run and experiment level | selects at experiment level only |

Brendan suggested a proxy (min run precursor q over the peptide's precursors) for the places that used the
run peptide q. It reduces to the table above in every gate except the retained set and gap-fill, where it
would keep a weak second charge state in play when its sibling passes. The prototype measured the strict
variant (no proxy) and found no loss, so the strict variant is what is implemented.

## Prototype measurement (2026-12-10, strict variant, vs master goldens)

`regression-parallel.ps1 -Dataset All` with the run peptide q set equal to the run precursor q; logs in
`C:\proj\pwiz\pwiz_tools\Osprey\TestResults\regression-lane-*-20261210_190124.log`.

| | Golden | Prototype |
|---|---|---|
| Astral experiment targets | 135,557 | 135,561 |
| StellarLibDecoy experiment targets | 40,941 | 40,942 |
| StellarGenDecoyEntrap accepted | 41,303 | 41,342 |
| Astral run-level detections at 1% | 145,834 | 147,689 |
| StellarLibDecoy run-level detections | 44,688 | 45,012 |
| StellarGenDecoyEntrap run-level detections | 45,667 | 46,152 |

Entrapment FDR sanity bounds PASS on both entrapment datasets; StellarGenDecoyEntrap experiment FDP
0.290% -> 0.295% at a reported 1%. All mechanics legs passed; the 14 failures were golden comparisons.

## File format changes

- Stub `<stem>.scores.parquet` and `scores-reconciled.parquet`: no `run_peptide_q` column.
- `FdrScoresSidecar`: v9 -> v10, record 36 -> 28 bytes (entry_id, score, run_precursor_q, apex_rt @20).
  `Regression/FdrSidecars.ps1` and `Regression/OspreyStubReader` follow; the fused cross-impl comparison
  no longer compares Rust's `run_peptide_qvalue`.
- Training export: `run_peptide_q` column dropped, `TrainingExportParquet.FORMAT_VERSION` 3 -> 4 (readers
  still accept 1-3; CarafeSharp never read the column).

## Gates run (2026-12-10 / 11, SKYLINE-DEV6)

- Unit tests: 665/665 (Release), also after the master merge. Four tests deleted with the behavior they
  tested (run q level selection, consensus protein rescue, the max-of-two floor, the diagnostics passing
  set switching by level). CarafeSharp 111/111, with a read-back case added for a format 3 export.
- Goldens regenerated (`regression-parallel.ps1 -Dataset All -CreateGolden`); the diff equals the prototype
  numbers above. Then `regression-parallel.ps1 -Dataset All`: 49 PASS / 0 FAIL in 58 min.
- Perf gate (Stellar, 3 reps): PASSED, total +0.3%.
- Inspection: 232 warnings, this machine's baseline.
- CHS 3 files (`...-runq-20261211_054432`): stubs 81.3 / 87.5 / 88.3 MB against 91.7 / 98.5 / 99.4 for
  #5133 (about -11%) and 52.0 / 62.9 / 60.3 for DIA-NN's `.quant`. Blib 43,111 precursors against 43,107.
- `/code-review medium`: three minor findings, all fixed (ja / zh-Hans text of
  `_reconciliation_compaction_fdr`, two unused parameters, stale comments and doc 10 lines). Regression and
  perf gate were run before these fixes; unit tests and inspection after.

## Open items

- [ ] PR against master (`osprey` label), then ask before the TeamCity Perf/Regression gate
- [ ] Follow-up, not this PR: whether the retained-set gate should use an experiment-level q (Brendan's
      question 2026-12-10); needs a count of retained precursors vs those with experiment q <= 1%
- [ ] Follow-up, not this PR: drop the experiment peptide q-value too, leaving three levels (run precursor,
      experiment precursor, protein). Brendan's proposal 2026-12-10; email sent to Mike 2026-12-11 asking
      for his view ("Osprey q-values: proposing we drop the peptide level"). Percolator and Proteome
      Discoverer pool to the peptide, DIA-NN and Spectronaut to the precursor; none reports both. Takes
      `PeptideQValue` / `PeptidePep` out of the blib and retires `--fdr-level`. Prototype first (alias
      experiment peptide q to experiment precursor q, run the regression) and send Mike the numbers.

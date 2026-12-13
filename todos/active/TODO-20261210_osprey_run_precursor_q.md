# Remove the run-level peptide q-value from Osprey

**Status**: PR #5134 CLOSED unmerged 2026-12-13 (see the last entry). Was: active since 2026-12-10 (SKYLINE-DEV6, Brendan). Committed 2026-12-11 as 289bd82966, with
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

## Which experiment-level q to keep: precursor or peptide (2026-12-11 / 12)

Mike's reply (2026-12-11) to the proposal above: keep the peptide. "All DDA tools are PSM, Peptide, and Protein.
EncyclopeDIA is done at the peptide level. All of our quantities from Skyline and downstream are on the peptide
level ... Otherwise we have a peptide quantity and multiple precursor detection q-values. I think the precursor
is more of the odd ball out. In all of proteomics I think it is just DIA-NN and Spectronaut."

Brendan's revised position (2026-12-11): three q-values, and no level carries both a precursor and a peptide q:
(1) per-run precursor q, the peak's q, the equivalent of a PSM; (2) experiment-wide peptide q; (3) experiment-wide
protein q. So the experiment precursor q is the one to drop, and `--fdr-level` goes with it. Skyline should not
need UI for four cut-offs. The run-level value is an either-or for Mike, in two places:
- `.scores.parquet` keeps the run precursor q (what #5134 does). A run peptide q can be computed from it later;
  the reverse is not possible.
- The `.blib` run q is the detection q Skyline reads ("was this element detected in this sample?"). Whether the
  element is the precursor or the peptide is the question put to Mike. Skyline mProphet uses the peptide: one q
  for every charge state and label type of a modified sequence, with matched integration boundaries.

Facts checked for the reply:
- Osprey already forces matched boundaries across the charge states of a peptide in a run:
  `MultiChargeConsensus.SelectRescoreTargets` (Stage 6 phase 1, `docs/09-multi-charge-consensus.md`) re-scores a
  charge state whose apex is away from the leader's at the leader's apex and bounds, and
  `SecondPassFdrTask.BuildSharedBoundaries` reports one RT window per peptide per run in the `.blib`.
- EncyclopeDIA (source read at v1.12.31, `c2dd918`): Percolator is always run with `--results-peptides`; the PSM id
  carries the charge but the pin `sequence` does not; the elib `peptidescores` holds the global peptide q and
  `proteinscores` the protein q; `PeptideQuantExtractor.findTargetPSMData` keeps only the charge of the peptide's
  best PSM. Two q-values, one precursor per peptide.

### Cost of gating on the experiment peptide q (`--fdr-level peptide` against the default `precursor`)

Counted from each run's `.blib` (`RefSpectra` rows), 1% everywhere, `--protein-fdr 0.01`. Entrapment is classified
from the pairing manifest; FDP is the combined estimate 2E/(T+E).

**Stellar entrapment (3 files) and Astral (3 files), six Percolator seeds each** (`OSPREY_FDR_SEED` 1-5 and the
default 42), exe `D:\test\osprey-runs\_bin\entryid-delta`, runs `D:\test\osprey-runs\fdr-level\{entrap,astral}-<level>`
(seed 42) and `...\fdr-level\seeds\<name>-<level>-s<N>`. Mean over seeds (sd); the difference is paired by seed.

| | Precursor gate | Peptide gate | Difference |
|---|---|---|---|
| Stellar precursors | 41,741 (171) | 41,286 (161) | -455 (sd 54, range -370..-516), -1.09% |
| Stellar peptides | 38,405 (154) | 37,950 (145) | -455 (54), -1.18% |
| Stellar second charge states | 3,336 | 3,336 | 0 (one seed -1) |
| Stellar protein groups at 1% | 4,991.5 | 4,988.0 | -3.5 |
| Stellar entrapment precursors | 89 (17) | 76 (13) | -13 (range -6..-19) |
| Stellar measured FDP, precursors | 0.43% | 0.37% | -0.06 points (range -0.03..-0.09) |
| Astral precursors | 135,780 (308) | 134,346 (278) | -1,434 (sd 128, range -1,280..-1,649), -1.06% |
| Astral peptides | 115,724 (246) | 114,293 (219) | -1,432 (129), -1.24% |
| Astral second charge states | 20,056 | 20,053 | -2.7 (range 0..-5) |
| Astral protein groups at 1% | 9,013.5 | 8,994.3 | -19.2 |

**CHS, 12 files (plate 0059)**, library `target+decoy+entrapment-20260817-single-peptide`, PR #5127 build, one seed.
Precursor arm: tonight's 64 GB arm A (`...-5127-A-rawdefault-20261211_173959`). Peptide arm: resumed from arm A's
per-run stubs with `Run-Chs.ps1 -FdrLevel peptide -LinkFrom <arm A>` (8.0 min; "12 of 12 files already have
up-to-date first-pass intermediate files"), `chs-12files-libdecoy-r1.0-default-fdrpeptide-night-12pep`.

| | Precursor gate | Peptide gate | Difference |
|---|---|---|---|
| Precursors | 50,568 | 49,941 | -627, -1.24% |
| Peptides | 45,365 | 44,738 | -627, -1.38% |
| Second charge states | 5,203 | 5,203 | 0 |
| Entrapment precursors | 219 | 190 | -29 |
| Measured FDP, precursors | 0.87% | 0.76% | -0.11 points |

What the numbers say:
* The peptide gate costs 1.1-1.2% of precursors on all three datasets, and the size is stable: the paired
  difference is several sd from zero, though the count itself moves 0.2-0.4% from seed to seed.
* Its output is a strict subset of the precursor gate's (compared precursor by precursor on the seed-42 Stellar
  and Astral runs and on CHS). Nothing is gained, and every lost precursor belongs to a peptide that is lost
  entirely; of 2,424 lost peptides across the three, all but one (Astral) had one charge state. The count of
  second charge states barely changes in any seed. (`gate-diff.py`, `chs-compare.py`.)
* What is lost is enriched for entrapment: 2.9% of the lost Stellar precursors and 4.6% of the lost CHS
  precursors are entrapment, against 0.2% and 0.4% of everything reported. Measured FDP falls.
* Reason: the peptide q counts each peptide once, by its best precursor. A target peptide with two charge
  states counts once instead of twice, while decoys do not pass with two, so at a given score the target count
  falls and the decoy count does not, and q rises. Checked by emulating both competitions from the Stellar
  seed-42 run's first-pass stubs (`gate-mechanism.py`; best score per entry over runs, then per modified
  sequence; not Osprey's own q code): at the score where the precursor-level q reaches 1% there are 39,924
  targets and 399 decoys; counted by peptide the same score has 36,738 targets (8.0% fewer) and still 399
  decoys, a ratio of 1.086%. Moving to the score where the peptide-level ratio is 1% drops 0.98% of the
  precursors, which is the size of the measured loss.
* A resumed peptide arm re-uses every per-run stub: `--fdr-level` is not part of the stub's validity.
* The model-diagnostics FDP views are drawn against the precursor q whichever level is chosen; they would need
  to follow the peptide q if it becomes the only experiment-level value.

**CHS plate 0059, 86 files** at both levels, same library and build as the 12-file pair, one seed. Precursor arm
`chs-86files-libdecoy-r1.0-default-night-plate-prec` (`-ParallelFiles 2`, 02:04-09:03 on 12/12, 419.3 min, exit 0;
experiment stages about 45 min of that). Peptide arm `chs-86files-libdecoy-r1.0-default-fdrpeptide-night-plate-pep`,
resumed from the precursor arm's stubs ("86 of 86 files already have up-to-date first-pass intermediate files"),
49.2 min, exit 0. Counts from `out.blib` (`chs-compare.py`), protein groups from `run.log`.

| | precursor gate | peptide gate | diff |
|---|---|---|---|
| Precursors | 60,758 | 60,027 | -731 (-1.20%) |
| Peptides | 54,133 | 53,402 | -731 (-1.35%) |
| Second charge states | 6,625 | 6,625 | 0 |
| Peaks (precursor x run) | 5,217,760 | 5,155,522 | -62,238 (-1.19%) |
| Entrapment precursors | 250 | 216 | -34 |
| FDP, precursors (2E/(T+E)) | 0.823% | 0.720% | |
| FDP, peptides | 0.924% | 0.809% | |
| Protein groups at 1% (see note) | 53,479 | 53,402 | -77 |

Note on protein groups: the `20260817-single-peptide` library gives every peptide its own protein accession
(`sp|Q04726_pep00087|TLE3_HUMAN` in the library, `PP0000001` in the pairing manifest), so parsimony makes one group
per peptide (54,133 groups from 54,133 peptides) and the "protein" FDR is a second peptide-level cut. These counts
say nothing about protein inference and must not be quoted as protein results; the same holds for the CHS 12-file
runs. Only the Stellar and Astral protein-group numbers above are real protein groups.

The peptide-gate list is again a strict subset (0 gained); all 731 lost are single-charge peptides; 34 of the 731
(4.7%) are entrapment against 0.41% of the precursor-gate list. The loss at 86 runs (1.20%) is the same size as at
12 runs (1.24%) and 3 runs (1.06-1.09%): it does not grow with the number of runs.

SEA-AD inputs are not on DEV6 (only the library); a SEA-AD pair needs another machine.

**Direction discussed with Brendan (2026-12-12 morning), pending Mike's answer; nothing implemented:**

* Keep both experiment-level q-values (precursor and peptide); #5134 removes only the run-level peptide q.
* Keep `--fdr-level` as a user-facing, documented argument, because others will want a like-for-like count against
  DIA-NN and Spectronaut. Two values: `peptide` becomes the default, `precursor` is documented as the comparison
  and compatibility setting with the measured difference. Drop `both` (`max(precursor q, peptide q)`): in every
  comparison above no precursor passed the peptide gate and failed the precursor gate, so it selects the same list
  as `peptide` (`both` itself was not run).
* Revised later the same morning (Brendan): levels are cumulative, each one stricter than the one below, so a
  cut-off at a level means passing that level and every level below it. `peptide` (the default) therefore means
  `max(precursor q, peptide q)`, which is today's `both`; the setting to remove is today's `peptide` (peptide q
  alone), which could admit a charge state that fails on its own. A `protein` level could be added on the same
  rule later (touches the protein FDR code MACS2 is finishing). This supersedes "drop `both`" above.
* `.blib` under that rule: `RefSpectra.score` is the q at the gated level (the max at the default level, the
  precursor q with `--fdr-level precursor`); today `BlibOutputWriter` always writes the experiment precursor q.
  The components stay in `PrecursorQValue`, `PeptideQValue` and `Proteins.QValue`, so released Skyline versions
  keep working off `score` and a later Skyline can offer one level control computed from the components.
  `RetentionTimes.score` stays the run precursor q.
* BlibBuild's DIA-NN reader (`BiblioSpec/src/BiblioSpec/DiaNNSpecLibReader.cs`) writes `Global.Q.Value` to
  `RefSpectra.score` and `PrecursorQValue`, gates rows on it, and writes the run `Q.Value` to
  `RetentionTimes.score`; an Osprey library gated at `precursor` has the same meaning in both tables.
* Reply sent to Mike by Brendan on 2026-12-12 (thread "Osprey q-values: proposing we drop the peptide level"),
  asking sign-off on: (1) Skyline reports the run q as Detection Q Value, never a cut-off, and its cut-off is
  experiment-wide at a user-chosen level (Precursor, Peptide, Protein) applied cumulatively from the component
  columns; (2) default `--fdr-level` becomes the cumulative peptide level, `precursor` stays for comparison, the
  peptide-q-alone setting is removed, components written at every setting; (3) one run-level q, the precursor's,
  in the scores file and `RetentionTimes.score`. Awaiting his answer; no code for this is started.
* The level is not only an output filter: it also feeds `ProteinFdrEngine`, `Stage6Planner`, `Pass2FdrSidecar` and
  the report, so a precursor-gated list is not exactly recoverable by filtering a peptide-gated run.
* Cost of flipping the default: every regression golden changes, the Rust comparison needs the flag passed
  explicitly (the current default matches Rust), and the model-diagnostics FDP views must follow the peptide q.
* Skyline: present run precursor q (the peak's), experiment peptide q and experiment protein q only. The
  experiment precursor gate acts on which precursors are in the `.blib`, so it needs no Skyline UI. Not yet
  checked: which experiment-level q-values the `.blib` carries today.

Scripts and logs: `ai\.tmp\sessions\20261210-stubdisk\{night-fdrlevel.ps1,night-fdrlevel.log,seed-summary.py,
gate-diff.py,chs-compare.py}`; night log `ai\.tmp\night-session-budget-20261211.md` (SKYLINE-DEV6).
The runner gained `-FdrLevel` (`OspreyDatasetRun.psm1`, `Run-Chs.ps1`; not yet committed).

## Run-level cost of the cumulative peptide cut-off (2026-12-12 evening)

Brendan's observation: the old blib per-run q, max(run precursor q, run peptide q), is the cumulative
peptide-level cut-off applied within a run, so Mike may have wanted exactly that for the run level.

Measured within one run (no gate differences), on stubs that still carry both run q-values
(`D:\test\osprey-runs\chs-seer\runs\chs-12files-libdecoy-r1.0-default-5127-A-rawdefault-20261211_173959`,
script `ai\.tmp\sessions\20261210-stubdisk\runq\count.py`), target rows at 1% summed over 12 files:

| Stage | run precursor q | max(precursor, peptide) | Difference |
|---|---|---|---|
| First pass (`scores.parquet`) | 374,919 | 371,011 | -1.04% |
| Reconciled (`scores-reconciled.parquet`) | 358,910 | 356,089 | -0.79% |

So #5134 has two separate run-level effects of about 1%:
* Gates: more rows reach the second pass. This is what moved the Astral diagnostics golden
  `pass2.coAssign.fdrCrossingNonDecoys` 145,834 -> 147,689; that count used the run precursor q on both
  sides at the default level, so it is NOT a blib effect (an earlier reading of it as one was wrong).
  Which gate is not isolated; the retained set is the likely one.
* Blib value: `RetentionTimes.score` stops being the max (the table above).

Options discussed: (1) #5134 as is; (2) recompute the run peptide q in memory for the blib writer only
(it is a competition over the file's scores, labels and sequences, all still available), which restores
the blib meaning but not the experiment-level goldens; (3) recompute at every stub load and keep all the
old gates, which reverts most of the PR. Recommendation: not (3); (1) against (2) is the run-level
question for Mike. Undecided.

### 2026-12-12 - Merged master (after #5109, #5127, #5140)

Commit 53af9806d8. One conflict, `PercolatorEngine.cs`: #5109 added `ApplyProteinBonus` /
`AddProteinBonus`, which still computed the run peptide q; both and the bonus-only path in
`PerFileScoringTask.cs` now compute only the run precursor q. Gates on the merged tree: unit tests
665/665, inspection 232 (baseline), `regression-parallel.ps1 -Dataset All` 49 PASS / 0 FAIL in 54:42
(`ai\.tmp\sessions\20261210-stubdisk\regression-5134-merge.log`). TeamCity Perf/Regression not rerun.

### 2026-12-13 - Closed #5134 without merging

Decision (Brendan): removing the run peptide q-value changes what Osprey reports while the meaning of
`--fdr-level` is still open with Mike, so the PR was closed and the branch kept for reference. The disk
saving is taken alone, with no change to any golden, in
[TODO-20261213_osprey_stub_one_run_q.md](TODO-20261213_osprey_stub_one_run_q.md). What master does with each
q-value, gate by gate, is on the review sheet `ai\.tmp\sessions\20261210-stubdisk\qgates\index.html`.
Brendan's proposed reading, to apply consistently once Mike answers: a level accepts a value only when its
own q and every lower level's q pass (operative q = max over precursor, peptide, protein; protein does not
apply at the run scope).

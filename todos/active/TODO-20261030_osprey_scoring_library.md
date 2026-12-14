# TODO-20261030_osprey_scoring_library.md - Phase 3

## Branch Information
- **Branches** (local in `D:\Users\brendanx\proj\pwiz-nightbase`, NOT pushed; nothing to GitHub until Brendan says):
  - `Skyline/work/20261107_osprey_protein_best_n` - 0288321816, OSPREY_PROTEIN_BEST trial (first pass only)
  - `nightlywork/20261107_refit_bandwidth` - 4eda4a820a refit bandwidth fix, 06e3c9a131 OSPREY_RECON_REFIT=off
  - `nightlywork/20261107_protein_best_pass2` - e8e5beda58 merge of the refit branch, c213f37184 PROTEIN_BEST through pass 2
  - all from c0c2bcd43c (#4950 head after #5005)
- **Base**: #4950 (`Skyline/work/20261028_osprey_diann_fdr_gap`); the eventual PR may go into #4850 (Brendan)
- **Module**: `osprey`
- **Created**: 2026-10-30; **Phase 3 started**: 2026-11-07
- **Status**: Protein evidence in training (OSPREY_PROTEIN_BEST) plus a transfer-based pass 2 with the reconciliation
  refit off is the best Osprey configuration on the placement-split audit: 5-6% behind DIA-NN final on 3 files with
  reported FDP honest (0.91%). 62- and 82-file confirmation in flight. Expect 1-2 more PRs.

## Phase History
- [Phase 1](TODO-20261030_osprey_scoring_library-phase1.md) (2026-10-30 to 2026-11-03): the candidate-score library
  (median polish, reference correlation, peak profile, time correlation, isotope/tight, dominance, top-3, wide-span),
  the two tight valuing loops, the classifier work (GBDT speedup and DeterministicMath, out-of-fold scoring, two-round
  training), the protein-shuffle entrapment audit. PRs #4967, #4968 (master), #4969 (into #4950).
- [Phase 2](TODO-20261030_osprey_scoring_library-phase2.md) (2026-11-03 to 2026-11-07): fragment tolerance diagnostics and
  correlation XICs, the protein-compact complement fix and goldens, weak-peak scoring (reference XIC, local RT window,
  shadow features), spectrum-match and library-agreement families, the 82-file A/B/C comparison. PRs #4992, #4998,
  #5005 (into #4950), #4993 (master).

## Goal (phase 3, Brendan 2026-11-07)
Close the remaining gap with a statistically defensible use of protein evidence, measured by the #5011 placement-split
audit, and a second pass that does not lose first-pass detections. Candidates: OSPREY_PROTEIN_BEST (protein-best-N
column in round-2 training, decoys reading their paired target's protein), the transfer pass 2 (Brendan's long-standing
preference: it never recompetes, so it needs no special audit to justify), experiment-wide aggregation
(OSPREY_EXPERIMENT_AGG=mean-best-N) at 62-82 runs, and an experiment-wide qualify gate for protein-compact. Brendan
(2026-11-07): about 5% behind DIA-NN is close enough for a first Osprey beta, given a start more than 50% behind.

## Target design (Brendan, 2026-11-08)

- Remove protein-compact: an inferior, statistically questionable way to get the same protein knowledge PB gives.
- PROTEIN_BEST on by default, with a switch to turn it off (transparency DIA-NN lacks).
- Keep mean-best-N available but off by default unless it beats PB alone at scale.
- PerFileRescoring always uses transfer for FDR estimation; no recompeting (unneeded without protein-compact, and
  hard to explain).
- GBDT is what #4850 merges on, as the PR that closes the gap to DIA-NN to under 10%.
- Also keep a tested linear SVM path and make it as strong as possible without protein-compact: target within 10% of
  DIA-NN (DIA-NN has a linear option too). Open: which features the SVM keeps (mask none vs default), whether PB
  and mean-best-N help it. First arms: `svm62.ps1` (62 files, links, off / PB / mb2 / mb2 + PB, log `svm62.log`).
- Calibration must be shown at scale: 3 files is easy. Accepted for now that own-protein FDP reads near zero under PB,
  because the on-target half shows the peptide-level FDP is honest. Evidence at scale: the s82 chain (82 files, sized
  split: mb2, mb2 + PB, transfer, PB + transfer) and DIA-NN 2.7.0 on the same 82 files and library
  (`diann82sized.ps1`, queued behind S82DONE, output `diann-vs-osprey\seaad\bisect\runs82\A2-sized`).

## Standing rules for this phase
- Read every number on the on-target half of the split (combined estimator e(1+1/r)/(t+e)); own-protein entrapment
  collapses under any protein-aware step and is not an FDP reading.
- Never quote an Osprey vs DIA-NN gap without stating how entrapment is annotated in the library (Carafe's
  per-peptide `_pepNNNNN` accessions vs real protein grouping). Closed-release DIA-NN analysis stays in
  `U:\tools\claude\diann-study\`.
- First-pass variants run as `-Task FirstPassFDR -LinkFrom <scored run>` on hard links (~30 min at 62-82 files).
- `Run-SeaAd.ps1` strips caller-set OSPREY_EXPERIMENT_AGG (and the other levers in OspreyDatasetRun.psm1 ~1022);
  pass `-ExperimentAgg mean-best-N`. Confirm every lever in run.log's "Environment switches" / `[PATH]` lines.
- Log each finding here and push pwiz-ai as it lands.

## Note from the entrapment-in-target-proteins session (2026-11-07, Brendan asked it be left here)
Please review `TODO-20261106_carafe_entrapment_in_target_proteins.md` (PR #5011, branch
`Skyline/work/20261106_carafe_split_entrapment`, now stacked on #4823's branch) before measuring a transfer-based pass 2.
What it gives you for testing a pass 2 that does not recompete:
- **The oracle.** `--model-diagnostics` now splits the entrapment FDP by protein placement (entrapment on real target
  proteins vs on its own proteins) and adds a protein-group FDP card. A pass with no protein information gives the two
  halves the same curve (pass 1 does: 106 vs 123 at q 1% on 3 files). protein-compact pass 2 reads 184 on target proteins
  (1.10%) vs 11 own (0.07%) while the standard design reports 0.07%: that gap is what recompeting against the depleted
  null buys. Success criterion for your transfer-based pass 2: the halves stay together in pass 2 with the yield held
  (51,384 targets at q 1% on the first 3 SEA-AD files). Any first-pass protein-evidence feature (#4580) must reach decoys
  through their paired target's protein, or the halves separate one pass earlier.
- **Libraries** (D:\test\osprey-runs\sea-ad\lib on BRENDANX-UW25; derive your own elsewhere with
  `ai/scripts/Osprey/Library/Build-ProteinShuffledEntrapment.py --in-targets 0.5` on any Carafe-layout library):
  `target+decoy+entrapment-arabidopsis-split` (1:1, half on target proteins), `-r0.2-split` (10% + 10%), unsplit twins.
  The Carafe-built Arabidopsis library has 82 merged decoy/target rows the libdecoy loader refuses; they are dropped from
  these manifests (`find-merged-rows.py` in the session folder does it for another copy).
- **Reader**: `read-placement.py <run dir>` (C:\proj\ai\.tmp\sessions\20261106-carafe-entrap) prints both passes at q 1%
  from the stored products; no HTML needed. Exe snapshots there: `_bin\split-entrap-20261106`, `_bin\before-4993`,
  `_bin\stack-4823-5011`.
- **Numbers to beat/keep** (3 files, 1:1 split): before #4993 pass 2 219 on targets / 73 own, 67 entrapment-only protein
  groups; after #4993 184 / 11, 5 groups; with #4823 stacked the precursor level is unchanged and the protein card gets a
  real q axis (3,887 groups at protein q 1%, 2 entrapment-only vs 19 expected).
Open questions you may hit: (1) 1:1 split vs unsplit differ in pass 1 (34,682 vs 33,978 targets on one file) where the
20% pair is bit-identical; cause unknown, so compare split against split. (2) Brendan's proposal: choose any protein
stratum by a pass-1 protein q from the full-library picked-protein competition, never by target-peptide counts or
per-run q (#4581); a transfer design that never recompetes sidesteps it. (3) Under #4823 a precursor's peptide q can
exceed its precursor q (picked-peptide, best against best by base id); intended, filter at the level you mean.

## Progress log

### 2026-11-07 - Protein evidence (OSPREY_PROTEIN_BEST), pass-2 refit root cause, 3/62/82-file placement audit
Session folder `ai/.tmp/sessions/20261104-night` (library builders `lib_*.py`, readers `read_sized.py`, `read_refit.py`,
`onehit_sized.py`, `read_fdr_sidecar.py`, `read_pb62.py`, chains `pb62-chain.ps1`, `pb62-mb2.ps1`, `s82-chain.ps1`);
runs under `D:\Users\brendanx\test\osprey-runs\sea-ad\runs-pb` (MACS2); minute-by-minute log `ai/.tmp/night-session-budget-20261107.md` (MACS2, not committed).
All numbers are real targets at entrapment FDP 0.5% / 1% read on the on-target half of the split (combined estimator
e(1+1/r)/(t+e)), "q1" = entrapment FDP at reported q 1%. B env: OSPREY_XIC_FRAGMENTS=12, FDR_MODEL=gbdt, LOESS_BANDWIDTH
0.10, MIN_RT_TOLERANCE 1.0, GBT_OOF=1, GBT_PREFILTER_SIZE 200000, TC_HALF_WINDOW 0.40, CORR_FRAGMENT_TOLERANCE 7,
REF_XIC=corr, LOCAL_RT_TOLERANCE 15, FDR_SEED 1, FEATURE_MASK none.

**Comparing with DIA-NN.** The Osprey vs DIA-NN gap depends on how entrapment is annotated in the library (Carafe's
per-peptide `_pepNNNNN` accessions vs real protein grouping); never quote a gap without stating it. Bisection detail
is kept privately. Osprey pass 1 uses no protein information (bit-identical across label variants).

**Audit design.** #5011 split: half the entrapment moved onto target proteins, half on its own proteins. The on-target
half is the auditable reading; the own half collapses under any protein-aware step. The uniform draw by accession
under-reads protein boosts: target peptides land on detected proteins 38.7% vs moved entrapment 31.3% (1.24x;
`placement_bias.py`). Size-weighted variant (`lib_split_entrap.py --sized`, draw proportional to a protein's target
peptides) corrects it: `D:\Users\brendanx\test\osprey-runs\lib\astral\target+decoy+entrapment-20260817-split-sized`.
Pass 1 off is identical on both libraries (control).

**Pass-2 loss root cause (CalibrationRefit).**
- `CalibrationRefit.Refit` hardcoded LOESS span 0.3, ignoring OSPREY_LOESS_BANDWIDTH=0.10. The refit missed the gradient
  end by +0.5 to +1.4 min after 20 min; 6,217 real pass-1 IDs were force-integrated at the wrong RT and floored above q 1%
  (5,845 elute >= 17 min); only 43 entrapment lost.
- Fix 4eda4a820a (`nightlywork/20261107_refit_bandwidth` from c0c2bcd43c): `Refit(..., double bandwidth =
  DEFAULT_BANDWIDTH)`, planner passes `config.RtCalibration.LoessBandwidth`; test
  TestRefitFollowsGradientEndAtConfiguredBandwidth; gate 679/679, inspection 0. Transfer 58,568 / 62,704 -> 61,860 /
  66,040; protein-compact 63,962 / 68,989 -> 67,404 / 72,648.
- Residual: 2,665 still moved at the late bend (refit residual 0.2-0.3 min at 18-22 min vs the 0.1-min tolerance floor),
  231 same-apex score changes (pass-2 rescoring uses the fold-mean model, pass 1 OOF), ~180 from the coarse score-to-q
  table near 1%.
- 06e3c9a131 OSPREY_RECON_REFIT=off (throws on other values): plan reconciliation with the first-pass calibration.
  Transfer pass 2 then equals pass 1 (64,556 / 68,644 vs 64,312 / 68,600): the loss is gone. Gate 679/679.
- Open: whether the refit earns its place at all; if kept, it needs a span that follows the gradient end.

**OSPREY_PROTEIN_BEST** (Brendan's protein-best-N proposal).
- Round-2 GBDT column through the prefilter seam (`TrainWithScorePrefilter`; needs gbdt and OSPREY_GBT_PREFILTER_SIZE):
  per protein, max (or mean of top N) of round-1 scores. OSPREY_PROTEIN_BEST=max|mean-N, _DECOY=paired|own, _SHUFFLE.
- Decoys must read their PAIRED target's protein evidence. "own" collapses FDR; shuffle control flat.
- Trial 0288321816 on `Skyline/work/20261107_osprey_protein_best_n` (`Osprey.FDR/ProteinBestFeature.cs` + tests).
  Through pass 2: e8e5beda58 (merge of the refit branch) + c213f37184 on `nightlywork/20261107_protein_best_pass2`,
  gate 682/682; per-run sidecar `<stem>.1st-pass.protein_best.bin` (OSPRYPBC v1, entry_id -> value, plus floor).
  Rescored rows use the persisted value; rows without one and all gap fills get the floor.
  **Decision for Brendan**: the gap-fill floor (conservative choice).
- Decoy origin (`read_fdr_sidecar.py`, `results_summary.txt`, 3 files, q <= 1%): own-protein entrapment 124 -> 11 and its
  decoys 204 -> 30 together; the entrapment share in the top N of the own pool is unchanged, so the collapse of the own
  half is symmetric and decoy competition stays fair there. The decoy budget moves into the detected stratum
  (target decoys passing 276 -> 456; target:decoy 243 -> 165).
- Exe snapshots: `_bin\n1107-proteinbest` (trial), `n1107-refitbw`, `n1107-norefit`, `n1107-pb-pass2` (all features),
  `n1106night-b` (baseline B, contains #4993).

**3 files, size-weighted split** (`read_sized.py`):

| Arm | FDP 0.5% / 1% | q1 FDP |
|---|---|---|
| DIA-NN final (aggregate, for scale) | 73,765 / 78,666 | 0.59% |
| PB max + transfer, no refit | 69,060 / 74,643 | 0.91% |
| PB max + protein-compact, no refit | 69,001 / 74,413 | 1.47% |
| PB max, pass 1 | 68,700 / 74,378 | 1.03% |
| protein-compact, no refit | 68,465 / 73,918 | 1.55% |
| protein-compact, refit bandwidth fixed (uniform split) | 67,404 / 72,648 | 1.30% |
| today's default (protein-compact, old refit) | 62,309 / 67,721 | 1.42% |
| pass 1 off | 65,656 / 69,794 (uniform) | |

Only PROTEIN_BEST arms report at or under 1%; protein-compact overshoots by ~50% at q 1%, consistent with its
per-run q < 1% union stratum hiding false discoveries. PB + transfer is 6.4% / 5.1% behind DIA-NN final. Transfer is
the pass-2 design that never recompetes, so it needs no new audit method to justify it (Brendan: the long-standing
preference; #4823 and #5011 are what make it the clear answer).

**One-peptide proteins** (`onehit_sized.py`, matched on-target FDP 1%, final): baseline 2,373 real proteins with one
peptide; PB + transfer still detects 68.5% of them, protein-compact 51.4%. Real proteins detected 8,556 / 7,865 / 7,518
(baseline / PB / protein-compact). Uniform split at q <= 1%: 2,263; 74.8% vs 54.0%. PB costs fewer singletons than
protein-compact but still costs some; size normalisation (#4580) may help.

**62 files, uniform split, pass 1** (`read_pb62.py`; the 82-file baseline ran out of disk after scoring files
0001-0062, so each arm is FirstPassFDR on hard links to those 62 score files, ~30 min each):

| Arm | q 1% targets | q1 FDP | own at q1 | FDP 0.5% / 1% |
|---|---|---|---|---|
| off | 84,576 | 0.69% | 192 | 81,828 / 87,738 |
| PB max paired | 96,321 | 1.02% | 10 | 89,931 / 96,209 (+9.9% / +9.7%) |
| PB mean-3 paired | 96,475 | 0.98% | 11 | 90,190 / 96,663 (+10.2% / +10.2%) |
| mean-best-2 (`-ExperimentAgg`) | 86,017 | 0.69% | 172 | 83,361 / 89,266 (+1.9% / +1.7%) |
| mean-best-2 + PB max paired | 97,012 | 1.05% | 13 | 89,848 / 96,413 (+9.8% / +9.9%) |

The PB gain grows with run count (3 files: +4.6% / +6.6% sized) and reported FDP holds. mean-best-2 alone adds
+1.9% / +1.7% at unchanged FDP, and with no protein information its two placement halves stay together (199 on
target vs 172 own). mean-best-2 + PB adds nothing over PB alone: PB already takes the gain mean-best-2 found.
To confirm on the sized split and at 82 files.

**Own-protein half = the standard FDRBench reading** (Wen et al., Nat. Methods 2025, entrapment on its own
proteins; `read_pb62_own.py`, combined estimator with r = 0.5 per half, r = 1.0 pooled). FDP at q 1%:

| Arm | on-target half | own half | both halves pooled |
|---|---|---|---|
| off | 0.69% | 0.68% | 0.91% |
| mean-best-2 | 0.69% | 0.60% | 0.86% |
| PB max paired | 1.02% | 0.03% | 0.70% |
| PB mean-3 paired | 0.98% | 0.03% | 0.68% |
| mean-best-2 + PB max | 1.05% | 0.04% | 0.73% |

With PB the standard reading reports FDP 30x below the reported q (own find rate at "1% FDP" 121k vs the honest
96k), and a pooled library hides the on-target 1.02% as 0.70%. PB is therefore invisible to the standard method:
only the split reading audits it. For scale, DIA-NN (3 files, uniform split, final) keeps own 83 vs on-target 160
at q1, about 1:2; Osprey PB keeps 10 vs ~330, about 1:33. Without PB Osprey is 1:1 (192 vs ~196).
Own:on counts by q (`read_pb62_counts.py`): off 1:1.0 at every q from 0.5% to 5%; mean-best-2 1:1.2 / 1:1.0;
PB max 1:77 at 0.5%, 1:33 at 1%, 1:11 at 5%; mean-best-2 + PB 1:43, 1:28, 1:9 (own 12 vs 10 at 1%, 214 vs 181 at
5%). PB sets the ratio; mean-best-2 softens it slightly without changing the find rate.

**Decision (Brendan, 2026-11-08): PB on by default, with a documented switch to turn it off.** Reason: PB is the
same score the protein-level competition uses, applied through paired decoys, and the #5011 split audits it
(own half = protein-level question, on-target half = peptide-level). DIA-NN has no such switch; its protein use only
showed when one-peptide-per-protein Carafe labels disabled it. To do when promoting: a real CLI/config option (not
only the env var), the active setting in run.log and in the output metadata, and a test that off reproduces the
pre-PB results bit for bit.

**What the PB column is (read from `ProteinBestFeature.cs`, 2026-11-08), and where it differs from the
protein-level competition score.** Per run, from round-1 scores: each peptide reduced to its best row (all charges,
all candidate peaks); a candidate reads max (or top-N mean) over the OTHER peptides of its protein, own peptide
excluded; no sibling -> floor = median of the run's decoy precursor best scores; shared peptide -> max over
accessions. Paired decoy: reads exactly its target's value (decoy scores never enter). So the column is identical
within each target/decoy pair: it sets a per-pair prior, not a target-vs-decoy signal. Differences from protein
FDR: self excluded, per run not experiment-wide, decoys do not form decoy proteins. Consequences to measure: (1)
one-peptide proteins always read the floor, which is below what an absent multi-peptide protein reads (max of k
noise siblings rises with k) - consistent with PB + transfer keeping 68.5% of baseline singletons; (2) size bias
for absent large proteins. Candidate fixes: no-sibling rows as missing / a sibling-count column, size-normalised
value (#4580).

**62 files: PB costs proteins** (`onehit62.py`, q <= 1%, real proteins = target-class peptides): off 9,216 proteins
(2,467 one-peptide), PB max paired 8,628 (1,859): -6.4% proteins while precursors rise ~14%. PB keeps 68.1% of the
baseline one-peptide proteins, loses 849 proteins overall, gains 261 (on-target FDP 1%: 63.2%, lost 1,050). The gain
lands on already-detected proteins (5+ peptides 4,289 -> 4,633). Shape arms running 2026-11-08 03:30
(`pbshape62.ps1`, exe `_bin\n1108-pbshape`, `OSPREY_PROTEIN_BEST_SHAPE`=nosib | size | size-nosib, local commit 39fc1b55fe on
`nightlywork/20261107_protein_best_pass2` in pwiz-nightbase; ProteinBestFeatureTest passes).

**Shape nosib = floor, bit for bit** (`pb62-max-nosib`, fdrbench.tsv md5 705c3863... identical to
pb62-max-paired). Not a dead switch: run.log shows `Shape: nosib` and the stored column
(`read_pbsidecar.py` on `<stem>.1st-pass.protein_best.bin`) holds the sentinel. Almost nothing has no
scored sibling: 1,334 of 4,403,242 entries in A01_005 (1,408 of 3.95M in A04_008), and the floor of a floor run
(-13.9 in P2-pb-pc A01_005) already sits near the 0.1% quantile of real values, so floor and sentinel share
the GBDT's lowest bin and the trees are the same. The one-peptide loss is therefore not about proteins with no
library sibling; a protein detected by one peptide still has unscored-but-present siblings whose max is noise.
That is the size question, which the size arms test.

**Shape size does not recover proteins either** (`pb62-max-size`, F_decoy(max)^k, no sibling 0.5): 96,059
targets at q 1% (paired 96,321), FDP on 1.03% own 0.05% pooled 0.72%, on-target find 88,756/95,748 at 0.5/1%
(paired 89,931/96,209); real proteins 8,625 (paired 8,628), one-peptide 1,866, 68.1% of baseline one-peptide
proteins kept. The column's growth with protein size is not what costs the proteins.

**Most of the protein loss is false proteins** (`entprot62.py`, q <= 1%). Own-protein entrapment proteins are
absent by construction and sit at r = 0.5 per target protein: off 190 detected (188 one-peptide), PB paired 10,
PB size 15. Estimated false target proteins: off ~380 of 9,216 (~4% protein FDP), PB ~20 of 8,628. So of the
net -588 proteins, ~360 are false proteins removed and ~230 are real proteins lost (~2.6% of real proteins);
one-peptide: ~2,090 real -> ~1,840 (~-12%). Estimate assumes own-entrapment proteins match absent target
proteins in size; on-target entrapment cannot test this (its peptides sit on detected proteins).

**Shape size-nosib: the same** (`pb62-max-size-nosib`): 96,313 targets, FDP on 1.04% own 0.05%, on-target find
88,359/95,991; 8,636 real proteins (1,836 one-peptide), 68.6% of baseline one-peptide proteins kept, 15 own-entrapment
proteins. Conclusion of the three shapes: keep the default floor shape; none moves proteins or find rate beyond noise,
and the switch need not ship. The cost of PB at the protein level is ~230 real proteins for ~360 false ones removed.

**DIA-NN entrapment FDP at its reported q 1%** (`read_split.py` on `diann-vs-osprey\seaad\bisect\runs3\<lib>\report.parquet`,
Global.Q.Value, e(1+1/r)/(t+e), r = 0.50): DIA-NN under-reports. 3 files uniform (A1-split): on-target 0.63%, own 0.33%
(160 / 83 of 75,725); 3 files sized (A2-sized): on 0.59%, own 0.34%; 1 file uniform: on 0.75%, own 0.44%. Its
on-target FDP reaches 1% only at q ~1.45-1.55% (find rate 78,666 sized, 79,335 uniform). Osprey PB is near
nominal (1.03% pass 1, 0.91% PB + transfer), so the gap is read at matched on-target FDP, not at reported q.

**DIA-NN linear (--no-nn), 3 files sized** (`diann3nonn.ps1`, `bisect\runs3\A2-sized-nonn`): 62,473 at on-target
FDP 1% (NN 78,666: -20.6%), 57,711 at 0.5%; at reported q 1% 56,662 targets, on 0.42%, own 0.15%.

**Osprey SVM, 62 files, first pass** (`svm62.ps1`, mask none, links to pb82-off scores):

| Arm | targets q1 | FDP on / own / pooled | on-target find 0.5% / 1% |
|---|---|---|---|
| SVM off | 70,900 | 0.57% / 0.51% / 0.72% | 70,137 / 76,722 |
| SVM mean-best-2 | 71,329 | 0.49% / 0.47% / 0.64% | 71,369 / 78,054 |
| GBDT off (for scale) | 84,576 | 0.69% / 0.68% / 0.91% | 81,828 / 87,738 |

SVM is 12.6% below GBDT at 62 files, calibrated (conservative), and mean-best-2 gives it +1.7%. Not comparable with DIA-NN
--no-nn above: 62 files vs 3 (more files find more), and first pass only (no pass 2 at all). The matched run is
`svm3.ps1`: 3 files sized, SVM, transfer, refit off, no PB, then mean-best-2 on links (log `runs-pb\svm3.log`). SVM + PB was refused
at startup (PB needs the two-round tree training); an agent is adding the two-round path and PB column for the SVM
on local `nightlywork/20261108_svm_protein_best` (snapshot `_bin\n1108-svmpb`).

**Osprey SVM, 3 files sized, transfer, no PB** (`read_svm3.py`; same 3 files and library as DIA-NN runs3):
pass 1 68,415 at on-target FDP 1% (q ~2%), 62,183 at 0.5%; at reported q 1% 61,230, on 0.46%, own 0.44%.
Pass 2 (transfer): 61,193 at q 1% (0.46%), 66,326 at q 2% (0.76%). Its FDRBench file holds only the 86,949 rows
that reached pass 2, and the conservative SVM never reaches 1% FDP inside it, so the reader's '1% FDP' value
(86,509) is just the file's end, not a find rate; pass 2 is bounded near pass 1's 68.4k. So: SVM ~68.4k vs
DIA-NN --no-nn 62,473 (+9.5%), DIA-NN NN 78,666 (-13%), GBDT PB + transfer 74,643 (-8%). Within 10% of DIA-NN
needs ~70.8k; PB gave GBDT +6.6% at 3 files, so SVM + PB is the arm to run next.

**SVM + mean-best-2, 3 files sized, transfer (2026-11-08 11:22).** On links to svm3-transfer. Pass 1: 69,616 at
on-target FDP 1% (+1.8% over SVM off 68,415), 64,326 at 0.5% (+3.4%); at q 1% 60,343 with on 0.29% / own 0.27%,
so mean-best-2 makes the SVM more conservative still (true 1% only at q ~2.5%). Pass 2 (transfer) by q: 60,313 at
q 1%, 63,362 at q 2% (0.39%), below pass 1, because only 86,949 rows reach pass 2. Still short of the 70.8k target;
mean-best-2 is a small lever for the SVM. Readers: `ai/.tmp/sessions/20261104-night/read_svm3.py`, `qlevels.py`.

**SVM two-round + PROTEIN_BEST (2026-11-08).** pwiz-nightbase `nightlywork/20261108_svm_protein_best` 3cd7072d50
(local, on 39fc1b55fe): round-1 SVM fold models score every candidate (held-out fold for round-1 training rows,
averaged weights otherwise), PB column and prefilter open to the SVM; OSPREY_GBT_OOF stays tree-only. Stellar
regression PASSED; gate 682/683, the failure is TestEnvironmentReadThroughEnvVar on the base commit's
OSPREY_PROTEIN_BEST_SHAPE help line (the shape switch is not shipping, so it goes with that commit). 3 files sized,
transfer, on links to svm3-transfer: **SVM + PB 71,934 at on-target FDP 1%** (+5.1% over SVM off 68,415), 67,458
at 0.5%; at q 1% 70,597 with on 0.81% / own 14 - PB also fixes the SVM's over-conservative q. Pass 2 71,915.
vs GBDT PB + transfer 74,643: -3.6%.
Split of the SVM gain (same 3 files, on-target find rate at FDP 1%, pass 1): off 68,415; two-round prefilter alone
(OSPREY_GBT_PREFILTER_SIZE=200000, no PB) 69,822 (+2.1%, q 1% still conservative at 0.47%); + PB 71,934 (+3.0% more);
mean-best-2 + PB 71,875 (no gain over PB alone; q 1% 68,264 at 0.57%, more conservative). As with GBDT, mean-best-2
adds nothing once PB is on. Runs `runs-pb\seaad-3files-libdecoy-r1.0-transfersvm3-pf`, `...-transfer-mean-best-2svm3-mb2-pb`.

**CORRECTION: the 3-file Osprey vs DIA-NN comparisons were on different files.** DIA-NN runs3 (A2-sized,
A2-sized-nonn, uniform) searched A01_005, A06_010, A10_014 (samples 0001/0005/0009); every Osprey `-NumFiles 3`
run searched A01_005, A02_006, A03_007 (0001/0002/0003). Within-Osprey deltas stand; the Osprey/DIA-NN ratios above
(SVM +9.5% vs --no-nn, -13% vs NN; GBDT PB -5%) do not. Matched runs queued (`m3.ps1`, `-IncludePattern
'A01_005|A06_010|A10_014'`): SVM, SVM + PB, GBDT, GBDT + PB, transfer, log `runs-pb\m3.log`.

**82-file timing (s82-off, 72 threads, 64 logical cores).** First-pass scoring ran 39,594 s for 82 files (11.0 h),
files one at a time; coelution scoring 349 s/file mean, RT calibration 42 s. While it had the machine alone
(00:48-03:32, 22 files) it averaged **7.4 min/file**; later files shared cores with the pb62/svm62/svm3 arms.
Percolator first-pass FDR 2,270 s. DIA-NN 2.7.0 on the same 82 files (diann-search-82, 72 threads, --reanalyse)
took 485.9 min total = **5.9 min/file for its whole search**, so Osprey's first pass alone is ~1.25x DIA-NN's
full run, and a full Osprey run projects to ~12 h vs 8.1 h. Brendan's bar: Osprey must stay faster than DIA-NN
(not as fast as the old ~2 h). Clean single-file ablations queued before the DIA-NN 82 sized run (`timing82.ps1`,
A10_014, PerFileScoring, 72 threads, nothing else running): full, then each of XIC_FRAGMENTS=12,
CORR_FRAGMENT_TOLERANCE, REF_XIC=corr, LOCAL_RT_TOLERANCE dropped, all dropped, the 26.1.1.301 exe, full again;
log `D:\Users\brendanx\test\osprey-runs\sea-ad\runs-timing\timing.log`.
SVM at 82 files (`svm82.ps1`, FirstPassFDR on links to s82-off): off, PB, mean-best-2 + PB.
s82-off pass-2 rescoring (protein-compact, 72 threads, sharing cores with the 3-file arms) runs ~3 min/file, so
~4 h for 82 files: a full Osprey 82-file run projects to ~16 h vs DIA-NN 8.1 h. Queue reordered (`night2.ps1`):
timings right after s82-off, then s82-pb-transfer beside svm82, s82-transfer, s82-mb2, s82-mb2-pb, then DIA-NN 82
sized; s82-pb-pc dropped.

**Matched 3 files: calibration and find rate, Osprey vs DIA-NN (2026-11-08 15:20).** A01_005, A06_010, A10_014, size-
weighted split, transfer, refit off; Osprey exe `_bin\n1108-svmpb`; DIA-NN 2.7.0 runs3. Precursor level, split-entrapment
FDP on the on-target half, r from each library's own counts (Osprey 565,555 / 1,131,671; `libdiff.out`). Reader
`ai/.tmp/sessions/20261104-night/calib3.py`, output `calib3.out`.

| arm | q 1%: kept, FDP | q 2%: kept, FDP | find at FDP 0.5% | find at FDP 1% | vs DIA-NN NN | vs --no-nn |
|---|---|---|---|---|---|---|
| DIA-NN NN | 75,125, 0.59% | 80,977, 1.33% | 73,758 | 78,668 | - | +25.9% |
| DIA-NN --no-nn | 56,662, 0.42% | 63,471, 1.14% | 57,709 | 62,472 | -20.6% | - |
| Osprey GBDT, PB off, pass 1 | 67,202, 0.68% | 72,237, 1.41% | 65,656 | 69,794 | -11.3% | +11.7% |
| Osprey GBDT + PB, pass 1 | 74,541, 1.04% | 79,132, 2.05% | 68,700 | 74,378 | -5.5% | +19.1% |
| Osprey GBDT + PB, pass 2 | 73,978, 0.91% | 78,240, 1.77% | 69,060 | 74,643 | **-5.1%** | +19.5% |
| Osprey SVM, PB off, pass 1 | 56,158, 0.52% | 62,193, 1.25% | 56,025 | 60,448 | -23.2% | -3.2% |
| Osprey SVM + PB, pass 1 | 64,441, 0.85% | 70,218, 1.85% | 60,286 | 65,753 | -16.4% | **+5.3%** |
| Osprey SVM + PB, pass 2 | 64,415, 0.85% | 68,932, 1.58% | 60,264 | 65,722 | -16.5% | +5.2% |

- PB is what puts both models on target: GBDT -11.3% -> -5.1% of DIA-NN NN; SVM from 3.2% behind --no-nn to 5.3% ahead.
- Calibration: Osprey + PB is close to nominal (q 1% -> FDP 0.85-1.04%); DIA-NN is conservative (q 1% -> 0.59% NN,
  0.42% --no-nn), so at reported q 1% GBDT + PB keeps 99% of DIA-NN NN's count (74.0k vs 75.1k) and SVM + PB keeps
  114% of --no-nn's. PB off, Osprey is conservative too (0.52-0.68%).
- The file mismatch above was narrower than written: only the `svm3-*` SVM arms (`-NumFiles 3`) searched A01-A03.
  Every GBDT 3-file arm (pb3-*, pb3s-*, P2-*, N-pc-sized) searched the matched files, and m3-gbdt-pb reproduced
  P2-pb-transfer bit for bit (all 101,395 pass-2 rows; same counts at every q). So the GBDT + PB -5% stood; the SVM
  ratios were wrong because A01-A03 find more (SVM + PB 71,934 there vs 65,753 here).
- DIA-NN on Osprey's own split library (`runs3\O-sized`, `O-sized-nonn`) is not a fair arm: that library carries
  Osprey's decoys with no Decoy flag, so DIA-NN searched them as targets (689 decoy-protein precursors at q 1% NN, 322
  --no-nn) on top of its own decoys, finding 75,180 / 57,565 at FDP 1% and calibrating conservatively (q 1% -> 0.27% /
  0.14%). The two libraries are otherwise the same peptides (Osprey 2,263,108 non-decoy, DIA-NN 2,259,099, all of
  DIA-NN's in Osprey's; the 4,009 Osprey-only are long peptides), so the shared-library DIA-NN rows are the reference.
- Pass-2 FDRBench holds only rows that reached pass 2; rows at q = 1 are now excluded from find counts (`*` marks).

**`--protein-best` packaged (2026-11-08, pwiz-nightbase `Skyline/work/20261108_osprey_protein_best`, local).**
c0c2bcd43c + cherry-picks 67f7073ac1, a2a3d9c909, a35c73458e, 62b3eec217, 7f68a16cca (39fc1b55fe's shape switch
dropped) + 227e8e40f7 (OSPREY_PROTEIN_BEST -> `--protein-best on|off`, default on; on = max, paired decoys, default
round-2 size 200000; the old variable is refused), 9c48a5cd39 (fixed `off` ending the argument parse: the handler bound
to the Func<..., bool> overload and dropped every later argument), ce85b50fd1 (goldens recaptured for the on default:
Stellar 32,270 -> 32,102 precursors, StellarLibDecoy 30,468 -> 30,156, GenDecoyEntrap 31,420 -> 31,140, Astral
117,660 -> 117,376; pass-1 accepted +7% at lower FDP on these 3-file sets, final library 0.2-1% smaller). Gate 683/683,
0 inspection. `off` is bit-identical to c0c2bcd43c (subset digest pinned in TestProteinBestPipeline; full Stellar
against the old golden). Snapshot `_bin
1108-pbcli`. Agent log `ai/.tmp/agent-pbcli-status.md`.
**SEA-AD confirmation, matched 3 files (`runs-pb\pbcli3.log`):** the packaged build reproduces the env-var arms byte
for byte in both passes' FDRBench: default (GBDT) == m3-gbdt-pb, `--protein-best off` == m3-gbdt, SVM default ==
m3-svm-pb. Runner: `Run-SeaAd.ps1 -ProteinBest on|off` (pwiz-ai 48ca1f1d).
**Small-library collapse: fixed, e994dedfaa (local).** Not the PB column: `--protein-best off` with the round-2 size
forced to 200000 fails the same way. On a 552-precursor library every candidate fits both the 300k round-1 subsample and
the 200k round-2 cap, so round 2 holds round 1's own 546 rows, and every starting score is out of fold from one of three
fold models on scales that differ severalfold (decoy max 0.590 / 0.139 / 0.159). The pooled ranking picks a poor first
positive set, round 2 stops after one iteration, and the second-pass stratum misses 1% by one target (best q 1/97).
Fix in `PercolatorTrainer.TrainWithScorePrefilter`: when round 2's rows are round 1's, round 2 starts from a single
feature like round 1 (logged). With it off and the second round forced, the model is bit-identical to single-round.
Full-size round 2 never equals round 1 (Stellar 300,000 vs 199,998; Astral 300,000 vs 199,999), so goldens are
unchanged. New FdrTest check (red before, green after, SVM and GBDT), the TestSubsetLibraryBuild workaround removed;
gate 683/683, 0 inspection. Open: GBDT on that tiny library fails with or without PB (sits at the 100-target floor);
the test leg passes at exactly 100 at 1%, a thin margin; at full size round 2's start still mixes out-of-fold and
fold-mean scores (fixing it would move goldens). Logs `ai/.tmp/agent-pbsmall/`.

**s82-off finished (82 files, size-weighted split, GBDT, PB off, protein-compact pass 2, refit off; 2026-11-08 19:21).**
Experiment-level precursors, on-target split FDP (`ai/.tmp/sessions/20261104-night/s82off.out`): pass 1 at q 1% 85,471
(FDP 0.71%), found at FDP 1% 89,086; pass 2 (protein-compact) at q 1% 92,630 at **FDP 1.29%**, found at FDP 1% 90,328.
Protein-compact's pass 2 is anti-conservative at 82 files (q 2% -> 2.55%, q 5% -> 6.26%), as suspected from its per-run
union; transfer arms on links come next. Wall time 66,535 s = 18.5 h on a shared machine: stages 1-4 39,782 s, stage 5
(first-pass FDR) 2,724 s, stage 6 (pass-2 rescoring) 21,139 s, second-pass FDR 953 s, stage 7 496 s, FDRBench 444 s,
blib 998 s. DIA-NN 82 files took 8.1 h. Clean single-file timings and dotTrace started 19:21 (`runs-timing	iming.log`).
Review note for the runtime work: with PB on, round 1 is rescored over every file three times (round-2 rows, score
pass, experiment fold; PercolatorEngine.cs ~1542, ~1762).

**Branch pushed (2026-11-08 ~21:05):** `Skyline/work/20261108_osprey_protein_best` at 1cbe1463bd (no PR yet). How to
run these tests on a second machine (data, library rebuild, settings, expected numbers, profiling, what is left):
`TODO-20261030_osprey_scoring_library-other-machines.md`. Profile-Osprey `-OspreyArgs` no longer needs the Stellar
test directory (3116a4f0). First dotTrace snapshot of PerFileScoring (A10_014): `runs-timing\profile-full.dtp`;
its report is not read yet (installed Reporter 2022.1 cannot read a 2026.2.1 snapshot).

**PerFileScoring slowdown is the experiment settings, not the code (dotTrace, 2026-11-08 22:00).** A10_014,
`--task PerFileScoring`, 64 threads, split-sized library, sampling scoped to the main search (another user's 2 Osprey
jobs held ~26 cores throughout). Coelution scoring: master 61591d866b 64.6 s (68,745 cand/s); branch at defaults
65.5 s (67,856 cand/s); branch with the SEA-AD experiment settings 317.8 s (13,854 cand/s). Branch-defaults and
master profiles match method by method. With the settings: TukeyMedianPolish.Compute own 283 -> 2,437 core-s (called
from CandidateLibCosine, ScoreWindow, CorrelationScoring.Set and the CWT fallback), MzBucketIndex.LowerBound 163 ->
1,126, CandidateLibCosine 81 -> 682, CWT Convolve 427 -> 1,162, plus ~3,500 core-s of new feature calculators
(dominance, reference-kth, time correlations, median-polish fits, CropToPeak). Double-counting dedup exists on master
too (16 s vs 27 s wall; master's profiler bracket ends before it). Snapshots and reports
`D:\Users\brendanx\test\osprey-runs\sea-ad\runs-timing\profile-{master,branchdefault,full}.dtp` / `-report.xml`
(read with dotTrace Reporter 2026.2.1, `_tools\dottrace-cli-2026.2.1`); diff script
`ai/.tmp/sessions/20261104-night/profdiff.py`. Per-setting cost (each added alone to the defaults): `runs-timing\addone.log`.

**Per-setting PerFileScoring cost (A10_014, 64 threads, coelution scoring; another user's jobs on the machine, +-15 s
noise; `runs-timing\addone.log`).** Each added alone to the branch defaults (65.5 s): FEATURE_MASK=none 84.2,
XIC_FRAGMENTS=12 81.9, LOESS 0.10 + MIN_RT_TOL 1.0 + TC_HALF_WINDOW 0.40 75.5, CORR_FRAGMENT_TOLERANCE=7 69.1,
LOCAL_RT_TOLERANCE=15 65.6, REF_XIC=corr 56.6; mask + XIC 12 together 121.6. Each dropped from the full set (267.0):
-mask 215.9, -XIC 12 216.8, -small three 223.4, -corr tolerance 235.0, -local RT 269.9, -REF_XIC corr 292.1 (dropping
it is slower). No single setting dominates; they multiply (more fragments, longer traces, a second XIC set, every
feature over all of it). Brendan: several cannot be dropped without losing detection power, so the work is shared
intermediates (median-polish fit and crops from the pick, one chosen-peak correlation matrix, the second extraction's
m/z lookups; sub-agent on local `Skyline/work/20261108_osprey_scoring_share`, byte-identical gate) and pipelining:
largest-window-first scheduling, dedup inside each window task, an ordered producer-consumer parquet writer
(Skyline's ProducerConsumerWorker pattern).

**Decision (Brendan, 2026-11-09): performance is enough for the #4950 checkpoint merge.** UW8 measures Osprey 1.33x
faster than DIA-NN on 3 SEA-AD files on an i9 without `--parallel-files`. Further tuning goes to a follow-up issue
(draft `ai/.tmp/sessions/20261104-night/issue-perf-draft.md`, not filed); no full feature-pruning study now, but keep
gathering data that targets it. MACS2 re-tests `--parallel-files-scoring 4` (the earlier ~2.2x optimum) when no other
user's jobs are running: `pf-idle.ps1`, log `D:\Users\brendanx\test\osprey-runs\sea-ad\runs-pfidle\pf-idle.log`.

**UW8 performance work and same-machine DIA-NN (2026-11-08 to 11-10; full detail in the "BRENDANX-UW8 results"
section of `TODO-20261030_osprey_scoring_library-other-machines.md`, night log `ai/.tmp/night-session-budget-20261109.md`).**
Branch `Skyline/work/20261109_osprey_scoring_uw8` (pushed): 4ecdc54fee + f90d19aaa6 on 1cbe1463bd.
- 4ecdc54fee, coelution speedups, output byte-identical: largest-window-first scheduling, the 7 ppm correlation
  XICs in the scan-major pass with a shared m/z bucket lookup, median polish of pick candidates in per-thread
  buffers. A10_014 coelution 182.8 -> 124.1 s (-32%). Single-setting ablations: XIC 12 and CORR_FRAGMENT_TOLERANCE
  7 each cost ~61 s of the 105 s the SEA-AD settings add; REF_XIC and LOCAL_RT ~free.
- f90d19aaa6, transfer second pass: paired decoys keep first-pass peaks; reconciliation, gap fill and multi-charge
  consensus take only the blib's precursors (`ExperimentOutputSet`, the blib's experiment-level gates on pass-1 q);
  the peptide q floor uses reported charge states only (bug: an unreported charge state re-scored at a sibling's
  boundaries could move a reported peptide's q; 3 of 74,210 at 3 files). With the fix, old and new rules give
  identical blibs; re-scored peaks -89%. Stage 6 time barely moved: on UW8's SATA HDD it is bound by reading the
  4.1 GB `.spectra.bin` and the 3.6 GB `.scores.parquet` per run, not by scoring.
- MACS2's share and pipeline branches: ~0 and ~6 s/file on UW8; not merged (Brendan).
- Same machine (UW8 i9-14900K, 32 threads), size-weighted split library, at true FDP 1% (pass 2):

  | files | Osprey f90d19aaa6 | DIA-NN 2.7.0 | Osprey vs DIA-NN |
  |---|---|---|---|
  | 3 | 15.2 min, 74,643 | 20.15 min, 78,667 | 1.33x faster, -5.1% |
  | 16 | ~84 min, 89,244 | 104.9 min, 95,115 | 1.24x faster, -6.2% |
  | 82 (Osprey diagnostics off) | 7 h 27 min, 96,654 | 9 h 49 min, 101,269 | 1.32x faster, -4.6% |

  Reported q 1% reads FDP 0.99% (Osprey 82) vs 0.78% (DIA-NN). Master 813bf69cee at its defaults on the 16 files:
  55.5 min, 54,504 (q 1% reads 1.17%). The branch's first-pass parquet is 3.62 GB/run vs master's 1.75 GB - the
  feature set is now the main disk and FDR-read cost (TODO-20261110_osprey_feature_set.md).

**Method note (Brendan).** Everything varied here (PROTEIN_BEST, OSPREY_EXPERIMENT_AGG=mean-best-N, a future qualify
gate) acts inside FirstPassFDR, so once one baseline is scored each variant is `-Task FirstPassFDR -LinkFrom <run>`
on hard links: ~30 min at 62-82 files instead of 6-8 h.

**Disk.** The split library nearly doubles candidates (6.18M per file): ~3.9 GB of scores per file, the same again
reconciled in pass 2. Freed ~1.4 TB on D: (now ~1.4 TB free): unregistered the WSL distro OspreyLinux (CHS 446-file
and SEA-AD Linux runs; logs, diagnostic HTML, stats and protein groups in
`D:\Users\brendanx\test\osprey-runs\_archive\wsl-OspreyLinux`; rootfs tarball kept in `D:\WSL`), deleted the TDP-43
.raw on D: (spectra.bin on E:) and this session's 3-file parquets.

**Harness bug found and fixed (23:30 PST).** The first 62-file mean-best-2 arms were set by exporting
OSPREY_EXPERIMENT_AGG, which `Run-SeaAd.ps1` strips (run.log: `[PATH] experiment-agg: max`; fdrbench byte-identical
to off). Both arms were removed and rerun with `-ExperimentAgg mean-best-2` (run.log now `experiment-agg: mean-best-2`).
OSPREY_PROTEIN_BEST and OSPREY_RECON_REFIT are not stripped (listed in run.log's Environment switches), so the PB and
no-refit results stand.

**In flight (2026-11-07 23:40 PST).**
- `pb62-mb2.ps1` (log `runs-pb\pb62.log`): 62 files, uniform split, FirstPassFDR on links: mean-best-2 alone, then
  mean-best-2 + PB max.
- `s82-chain.ps1` (log `runs-pb\s82.log`), waits for PB62MB2DONE: 82 files, size-weighted split, refit off, one exe
  `_bin\n1107-pb-pass2`: baseline (all stages, protein-compact pass 2), then FirstPassFDR-only mean-best-2 and
  mean-best-2 + PB (`-ExperimentAgg`), then transfer, PB + transfer, PB + protein-compact (Stage 5 onward on links;
  reconciled parquets dropped after each arm's pass-2 FDRBench). Baseline ~8 h, whole chain ~12-14 h.

**Next.**
- Read the 82-file arms: does PB + transfer hold, is the transfer-only arm honest (halves stay together, per the note
  from the #5011 session above), does protein-compact's per-run union inflate FDP at scale.
- Experiment-wide qualify gate for protein-compact: OSPREY_PROTEIN_COMPACT_QUALIFY was never committed on any pwiz
  branch (`-QualifyBy experiment` in Run-SeaAd.ps1 is a no-op); design in
  TODO-20260804_osprey_pass2_ab_and_library_production.md; separate OSPREY_PROTEIN_COMPACT_QUALIFY_FDR; the runner should
  refuse it on builds that cannot honour it. Mike's protein-compact testing was at ~3 files.
- Pass-2 consistency: OOF vs fold-mean rescoring; a finer score-to-q table.
- PB refinements: size normalisation (#4580), feedback each iteration.
- Eventually one PR, possibly into #4850. Nothing to GitHub until Brendan says.

#### Recovered detail for 2026-11-07 (sub-agent status files)

- Pass-2 loss counts (agent pass2-loss): transfer keeps pass-1 q for 196,037 peaks; 290,914 moved and 14,276 missing get a new
  run q; "Raised 30,182 of 178,955 experiment q to best run-level". q2 >= q1 always (0 gains). Lost IDs: median q1 0.00016 ->
  q2 0.27, score 7.7 -> -3.7; 5,768 had all three runs' peaks moved. Refit bias reproduced offline: lib 19.72 -> 20.80 min
  where its own data median is 21.99. [unmerged, local nightlywork/20261107_refit_bandwidth]
- Score-to-q table (pass2-loss): 1,000 equal-count bins over ~4.4M rows; near 1% it steps 0.0048 -> 0.0104, so every pass-1
  good row at run q 0.006-0.01 maps above 1% at an unchanged score (8,789/8,789). A 10k/50k-bin table rescues only 173 of 2,896
  residual losses. Tolerance floor 0.1 min binds (within-peptide MAD 0.009); cap 0.58 does not. An earlier "pass-1 clamp" note
  was an np.interp artifact - LoessRegression extrapolates linearly both ways. [unmerged]
- Sidecar format (agent decoy-origin, read_fdr_sidecar.py): FdrExperimentSidecar v3 = 32-byte header, 44-byte records (u32
  entry_id, f64 prec_q, pep_q, prot_q, agg_score, pep), trailing stamp; entry_id = blib RefSpectra row index (id-1) of the
  TARGET, paired decoy = index | 0x80000000 (BlibDecoyPairs.Pair). Validated: all 2,641,338 fdrbench rows join, |dq| <= 5e-12.
  [unmerged, tool]
- PB pass 2 implementation (agent pb-pass2): ProteinBestSidecar; declared FirstPassFDR output and PerFileRescoring input;
  resume requires it; FrozenModelScorer.ScoresProteinBest; Stage 7 verify path loads the column; ModelDiagnostics task and
  library build still refused with PB. TestProteinBestPipeline 2m04s; TestPass2ProteinBestColumn. [unmerged, c213f37184]

### 2026-11-11 - #5016 merged into #4950

PR [#5016](https://github.com/ProteoWizard/pwiz/pull/5016) squash-merged into `Skyline/work/20261028_osprey_diann_fdr_gap`
as 6e3df3130c. Shipped: `--protein-best on|off` (off by default, so the default output equals master's and the
regression goldens are master's), the identical-output coelution speedups, the transfer pass 2 reconciling only reported
precursors, `docs/25-diann-gap-settings.md`, and a pwsh install fallback for fresh Linux agents (PowerShell 7.7.0
reached NuGet without `powershell.linux-x64`). TeamCity: 13/13 green on 3d8b2772ae; Osprey Perf/Regression 4259333
SUCCESS on 29495431a9 (the head differs only in the two Linux build scripts). Branch deleted. Still local, for later PRs
onto #4950: `nightlywork/20261110_gbt_oof_key` (671beae0f5), `nightlywork/20261110_master_merge` (3244efc140, to redo
on #4950), pwiz-perfbase `nightlywork/20261110_inwindow_parallel` (b97c39dff4 + da206d56df). Detail in
TODO-20261030_osprey_scoring_library-other-machines.md.

### 2026-11-11 - master merged into #4950; #5019 opened

Master merged into #4950 as 10a7d56bec (fast-forward push; goldens = master's; tree = the verified trial merge
3244efc140 plus the two Linux build scripts); Perf/Regression 4259568 queued. PR
[#5019](https://github.com/ProteoWizard/pwiz/pull/5019) onto #4950, branch `Skyline/work/20261111_osprey_gap_pr3`
(pwiz-perfbase): cherry-picks 5e487db3d7 (OSPREY_GBT_OOF validity key), 3cb5347997 + 245afa97c5 (in-window parallel
coelution scoring and its window-retention fix). Gate 693 + 0 inspection, regression-parallel 49 PASS / 0 FAIL
(`ai/.tmp/sessions/20261104-night/pr3-gate.log`, `pr3-regression.log`); Perf/Regression 4259570 queued. Removed the
stale pwiz-fdrgap worktree (clean, nothing unpushed; it held the #4950 branch at c0c2bcd43c).

### 2026-11-11 - #5019 on hold (draft) until the in-window change shows a visible gain

Brendan: no added complexity for a theoretical gain the user cannot see. No wall-clock gain is measured. Six interleaved
pairs, defaults, 72 threads, MACS2 at 50-65% load: coelution 38.4 s base vs 39.7 s new, run 150 s vs 156 s (run logs
`D:\Users\brendanx\test\osprey-runs\sea-ad\runs-inwindow\*m[1-6]-*\run.log`; walls `ai/.tmp/sessions/20261104-night/
def72-mem*.log`). Recipe 72-thread pairs t1/t2: 118/132 s, 151/125 s. Ceiling from 88-94% busy window threads: 6-14% of
coelution, ~1-3% of a default run, 3-7% at the recipe. Unpaired hint: recipe 8 threads 573 s base vs 417-424 s new
(base ran 3 h earlier); confirm with a pair before citing. Cancelled the 06:30 quiet-timing fallback (load 86%).
Next: paired recipe 72- and 8-thread arms on a quiet machine; if no user-visible gain, revert 3cb5347997 + 245afa97c5
(merge, no rebase) and reduce #5019 to the OSPREY_GBT_OOF key.

### 2026-11-14 - #5019 closed; OSPREY_GBT_OOF key split into #5037

No visible gain was ever measured for the parallel scoring, so #5019 is closed unmerged. The standalone key commit
5e487db3d7 was cherry-picked onto the #4950 head 849586af76 as 6997607462, branch `Skyline/work/20261114_osprey_gbtoof_key`,
[#5037](https://github.com/ProteoWizard/pwiz/pull/5037) against #4950. Gate 684/684, inspection 0
(`ai/.tmp/sessions/20261112-5023/gbtoof-gate.log`). Caveat: it re-keys existing OSPREY_GBT_OOF=1 output directories, so
they are not adopted by a build with it; keep UW8's #5036 runs on #5036 builds until they finish.

### 2026-11-14 - #5037 merged

Perf/Regression #388 (4265713) SUCCESS on 6997607462; squash-merged into the #4950 branch as a571fb447b. Work branch
deleted (local and remote).

## Open questions and unfinished items (carried from phases 1-2)

- OspreyDatasetRun.psm1 gendecoy pairing-manifest elseif is uncommitted (from 2026-10-30); gendecoy q 1% -> FDP 1.76%.
- pwiz-blib branch (42d9c53126, 26ea0d9a9d) unpushed, no PR; issue #4948. Fix must not trip IsRedundantLibrary; needs a
  non-redundant .blib test input. Skyline findings 2-5 in the TODO still unfiled.
- Mutation-decoy library (`decoys\lib\...-mutdecoy1712`) never searched with Osprey; reverse decoys near-copy other targets
  18.6% vs 1.0% for mutation decoys, and Osprey's co-assignment gate checks only the own target.
- Linux regression patch (regression-linux.patch) recovered 2026-11-10 from the session scratchpad before it was cleared:
  MACS2 `ai/.tmp/sessions/20261104-night/scratchpad-rescue/linuxregress/regression-linux.patch` (local only, not pushed);
  apply before Linux regression runs;
  WSL OspreyLinux was unregistered on 2026-11-07 (rootfs tarball in D:\WSL).
- SVM path is not bitwise across Windows/Linux (PrecursorPep <= 8.6e-16); only GBDT was made deterministic.
- #4993 decisions flagged for Brendan: per-half +1 vs one +1 for the union; lowered subset floors (0.7 -> 0.6, export floor on
  the total). Post-capture regression-parallel against new goldens was done serially, not in parallel.
- In-stratum protein-aware excess under GBDT OOF (fold-mean rescoring of training rows) remains; affects #4993, PB pass 2 (231
  same-apex score drops) and the GBDT pass-2 FDP on Stellar (1.15-1.19%).
- Shadow-detail round 2 (c34dd8d345): confirm whether it went into #4998; gain +324 at 0.5%, flat at 1%.
- wide_* (93-96) and heavy/tight, dominance families add ~0: candidates for pruning in the feature-cost analysis.
- Coelution scoring cost of OSPREY_CORR_FRAGMENT_TOLERANCE (+65% in twoxic) to account for before any default flip.
- 1.7.12 NN with Osprey features at ~52.9k shows ensemble size (96+ CV nets) gives +5.9% over GBDT at 300k; untested in Osprey
  whether GBDT on all rows + OOF fully matches it.
- Score-to-q table resolution near 1% (1,000 bins) and refit keep/remove decision remain open (TODO lists both).
- Cleanup: C:/t/prBpre clone; protshuf libs (22 GB) and runs (11 GB); diann1712 (9.6 GB); pwiz-cdexp worktree; decomp ablation
  process 61340 may have kept running.
- Decomp ablation finished only 2 variants; per-family offline ablation of the late features is incomplete.

### 2026-11-21 - Second dataset: TDP-43 every-8th (21 files), Osprey now ahead of DIA-NN

Master-equivalent exe (`_bin\nnfdr`, GBDT, default 70 of 109 features, protein-best), 21 files from the E: caches,
library `target+decoy+entrapment-20260817` (the October library), FDRBench both passes. Run
`D:\Users\brendanx\test\osprey-runs\tdp43\runs\tdp43-21files-libdecoy-r1.0-defaultevery8-now`; 43,702 precursors at 1%.
Compared with the same DIA-NN 2.7 reports as October (`compare-view.ps1`):

| | DIA-NN | Osprey | Osprey vs DIA-NN |
|---|---|---|---|
| Pass 1 at FDP 0.2% | 39,638 | 43,256 | +9.1% |
| Pass 1 at FDP 0.3% | 41,922 | 44,841 | +7.0% |
| Pass 1 at matched FDP 0.35% | 42,490 | 45,158 | +6.3% |
| Pass 2 vs MBR at matched FDP 0.35% | 43,149 | 45,200 | +4.8% |
| q 1%: kept, FDP | 46,015 at 0.63% | 43,650 at 0.24% | |

- October on the same files and DIA-NN report: Osprey 18,316 vs 44,467 (-59%, `tdp43\cmp21-fp-pass1`,
  `ai/.tmp/handoff-20261030.md`). SEA-AD at 82 files is still -5.6% at FDP 0.5%; TDP-43 plasma EV is not SEA-AD-shaped.
- Osprey is very conservative here: q 1% gives FDP 0.24%, so its curve ends at FDP 0.35% and nothing above that can be
  matched. At reported q 1% DIA-NN keeps 5% more, at 2.6x Osprey's FDP.
- Stage times are contended (the TDP-43 .raw download ran 04:21-05:50, then an 82-file SVM arm): PerFileScoring 6,665 s,
  FirstPassFDR 563 s, PerFileRescoring 232 s, SecondPassFDR 38 s.
- Outputs: `D:\Users\brendanx\test\diann-vs-osprey\tdp43\cmp21-fp-pass1-every8-now`, `cmp21-mbr-pass2-every8-now`.

### 2026-11-23 - TDP-43 at full scale (163 files): Osprey arm done, DIA-NN arm running

Osprey master 925410c (shipped defaults, `--threads 72 --parallel-files-scoring 4 --parallel-files-rescoring 8` as the
SEA-AD baseline, FDRBench both), library `target+decoy+entrapment-20260817`, the 163 caches on D:. Run
`D:\Users\brendanx\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-default`: 6 h 54 min, exit 0,
+274 GB on D:, 4,696 protein groups at 1%. From `SEA-AD/tools/pass1_fdp.py`:

| view | q 1% kept | its true FDP | at true FDP 1% |
|---|---|---|---|
| pass 2, experiment | 69,549 | 0.11% | 79,819 |
| pass 2, run | 93,908 | 5.2% | 78,532 |
| pass 1, experiment | 69,675 | 0.11% | 74,364 |
| pass 1, run | 96,294 | 6.1% | 78,961 |

- **Own-protein FDP only - not an auditable reading.** The library is the unsplit one (all entrapment on its own
  proteins) and protein-best is on in both passes (run.log line 17), so per the standing rule above the entrapment
  collapses: FDP 0.11% at q 1% is that collapse, not a 10x-conservative q. These counts are not comparable with the
  SEA-AD headline (96,654 vs DIA-NN 101,269), which was read on the size-weighted split library. A calibration and
  DIA-NN comparison at 163 files needs both arms on `target+decoy+entrapment-20260817-split-sized`.
- The run-scope rows (FDP 5-6% at q 1%) are not a calibration failure: the run view pools per-run q over 163 runs, and
  that union inflates with run count by construction. Per-run q is judged only against single-run FDP; the
  experiment-wide q is the one that must hold as runs grow.
- Trap hit first: 46 raw mtimes restored by Python `os.utime` with float seconds landed 1 ms below the cache's
  `source_mtime`; Osprey truncates to ms, judged the caches stale and died at file 3 ("no reader for this instrument
  vendor format"). Restore with `os.utime(path, ns=...)` or `[IO.File]::SetLastWriteTimeUtc`, and verify with the
  truncating .NET conversion, not a rounded one.
- DIA-NN 2.7.0 arm started 14:34, the SEA-AD 82-file flags (`--reanalyse`, `--qvalue 0.05`, 72 threads) on the same
  163 raws, library re-predicted from the same Osprey library (2,782,820 peptides, 1,391,232 entrapment, 3,081,739
  precursors, identical to SEA-AD's). Launcher `ai/.tmp/sessions/20261121-tdp43/Start-Tdp43Diann.ps1`, output
  `D:\Users\brendanx\test\osprey-runs\tdp43-plasma-ev\diann\diann-search-163`. SEA-AD's 82 files took 8 h 6 min on
  MACS2, so expect ~16 h.

### 2026-11-25 - TDP-43 163 files, non-split: DIA-NN result; split arms and protein-free arms queued

DIA-NN finished 11/24 07:05 after **16 h 31 min** (59,483 s, `diann\launcher.log`), against Osprey's 6 h 54 min.
Combined entrapment FDP 2E/(T+E), entrapment = every protein carries `_p_target`, from `report.parquet` /
`report-first-pass.parquet`; 70,331 matches DIA-NN's own "Target precursors at 1% global q-value":

| | Osprey 925410c | DIA-NN 2.7.0 |
|---|---|---|
| final, experiment q 1%: kept (FDP) | 69,549 (0.11%) | 70,331 (0.78%) |
| final at FDP 1% / at 0.11% | 79,819 / 69,549 | 72,231 / 56,543 |
| first pass, experiment q 1% (FDP) | 69,675 (0.11%) | 70,679 (0.89%) |
| per-run q 1% union (FDP) | 93,908 (5.2%) | 81,184 (2.3%) |
| protein groups at 1% | 4,696 | 4,985 |

- Not an auditable FDP comparison: on the unsplit library entrapment sits on its own proteins, which collapses
  Osprey's FDP under protein-best and shifts DIA-NN's by a different amount. Counts at reported q are even.
- Queued (Brendan, 11/25), all 163 or 82 files, Osprey head aa864c3d2e with auto lanes:
  1. TDP-43 split-sized, Osprey then DIA-NN (`ai/.tmp/sessions/20261121-tdp43/Start-Tdp43SplitChain.ps1`, started
     11:10; the non-split head run was stopped after 30 min, folder `...defaulthead-aa864c3d2e-stopped-nonsplit`).
  2. SEA-AD with every peptide its own protein, Osprey and DIA-NN.
  3. TDP-43 the same.
  Goal: measure how much each tool gains from protein information ("protein boosting") against its plain
  spectrum scoring. The original DIA-NN observation (-15% on Carafe's per-peptide `_pepNNNNN` accessions) was not a
  fair test: Osprey's `CarafeProteinIdNormalizer` strips that suffix, so Osprey had protein groups and DIA-NN did not.
  The protein-free library must therefore use per-peptide accessions Osprey does not regroup.
- Coverage matrix (goal: split and protein-free for each dataset and tool):

  | | SEA-AD split | SEA-AD protein-free | TDP-43 split | TDP-43 protein-free |
  |---|---|---|---|---|
  | Osprey | done (MACS2 11/25 head + pre; UW8 11/09) | to run | done (7:22, 66,482 at FDP 1%) | to run |
  | DIA-NN | done on UW8 (9 h 49 min); MACS2 timed only unsplit | to run | done (16:28, 68,443 at FDP 1%) | to run |
- SEA-AD 82 split audit of the 11/25 MACS2 runs (`SEA-AD/tools/split_calibration.py`, split-sized lib), true
  on-target FDP; pass 1 / pass 2 at FDP 1%: pre-#5070 c21d734ce7 97,120 / 97,082; head aa864c3d2e 98,280 / 98,244
  (+1.2%), identical at 4 x 18 and auto 9 x 8. Reported q 1% honest in both (FDP 0.97% / 0.93%). Against DIA-NN's
  101,269 (UW8, same split): **-3.0%**, down from -4.6% at the f90d19aaa6 headline.
- Protein-free library built: `lib\astral\target+decoy+entrapment-20260817-single-peptide`
  (`ai/scripts/Osprey/Library/Build-PerPeptideProteins.py` from the unsplit drop): 2,782,820 peptides, each its own
  protein `sp|PP<n>|PP<n>_HUMAN` (entrapment `..._p_target`, 1,391,232), decoys `decoy_` + pair; no `_pepNNNNN`
  token, so Osprey cannot regroup it. Not yet checked end to end: run 1 file and confirm the protein count in the
  log before the 82/163-file arms. FDP for it must use r over all entrapment (no on-target/own halves).

### 2026-11-25 - TDP-43 163 files, split-sized: Osprey HEAD result

- Osprey master aa864c3d2e, auto lanes (9), 72 threads, MACS2. Run dir
  `D:\Users\brendanx\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-defaultsplit-sized-head-aa864c3d2e-auto`.
- Wall 7 h 22 min: PerFileScoring 22,349 s, FirstPassFDR 1,397 s, PerFileRescoring 2,391 s, SecondPassFDR 416 s.
  Memory bounded (private troughs 55-65 GB, peaks 130-155 GB, one 170 GB first-round peak).
- Split audit (`split_calibration.py`, true on-target FDP):

  | | q 0.5%: kept (FDP) | q 1%: kept (FDP) | at FDP 0.5% | at FDP 1% |
  |---|---|---|---|---|
  | pass 1 | 63,712 (0.58%) | 67,013 (1.09%) | 63,017 | 66,482 |
  | pass 2 | 63,581 (0.57%) | 66,908 (1.09%) | 62,880 | 66,380 |

- Reported q is slightly optimistic here (1.09% at q 1%); SEA-AD split was 0.93%.
- Not comparable with the non-split 69,549 (FDP 0.11%): that library hides entrapment on its own proteins.
- 4,696 protein groups; 67,160 library spectra.
- DIA-NN split started 18:42 (library predicted in 209 s), ~16.5 h, so ~11:15 on 11/26.

### 2026-11-26 - Random-protein library (protein assignments shuffled), both tools

- A companion to single-peptide proteins: start from standard entrapment and shuffle protein
  assignments, so grouping is random. Split minus random = what true biological grouping adds; random minus
  single-peptide = what grouping adds by chance (more attempts per protein at a detectable peptide). A
  library-level shuffle applies to DIA-NN too, unlike `OSPREY_PROTEIN_BEST_SHUFFLE` (Osprey only, recorded
  only as "flat").
- Built by `ai/scripts/Osprey/Library/Build-ShuffledProteins.py` (seed 20261126) at
  `D:\Users\brendanx\test\osprey-runs\lib\astral\target+decoy+entrapment-20260817-random-protein`: whole
  protein lists permuted among the 2,782,820 forward peptides, accessions renamed neutrally (`sp|RP<n>|...`,
  no `_p_target`), so entrapment is identified by sequence only (DIA-NN FDP must not use the suffix).
  348 shuffle-entrapment sequences drawn from two targets had their lists merged. Log
  `ai/.tmp/sessions/20261121-tdp43/build-random-protein.log`.
- Assess with peptides-per-protein histograms (library peptides, not residues: attempts per protein)
  (`ai/.tmp/sessions/20261121-tdp43/protein-size-histograms.log`):

  | Library | Proteins | All peptides per protein, median | Target-holding proteins | Target peptides per protein, median | Entrapment on target proteins |
  |---|---|---|---|---|---|
  | standard | 41,274 | 51 | 20,637 | 51 | 0% |
  | split-sized | 41,223 | 43 | 20,637 | 51 | 48.7% |
  | random-protein | 41,274 | 51 (identical histogram) | 41,165 | 26 | 100% |
  | single-peptide | 2,782,820 | 1 | 1,391,588 | 1 | 0% |

  Random keeps attempts per protein exactly but halves the TARGET attempts per protein; split keeps target
  attempts exactly but enlarges target proteins. Neither leaves both unchanged; read results with that.
- split_calibration.py on it: `--n-target 1391588 --n-on 1390993` (manifest counts; check against the TSV).

### 2026-11-26 - TDP-43 163 files, split-sized: DIA-NN result and the comparison

- DIA-NN 2.7.0, same split-sized library, MACS2: 59,282 s (16 h 28 min), finished 11:10. Report
  `D:\Users\brendanx\test\osprey-runs\tdp43-plasma-ev\diann-split-sized\diann-search-163\report.parquet`.
- Split audit (`split_calibration.py --diann`, true on-target FDP):

  | | q 1%: kept (FDP) | at FDP 0.5% | at FDP 1% | Wall |
  |---|---|---|---|---|
  | Osprey aa864c3d2e, pass 2 | 66,908 (1.09%) | 62,880 | 66,380 | 7 h 22 min |
  | DIA-NN 2.7.0 | 68,010 (0.91%) | 64,802 | 68,443 | 16 h 28 min |

- Osprey is -3.0% at FDP 1% (-3.0% at 0.5%), the same gap as SEA-AD on the split library (98,280 vs 101,269),
  in 45% of DIA-NN's wall time.
- The non-split TDP-43 reading (Osprey 79,819 vs DIA-NN 72,231 at "FDP 1%", +10.5%) was an artifact of
  own-protein entrapment: moving to the split library cost Osprey 17% and DIA-NN 5%. So Osprey's protein
  boost is larger than DIA-NN's and the standard library cannot see it. The single-peptide and random-protein
  arms (SEA-AD, queued 11/26) measure each tool's boost directly.

### 2026-11-26 - SEA-AD 82 files, single-peptide library: Osprey result

- Osprey master aa864c3d2e, auto lanes, 72 threads, MACS2, E: caches. Run dir
  `D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultsingle-peptide-head-aa864c3d2e-auto`.
  Wall 3 h 38 min (13,118 s). The re-download of the 21 SEA-AD raws (11:10-11:30, since moved to E:) overlapped
  its library load and blib build.
- 75,986 protein groups at 1% protein FDR: about one per detected peptide, so no regrouping.
- FDP over ALL entrapment (no own/on-target halves here): assignment from
  `ai/.tmp/sessions/20261121-tdp43/make_all_entrap_assign.py`, counts over the peptides the TSV holds,
  `--n-target 1131671 --n-on 1131437` (r = 0.9998). Log `ai/.tmp/sessions/20261121-tdp43/audit-seaad-single-peptide-osprey.log`.

  | | q 0.5%: kept (FDP) | q 1%: kept (FDP) | at FDP 0.5% | at FDP 1% |
  |---|---|---|---|---|
  | pass 1 | 79,148 (0.38%) | 85,896 (0.82%) | 82,032 | 87,622 |
  | pass 2 | 79,107 (0.37%) | 85,880 (0.82%) | 82,085 | 87,607 |

- Against Osprey on the split library (98,280 at on-target FDP 1%): -10.8%. Reported q is conservative
  here (0.82% at q 1%). The DIA-NN single-peptide arm (started 15:22) gives the matching number for DIA-NN.

### 2026-11-26 - SEA-AD 82 files, single-peptide library: DIA-NN result, each tool's protein boost

- DIA-NN 2.7.0, single-peptide library, 82 raws from E:, same flags as the UW8 split arm (72 vs 32 threads):
  25,389 s (7 h 03 min). Report `D:\Users\brendanx\test\diann-vs-osprey\seaad-single-peptide\diann-search-82\report.parquet`.
  Audit (all entrapment, r 0.9998): q 1% kept 94,202 (FDP 0.93%); at FDP 0.5% 88,233, at FDP 1% 94,767.
- The UW8 split report (`U:\data\MacCoss\Osprey\sea-ad\diann-search-82-uw8\report.parquet`) reproduces 101,269.
- Protein boost, true FDP 1%, SEA-AD 82 files:

  | | split-sized lib | single-peptide lib | boost |
  |---|---|---|---|
  | Osprey aa864c3d2e (pass 2) | 98,244 | 87,607 | +12.1% (single = split -10.8%) |
  | DIA-NN 2.7.0 | 101,269 | 94,767 | +6.9% (single = split -6.4%) |
  | Osprey vs DIA-NN | -3.0% | **-7.6%** | |

  Grouping hides about 60% of Osprey's scoring gap to DIA-NN. (Split FDP reads the on-target half,
  single-peptide all entrapment; both true FDP.)
- Which precursors grouping adds (`boost_anatomy.py`, k = split precursors found in the protein):

  | k | 1 | 2 | 3-4 | 5-9 | 10-19 | 20-49 | 50+ |
  |---|---|---|---|---|---|---|---|
  | Osprey: lost without grouping | 11.6% | 12.9% | 14.6% | 16.4% | 13.9% | 11.8% | 10.1% |
  | Osprey: net without grouping | +13.6% | -2.1% | -10.4% | -15.4% | -13.7% | -11.8% | -10.0% |
  | DIA-NN: lost without grouping | 7.5% | 7.3% | 10.2% | 9.8% | 8.1% | 6.2% | 5.4% |
  | DIA-NN: net without grouping | -1.4% | -4.0% | -8.3% | -9.2% | -7.8% | -6.0% | -5.2% |

  Osprey's grouping penalizes single-hit proteins (their protein-best column reads the decoy-median floor),
  and the single-peptide arm also gains 994 precursors from proteins the split arm found nothing in
  (DIA-NN: 184). DIA-NN's single-hit proteins barely move. Every precursor lost sits just past the cut
  (single-peptide q 0.01-0.1) in both tools.
- Agreement (`split_calibration.py --agree --agree-global`, pass 2): Osprey split vs DIA-NN split 90.5% both;
  Osprey single vs DIA-NN split 94.7%. Of the 10,629 precursors grouping adds to Osprey, 4,679 (44%) are not
  identified by DIA-NN, against 9.5% of the whole split set. Osprey single vs DIA-NN single: 92.8% both,
  6,340 Osprey-only, 13,494 DIA-NN-only.
- The 13,433 DIA-NN-only precursors with no grouping (`diann_only_in_osprey.py`): 0.3% absent from Osprey's
  pass-1 table, 52% just past Osprey's cut (q 0.01-0.05), 32% far down (q > 0.1). Per run (`rt_compare.py`,
  8 runs, Osprey first-pass apex vs DIA-NN RT): DIA-NN-only run IDs are at a peak > 0.25 min away 24.0% of
  the time, against 5.0% for precursors both find. So the no-grouping gap is mostly Osprey scoring the same
  peak lower (~3/4), with a different peak choice in ~1/4.
- Logs in `ai/.tmp/sessions/20261121-tdp43/`: audit-seaad-single-peptide-diann.log, anatomy-*-split-vs-single.log,
  agree-*.log, diann-only-in-osprey-single.log, rt-compare-single.log; timeline in
  `ai/.tmp/night-session-budget-20261126.md`.
- Cross-confirmation of each tool's grouping additions (`boost_confirmed.py`, boost-confirmed.log): of the
  12,275 precursors Osprey's split arm finds and its single-peptide arm does not, DIA-NN split finds 58.9%
  (DIA-NN single 46.5%), against 95.6% of Osprey's precursors found either way. Of DIA-NN's 7,137 additions,
  Osprey split finds 49.1% (Osprey single 27.9%), against 91.2%. Additions near the threshold confirm poorly
  in both directions; Osprey's are not worse confirmed than DIA-NN's.
- What the DIA-NN-only precursors (single-peptide arms) are (`abundance_classes.py`, `rt_compare.py`): median
  DIA-NN quantity at the 25th percentile of the shared set; DIA-NN identifies them in a median 26 of 82 runs
  (shared 80; Osprey-only precursors appear in a median of 1 DIA-NN run). In DIA-NN's run-level IDs, Osprey's
  run q <= 1% for 70.2% of shared and 9.7% of DIA-NN-only (<= 5%: 78.7% / 26.6%). The no-grouping gap is
  per-run sensitivity on weak, sparse signal.

### 2026-11-27 - SEA-AD 82 files, random-protein library: Osprey result

- Run dir `D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultrandom-protein-head-aa864c3d2e-auto`,
  22:25-01:56 (3 h 31 min), exit 0; 28,097 protein groups at 1% protein FDR.
- FDRBench (all entrapment, `--n-target 1131671 --n-on 1131437`, assign-random-protein-all): pass 2
  **88,125** at true FDP 1% (pass 1 88,139); q 1% keeps 86,245 at FDP 0.79%; at FDP 0.5% 82,773.

  | Osprey, SEA-AD 82, true FDP 1% | Precursors | vs split |
  |---|---|---|
  | split-sized (biological grouping) | 98,244 | |
  | random-protein (chance grouping) | 88,125 | -10.3% |
  | single-peptide (no grouping) | 87,607 | -10.8% |

  Chance grouping adds +0.6% (random minus single-peptide); biological grouping adds +11.5% over random.
  Random and single-peptide share 85,447; each finds ~2,200-2,700 the other does not, and the split arm
  finds 83.2% of each of those sets (98.5% of the shared set): threshold churn, not a systematic gain
  (random_vs_single.py, random-vs-single-osprey.log). Anatomy split vs random
  (anatomy-osprey-split-vs-random.log) has the same shape as split vs single (k=1 net +18.0%, 5-9 net
  -14.4%, 50+ -9.7%; 1,003 precursors from proteins split found nothing in). Caveat from the histograms
  above: random halves the target peptides per protein (median 26 vs 51), so a random protein's best other
  peptide is often entrapment.
- Reading the random arm: random grouping keeps the protein size distribution but carries no
  information, so a near-zero gain is the result an unbiased grouping score should give. A clear gain
  (e.g. +5%) would have meant the score favours grouped over ungrouped peptides regardless of content. One
  seed (20261126) cannot call +0.6% zero: the arms churn 2,200-2,700 precursors each way, and seed-to-seed
  variance needs ~5 shuffles (Osprey ~3.5 h per seed, DIA-NN ~7 h), not yet queued.
- protein_best under each grouping (`protein_best_dist.py`, protein-best-dist.log, first run's first-pass
  targets): split-sized quartiles -6.0 / -1.3 / 6.6, correlation with the precursor's own score 0.40;
  random-protein quartiles 5.0 / 9.0 / 10.2, correlation -0.003. Protein size is the same in both, so the
  difference lies in where detectability sits: real proteins not expressed in this tissue hold only
  undetected peptides (low protein_best), concentrating detectability in expressed proteins, while each
  random protein mixes peptides from many real proteins and nearly always includes an expressed one (high
  protein_best, unrelated to the precursor).
- What Osprey's per-run sensitivity gap is made of (single-peptide arms; `feature_gap.py`,
  feature-gap-single.log; 8 runs; DIA-NN run IDs at Q.Value <= 1% where Osprey's apex is within 0.1 min,
  binned by within-run DIA-NN quantity decile; medians DIA-NN-only / both):

  | Decile | n DIA-NN-only | Osprey fragment_coelution_sum | Osprey bounds_area | Osprey run q | DIA-NN Q.Value | DIA-NN Evidence | DIA-NN Ms1.Area |
  |---|---|---|---|---|---|---|---|
  | 0 | 4,821 | 2.6 / 3.3 | 16 / 15 | 0.39 / 0.13 | 0.0039 / 0.0009 | 1.51 / 1.49 | 0 / 0 |
  | 3 | 3,316 | 4.1 / 7.5 | 38 / 46 | 0.11 / 0.002 | 0.0036 / 0.0003 | 2.05 / 2.35 | 2.2e5 / 1.9e5 |
  | 5 | 2,483 | 5.2 / 11.6 | 60 / 86 | 0.062 / 0.0005 | 0.0035 / 0.0001 | 2.38 / 3.05 | 4.0e5 / 3.9e5 |
  | 7 | 1,872 | 6.4 / 19.4 | 106 / 193 | 0.036 / 0.0002 | 0.0038 / 0.00005 | 2.98 / 4.18 | 1.0e6 / 1.0e6 |
  | 9 | 474 | 9.5 / 44.8 | 300 / 1,503 | 0.022 / 0.00008 | 0.0025 / 0.00005 | 3.65 / 6.26 | 7.4e6 / 8.3e6 |

  At equal DIA-NN quantity and equal MS1 area, the DIA-NN-only precursors have half or less of the
  fragment coelution Osprey measures for shared ones, and DIA-NN rates them marginal too (run Q ~0.0035
  against ~1e-4, lower Evidence). They are precursors whose MS2 evidence is weak relative to their
  abundance. DIA-NN accepts them just inside 1% per run, and Osprey puts them at run q 2-40%. Next questions:
  whether these are fragment-library mismatch or interference, and whether DIA-NN's quantity on them comes
  from fewer fragments. Sequence traits (`class_traits.py`, class-traits-single.log) barely differ: the
  DIA-NN-only precursors are slightly shorter (median 11 vs 12 residues) and lighter (median m/z 538 vs
  595), with the same charge mix (36.7% vs 35.7% 3+). That fits fewer, weaker fragments, but no class of
  peptide accounts for the gap.
### 2026-11-27 - SEA-AD 82 files, random-protein library: DIA-NN result, and a confound in DIA-NN's split arm

- `D:\Users\brendanx\test\diann-vs-osprey\seaad-random-protein\diann-search-82\report.parquet`, 01:56-08:29,
  exit 0. True FDP 1% (all entrapment): **94,767**, the same set as single-peptide, and every one of the
  7,719,851 report rows has the same Global.Q.Value and RT as the single-peptide report, though the run used
  the random labels (`RP...`, 57,537 protein groups, 2.9% of rows shared). With these flags (`--pg-level 0
  --reanalyse`) DIA-NN's precursor result does not depend on protein grouping in these two libraries.
- So DIA-NN's "+6.9% protein boost" (split 101,269 vs single 94,767) needs another explanation. Differences
  between the arms (estimator-swap.log):
  - FDP estimator: split uses on-protein entrapment (n_on 565,555), controls all entrapment. Swapping them on
    the same report: DIA-NN single 97,060 (split estimator) vs 94,767; DIA-NN split 101,269 vs 101,153.
    The estimator accounts for up to ~2.4 points on the single report.
  - Run conditions: the split arm (`U:\data\MacCoss\Osprey\sea-ad\diann-search-82-uw8`) searched mzML on UW8
    at 32 threads; the control arms searched Thermo .raw on MACS2 at 72 threads; same DIA-NN 2.7.0, same
    flags, same library size (3,081,739 precursors). mzML is a faithful rendering of the vendor data, so
    neither input format nor machine is expected to move the result; a difference from either would point
    to a code-path difference and would itself need tracking down.
  - The MACS2 .raw search with the standard library (`U:\data\MacCoss\Osprey\sea-ad\diann-search-82`,
    entrapment in its own proteins) gives 107,394 (all-entrapment estimator), well above both.
  Hypothesis, not yet tested: DIA-NN applies protein evidence as a step after its base model, and that step
  makes no change in either the single-peptide or the random-protein library. Consistent with this:
  bit-identical reports (a step fitted to uninformative grouping would still move scores slightly). Osprey's
  protein-compact is also a step after the base model; its single-peptide, random-protein and split-sized
  arms are queued (`ai/.tmp/sessions/20261121-tdp43/Start-SeaAdCompactChain.ps1`, behind the parallel
  DIA-NN test). With input and machine not expected to matter, the split arm's
  101,153 (all-entrapment estimator) vs 94,767 is DIA-NN's gain from real grouping (+6.7%), and the
  standard library's 107,394 is consistent with a larger gain when entrapment sits in its own proteins. A
  DIA-NN split-sized .raw search on MACS2 would confirm the split figure under identical conditions. An
  alternative mechanism, also untested: protein-q filtering of the empirical library at the reanalysis step,
  which would likewise leave random and single identical.
- Split-sized FDP by entrapment half (`split_halves.py`, split-halves.log; shared = entrapment placed in target
  proteins, 565,555; own = entrapment in entrapment-only proteins, 565,882; precursors kept at true FDP 1%):

  | Arm | shared estimator | own estimator | both halves |
  |---|---|---|---|
  | Osprey protein-best, split-sized | 98,244 | 128,034 | 101,165 |
  | DIA-NN, split-sized (UW8 mzML) | 101,269 | 107,010 | 101,153 |

  The halves differ only in protein placement. Osprey's protein-best separates them strongly: entrapment in
  proteins with no target evidence is suppressed far more than entrapment on target proteins. DIA-NN
  separates them much less. Under the shared estimator Osprey is 3.0% behind DIA-NN; using both halves, the
  two are equal. Which estimator reflects real false IDs depends on how often a false match lands on a
  protein with no true evidence. Shared placement already includes target proteins with zero true evidence
  (unexpressed). Own placement adds proteins that hold no target peptides at all, which a real database does
  not contain, so it is the most favourable case for protein boosting. The 1:1 weighting of the two halves
  is set by the library design, not by data.

### 2026-11-27 - DIA-NN 2.7.0 split into per-file jobs: exact, and little faster on one machine

- Recipe (`ai/.tmp/sessions/20261121-tdp43/Run-DiannSplit.ps1`): pass 1 one process per file (predicted
  library, shared `--temp`, no `--reanalyse`); merge 1 over all files with `--use-quant --gen-spec-lib
  --out-lib` (cross-run step, writes the empirical library); pass 2 one process per file with that library
  and a second `--temp`; merge 2 with `--use-quant --matrices` for the report. Same flags as the 82-file runs.
- Test: 8 SEA-AD runs (every 10th, no pools), single-peptide predicted library, MACS2 otherwise idle
  (`D:\Users\brendanx\test\diann-parallel\seaad-8files\`, split_equiv.py, split-equiv.log).
- Equivalence: every split arm's report is **bit-identical** to the single command's: 664,612 rows, equal
  Q.Value, Global.Q.Value, RT and Precursor.Quantity on every row; 75,771 precursors at Global.Q 1%, 76,587
  at true FDP 1%. DIA-NN 2.7.0 output is also invariant to thread count (72, 36, 18, 9 per process).

  | Arm (processes x threads) | Total | Pass 1 | Merge 1 | Pass 2 | Merge 2 |
  |---|---|---|---|---|---|
  | 1 x 72, single command | 36:11 | 27:06 (first pass) | ~1.5 (cross-run, library) | 5:33 | ~2.1 |
  | 4 x 18 | 34:02 | 23:42 | 2:57 | 5:04 | 2:19 |
  | 2 x 36 | 39:12 | 27:01 | 3:00 | 6:51 | 2:20 |
  | 8 x 9 | 32:26 | 23:13 | 2:58 | 3:56 | 2:15 |

- On one machine the gain is at most ~10% (8 x 9): DIA-NN already keeps the 72 logical processors busy, and
  the two merges cost ~5 min against ~3.5 min for the single command's cross-run steps. The recipe's value
  is spreading pass 1 and pass 2 over several machines: each per-file step then takes about one file's time,
  and only the merges are serial.

### 2026-11-27 - Osprey with no protein evidence (`--protein-boost compact`, inert since #5070), split-sized library

- **Correction: this arm is protein boost off, not protein-compact.** At aa864c3d2e (#5070) `ProteinBoost.compact`
  is read only by `OspreyConfig.ProteinBest` (false), and the pass-2 q-value is the transfer regardless
  (`Pass2QValue`); the protein-compact competition is reachable only through `OSPREY_PASS2_QVALUE`, which
  `PerFileScoringTask` refuses because each run now trains its own model. Removal is #5084
  (TODO-20261126_osprey_remove_protein_compact.md). Protein-compact at 82 SEA-AD files, before #5070, is
  anti-conservative and its FDP grows with run count (its stratum is the union of per-run q 1% peptides):
  s82-off above (split library, on-target FDP, PB off) pass 2 at q 1% reads FDP 1.29% (q 5% -> 6.26%) and
  finds 90,328 at FDP 1% against 89,086 for pass 1 (+1.4%); TODO-20260804_osprey_pass2_ab_and_library_production.md
  pass-2 FDP 1.156% vs transfer 0.770% from identical Stages 1-4; TODO-20260727_osprey_pass2_fdr_default.md
  FDP 0.90% at 3 files vs 1.51% at 82, and fewer IDs than pass 1 at 82. The 3-file split audit
  (TODO-20261106_carafe_entrapment_in_target_proteins.md) is the favourable case. The rows below read
  "compact" as "off".

- Run: master aa864c3d2e, 82 files, split-sized library, auto lanes, 72 threads, 3 h 14 min, exit 0
  (`D:\Users\brendanx\test\osprey-runs\sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultsplit-sized-compact-head-aa864c3d2e-auto`;
  split_halves.py, `ai/.tmp/sessions/20261121-tdp43/audit-seaad-split-sized-compact.log`).

  | Arm (split-sized library) | Shared estimator | Own estimator | Both halves |
  |---|---|---|---|
  | Osprey compact | 90,333 | 90,056 | 87,829 |
  | Osprey protein-best | 98,244 | 128,034 | 101,165 |
  | DIA-NN 2.7.0 | 101,269 | 107,010 | 101,153 |

- With both halves, protein boost off keeps 87,829 on the split-sized library against 87,607 for protein-best
  on the single-peptide library (+0.3%): with no protein feature, protein grouping has no effect, and
  protein-best on a single-peptide library is equivalent to off. Protein-best on the split-sized library
  keeps 101,165 (+15.5% over off) and DIA-NN gains +6.7% (all-entrapment estimator). Off's two halves are
  nearly equal, as expected when no protein evidence is used.

### 2026-11-27 - Protein-compact vs protein-best at 5 files, same code: training recipe isolated

All arms: SEA-AD files 0001-0005, Osprey v26.1.1.328 (c21d734ce7, the last binary that runs compact), libdecoy
r1.0, counts at true FDP 1% with all entrapment (`split_calibration.py --lib-dir assign-single-peptide-all`).
Split halves from `split_halves.py`. Logs: `ai/.tmp/sessions/20261121-tdp43/audit-trial5-*.log`.

**Confound found and removed.** `--protein-boost best` also switches the first pass to two-round training (round 2 on
the top 200,000 rows, `PrefilterSizeFor`); compact and off train one round. On the single-peptide library the
protein-best column is a per-run constant (siblings exclude the candidate's own peptide; no sibling gives the decoy
median floor), so any gain there is the recipe. One round vs two: 66,479 vs 74,544 pass 1 on identical inputs. The
compact arms were rerun with `OSPREY_GBT_PREFILTER_SIZE=200000` (round 2 confirmed by the `prefilter candidates` log
line), so only the boost mode differs.

| Library | Compact, two-round | Protein-best | Compact FDP at q 1% | Best FDP at q 1% |
|---|---|---|---|---|
| Single-peptide (no grouping) | 74,453 | 74,501 | 0.73% | 0.69% |
| Random-protein (no signal) | 73,752 | 74,575 | **1.09%** | 0.73% |
| Split-sized | 82,483 | 83,486 | 0.97% | 0.64% |
| Split-sized, shared / own half | 79,970 / 141,452 | 81,065 / 103,451 | | |

- Both nulls hold for protein-best (random +0.1% over single-peptide, calibration unchanged). Compact on random groups
  loses 1.0% under its own pass 1 (74,497) and exceeds its FDR bound at q 1% even at 5 files.
- Gain from grouping on the split library: compact +10.7% over its pass 1, protein-best +12.1% over single-peptide.
  Compact is 1.2% behind at matched training, and its FDP at q 1% is already 0.97%.
- Compact's own-protein estimator is 1.77x its shared one (protein-best 1.27x): it suppresses entrapment on
  target-free proteins far harder, so an unsplit entrapment design would flatter it most.
- Earlier one-round compact arms (same day) differ only by the recipe: split 74,655, single-peptide 66,566,
  random-protein 65,898 (FDP 0.75 / 0.74 / 0.89% at q 1%). Not comparable to protein-best.
- Single-peptide off on aa864c3d2e at 82 files (the inert-compact arm, 17:44) gives 87,829, identical to the
  split-sized off arm's both-halves count: with no protein boost the result does not depend on protein labels.

Queued: the same five arms at 82 files (`chain-seaad-pre5070-compact.log`, started 22:30), compact two-round, each arm
audited then its `*.scores.parquet` deleted (~154 GB per arm on this binary).

### 2026-11-27 - Calibration by entrapment half: each half's FDP at the tool's own q

Counts kept at true FDP 1% understate the halves' difference (protein-best 128,034 own vs 98,244 shared, 1.30x).
The calibration measure is each half's estimated FDP among what the tool reports at its own q (`halves_fdp.py`,
log `ai/.tmp/sessions/20261121-tdp43/halves-fdp.log`; E(1 + 1/r)/(T + E), r = half size / target count):

| Arm, split-sized library | Files | Shared FDP at q 1% | Own FDP at q 1% | Shared FDP at q 2% |
|---|---|---|---|---|
| Osprey protein-best, aa864c3d2e | 82 | 0.93% | 0.03% | 2.07% |
| Osprey protein-best, c21d734ce7 | 82 | 0.97% | 0.02% | 2.18% |
| DIA-NN 2.7.0 (UW8 mzML arm, see the 2026-11-27 confound note) | 82 | 0.78% | 0.44% | 1.59% |
| Osprey boost off, aa864c3d2e | 82 | 0.60% | 0.65% | 1.41% |
| Osprey protein-best, c21d734ce7 | 5 | 0.91% | 0.05% | 1.88% |
| Osprey compact two-round, c21d734ce7 | 5 | 1.32% | 0.13% | 2.51% |

- With no boost the halves agree, so the asymmetry is the boost alone.
- Protein-best drives own-protein entrapment to ~0.03% (about 1/20 of its no-boost level) while the shared half sits
  near the bound. Mechanism in the code: a decoy reads its paired target's protein-best value
  (`ProteinBestFeature`), so decoys model a false peptide on a protein with true evidence (shared placement) and
  never a protein whose siblings are all false (own placement).
- DIA-NN boosts (+6.7%) yet keeps own-protein FDP at 0.44% and the shared half conservative (0.78% at q 1%,
  1.59% at q 2%).
- Compact exceeds the bound on shared entrapment at 5 files (1.32% at q 1%).
- Proposed standard report, black-box (library constructions only, no tool switch): both halves' FDP at the
  tool's own q. The halves are the same kind of peptide randomly divided between placements, so with no protein
  boost their FDPs agree by design and own/shared = 1 for any tool. The departure from 1 is the boost's asymmetry:
  Osprey protein-best 0.03, DIA-NN 0.56 (82 files, q 1%). Each half is also checked against the bound. The
  Osprey boost-off arm (0.60% / 0.65%) is a one-time check that the halves are exchangeable, not part of the
  standard. Own-protein-only entrapment (the unsplit design) reads a collapsed own half as a very safe estimate.
- Still needed for its own reason: the split-sized DIA-NN search on `.raw` input (the UW8 mzML input confound).

### 2026-11-28 - Protein-compact at 82 files, training matched to protein-best (c21d734ce7)

Split-sized library, 82 files, `OSPREY_GBT_PREFILTER_SIZE=200000` (two-round, as protein-best), pfscore 4 /
pfrescore 8, 3h21m. Run `seaad-82files-libdecoy-r1.0-defaultsplit-sized-compact-2round-pre5070-c21d734ce7-auto`
(scores.parquet trimmed after audit); logs `ai/.tmp/sessions/20261121-tdp43/audit-seaad-split-sized-compact-2round-*`,
`halves-fdp.log`.

| Same binary, 82 files | True FDP 1%: shared / own / all | FDP at q 1%: all | shared half | own half |
|---|---|---|---|---|
| Compact, two-round | 90,589 / 99,837 / 91,183 | **1.16%** | **1.25%** | 0.50% |
| Protein-best | 97,082 / 127,708 / 100,167 | 0.66% | 0.97% | 0.02% |

- Compact finds 9.0% fewer (all-entrapment estimator) and 6.7% fewer on the shared half than protein-best, at
  matched training. At 5 files it was 1.2% behind; the gap grows with run count.
- Compact exceeds its bound at q 1% (1.16% overall, 1.25% on the shared half); at 5 files 0.97% / 1.32%. Its FDP
  is not bounded as run count grows, as expected from its per-run 1% stratum.
- Its own half is not collapsed (0.50%, own/shared 0.40, near DIA-NN's 0.56), but only because it boosts less
  and calibrates worse, so it is not the model for a balanced protein-best.
- The rest of this chain (single-peptide best, random-protein compact and best, single-peptide compact) was
  stopped for the protein-best decoy experiments (next entry).

### 2026-11-28 - Protein-best decoy and column experiments (5 files): the split-half skew tracks boost strength

Night session log: `ai/.tmp/night-session-budget-20261128.md`. Branch `nightlywork/20261128_protein_best_decoy`
(worktree `pwiz-decoy`, off master 63087163d1, local commits 2a7b49ce6e and 256fc1516c, not pushed). Developer switches,
unset = master output: `OSPREY_PROTEIN_BEST_DECOY=random` (a decoy reads a seeded random peptide's value, not its
pair's), `OSPREY_PROTEIN_BEST_CLAMP=<q>` (column raised to the q quantile of the run's decoy values, targets and decoys
alike), `OSPREY_PROTEIN_BEST_SHUFFLE_FRACTION=<f>` (accessions permuted among a seeded ~f of peptides: a strength dial).
Snapshots `_bin\n1128-pbdecoy`, `_bin\n1128b-pbdecoy`. Arms: SEA-AD 0001-0005, `--protein-boost best`;
audit `audit_decoy.py` (log `ai/.tmp/sessions/20261121-tdp43/audit-decoy.log`). Single-peptide (any variant, the
column is a per-run constant there) keeps 74,206 at true FDP 1%.

| Variant | Gain, all / shared | FDP at q 1%: shared half | own half | own/shared |
|---|---|---|---|---|
| Paired (master) | +13.2% / +9.5% | 0.93% | 0.03% | 0.03 |
| Random decoy matching | +12.7% / +9.4% | 0.88% | 0.02% | 0.02 |
| Clamp 0.5 | +13.0% / +9.4% | 0.94% | 0.02% | 0.02 |
| Clamp 0.7 | +12.5% / +8.7% | 1.00% | 0.04% | 0.04 |
| Clamp 0.8 | +9.7% / +8.2% | 0.85% | 0.15% | 0.18 |
| Clamp 0.9 | +4.7% / +5.2% | 0.68% | 0.35% | 0.51 |
| DIA-NN 2.7.0, 82 files (reference) | +6.7% / +6.9% | 0.78% | 0.44% | 0.56 |

Random-protein null, master code: +0.3% over single-peptide, FDP 0.76% at q 1%.

- Unpairing the decoys (random) does not change the skew: the protein feature cancelling inside each target-decoy
  pair is not its cause. Consistent with the 3-file decoy-origin audit (2026-11-07): own-protein entrapment and its
  decoys fall together, a low-evidence stratum removed whole, because the decoys on detected proteins are boosted
  as false targets there are - which keeps the shared half calibrated and raises the score threshold.
- The skew tracks how hard the boost pushes: weakening the column at its low end (clamp 0.8-0.9) moves Osprey to
  DIA-NN's pattern - own half not collapsed, shared half more conservative - at a smaller gain.
- Clamp 0.8 keeps 86% of the shared-estimator gain (8.2 of 9.5 points), cuts the skew six-fold (own/shared 0.03 ->
  0.18) and moves the shared half further inside the bound (0.93% -> 0.85%). 82-file run queued.
- In flight: shuffle-fraction dial (0.5, 0.25), clamp 0.6, random-protein null at clamp 0.8; DIA-NN on the same 5
  raws (single-peptide and split-sized) so the tool's point sits on the same scale; 82-file clamp 0.8.

### 2026-11-28 - DIA-NN at 5 files, the pass clamp, and boost response curves

**DIA-NN 2.7.0, SEA-AD 0001-0005 from .raw on both libraries** (`Start-DiannFive.ps1`; reports
`D:\Users\brendanx\test\diann-vs-osprey\seaad-{single-peptide,split-sized}\diann-search-5\report.parquet`): single-peptide
79,206; split 84,189 all / 84,426 shared (+6.3% / +6.6%); FDP at q 1% shared 0.61%, own 0.42%, own/shared 0.69. Same scale
and input as the Osprey 5-file arms. Interpolating Osprey's clamp curve to +6.6% gives own/shared ~0.36, shared ~0.77%:
DIA-NN sits above Osprey's frontier - for the same gain its halves are more balanced and more conservative. Shuffle 0.5
(+3.4%, 0.87) and 0.25 (+4.1%, 0.56) lie on Osprey's curve too, so the curve does not depend on how the boost is weakened.

**Pass clamp** (`OSPREY_PROTEIN_BEST_CLAMP=pass`, the run's round-1 score at q 1%, commit 4aca9c7efe): +12.6% / +9.4%,
0.94% / 0.03% - unchanged from paired. A protein with any identified peptide almost always has a best sibling above the
cut, so the clamp level sits below the decoy-value 0.7 quantile.

**Boost response curve** (`boost_response.py`, log `ai/.tmp/sessions/20261121-tdp43/boost-response.log`): per split-library
precursor, the protein's evidence is the number of other peptides on it that the same tool reports at q 1% on the
single-peptide library (no boost); per evidence bin, the count reported at q 1% on split over single-peptide.

| Ratio split / single | Evidence 0 | 1 | 2-3 | 4-7 | 8+ |
|---|---|---|---|---|---|
| Osprey paired: targets | 0.50 | 1.02 | 1.16 | 1.18 | 1.12 |
| shared-half entrapment | 0.11 | 1.40 | 3.33 | 3.21 | 5.50 |
| own-half entrapment | 0.06 | 0.25 | | | |
| Osprey clamp 0.8: targets | 0.71 | 0.86 | 0.98 | 1.11 | 1.12 |
| shared-half entrapment | 0.38 | 0.30 | 1.83 | 1.93 | 5.20 |
| own-half entrapment | 0.30 | 0.75 | | | |
| DIA-NN: targets | 0.84 | 1.02 | 1.08 | 1.07 | 1.04 |
| shared-half entrapment | 0.64 | 1.31 | 1.36 | 1.62 | 2.22 |
| own-half entrapment | 0.69 | | 0.67 | | |

- Osprey penalises absence hard (evidence 0: half of targets and ~94% of entrapment lost; DIA-NN 16% / ~31%): this is the
  own-half collapse, and the clamp softens it.
- Osprey lifts false matches on well-detected proteins far more than true ones (8+: entrapment 5.5x vs targets 1.12x, a
  4.9x bias; DIA-NN 2.2x vs 1.04x, 2.1x). The clamp does not touch this (5.2x). The paired decoys get the same lift, so
  q stays calibrated - by raising the threshold, which removes the zero-evidence stratum.
- Entrapment counts in the evidence >= 1 bins are small (Osprey 30 -> 165 at 8+, DIA-NN 23 -> 51): read as direction and
  rough size; the target rows rest on thousands.
- Design target this points to (a decision for the developer, not built): bound how far protein evidence can move a
  candidate whose own spectral evidence is weak, e.g. cap the shift of the round-2 score over round 1, rather than
  reshaping the column. A clamp cannot reach the high-evidence false-match lift.
- Deck: the response curve is a black-box figure (only the three libraries and each tool's q), the clearest single view
  of what a boost does to true and false matches by protein evidence.

In flight: 82-file clamp 0.8 on split-sized (`seaad-82files-libdecoy-r1.0-defaultsplit-sized-best-clamp80-n1128c-auto`,
started 06:07, ~3 h; `chain-seaad-clamp82.log`).

### 2026-11-28 - Response curves at 82 files; compact's mechanism; a post-classifier design (proposed, not built)

**82-file response curves** (`boost-response.log`; Osprey aa864c3d2e single-peptide vs split protein-best; DIA-NN 82
single-peptide (.raw) vs the UW8 split arm (mzML input confound)):

| Ratio split / single, 82 files | Evidence 0: target / shared / own | 8+: target / shared entrapment | false-match bias at 8+ |
|---|---|---|---|
| Osprey protein-best | 0.43 / 0.07 / 0.07 | 1.14 / 5.95 (38 -> 226) | 5.2x |
| DIA-NN | 0.90 / 0.82 / 0.69 | 1.06 / 1.81 (62 -> 112) | 1.7x |

Same picture as 5 files with larger counts: Osprey's trained column penalises absence and lifts false matches on strong
proteins; DIA-NN's protein effect is gentle at both ends.

**What protein-compact is** (c21d734ce7 `FirstPassFdrTask.BuildProteinCompactStratum`, `OSPREY_PASS2_QVALUE`): stratified
target-decoy competition, scores unchanged. Stratum = precursors on proteins with >= 2 distinct first-pass detected
peptides; stratum and complement each compete against their own paired decoys. The count includes the candidate's
own peptide (protein-best's column excludes it) - a possible source of compact's FDP growth with run count, untested.

**DIA-NN black-box check of "boosting on the q < 5% first pass"**: the report holds only rows at run q <= 5% (no
decoys), so per-row score comparison between libraries is not clean (Evidence identical for 55% of rows, RT for 85%:
`--reanalyse` rebuilds the library from the first pass). Precursor counts, experiment-wide, 5 files: DIA-NN +4.5% at
both q 1% and q 5% (77,862 -> 81,367; 92,329 -> 96,520); Osprey pass 1 +12.1% / +9.3%. The data neither confirms nor
rules out a boost confined to the q < 5% set; only the response-curve shape points to a gentle post-classifier step.

**Proposed design (decision for the developer)**: a DIA-NN-like post-classifier boost - (1) first pass scored by the
model without the protein column; (2) take the experiment-wide q < 5% set, compute each precursor's protein evidence
from it, siblings only (self excluded); (3) re-rank within that set by a small bounded combination of base score and
protein evidence trained target vs decoy, decoys reading their paired target's evidence; (4) recompute q. Differs from
compact in using the 5% experiment-wide set (not a per-run 1% stratum), excluding self, and rescoring (not stratified
competition). Acceptance: matched gain on the split library, a DIA-NN-like response curve and own/shared, the
random-protein null ~0, at 5 files and then 82.

### 2026-11-28 - Post-classifier protein boost, offline prototype: on DIA-NN's frontier

`ai/.tmp/sessions/20261121-tdp43/posthoc_boost.py` (logs `posthoc-boost.log`, `posthoc-boost-82.log`,
`posthoc-boost-setq.log`). On Osprey's protein-blind first pass (the single-peptide library run: experiment aggregate
scores of targets from `fdrbench.pass1.tsv` and decoys from `out.1st-pass.fdr_experiment.bin`), pooled target-decoy
q reproduces Osprey's count within 0.2% (5 files) / 0.6% (82). Then: set S = targets at q <= 5%; protein evidence =
other distinct peptides of the protein in S (self excluded, split-library membership); bonus w * log1p(evidence) to
every candidate at or above S's score threshold, decoys reading a random library target's evidence; q recomputed.
Offline only: no second-pass reconciliation, pooled rather than Osprey's competition.

| Point | Files | Gain, reported targets at q 1% | own/shared | shared FDP at q 1% | kept at true FDP 1%, shared estimator |
|---|---|---|---|---|---|
| Trained column (master) | 5 | +12.1% | 0.03 | 0.93% | 81,279 |
| Clamp 0.8 | 5 | +9.9% | 0.18 | 0.85% | 80,279 |
| Post-classifier w 0.08 | 5 | +9.1% | 0.06 | 0.79% | 80,581 |
| **Post-classifier w 0.04** | 5 | +7.1% | **0.37** | **0.70%** | **79,764** |
| Post-classifier w 0.02 | 5 | +4.3% | 0.67 | 0.58% | 78,758 |
| Clamp 0.9 | 5 | +4.6% | 0.51 | 0.68% | 78,076 |
| DIA-NN 2.7.0 | 5 | +4.5% | 0.69 | 0.61% | (own scoring) |
| No boost | 5 | 0 | 0.94 | 0.55% | 76,705 |
| Trained column (aa864c3d2e) | 82 | +13.4% | 0.03 | 0.93% | |
| Post-classifier w 0.02 | 82 | +6.0% | 0.60 | 0.62% | |
| Post-classifier w 0.04 | 82 | +9.1% | 0.26 | 0.71% | |
| DIA-NN 2.7.0 (UW8 split arm) | 82 | +5.7% | 0.56 | 0.78% | |

- At DIA-NN's gain the prototype lands on DIA-NN's point (5 files 0.67 vs 0.69, 0.58% vs 0.61%; 82 files 0.60 vs 0.56,
  0.62% vs 0.78%), from a protein-blind classifier and a log bonus within the q < 5% set - consistent with the
  recollection that DIA-NN boosts after its network on a q < 5% first pass.
- It dominates the clamp at matched value: w 0.04 keeps 98% of the trained column's shared-estimator count with a
  twelve-fold less extreme skew (0.37 vs 0.03) and a third more margin under the bound (0.70% vs 0.93%).
- Random-protein null: 5 files -0.1% (w 0.02), -0.8% (0.04), -4.0% (0.08); 82 files -0.3%, -0.8% (0.03), -1.7% (0.04);
  calibration unchanged. Useful range w <= 0.04.
- Set cut: q 1% does nothing (the bonus only reorders what already passes); 5% and 10% match.
- Not yet in Osprey. Building it means a post-first-pass rescoring step and its pass-2 behaviour (the transfer and
  reconciliation); the weight could be fitted target-vs-decoy within S rather than fixed. Decision for the developer.
- Prototype response curve, 82 files, w 0.04 (`boost-response.log`): evidence 0 targets 0.78, own entrapment 0.33; 8+
  targets 1.10, shared entrapment 3.58 (3.3x bias) - between the trained column (0.43 / 0.07; 5.2x) and DIA-NN
  (0.90 / 0.69; 1.7x). At 82 files w 0.04 keeps 96,122 at true FDP 1% (shared estimator), 97.8% of the trained
  column's 98,244, with own/shared 0.26 vs 0.03.
- **The weight the data chooses** (`posthoc-fitted-w.log`): logistic target-vs-decoy on (score, log1p(evidence))
  within the set gives w = 0.097 (5 files) / 0.079 (82) - the strong end, own/shared ~0.06, as extreme as the trained
  column. A boost learned to separate targets from decoys picks the maximal skew, because true targets concentrate on
  strongly evidenced proteins and the most discriminating use of that evidence removes the zero-evidence stratum.
  Osprey's GBDT column sits at that optimum; DIA-NN's point is about a quarter of it (w ~0.02), so its weight is held
  down deliberately (a prior or regularisation), not learned. The skew is a choice of operating point - how far to
  trust protein evidence - and the split library measures what it costs; the decoys are not at fault.

### 2026-11-28 - Experiment q < 1% with no run below 1%: DIA-NN never, Osprey never, the prototype needs a gate

Requirement (Mike): no experiment-wide q below 1% for a precursor no single run puts below 1%.
- **DIA-NN 2.7.0** (`diann_run_qualify.py`, `diann-run-qualify.log`): 0 such precursors in all four reports (5 and 82
  files, single-peptide and split; 78,176 / 81,647 / 94,640 / 99,979 at Global.Q <= 1%). Global.Q is never below the
  precursor's best run Q (equal for 37% single-peptide, 78% split; above for the rest), and its protein effect moves
  run-level q too: (run, precursor) at run Q <= 1% +3.8% split vs single-peptide (5 files).
- **Osprey protein-best** (`osprey_run_qualify.py`, `osprey-run-qualify.log`, pass-2 experiment sidecar vs per-file
  run_precursor_q): 0 of 72,340 (single-peptide) and 0 of 81,036 (split), 5 files.
- **Post-classifier prototype** (`posthoc-gate.log`): it moves only experiment scores, so it can create the anomaly.
  Gated (a pass needs a first-pass run q <= 1%; the 1.7% of rows the score join could not map count as failing):
  w 0.02 75,065 -> 74,697 (+4.0% over the gated base 71,855), w 0.04 77,077 -> 76,394 (+6.3%), w 0.08 78,505 -> 76,511
  (+6.5%; shared FDP 0.79% -> 0.59%). The gate costs 0.5-0.9% at moderate w: most lifted precursors already had a run at
  q <= 1%. A pipeline version could instead apply the bonus to run-level scores and recompute run q as well, keeping
  the two consistent by construction as DIA-NN's numbers suggest it does.

### 2026-11-28 - What the boosts add and remove: DIA-NN agreement and segment FDP

`agreement_segments.py` (log `agreement-segments.log`), 5 files, sets at q <= 1%. Agreement: real targets DIA-NN also
identifies at run Q <= 1% in the same runs, DIA-NN on the single-peptide library (no boost in the yardstick).
Segment FDP: the segment's own entrapment-estimated FDP, both halves, E (1 + N_T/N_E) / (T + E). Prototype gated
(a pass needs a first-pass run q <= 1%).

| Segment | Targets | DIA-NN agreement | Entrapment shared / own | Segment FDP |
|---|---|---|---|---|
| Base (protein-blind) | 71,599 | 93.5% | 132 / 124 | 0.71% |
| Protein-best: added over base | 10,203 | 51.4% | 195 / 4 | 3.83% |
| Protein-best: removed from base | 1,026 | 63.4% | 75 / 120 | 31.9% |
| Prototype w 0.04: added over base | 5,019 | 56.3% | 60 / 0 | 2.36% |
| Prototype w 0.04: removed from base | 224 | 44.2% | 23 / 58 | 53.1% |
| Protein-best only (not in prototype w 0.04) | 5,606 | 46.6% | 152 / 5 | 5.45% |
| Prototype w 0.04 only (not in protein-best) | 1,224 | 60.7% | 69 / 63 | 19.5% |
| Prototype w 0.02: added over base | 3,171 | 57.8% | 24 / 0 | 1.50% |
| Protein-best only (not in prototype w 0.02) | 7,211 | 48.5% | 180 / 5 | 5.00% |

- The trained column's extra IDs beyond the prototype are a high-FDR segment: 5,606 targets at 5.45% marginal FDP
  (shared estimator alone ~7.9%), 46.6% DIA-NN agreement, entrapment almost all shared-half - false matches lifted on
  strongly evidenced proteins.
- The prototype adds cleaner IDs (2.36% at w 0.04, 1.50% at w 0.02, vs 3.83% for protein-best's additions; 56-58%
  agreement) and keeps part of the zero-evidence stratum protein-best removes (19.5% segment FDP, mostly own-half
  entrapment; its targets 60.7% agreement) - which is why its own half does not collapse.
- Small entrapment counts (24-81) make those segment FDPs rough; the 152-entrapment segment is solid. Agreement with
  a 5-file DIA-NN is a proxy, not truth.

### 2026-11-28 - False protein discoveries: protein-best 11, DIA-NN 144 (82 files)

`false_proteins.py` (log `ai/.tmp/sessions/20261121-tdp43/false-proteins.log`): on the split-sized library an own-half
entrapment protein (an accession holding only entrapment) with any precursor at q <= 1% is a false protein discovery,
black-box. 26,720 such proteins.

| 82 files | False proteins (one-hit) | Shared-half false precursors (false peptides on real proteins) | Reported |
|---|---|---|---|
| Osprey boost off (aa864c3d2e) | 182 (177) | 174 | 86,611 |
| Osprey protein-best (aa864c3d2e) | **11 (11)** | 303 | 97,691 |
| Osprey compact two-round (c21d734ce7) | 137 (119) | 387 | 93,237 |
| DIA-NN 2.7.0 (UW8 split arm, mzML) | 144 (143) | 259 | 99,979 |

- Protein-best makes 13x fewer false protein discoveries than DIA-NN, nearly all of DIA-NN's being one-hit wonders, at
  17% more false peptides on real proteins. Its errors land where they least affect protein conclusions; DIA-NN's land
  as false proteins. Compact is worst on both.
- Reframes the own-half collapse: on the realistic shared half protein-best stays calibrated, and the own-half 0.03% is
  the one-hit-wonder suppression researchers apply by hand, measured - which own-protein-only entrapment (the Wen et
  al. design) would read as an implausibly safe estimate.
- Matching DIA-NN is not the goal: it may be tuned for own-protein entrapment. The clamp and the post-classifier
  prototype are options for peptide-centric use, not replacements; the case for protein-best as default is stronger.
- Deck: report together precursor FDP per split half, false protein discoveries, and the boost response curve - no
  single number captures a protein boost.
- Open: protein-best's shared half is over the bound at q 2% (2.07-2.18%); the 82-file clamp 0.8 run (due ~10:00).

### 2026-11-28 - Does the split design inflate the value of protein evidence?

Hypothesis: the own half adds ~565k zero-evidence false targets (and their decoys), more than a real database holds,
so training learns a stronger absence penalty and the shared half is pushed to its bound (over it at q 2%).
Fitted weight (target vs decoy on (score, log1p(evidence)) within the q < 5% set, `posthoc-fitted-w.log`):

| Decoy evidence | Rows | 5 files | 82 files |
|---|---|---|---|
| random target's | all | 0.097 | 0.079 |
| random target's | own half and its decoys removed | 0.106 | 0.090 |
| paired target's (Osprey's column) | all | 0.098 | 0.071 |
| paired target's | own half and its decoys removed | 0.076 | 0.055 |

With paired decoy evidence the own half inflates the fitted weight by ~28% (removing it lowers it 22%): own-half
decoys inherit their entrapment pair's zero evidence and teach the absence penalty. The direction reverses with
random decoy evidence. Still the strong end of the frontier without it, so the split design exaggerates protein-best's
boost somewhat but does not create it. Direct test queued: protein-best, 5 files, on a shared-only library
(`target+decoy+entrapment-20260817-split-sharedonly`, split-sized minus own-half entrapment and their decoys,
`build_sharedonly.py`), read for the shared half's FDP at q 1% and 2% against the split library's 0.93% / ~1.9%.

### 2026-11-28 - Peptides per protein: one-hit suppression also costs real proteins

`peptides_per_protein.py` (`ai/.tmp/sessions/20261121-tdp43/peptides-per-protein.log`, `.tsv`), 82 files, q <= 1%,
real-target proteins by distinct peptides (split-sized FASTA membership; a shared peptide counts for each protein):

| Method | Proteins | 1 peptide | 2 | 3 | 4-5 | 6-9 | 10-19 | 20+ |
|---|---|---|---|---|---|---|---|---|
| Osprey boost off | 8,347 | 1,650 | 871 | 644 | 996 | 1,301 | 1,703 | 1,182 |
| Osprey protein-best | 7,628 | 1,044 | 659 | 503 | 880 | 1,265 | 1,820 | 1,457 |
| Osprey compact (two-round) | 8,301 | 1,159 | 954 | 669 | 1,053 | 1,378 | 1,786 | 1,302 |
| DIA-NN 2.7.0 (UW8 split arm) | 8,676 | 1,568 | 806 | 620 | 928 | 1,387 | 1,908 | 1,459 |

Protein-best's one-hit suppression that removes false proteins (11 vs DIA-NN's 144) also removes real one-peptide
proteins: ~600 fewer than boost off, ~1,050 fewer real proteins in total than DIA-NN. Both sides belong in a report.
(Entrapment-only protein counts from this FASTA membership differ slightly from `false_proteins.py`'s assign-based ones,
e.g. 189 vs 182 for boost off, because shared peptides map to several accessions.) Deck slide `perprotein`.

### 2026-11-28 - Clamp 0.8 at 82 files: the 5-file skew reduction does not survive scale

`seaad-82files-libdecoy-r1.0-defaultsplit-sized-best-clamp80-n1128c-auto` (decoy branch, `OSPREY_PROTEIN_BEST_CLAMP=0.8`,
3h20m; `audit-seaad-split-sized-best-clamp80-n1128c-auto-{halves,fdp}.log`), against protein-best on aa864c3d2e:

| 82 files | True FDP 1% shared / all | FDP q 1% shared / own | own/shared | shared at q 2% |
|---|---|---|---|---|
| Protein-best | 98,244 / 101,165 | 0.93% / 0.03% | 0.03 | 2.07% |
| Clamp 0.8 | 96,850 / 99,414 | 0.89% / 0.04% | 0.04 | 2.00% |

At 5 files clamp 0.8 gave own/shared 0.18; at 82 it barely moves the skew while costing 1.4-1.7% of detections.
With more runs most proteins carry sibling evidence well above the decoy-value quantile, so the clamp binds on few
candidates. Not a usable knob. The post-classifier prototype is the only variant that held at 82 files (offline).
Binary note: n1128c is master 63087163d1 plus unset switches; aa864c3d2e is the comparison's earlier master.

### 2026-11-28 - Shared-only library, 5 files: no measurable effect of the own half on the shared half

Protein-best (decoy branch, switches unset), SEA-AD 0001-0005, on `target+decoy+entrapment-20260817-split-sharedonly`
(split-sized minus own-half entrapment and their paired decoys; 280 target decoys lost to sequence collisions) vs the
split-sized library on the same binary (`audit-trial5-sharedonly-fdp.log`):

| 5 files, protein-best | Reported q 1% | Shared FDP q 1% | q 2% | Shared estimator, true FDP 1% |
|---|---|---|---|---|
| Split-sized (with own half) | 80,776 | 0.93% | 1.89% | 81,279 |
| Shared-only | 81,524 | 0.99% | 2.02% | 81,629 |

The shared half does not come down without the own half (slightly up, within noise: ~250 shared entrapment at q 1%,
so 0.93% vs 0.99% is about one standard deviation). The logistic refit's 22% lower weight does not carry over to the
GBDT column at 5 files. 82-file shared-only run in flight (`chain-seaad-split-sharedonly-paired-82.log`, started 09:45).

### 2026-11-28 - Shared-only library, 82 files: the own half does not inflate the shared half at scale either

Same comparison at 82 files (`.tmp/sessions/20261121-tdp43/audit-seaad-split-sharedonly-best-paired-n1128c-auto-{fdp,halves}.log`
vs `halves-fdp.log`, master aa864c3d2e row):

| 82 files, protein-best | Reported q 1% | Shared FDP q 0.5% | q 1% | q 2% | Shared estimator, true FDP 1% |
|---|---|---|---|---|---|
| Split-sized (with own half) | 97,377 | 0.43% | 0.93% | 2.07% | 98,244 |
| Shared-only | 98,144 | 0.41% | 0.98% | 2.15% | 98,292 |

No reduction: about 700 shared entrapment precursors at q 2%, so 2.07% vs 2.15% is about one standard deviation.
The own half is not the reason protein-best's shared half sits at the bound; measuring with the split library does
not change the boost it measures. The 22% weight drop in the offline logistic refit does not carry over to the GBDT
column at either scale. The q 2% crossing (2.15%) is protein-best's own.

### 2026-11-28 - Decision: paired decoys stay; `--protein-boost bonus` replaces `compact`

Decided: protein-best keeps its paired decoy scoring (no decoy variant held the gain at 82 files with a less
extreme split, and the shared-only library showed the split measures the boost without inflating it). The
post-classifier prototype is built as a second boost, `--protein-boost bonus`, replacing the `compact` value
(already inert on master: it mapped to `off`). Compact's costs: fewer detections, worse calibration, and no fit
with per-run models and run-level q-values.

Branch `Skyline/work/20261128_osprey_protein_bonus` (worktree `pwiz-decoy`, off master 63087163d1, local):
* `ProteinBonus` (Osprey.FDR): after each run's own protein-blind model scores and calibrates the run, set S =
  targets at run precursor q <= OSPREY_PROTEIN_BONUS_SET_Q (default 0.05); evidence of a peptide = other distinct
  peptides of its protein in S (max over accessions); bonus = OSPREY_PROTEIN_BONUS_WEIGHT (default 0.04) x
  ln(1 + evidence), added only at or above S's lowest score; a decoy reads its paired target's evidence; run
  q-values recomputed. Experiment q follows from those runs, so the existing best-of-runs floor keeps any experiment
  q from going below every run's.
* Pass 2: the bonus per entry is the stub parquet's protein column, the threshold is in the run model file;
  `RunModelScorer` adds the same bonus to a re-scored row (`ProteinBonus.Add`, the same bits as pass 1).
* Keyed (`;proteinbonus=<w>;proteinbonussetq=<q>`), refused with OSPREY_PASS2_QVALUE=protein-compact and when its
  variables are set without the mode. Unit test `TestProteinBonus`; subset leg in `TestSubsetOptionVariants`.

5-file trial in flight (`.tmp/sessions/20261121-tdp43/Start-SeaAdBonusTrial.ps1`, binary `_bin\n1128d-bonus`):
split, single-peptide and random-protein libraries at w 0.04 then 0.02; audit `audit-bonus-w04.log` / `-w02.log`.
Target: DIA-NN-like halves (shared/own FDP balanced, both within bound) with a real boost, a middle ground between
off and protein-best even at some detection cost.

### 2026-11-28 - `--protein-boost bonus`, 5 files: w 0.02 lands on DIA-NN's split halves

SEA-AD 0001-0005, binary `_bin\n1128d-bonus` (`.tmp/sessions/20261121-tdp43/audit-bonus-w04.log`, `-w02.log`).
Gains over the single-peptide arm (74,517 kept at true FDP 1%; the bonus adds nothing there, verified: 0 rows gain
it, and the protein-blind evidence sets equal the split run's):

| 5 files | Split all | Gain | Shared est. | Gain | Shared / own FDP q 1% | Own/sh | Random-protein | Gain | FDP q 1% |
|---|---|---|---|---|---|---|---|---|---|
| bonus w 0.04 | 79,947 | +7.3% | 79,764 | +7.0% | 0.70% / 0.28% | 0.40 | 73,660 | -1.2% | 0.72% |
| bonus w 0.02 | 77,899 | +4.5% | 78,610 | +5.5% | 0.60% / 0.40% | 0.67 | 74,330 | -0.3% | 0.68% |
| protein-best | 84,000 | +13.2% | 81,279 | +9.5% | 0.93% / 0.03% | 0.03 | 74,440 | +0.3% | 0.76% |
| compact (2-round, pre-5070) | 82,483 | | 79,970 | +7.4% | 1.32% / 0.13% | | | | 1.09% |
| DIA-NN 2.7.0 (.raw) | | +6.3% | | +6.6% | 0.61% / 0.42% | 0.69 | | | |

The pipeline reproduces the offline prototype (w 0.04: 0.70% shared, own/shared 0.37 offline vs 0.40 here; +7.1%
vs +7.0%). w 0.02 matches DIA-NN's halves (0.60/0.40 vs 0.61/0.42) at a smaller gain (+5.5% vs +6.6%; DIA-NN's
single-peptide baseline is its own, 79,206). Random-protein nulls hold at both weights. Compact's single-peptide
baseline was 74,453. 82-file split runs queued: w 0.04 started 15:43 (`chain-seaad-split-sized-bonus-82.log`), w 0.02
after it; they decide compact's third flaw (detections: compact 90,589 shared at 82 files vs protein-best 98,244).

Library composition (`library-peptides-per-protein.log`): the split-sized shared half grows every target protein
x1.46-1.54 (median 51 -> 76 library peptides), the own-half twins keep 50% (median 26), so own-half proteins are a
half-size proteome, not size-matched. Deck wording corrected.

### 2026-11-28 - Split library with a size-matched own half (`split-matched`), queued for tonight

The split-sized library's halves differ in protein SIZE as well as presence: the size-weighted shared half grows
every target protein x1.5 (median 51 -> 76 library peptides; an entrapment peptide's protein median 148), while each
own-half twin keeps half its peptides (median 26; per peptide 51). A shared-half peptide has about three times the
siblings of an own-half one, so every split-half FDP gap presented so far mixes presence with size. Hypothesis to
test: protein-best's collapsed own half (0.03%) is partly this size artifact.

Built `lib\astral\target+decoy+entrapment-20260817-split-matched` with the new `--own-matched` option of
`scripts/Osprey/Library/Build-ProteinShuffledEntrapment.py` (`--in-targets 0.5 --size-weighted --own-matched`): the
shared half is identical to split-sized (verified, every accession); the 695,616 unmoved peptides are repacked into
6,742 proteins (32.7% of the target count) with sizes drawn from targets + shared half. Per-peptide protein size: own
145 vs shared 148 (was 51). Only the pairing manifest differs, so the halves audit (`halves_fdp.py`,
`split_halves.py`) applies unchanged; DIA-NN's FASTA is rebuilt from the manifest.

Queued (`.tmp/sessions/20261121-tdp43/Start-SeaAdMatchedTrial.ps1`, after the 82-file bonus runs, ~21:15): 5 files,
split-matched best / off / bonus w 0.04 / w 0.02, split-sized off (the missing boost-free reference on master), then
DIA-NN 2.7.0 on split-matched; audit `audit-matched-fdp.log` / `audit-matched-halves.log` pairs each with its
split-sized arm. The shared half should not move (the shared-only test showed the own half does not affect it).

### 2026-11-28 - `--protein-boost bonus` w 0.04 at 82 files: compact's detection flaw is avoided

`seaad-82files-libdecoy-r1.0-defaultsplit-sized-bonus-w04-n1128d-auto` (`_bin\n1128d-bonus`, 3h15m, box otherwise
idle: 8.5% CPU at 18:28; `.tmp/sessions/20261121-tdp43/audit-seaad-split-sized-bonus-w04-n1128d-auto-{halves,fdp}.log`).
Split-sized, kept at true FDP 1%, gains over the 82-file single-peptide arm (87,607):

| 82 files | Shared est. | Gain | Own / all | Shared / own FDP q 1% | Own/sh | Targets q 1% |
|---|---|---|---|---|---|---|
| protein-best (aa864c3d2e) | 98,244 | +12.1% | 128,034 / 101,165 | 0.93% / 0.03% | 0.03 | |
| protein-best clamp 0.8 | 96,850 | +10.6% | 114,547 / 99,414 | 0.89% / 0.04% | 0.04 | 96,058 |
| **bonus w 0.04** | **96,387** | **+10.0%** | 103,962 / 97,244 | **0.78% / 0.27%** | **0.35** | 94,348 |
| compact (2-round, pre-5070) | 90,589 | +3.4% | 99,837 / 91,183 | | | |
| bonus w 0.02 | 94,934 | +8.4% | 97,397 / 93,545 | 0.70% / 0.45% | 0.64 | 91,252 |

Bonus at q 2%: shared 1.65%, own 0.73%. Against compact, bonus keeps 5,798 more shared-estimator detections (+6.4%)
on a calibrated per-run model, so all three of compact's flaws (detections, calibration, per-run q) are avoided. It
gives up 1.9% of protein-best's count for an own half at a third of the shared half's FDP instead of a thirtieth. The
5-file gain (+7.0%) grew to +10.0% at 82 files, as protein-best's did (+9.5% -> +12.1%). w 0.02 at 82 files is running
next (`chain-seaad-split-sized-bonus-82.log`); the split-matched trial follows it.

w 0.02 at 82 files (3h31m, slowed by a concurrent regression run; `audit-seaad-split-sized-bonus-w02-n1128d-auto-{halves,fdp}.log`):
94,934 shared (+8.4%), own/shared FDP 0.64, the ratio DIA-NN shows at 5 files (0.69). The bonus spans the frontier
from DIA-NN-like halves at -3.4% of protein-best's count (w 0.02) to a third of the skew at -1.9% (w 0.04).

### 2026-11-28 - Split-matched, 5 files: protein-best's empty own half is not a size artifact

First arms of `.tmp/sessions/20261121-tdp43/Start-SeaAdMatchedTrial.ps1` (`_bin\n1128d-bonus`; `halves_fdp.py` and
`split_halves.py` run by hand on the finished arms, 23:40). Kept at true FDP 1%, entrapment FDP of the halves at q 1%:

| 5 files | Shared est. | Own est. | Shared / own FDP q 1% | Targets q 1% |
|---|---|---|---|---|
| split-sized protein-best (n1128) | 81,279 | 103,250 | 0.93% / 0.03% | 80,776 |
| **split-matched protein-best** | **81,266** | **102,865** | **0.91% / 0.04%** | 80,566 |
| split-matched off | 76,433 | 76,530 | 0.55% / 0.52% | 72,252 |

With the boost off, the matched halves agree (0.55% vs 0.52%, estimators 76,433 vs 76,530), so the matched library is
balanced at baseline. Matching own-half protein size to the shared half (per-peptide 145 vs 148, was 51) moves
protein-best's shared half by 13 detections and its own half from 0.03% to 0.04%. The hypothesis that the collapsed
own half was partly a size artifact is rejected: protein-best credits protein PRESENCE of target evidence, not
sibling count. The split-sized numbers presented so far stand.

All five Osprey arms (00:05; split-sized off and bonus rows re-audited the same way):

| 5 files, q 1% | Sized: shared est. | Matched: shared est. | Sized: sh / own FDP (ratio) | Matched: sh / own FDP (ratio) |
|---|---|---|---|---|
| off | 76,433 | 76,433 | 0.55% / 0.52% (0.95) | 0.55% / 0.52% (0.95) |
| protein-best | 81,279 | 81,266 | 0.93% / 0.03% (0.03) | 0.91% / 0.04% (0.04) |
| bonus w 0.04 | 79,764 | 79,763 | 0.70% / 0.28% (0.40) | 0.70% / 0.31% (0.44) |
| bonus w 0.02 | 78,610 | 78,611 | 0.60% / 0.40% (0.67) | 0.60% / 0.43% (0.72) |

The off arm is identical on both libraries (72,252 targets at q 1%), as it must be: a protein-blind search sees no
grouping, so the two libraries differ only in protein grouping. Every shared-half estimator holds to within 13
detections, and every own half rises a little (by 0.01 to 0.03 points), the bonus's most since it counts siblings.
The frontier's ordering and gains are unchanged; protein size explains none of protein-best's skew.

DIA-NN 2.7.0 on split-matched (00:04-01:06, beside the 82-file runs, so no timing): shared / own FDP at q 1% 0.61% /
0.42% on both libraries (ratio 0.69); at q 2% own 0.77% -> 0.83%. Its halves do not move either. Audits:
`.tmp/sessions/20261121-tdp43/audit-matched-fdp.log`, `audit-matched-halves.log`. The 82-file split-matched
protein-best and bonus w 0.04 runs started 00:05 in parallel (`chain-seaad-split-matched-{best,bonus}-82.log`).

### 2026-11-29 - Split-matched at 82 files: the halves hold at scale

`seaad-82files-libdecoy-r1.0-defaultsplit-matched-{best-paired,bonus-w04}-n1128d-auto` (`_bin\n1128d-bonus`, both run
in parallel 00:05-06:21 beside DIA-NN for the first hour, so no timing; box 92% CPU, load in
`.tmp/sessions/20261121-tdp43/seaad-split-matched-82-load-watch.log`; audits
`audit-seaad-split-matched-{best-paired,bonus-w04}-n1128d-auto-{halves,fdp}.log`). Gains over the 82-file
single-peptide arm (87,607):

| 82 files | Sized: shared est. | Matched: shared est. | Sized: sh / own FDP q 1% | Matched: sh / own FDP q 1% | Matched q 2% sh / own |
|---|---|---|---|---|---|
| protein-best | 98,244 (+12.1%) | 97,792 (+11.6%) | 0.93% / 0.03% | 0.92% / 0.03% | 2.02% / 0.12% |
| bonus w 0.04 | 96,387 (+10.0%) | 96,387 (+10.0%) | 0.78% / 0.27% | 0.77% / 0.28% | 1.61% / 0.77% |

The halves agree to 0.01 points at 82 files as they did at 5. The 452-detection protein-best difference is a library effect, not a binary one, and #5084 is in neither binary
(`n1128d` is master 63087163d1, before #5084, plus the bonus; see the next entry).The presented split-sized numbers stand at both scales.
### 2026-11-29 - Recommendation: `--protein-boost best` stays the default; `bonus` ships as the option

The case for `best`:
* Its shared half, where a real search lives, is calibrated on every library tried. At q 1% it is 0.91-0.93% at 5
  runs (sized, matched, shared-only 0.99%) and 0.93% at 82. At q 2% it is 2.07% at 82 runs (shared-only 2.15%),
  within one standard deviation.
* It gains the most: +12.1% at 82 files against +10.0% for bonus w 0.04 and +8.4% for w 0.02.
* Its empty own half is now shown to be about presence, not size. Own-half entrapment leaves together with its
  paired decoys, so a stratum with no protein evidence is removed whole; that is not a miscalibration of the
  reported q. An unsplit FDRBench library sees only this half.

The case for `bonus`:
* Its halves match DIA-NN's: w 0.02 gives 0.64 at 82 files against DIA-NN's 0.69 at 5.
* It leans less on the protein assumption, which matters where that assumption fails: a present protein with one
  detectable peptide is treated like an own-half protein.
* It is a per-run step after a protein-blind model, with two keyed settings.

That cost is not measured here. The single-peptide and kept-at-true-FDP numbers count it only in aggregate, so it is
the one open question that could change the default.

First look at it, 01:40: `.tmp/sessions/20261121-tdp43/best_vs_bonus_diff.py`, `best-vs-bonus-diff-82-best.log`
(82 files, split-sized, default protein-best `seaad-82files-libdecoy-r1.0-defaulthead-aa864c3d2e-auto-E` vs bonus
w 0.04). These are the precursors at q 1% that one arm reports and the other does not, binned by the other
peptides of the protein in that arm's set. FDP uses the halves_fdp.py estimator within each subset:

| q 1% | n | Labelled targets | Est. FDP | Of which 0 other peptides | Bin-0 FDP |
|---|---|---|---|---|---|
| best only | 5,600 | 5,426 | 6.2% | 43 | 14% |
| bonus only | 2,588 | 2,397 | 14.8% | 689 | 35% |

Bonus does rescue low-evidence real targets: about 450 true precursors on proteins with no other reported peptide.
It does so at a 35% FDP there, and in exchange drops about 5,250 true precursors that best reports, 85% of them on
proteins with 5+ other peptides. Net, bonus loses about 3,000 true precursors (5,250 against 2,200 added). The default stays `best`. (The same
script against the clamp 0.8 arm is `best-vs-bonus-diff-82.log`.)

### 2026-11-29 - Single-hit proteins: protein-best halves them and keeps the true half clean

`.tmp/sessions/20261121-tdp43/single_hits.py`, `single-hits.log`. Split-sized library, q 1%. Precursors are binned by
the other reported peptides of their protein in the arm's own set; bin 0 is a single-hit protein. "Est. true" is
n x (1 - FDP), with halves_fdp.py's estimator applied within the bin.

| q 1%, bin 0 | n | Own-half entrapment | Shared / own FDP | Est. true | Single-peptide accessions (entrapment-only) |
|---|---|---|---|---|---|
| 5 files, off | 1,392 | 122 | 19.9% / 28.0% | 980 | 1,787 (134) |
| 5 files, protein-best | 579 | 8 | 4.2% / 4.2% | 547 | 914 (8) |
| 5 files, bonus w 0.04 | 1,190 | 70 | 15.0% / 18.5% | 938 | 1,569 (72) |
| 5 files, bonus w 0.02 | 1,292 | 97 | 16.8% / 23.8% | 964 | 1,679 (101) |
| 82 files, protein-best | 584 | 11 | 3.7% / 5.7% | 548 | 1,055 (11) |
| 82 files, bonus w 0.04 | 1,211 | 81 | 14.6% / 21.0% | 939 | 1,566 (85) |
| 82 files, bonus w 0.02 | 1,363 | 131 | 19.2% / 30.6% | 943 | 1,711 (137) |
| 82 files, compact 2-round | 987 | 119 | 42.5% / 41.3% | 503 | 1,291 (135) |

* Single-hit proteins are where the false detections concentrate even with no boost: at 5 files, off's bin 0 runs
  at 20-28% FDP against 0.17% / 0.00% for 2+ other peptides.
* Protein-best does not eliminate single-hit detections. It removes 58% of them and keeps about 547 of off's
  estimated 980 true ones (56%), at about 4% FDP; entrapment-only single-peptide accessions fall from 134 to 8.
* Bonus keeps nearly all the true single hits (938 at 5 files, 939 at 82), but also most of the false ones:
  70-81 own-half entrapment at 15-21% FDP.
* Protein-best's net gain is in bin 2+, not bin 0: 79,297 precursors against off's 69,653 at 5 files (+9,644),
  while bin 0 costs about 430 true precursors. At bin 1 (one other peptide) every arm is near clean, with 0-6
  own-half entrapment and 2-6% shared FDP.
* So protein-best trades about 390 true single-hit precursors at 82 files (548 against bonus's 939) for removing
  about 70 false own-half proteins and, in bin 2+, about 3,900 more detections than bonus.

### 2026-11-29 - Protein-best's split-matched drop is the library: bigger false proteins weaken its column

Protein-best keeps fewer detections on split-matched than on split-sized: -210 targets at q 1% at 5 files, -521 at
82 (shared estimator -13 and -452). #5084 is not involved. `_bin\n1128d-bonus` is master 63087163d1 + the bonus,
which is before #5084 merged. The only Osprey commits between aa864c3d2e (the 82-file split-sized arm) and
63087163d1 are #5077 (training progress) and #5067 (`--spectra-cache off`).

Binary ruled out. `n1128d` rerun on split-sized protein-best, 5 files
(`seaad-5files-libdecoy-r1.0-defaultsplit-sized-best-paired-n1128d-trial5`): 80,776 targets at q 1%, 0.93% / 0.03%,
shared estimator 81,279. This is identical to `n1128` on split-sized; the same binary on split-matched gives 80,566.

Mechanism (`.tmp/sessions/20261121-tdp43/pb_mechanism.py`, `pb-mechanism.log`, first-pass scores.parquet of the
5 runs). `PROTEIN_BEST` (proteinbest=max: the best first-pass score among the protein's other peptides), above the
run floor:

| 5 files | target median / q75 | shared | own-half entrapment | AUC target vs own | AUC target vs decoy |
|---|---|---|---|---|---|
| split-sized | 1.405 / 8.747 | 0.921 / 8.389 | -5.661 / -2.295 | 0.818 | 0.587 |
| split-matched | 1.405 / 8.747 | 0.921 / 8.389 | -2.538 / -0.026 | 0.714 | 0.561 |

* Targets, the shared half and every paired decoy of those are bit-identical. Only the own half moves: the best of
  about 3x more false siblings is higher.
* That costs the column separation from own-half entrapment and, through the paired decoys, from decoys overall.
  The models use it as often (3.9% of split nodes, 10% of tree roots on both libraries) but gain less from it.
* So the small-protein own half of split-sized flattered protein-best by about 0.3% (5 files) to 0.5% (82 files)
  of detections. Bonus moves by 38 targets (5 files) and 0 at the shared estimator (82). Its evidence counts
  confident siblings, and false siblings are rarely confident however many there are.
* Real false proteins are not small, so split-matched is the fairer library. The gain is +11.6% at 82 files for
  protein-best and +10.0% for bonus; the default recommendation is unchanged.

### 2026-11-29 - PLAN: replicate the SEA-AD protein-boost readouts on TDP-43 (163 runs), MACS2 + UW8

Goal: a TDP-43 column for the deck's critical numbers (halves, size against single-peptide, random-protein null,
false proteins, single hits, the bonus frontier) from the same libraries and binaries as SEA-AD. MACS2 holds the 163 TDP-43
raws (the `-bad.raw` aborted acquisition excluded); UW8 did not, so on 2026-11-29 they are copied MACS2 D: -> U: ->
UW8 M: -> UW8 D: (2-3 h) before its DIA-NN arms start. Machine choice does not change results.
Split by speed: UW8 is 1.7x slower than MACS2 for Osprey but 1.2x for DIA-NN (SEA-AD 82: 9 h 49 min against
8 h 06 min). So UW8 takes the two DIA-NN control arms, and MACS2, which holds the TDP-43 spectra caches, takes the
Osprey arms.

Already done at 163 runs, split-sized (`.tmp/sessions/20261121-tdp43/audit-tdp43-163-split-sized-fdp.log`):

| TDP-43 163, q 1% | Targets | Shared / own FDP | Own / shared | Shared at q 2% |
|---|---|---|---|---|
| Osprey protein-best aa864c3d2e | 66,908 | 1.09% / 0.04% | 0.04 | 2.15% |
| DIA-NN 2.7.0 | 68,010 | 0.91% / 0.63% | 0.69 | 1.60% |

The SEA-AD pattern repeats. Protein-best's shared half sits slightly above its bound on TDP-43 (1.09% at q 1%;
SEA-AD 82 0.93%), which the bonus arms will test.

**Shared storage path differs by machine**: MACS2's `U:\` is `M:\home\brendanx\` on UW8 and UW25, so every
`U:\data\MacCoss\Osprey\...` below is `M:\home\brendanx\data\MacCoss\Osprey\...` there.

**Libraries, identical on both machines**: `U:\data\MacCoss\Osprey\lib-variants-20261129`. Verify every file against
`SHA256SUMS.tsv` before use:
* `carafe_spectral_library.tsv` (one copy at the root, 12,388,203,249 bytes) is identical in every variant;
* per variant (`target+decoy+entrapment-20260817-{split-sized,split-matched,single-peptide,random-protein}`): the
  pairing manifest, `assign.tsv` and the DIA-NN peptide FASTA (`target_entrapment_peptides.fasta`, built on MACS2 by
  `20261028-diann\seaad_peptides.py`).

A variant directory for Osprey is the root TSV plus that variant's pairing manifest.

**MACS2** (running, `.tmp/sessions/20261121-tdp43/Start-Tdp43ReplicationChain.ps1`, log
`chain-tdp43-replication.log`, started 08:00 11/29, about 38 h):
1. DIA-NN SEA-AD 5 raws, random-protein (fills the deck's blank DIA-NN 5-run null).
2. Osprey `_bin\n1128d-bonus`, TDP-43 split-sized, `--protein-boost bonus` w 0.04.
3. The same at w 0.02.
4. Osprey `_bin\master-aa864c3d2e` (the split arm's binary), TDP-43 single-peptide, protein-best.
5. The same, random-protein.
6. DIA-NN SEA-AD 82 raws from E:, split-sized, which replaces the UW8 mzML arm in the deck (input confound).

**UW8** (to start; pick these up from this entry):
1. Copy `U:\data\MacCoss\Osprey\lib-variants-20261129\target+decoy+entrapment-20260817-{single-peptide,random-protein}`
   locally and check SHA-256 against `SHA256SUMS.tsv`.
2. DIA-NN 2.7.0 (`diann.exe` 2.7.0 exactly), the TDP-43 163 raws, one search per variant, the 11/23 flags of
   `.tmp/sessions/20261121-tdp43/Start-Tdp43DiannSplit.ps1` (MACS2 only):
   * library: `--fasta <variant FASTA> --cut '' --duplicate-proteins --fasta-search --predictor --gen-spec-lib`;
   * search: `--qvalue 0.05 --matrices --pg-level 0 --cut '' --duplicate-proteins --individual-mass-acc
     --individual-windows --reanalyse --rt-profiling`, with the same FASTA;
   * common: `--min-pr-mz 400 --max-pr-mz 900 --min-pr-charge 2 --max-pr-charge 3 --min-fr-mz 200
     --max-fr-mz 1960 --min-pep-len 7 --max-pep-len 35 --unimod4 --threads 32 --verbose 1`.
   * Assert 163 raws, sorted by name, and log machine load (`ai/scripts/Get-CpuByUser.ps1`) every 10 min.
3. Copy `report.parquet`, `report-first-pass.parquet`, `command.txt` and the step log to
   `U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-{single-peptide,random-protein}-163-uw8\`, then push a short TODO
   entry with the wall time and the files' SHA-256.
4. Do not run the Osprey arms; MACS2 has them.

**Audit, on MACS2 once all arms land**: `halves_fdp.py`, `split_halves.py`, `single_hits.py`, `false_proteins.py`,
`boost_response.py` and `best_vs_bonus_diff.py` at 163 runs (same assign files; the single-peptide and random-protein
FDP use r over all entrapment, as on SEA-AD). Then a TDP-43 column in the deck's halves, size, proteins, single-hit
and frontier slides.

Runner change for step 2: `ai/scripts/Osprey/TDP43/Run-Tdp43.ps1` gains `-ProteinBoost` (as Run-SeaAd.ps1 has).

### 2026-11-29 - DIA-NN 5-run random-protein: zero gain, as at 82 runs

MACS2 chain step 1 (08:00-08:23, `D:\Users\brendanx\test\diann-vs-osprey\seaad-random-protein\diann-search-5`):
kept at true FDP 1% (all entrapment, `split_calibration.py --lib-dir assign-random-protein-all`) 79,206, identical to
the 5-run single-peptide arm (79,206; `.tmp/sessions/20261121-tdp43/audit-diann5-random-protein.log`). DIA-NN's
random-group gain is 0.0% at both 5 and 82 runs. The deck's size slide is filled.
### 2026-11-29 - Decision: add a `bonus-low` preset to #5089 once TDP-43 confirms w 0.02

* `--protein-boost bonus-low` maps to w 0.02; `bonus` stays w 0.04; `best` stays the default. The numeric weight
  stays the developer variable `OSPREY_PROTEIN_BONUS_WEIGHT`, valid as an override of either preset. No CLI weight.
* Gate: the TDP-43 163-run w 0.02 arm (MACS2 chain step 3, `split-sized-bonus-w02-n1128d-auto`) must land near
  DIA-NN 2.7.0's own / shared ratio there (0.69). SEA-AD 82: w 0.02 0.64 against DIA-NN 0.56.
* Help and docs describe datasets by their attributes, not lab names: "close to DIA-NN 2.7's split-entrapment
  balance on a single-plate (82 files) and a 2-plate (163 files) real-world Thermo Astral dataset". The option name
  does not contain DIA-NN.
* Work when it lands: the enum value, help line, `07-fdr-control.md` row, a test leg, help-text regeneration, and the
  validity key (it already includes the weight, so `bonus` and `bonus-low` caches cannot mix).

### 2026-11-29 - UW8: TDP-43 DIA-NN arms prepared, blocked on the raws (this machine has only the caches)

Session on BRENDANX-UW8, working files `ai/.tmp/sessions/20261129-tdp43-uw8/`.

* Step 1 done: `single-peptide` and `random-protein` copied to `D:\test\osprey-runs\lib-variants-20261129\` and all
  six files match `SHA256SUMS.tsv` (bytes and SHA-256; `copy-lib-variants.log`).
* DIA-NN: `C:\DIA-NN\2.7.0\diann.exe`, banner "DIA-NN 2.7.0 Academia, Compiled on Sep 15 2026 21:29:05", SHA-256
  `2BD8AC197EC06F734BFED4BD297D2AAF3E05B85A3E49A796960FD51C9E1FD51E`. (Corrected 10:50: the first version of
  this entry gave the hash of `DIA-NN.exe`, the GUI in the same folder.)
* Machine idle (1.9% of 32 logical processors). Free space: D: 1,060 GB, C: 411 GB.
* **Blocker for step 2**: UW8 does not hold the TDP-43 raws. `D:\test\osprey-runs\tdp43-plasma-ev\raw` (the
  `OSPREYDEV_TDP43_DIR` here) has the 163 `.spectra.bin` caches and the `.libcache`, no `.raw`; a search of `D:\test`
  finds no TDP-43 `.raw`, and `M:\home\brendanx\data\MacCoss\Osprey\tdp43-plasma-ev\raw` holds the same 163 caches
  only. DIA-NN reads the raws, 787 GB for 164 files.
* Ways forward, awaiting the developer: (a) download the 163 raws from Panorama to D: (leaves about 270 GB free
  before DIA-NN's own output); (b) copy them from MACS2 through the shared drive (2.0 TB free on M:); (c) swap the
  split: UW8 runs Osprey arms from the caches it has, MACS2 runs the two DIA-NN control arms on its raws.
* Update 10:50: the raws are being copied from MACS2 to the shared drive (Brendan, about 2 h). UW8 copies each one
  on to `D:\test\osprey-runs\tdp43-plasma-ev\raw-diann` once it is complete on the share
  (`Copy-RawsLagging.ps1`, log `copy-raws.log`), and predicts both variants' libraries meanwhile
  (`Run-Tdp43Diann.ps1 -Steps predict`). Searches start when 163 raws are local: single-peptide, then random-protein.
* Update 13:30: all 163 raws are local on UW8 (`D:\test\osprey-runs\tdp43-plasma-ev\raw-diann`, 784.2 GB; size and
  timestamp of every file match the share). Both libraries predicted (single-peptide 6.32 min, random-protein
  5.88 min; 3,081,739 precursors each). Search chain started 13:28 (`Start-SearchChain.ps1`, log `search-chain.log`):
  single-peptide, then random-protein, 32 threads, into
  `D:\test\osprey-runs\tdp43-plasma-ev\runs\diann-{single-peptide,random-protein}-163-uw8\` (`command-search.txt`,
  `search.log`, `load.log`, `raws.tsv` beside each report). D: has 273 GB free.

### 2026-11-29 - TDP-43 163, bonus w 0.04: own / shared 0.52, between protein-best and DIA-NN

MACS2 chain step 2 (08:23-15:29, `D:\Users\brendanx\test\osprey-runs\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-defaultsplit-sized-bonus-w04-n1128d-auto`),
split-sized library, `halves_fdp.py` (`.tmp/sessions/20261121-tdp43/audit-tdp43-163-bonus-w04-fdp.log`):

| q 1% | Targets | Shared FDP | Own FDP | Own / shared |
|---|---|---|---|---|
| Osprey protein-best (aa864c3d2e) | 66,908 | 1.09% | 0.04% | 0.04 |
| Osprey bonus w 0.04 (n1128d) | 64,623 | 0.84% | 0.44% | 0.52 |
| DIA-NN 2.7.0 | 68,010 | 0.91% | 0.63% | 0.69 |

* The ordering matches SEA-AD 82 (best 0.03, w 0.04 0.35, DIA-NN 0.56), but w 0.04 sits closer to DIA-NN here:
  0.52 against 0.69, where SEA-AD gave 0.35 against 0.56. Bonus is calibrated on both halves (0.84% shared).
* Protein-best's shared half is 1.09% at q 1% and 2.15% at q 2%, slightly over the bound on this dataset.
* Gains over single-peptide wait for chain step 4. Step 3 (w 0.02) started 15:29; expected about 23:15.
### 2026-11-29 - TDP-43 163, bonus w 0.02: own / shared 0.90; DIA-NN sits between w 0.02 and w 0.04 on both datasets

MACS2 chain step 3 (15:29-22:28, `...\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-defaultsplit-sized-bonus-w02-n1128d-auto`),
split-sized, `halves_fdp.py` (`.tmp/sessions/20261121-tdp43/audit-tdp43-163-bonus-w02-fdp.log`; the other rows from
`audit-tdp43-163-bonus-w04-fdp.log`):

| TDP-43 163, q 1% | Targets | Shared FDP | Own FDP | Own / shared |
|---|---|---|---|---|
| Osprey protein-best | 66,908 | 1.09% | 0.04% | 0.04 |
| Osprey bonus w 0.04 | 64,623 | 0.84% | 0.44% | 0.52 |
| Osprey bonus w 0.02 | 61,979 | 0.71% | 0.64% | 0.90 |
| DIA-NN 2.7.0 | 68,010 | 0.91% | 0.63% | 0.69 |

| Own / shared at q 1% | w 0.04 | DIA-NN 2.7.0 | w 0.02 |
|---|---|---|---|
| SEA-AD 82 | 0.35 | 0.56 | 0.64 |
| TDP-43 163 | 0.52 | 0.69 | 0.90 |

* DIA-NN's balance lies between w 0.04 and w 0.02 on both datasets. w 0.02 is the nearer on SEA-AD (+0.08 against
  -0.21), and the two are about equally far on TDP-43 (+0.21 against -0.17).
* At w 0.02 the own-half FDP equals DIA-NN's (0.64% against 0.63%); the ratio is higher because the shared half is
  lower (0.71% against 0.91%). At q 0.5% and 2% the own half is 0.28% / 1.30% against DIA-NN's 0.40% / 1.04%.
* For the `bonus-low` decision: "close to DIA-NN" holds on SEA-AD but overshoots on TDP-43. Options for the
  developer: keep w 0.02 and describe it as bracketing DIA-NN with `bonus`, or measure w 0.03. Not run: no new arms
  before the first measurement completes. `bonus-low` is not drafted.
* Step 4 (protein-best, single-peptide) started 22:28; expected about 05:30. Gains over single-peptide follow it.
### 2026-11-29 - TDP-43 163 split arms, kept at true FDP 1% over all entrapment (for the gain over single-peptide)

`split_calibration.py --lib-dir assign-single-peptide-all --n-target 1131671 --n-on 1131437` (the variants share one
spectral TSV and peptide types, so the all-entrapment assignment serves the split library too; the estimator of the
deck's size slide). Log `.tmp/sessions/20261121-tdp43/audit-tdp43-163-split-allentrap.log`, pass 2:

| TDP-43 163, split-sized | at FDP 0.5% | at FDP 1% | q 1% kept (FDP) |
|---|---|---|---|
| Osprey protein-best | 64,984 | 68,603 | 66,908 (0.75%) |
| Osprey bonus w 0.04 | 62,455 | 65,273 | 64,623 (0.85%) |
| Osprey bonus w 0.02 | 59,302 | 62,372 | 61,979 (0.89%) |
| DIA-NN 2.7.0 | 63,436 | 67,824 | 68,010 (1.02%) |

On the split library protein-best keeps 1.1% more than DIA-NN at true FDP 1% (SEA-AD 82: 101,165 against 101,153).
The gains need the single-peptide arms: Osprey (MACS2 step 4, about 05:30) and DIA-NN (UW8).
### 2026-11-30 - TDP-43 163, Osprey single-peptide: the boost gains replicate (best +17.5%, w 0.04 +11.8%, w 0.02 +6.8%)

MACS2 chain step 4 (22:28-05:32, `...\tdp43-plasma-ev\runs\tdp43-163files-libdecoy-r1.0-defaultsingle-peptide-head-aa864c3d2e-auto`),
all-entrapment estimator as above (`.tmp/sessions/20261121-tdp43/audit-tdp43-163-single-peptide-osprey.log`). Pass 2:
at FDP 0.5% 54,653, at FDP 1% **58,388**; q 1% kept 57,978 at FDP 0.92%.

| Kept at true FDP 1%, all entrapment | TDP-43 163 | Gain | SEA-AD 82 | Gain |
|---|---|---|---|---|
| Osprey single-peptide | 58,388 | | 87,607 | |
| Osprey protein-best, split-sized | 68,603 | +17.5% | 101,165 | +15.5% |
| Osprey bonus w 0.04, split-sized | 65,273 | +11.8% | 97,244 | +11.0% |
| Osprey bonus w 0.02, split-sized | 62,372 | +6.8% | 93,545 | +6.8% |
| DIA-NN 2.7.0, split-sized | 67,824 | UW8 single-peptide pending | 101,153 | +6.7% |

* Protein-best's boost replicates and is larger on TDP-43 (+17.5% against +15.5%). The bonus gains replicate almost
  exactly: w 0.04 +11.8% / +11.0%, w 0.02 +6.8% / +6.8%. At w 0.02 Osprey's boost equals DIA-NN's SEA-AD +6.7%.
* SEA-AD 82 bonus rows: the same estimator on the n1128d runs (udit-seaad-82-split-allentrap.log, which also
  reproduces protein-best's 101,165).
* Step 5 (Osprey random-protein) started 05:32. DIA-NN TDP-43 single-peptide and random-protein are UW8's; no report
  has reached U: or the TODO yet.
### 2026-11-30 - PLAN: the balanced (split-matched) library next, then w 0.03

Priority from here: re-measure on the split-matched library (own-protein lengths matched to target proteins) before
anything else. Bonus w 0.03 comes last, as an exercise in landing on DIA-NN's balance, not as a user setting; a
`bonus-diann` preset at w 0.03 beside `bonus-low` is possible but not decided.

MACS2, `.tmp/sessions/20261121-tdp43/Start-MatchedChain.ps1` (log `chain-matched.log`). It waits for the replication
chain's step 5 (Osprey TDP-43 random-protein, about 12:30) and takes over; that chain's step 6 stops at a 0-byte
placeholder report and is re-run here as step 6. Times assume about 7 h per Osprey TDP-43 arm, 4 h per Osprey SEA-AD 82
arm and 7 h per DIA-NN SEA-AD 82 arm:

| Step | Arm | Expected end |
|---|---|---|
| 1 | Osprey TDP-43 163, split-matched, protein-best (aa864c3d2e) | Mon 19:30 |
| 2 | the same, bonus w 0.04 (n1128d) | Tue 02:30 |
| 3 | the same, bonus w 0.02 | Tue 09:30 |
| 4 | Osprey SEA-AD 82, split-matched, bonus w 0.02 (best and w 0.04 exist) | Tue 13:30 |
| 5 | DIA-NN 2.7.0 SEA-AD 82 raws, split-matched | Tue 20:30 |
| 6 | DIA-NN 2.7.0 SEA-AD 82 raws, split-sized (replaces the UW8 mzML arm) | Wed 03:30 |
| 7-8 | bonus w 0.03, split-matched: TDP-43 163, SEA-AD 82 | Wed 14:30 |

The single-peptide and random-protein controls carry over unchanged: every variant shares one spectral TSV, so only
the split arms are re-run.

**UW8, after its two TDP-43 control arms:** DIA-NN 2.7.0, TDP-43 163 raws, the split-matched library from
`M:\home\brendanx\data\MacCoss\Osprey\lib-variants-20261129\split-matched\` (verify `SHA256SUMS.tsv`). Same flags,
thread count and layout as the control arms (`Run-Tdp43Diann.ps1 -Steps predict` for its library, then the search),
into `D:\test\osprey-runs\tdp43-plasma-ev\runs\diann-split-matched-163-uw8\`. Copy each finished `report.parquet` (with
`command-search.txt` and `search.log`) to `M:\home\brendanx\data\MacCoss\Osprey\tdp43-plasma-ev\diann-{variant}-163-uw8\`
so MACS2 can audit it, and add a TODO entry when each lands. Do not run Osprey arms.

D: on MACS2 has 609 GB free; this queue brings it to about 400 GB. The Osprey floor is 400 GB, so the w 0.03 arms
may stop on space unless older run directories are cleared (needs the developer's approval of specific items).

### 2026-11-30 - UW8: DIA-NN 2.7.0 TDP-43 163, single-peptide: done, 18 h 06 min

`diann.exe` 2.7.0 (SHA-256 above), 163 raws from local disk, 32 threads, the plan's flags (`command.txt`).
Start 2026-11-29 13:25:51, end 2026-11-30 07:31:52: **1,086.02 min**. First pass 13 h 00 min (to 02:26, 4.7
min/file), second pass and reports 5 h 06 min (about 1.6 min/file). DIA-NN's own count: 61,975 target precursors
at 1% global q. Machine otherwise idle (106 load samples in `load.log`; no other user above 0.2 logical processors
in the samples checked). Not audited here: the audit is MACS2's.

Published to `U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-single-peptide-163-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 680,890,001 | `2CB4E9AB3F5211199100FC62C35AED06B2350492E471034E75CF330C6378EC14` |
| `report-first-pass.parquet` | 394,183,914 | `D142ADF855F5698438262D78ABC0680DA49A5B58653531D6B0536CC6091A9B0E` |
| `command.txt` | 16,513 | `929664148874147787A2A645CD4B1DF313E62CC085823912823967D48CB9FE9E` |
| `search.log` | 367,806 | `31F7FE8C345F69AD31C4FBA98391F253F8139D849840B07C26FA3E7070EFE0C9` |

Also there: `command-predict.txt`, `predict.log`, `report.log.txt`, `raws.tsv` (the 163 names and sizes), `load.log`.
The random-protein search started 07:31:53 and should end about 01:40 on 12/01.

D: on UW8 was cleaned on 11/29 (Brendan): 15 finished-sprint run folders deleted, 273 GB -> 1,935 GB free. Gone
with them: `chs-seer\runs\chs-446files-libdecoy-r1.0-protein-compactsprintfinal`,
`sea-ad\runs\seaad-82files-libdecoy-r1.0-default-pr5043`, `-m1perf`, `-m1final`, `stellar-recipe`,
`stellar-recipe-4997`, `pr4997-2th`, and `sea-ad\runs-uw8\{lsweep,lrt,lrt-20,mpsweep,featset,cwtab,cwtab-ssd}`.
Kept: `sea-ad\runs-uw8\diann270-82files` and `sea-ad\runs\seaad-82files-libdecoy-r1.0-defaultfullperrun`.
### 2026-11-30 - TDP-43 163, DIA-NN single-peptide (UW8): DIA-NN's boost is +10.6% here, Osprey's +17.5%

MACS2 audit of UW8's report (`U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-single-peptide-163-uw8\report.parquet`),
all-entrapment estimator (`.tmp/sessions/20261121-tdp43/audit-tdp43-163-single-peptide-diann.log`): at FDP 0.5%
56,761, at FDP 1% **61,319**; q 1% kept 61,647 at FDP 1.06%.

| Kept at true FDP 1%, all entrapment | TDP-43 163 single | split-sized | Gain | SEA-AD 82 gain |
|---|---|---|---|---|
| Osprey protein-best | 58,388 | 68,603 | +17.5% | +15.5% |
| Osprey bonus w 0.04 | | 65,273 | +11.8% | +11.0% |
| Osprey bonus w 0.02 | | 62,372 | +6.8% | +6.8% |
| DIA-NN 2.7.0 | 61,319 | 67,824 | **+10.6%** | +6.7% |

* DIA-NN boosts more on TDP-43 than on SEA-AD (+10.6% against +6.7%), so both tools gain more here; on TDP-43 its
  gain sits between bonus w 0.04 and w 0.02, as its halves balance did.
* Without grouping Osprey trails DIA-NN by 4.8% (58,388 against 61,319; SEA-AD 7.6%); with it Osprey leads by 1.1%.
* DIA-NN's reported q is slightly liberal on this library (1.06% at q 1%; SEA-AD 82 0.93%).
* The DIA-NN TDP-43 split arm is MACS2's .raw search (11/25) and this control is UW8's .raw search: the same input
  format, different machines.
### 2026-11-30 - TDP-43 163 readouts on the reduced library, and SEA-AD 82 matched at true FDP; deck v26 covers both

All in `.tmp/sessions/20261121-tdp43/`. Every readout of the deck now has a 163-run column on the reduced (split-sized)
library; matched-library cells wait for the matched chain.

* False proteins / false peptides on real proteins at q 1% (`false-proteins-tdp43-163.log`): protein-best 8 / 243,
  bonus w 0.04 93 / 181, w 0.02 131 / 146, DIA-NN 141 / 207 (82 runs: 11 / 303, 83 / 246, 134 / 212, 144 / 259).
* Response curve, reduced split / single-peptide, evidence none / 2-3 / 8+ (`boost-response-tdp43-163.log`): protein-best
  targets 0.51 / 1.20 / 1.15, shared entrapment 0.16 / 1.56 / 10.65; bonus w 0.04 0.95 / 1.09 / 1.12 and
  0.82 / 0.89 / 5.24; DIA-NN 0.89 / 1.15 / 1.10 and 0.85 / 1.56 / 3.50. The 82-run bonus run's own curve
  (`boost-response-seaad-82-w04.log`): 0.85 / 1.03 / 1.11 and 0.62 / 0.76 / 3.79.
* Single hits (`single-hits-tdp43-163.log`): protein-best 431 reported, 7 own-half, est. true 387; w 0.04 990, 92, 672;
  w 0.02 1,112, 130, 690. Protein-best keeps 56-58% of the true single hits bonus keeps, on both datasets.
* SEA-AD 82 matched, all-entrapment (`audit-seaad-82-matched-allentrap.log`): protein-best (n1128d) 101,262 at true
  FDP 1% (+15.6%; reduced 101,165), bonus w 0.04 97,003 (+10.7%; reduced 97,244). Under this estimator protein-best's
  matched-library drop disappears; the 0.3-0.5% drop was at reported q 1%.
* Matched false proteins (`false-proteins-seaad-82-matched.log`, `false_proteins.py` now takes `SPLIT_LIB`, since the
  matched own half has 6,742 proteins): protein-best 11 / 299, w 0.04 88 / 241, all one-hit.
* Clamp 0.8 at 82 runs, all-entrapment (`audit-seaad-82-clamp80-allentrap.log`): 99,414, +13.5%.

Deck https://claude.ai/artifact/SndRSGNdahYtPu3bkiYhsv v26: a test-matrix slide (1 plate / 82 runs and 2 plates /
163 runs; reduced-length own proteins, 26,720, and matched-length, 6,742), and two-dataset columns on the standard,
halves, size, response, false-protein, single-hit, scale and frontier slides. The frontier now uses the
all-entrapment gain throughout.

### 2026-11-30 - TDP-43 random groups; protein-compact queued on TDP-43; bonus acts on run q

* Osprey TDP-43 163 random-protein (aa864c3d2e), all-entrapment (`ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-random-protein-allentrap.log`):
  58,871 kept at true FDP 1% against single-peptide 58,388 (+0.8%), FDP 0.86% at q 1%. Real grouping gives +17.5%.
* Protein-compact on TDP-43 163, split-sized, pre-#5070 c21d734ce7 with `OSPREY_GBT_PREFILTER_SIZE=200000` (two rounds,
  as the SEA-AD 82 compact arm): inserted as step 4 of `Start-MatchedChain.ps1`, after the three TDP-43 matched arms
  (expected Tue ~09:30-16:30; later steps move back ~7 h). A 3-file trial checks the binary reads the TDP-43 caches.
* The bonus is applied inside each run before that run's q-values are recomputed
  (`PercolatorEngine.ScoreRunWithOwnModel`), and experiment-wide q starts from the same bonused scores, so the
  per-run q 1% requirement includes the bonus. Deck designs slide reworded (v30); size slide random cell filled (v32).

### 2026-11-30 - TDP-43 163 matched library, protein-best: the gain holds (+16.8% against +17.5% reduced)

* Osprey protein-best aa864c3d2e on target+decoy+entrapment-20260817-split-matched, 163 runs (7 h 07 min):
  68,226 kept at true FDP 1% over all entrapment, against 68,603 on the reduced library and 58,388 single-peptide
  (+16.8% against +17.5%); FDP 0.77% at q 1% (66,847 reported, reduced 66,908 at 0.75%).
  `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-matched-allentrap.log`
* Halves at q 1%: shared 1.07%, own 0.09% (reduced 1.09% / 0.04%); own precursors 19 against 9.
  False proteins 17 of 6,742 (16 one-hit, one with 3+ peptides; reduced 8 of 26,720); shared-half false
  precursors 239 (reduced 243). `audit-tdp43-163-matched-halves.log`, `false-proteins-tdp43-163-matched.log`,
  `single-hits-tdp43-163-matched.log`, `boost-response-tdp43-163-matched.log` (same session folder).
* As at 82 runs, the matched library changes protein-best's count by under 1%; its own half rises slightly with the
  run count. Deck v35: frontier, halves, matched, proteins and size slides filled.
* Disk: run intermediates trimmed per the standing approval (584 GB, D: 543 -> 1,127 GB free); a watcher
  (`Start-TrimWatcher.ps1`) trims each chain run on its exit=0. `trim-20261130.log`.

### 2026-11-30 - UW8: random-protein in its second pass; split-matched queued behind it

* DIA-NN TDP-43 random-protein: first pass ended 21:17 (13 h 45 min), second pass at file 19 of 163 at 21:49;
  expected end about 02:10 on 12/01. It is published to the share automatically when it ends.
* Split-matched (the 11/30 plan's UW8 arm): the variant's three files are copied and match `SHA256SUMS.tsv`.
  `Start-MatchedFollowOn.ps1` (log `matched-followon.log`) waits for random-protein, then predicts the library,
  searches the 163 raws and publishes to `...\tdp43-plasma-ev\diann-split-matched-163-uw8\`. Expected end about
  20:30 on 12/01. Hashes and wall times follow in an entry per arm.

### 2026-12-01 - UW8: DIA-NN 2.7.0 TDP-43 163, random-protein: done, 19 h 13 min; split-matched started

Same binary, raws, flags and thread count as the single-peptide arm. Start 2026-11-30 07:31:53, end 2026-12-01
02:44:36: **1,152.71 min** (single-peptide 1,086.02). First pass 13 h 46 min (to 21:17), second pass and reports
5 h 27 min. DIA-NN's own count: 61,975 target precursors at 1% global q, the same number as the single-peptide arm
(first pass 61,759). 113 load samples in `load.log`. Not audited here.

Published to `U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-random-protein-163-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 699,606,321 | `2B9E481956B4BF38D97AB6F8D80C0EAFFA1099FC3F26408F61569830DBACFE8E` |
| `report-first-pass.parquet` | 403,413,414 | `A2C4B81626405C3843DF1968D14F03E7B8A67BF27DCD0048055EF726F4AC5591` |
| `command.txt` | 16,513 | `84B765B6A1BB883ACC4A371CEDA839865ECBFFCC01130AC3A887A5C110A1A2B2` |
| `search.log` | 368,283 | `AAC1BBA0B8CC1C6C035E505E438CC2943083C35539945D7AEC19BE38C93B0641` |

Split-matched: library prediction started 02:45:53, the search follows it; expected end about 21:30 on 12/01,
published automatically to `...\diann-split-matched-163-uw8\`.

### 2026-12-01 - TDP-43 163 matched library, bonus w 0.04: the gain holds (+11.6% against +11.8% reduced)

* Osprey bonus w 0.04 (n1128d) on -split-matched, 163 runs (7 h 03 min): 65,134 kept at true FDP 1% over all
  entrapment, against 65,273 reduced (+11.6% against +11.8% over single-peptide 58,388); FDP 0.89% at q 1%.
  `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-matched-w04-allentrap.log`
* Halves at q 1%: shared 0.85%, own 0.49% (reduced 0.84% / 0.44%); own / shared 0.58 against 0.52.
  False proteins 99 of 6,742 (92 one-hit; reduced 93 of 26,720); shared-half false precursors 183 (reduced 181).
  `audit-tdp43-163-matched-w04-halves.log`, `false-proteins-tdp43-163-matched-w04.log`,
  `single-hits-tdp43-163-matched-w04.log`. Deck v37: frontier, halves and proteins cells filled.

### 2026-12-01 - UW8: DIA-NN 2.7.0 TDP-43 163 random-protein: bit-identical to single-peptide

* Report posted 02:44 (`U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-random-protein-163-uw8`, .raw input,
  random-protein FASTA). 61,319 kept at true FDP 1% over all entrapment, identical to single-peptide, and the kept
  sets are the same precursors (61,319 both, none in one only). DIA-NN's random-group gain is exactly zero at 5, 82
  and 163 runs. `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-random-protein-diann.log`,
  `random-vs-single-diann-tdp43-163.log`. Deck v39 size slide filled.

### 2026-12-01 - TDP-43 163 matched library, bonus w 0.02: the gain holds (+6.8%), halves near balanced

* Osprey bonus w 0.02 (n1128d) on -split-matched, 163 runs (7 h 13 min): 62,356 kept at true FDP 1% over all
  entrapment (pass 2), against 62,372 reduced (+6.8% both, over single-peptide 58,388); FDP 0.91% at q 1%.
  `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-matched-w02-allentrap.log`
* Halves at q 1%: shared 0.71%, own 0.66% (reduced 0.71% / 0.64%); own / shared 0.93 against 0.90.
  False proteins 128 of 6,742 (120 one-hit; reduced 131 of 26,720); shared-half false precursors 147 (reduced 146).
  `audit-tdp43-163-matched-w02-halves.log`, `false-proteins-tdp43-163-matched-w02.log`,
  `single-hits-tdp43-163-matched-w02.log`. Deck v42: frontier, halves, proteins and halves chart filled.
* The matched dial on 163 runs is complete except w 0.03 (protein-best +16.8% / 0.08, w 0.04 +11.6% / 0.58,
  w 0.02 +6.8% / 0.93). w 0.03 on both datasets is chain steps 8-9 (`Start-MatchedChain.ps1`).

### 2026-12-01 - MACS2 chain reordered for PR #5089; DIA-NN SEA-AD 82 arms move to UW25 / UW8

Decision: finish the #5089 bonus decision first (w 0.03 on both datasets), keep MACS2 on Osprey runs, and run
DIA-NN on UW8 and UW25. DIA-NN results are identical across machines, so MACS2 runs DIA-NN only when it has no
Osprey work left, or for a side-by-side timing comparison.

MACS2 chain `ai/.tmp/sessions/20261121-tdp43/Start-Pr5089Chain.ps1` (started 10:29, log `chain-matched.log`;
replaces `Start-MatchedChain.ps1`, stopped 10:29 during its step 4, the compact run 10 minutes old and deleted):

1. Osprey SEA-AD 82, split-matched, bonus w 0.02 (n1128d) - done 14:25, below
2. Osprey TDP-43 163, split-matched, bonus w 0.03 (n1128d) - done 21:41, below
3. Osprey SEA-AD 82, split-matched, bonus w 0.03 (n1128d) - done 01:03 (2026-12-02), below
4. Osprey TDP-43 163, split-sized, protein-compact (pre-#5070 c21d734ce7, two rounds) - done 08:24 (2026-12-02), below

**For UW25 (or UW8 after its TDP-43 split-matched search, due ~21:30): DIA-NN 2.7.0 on the SEA-AD 82 mzML**, two
arms, formerly MACS2 chain steps 6-7. Input is .raw after all (2026-12-02: msconvert mzML differs from .raw for DIA-NN, #5098; DIA-NN reads both
with its own readers, while Osprey reads both through ProteoWizard and matches). The .raw files are in
`U:\data\MacCoss\Osprey\sea-ad\raw` (82, copied 2026-12-02). Superseded: UW8 already
holds the 82 files in `D:\test\osprey-runs\sea-ad\mzml` (its earlier split search, `diann-search-82-uw8`, used
them); the source copy is `U:\data\MacCoss\Osprey\sea-ad\mzml` (mzML and `.spectra.bin`, 82 each).

* `split-matched` and `split-sized`, FASTAs in `U:\data\MacCoss\Osprey\lib-variants-20261129\target+decoy+entrapment-20260817-<variant>\target_entrapment_peptides.fasta`
  (`M:\home\brendanx\...` on UW8 / UW25). Same library as TDP-43, so UW8's predicted `.speclib` for each variant
  is reusable as is; otherwise predict as for the TDP-43 arms.
* Flags as the TDP-43 arms (`command.txt` in `diann-random-protein-163-uw8`): `--qvalue 0.05 --matrices --pg-level 0
  --cut '' --duplicate-proteins --individual-mass-acc --individual-windows --reanalyse --rt-profiling`, precursor
  m/z 400-900, charge 2-3, fragment m/z 200-1960, length 7-35, `--unimod4`.
* Publish `report.parquet`, `report-first-pass.parquet`, `command.txt` and the log to
  `U:\data\MacCoss\Osprey\sea-ad\diann-split-<variant>-82-<machine>\`; MACS2 audits them (all-entrapment and halves).

CHS 446 is next after #5089 merges; planning (DIA-NN distributed across MACS2 and UW8, disk) comes first, and
nothing for it is queued. Space on MACS2 D: and E: is being freed by other users.

**2026-12-01 14:25: SEA-AD 82 split-matched, bonus w 0.02 (n1128d), 3 h 56 min** (chain step 1; step 2, TDP-43 163
matched w 0.03, started 14:25):

* 93,374 kept at true FDP 1% over all entrapment, pass 2 (+6.6% over single-peptide 87,607); the reduced w 0.02 arm
  is 93,545 (+6.8%). FDP at reported q 1%: 0.76% on both.
  `ai/.tmp/sessions/20261121-tdp43/audit-seaad-82-matched-w02-allentrap.log`
* Halves at q 1%: shared 0.69%, own 0.46% (own / shared 0.67; reduced 0.64).
  `audit-seaad-split-matched-bonus-w02-n1128d-auto-fdp.log`
* False proteins (own half): 139 of 6,742 (138 one-hit); shared-half false precursors 209 (reduced 134 / 212).
  `false-proteins-seaad-82-matched-w02.log`, `single-hits-seaad-82-matched-w02.log`
* Matched dial so far (82 / 163 runs, gain and own / shared): protein-best +15.6% / +16.8% at 0.03 / 0.08;
  w 0.04 +10.7% / +11.6% at 0.36 / 0.58; w 0.02 +6.6% / +6.8% at 0.67 / 0.93. w 0.03 pending on both. Deck v44.

**2026-12-01: DIA-NN input format is not a confound; mzML is the input for UW8 / UW25.** The SEA-AD mzML were
converted from the vendor .raw, and Osprey's `.spectra.bin` caches were built from those mzML, so all three
formats carry the same spectra. Any doubt about mzML would apply equally to every Osprey number in this TODO.
The 2026-11-27 note's "mzML input confound" and the plan to replace the UW8 mzML split arm with a .raw search are
withdrawn: the UW8 mzML arm (`U:\data\MacCoss\Osprey\sea-ad\diann-search-82-uw8`) stands as the DIA-NN split-sized
82-run result, and no SEA-AD DIA-NN search needs .raw. Remaining SEA-AD DIA-NN work is the split-matched arm (and
split-sized only if wanted as a repeat), on mzML.

SEA-AD data on MACS2, for reference: `.spectra.bin` caches in `E:\Users\brendanx\test\osprey-runs\sea-ad\mzml`
(no mzML there); 82 .raw (447 GB) in `E:\Users\brendanx\test\osprey-runs\sea-ad\raw`, the runner's convention
(`raw\` beside the mzML folder, `Run-SeaAd.ps1 -InputFormat raw`). Renamed 2026-12-01 from
`E:\Users\brendanx\test\sea-ad-raw`; the chain scripts in `ai/.tmp/sessions/20261121-tdp43` were updated.

### 2026-12-01 - UW8: SEA-AD 82 DIA-NN arms run on the mzML (Brendan); split-matched queued, split-sized exists

* Decision (Brendan, 2026-12-01): the SEA-AD DIA-NN arms read the 82 mzML, not `.raw`. The mzML are the files
  every SEA-AD Osprey result came through (the `.spectra.bin` caches were built from them), and raw-sourced and
  mzML-sourced reads were made bit-identical in the raw reader work
  (`todos/completed/2026/07/TODO-20260729_osprey_vendor_raw_reader.md`: m/z, intensity, isolation and scan fields
  0 differing records of 161,099; retention time 1 ULP on 5.8% of records until #4500 / #4501; then byte-identical
  `.spectra.bin` on TDP-43, SEA-AD Astral and Stellar files). `.raw` came into the DIA-NN plan from TDP-43, which has
  no mzML.
* So the existing UW8 split-sized arm stands as a like-for-like input: DIA-NN 2.7.0, 82 mzML, 2026-11-10,
  `U:\data\MacCoss\Osprey\sea-ad\diann-search-82-uw8` (local `sea-ad\runs-uw8\diann270-82files`, 9 h 49 min). It
  is not re-run. UW8 does not hold the SEA-AD raws.
* Split-matched: queued behind the TDP-43 split-matched arm (`Start-SeaAdFollowOn.ps1`, log `seaad-followon.log`;
  runner `Run-SeaAdDiann.ps1`). 82 mzML from `D:\test\osprey-runs\sea-ad\mzml`, the split-matched library predicted
  for the TDP-43 arm, the TDP-43 arms' flags, 32 threads. Expected start about 21:45 on 12/01, end about 07:30 on
  12/02; published to `U:\data\MacCoss\Osprey\sea-ad\diann-split-matched-82-uw8\`.

### 2026-12-01 - UW8: DIA-NN format check queued (SEA-AD 0001-0005 as mzML, to compare with MACS2's .raw search)

Brendan, 2026-12-01: check that DIA-NN gives the same result from mzML as from `.raw`. The ProteoWizard readers
are proven bit-identical on these files; DIA-NN reads `.raw` through its own reader, so this is the one link not
yet measured.

* UW8 runs DIA-NN 2.7.0 on SEA-AD files 0001-0005 as mzML (`D:\test\osprey-runs\sea-ad\mzml`), single-peptide
  library, the TDP-43 arms' flags, 32 threads; about 25 min, right after the TDP-43 split-matched arm (about 21:45)
  and before the SEA-AD 82 split-matched search (`Start-SeaAdFollowOn.ps1`).
* Published to `U:\data\MacCoss\Osprey\sea-ad\diann-single-peptide-5-uw8\` (`report.parquet`,
  `report-first-pass.parquet`, `command.txt`, `search.log`, `raws.tsv`).
* **For MACS2**: compare with the `.raw` search of the same five files and library
  (`D:\Users\brendanx\test\diann-vs-osprey\seaad-single-peptide\diann-search-5\report.parquet`, 11/28): row count,
  precursor set at q 1%, and per-row `Global.Q.Value`, `Q.Value`, `RT` and quantity.
* The two searches also differ in machine, thread count (32 against 72) and in which machine predicted the library.
  UW8's predicted single-peptide `.speclib`: 1,087,747,204 bytes, SHA-256
  `01039BA5BBFB7D1D61DBDA944FBCB586A254B74E1BF38D3B496AE9AD7725E513`; compare with MACS2's. If the reports match,
  format, machine and threads are all cleared at once. If they differ, the next step is both formats on one
  machine with one library (five raws copied to UW8, about 25 GB).

**2026-12-01: queued protein-compact on the standard 1:1 entrapment library, same build as the split arm.** Slide 5
of the deck juxtaposed July's FDRBench 1.51% (82 runs, July build, standard library) with November's split halves
(c21d734ce7: 1.16% all, 1.25% shared half, 0.50% own half); different builds and libraries, so not comparable.
This run gives the standard FDRBench placement on the November build: SEA-AD 82,
`target+decoy+entrapment-20260817`, pre-#5070 c21d734ce7, two rounds, pfscore 4 / pfrescore 8, as the split arm.
One compact flaw it should expose: peptides of single-peptide proteins keep their pass-1 q below 1%, which
favours the case entrapment peptides most often fall in. Script
`ai/.tmp/sessions/20261121-tdp43/Start-SeaAdStdCompact.ps1` (log `chain-seaad-std-compact.log`) waits for
`Start-Pr5089Chain.ps1` to finish, then runs, audits (all-entrapment estimator) and trims its scores.parquet.
Slide 5 stays as is until this lands.

**2026-12-01 21:41: TDP-43 163 split-matched, bonus w 0.03 (n1128d), 7 h 16 min** (chain step 2; step 3, SEA-AD
82 matched w 0.03, started 21:41):

* 64,060 kept at true FDP 1% over all entrapment, pass 2 (+9.7% over single-peptide 58,388). FDP at reported
  q 1%: 0.89%. `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-matched-w03-allentrap.log`
* Halves at q 1%: shared 0.74%, own 0.60% (own / shared 0.81). `audit-tdp43-163-matched-w03-halves.log`
* False proteins (own half): 119 of 6,742 (111 one-hit); shared-half false precursors 158.
  `false-proteins-tdp43-163-matched-w03.log`, `single-hits-tdp43-163-matched-w03.log`
* TDP-43 163 matched dial (gain, own / shared): w 0.02 +6.8% at 0.93; w 0.03 +9.7% at 0.81; w 0.04 +11.6% at
  0.58; protein-best +16.8% at 0.08. Deck cells wait for SEA-AD w 0.03 so the w 0.03 row lands whole.

### 2026-12-01 - UW8: DIA-NN 2.7.0 TDP-43 163, split-matched: done, 19 h 00 min

Same binary, raws, flags and thread count as the two control arms; library predicted from the split-matched FASTA
in 5.87 min. Search start 2026-12-01 02:51:46, end 21:51:18: **1,139.53 min**. First pass 13 h 41 min (to 16:33),
second pass and reports 5 h 18 min. DIA-NN's own count: 68,116 target precursors at 1% global q (first pass 68,266).
111 load samples in `load.log`. Not audited here.

Published to `U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-split-matched-163-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 698,291,947 | `E9B4138E0153C9D3DA7359E05D3505735AEFDD75FBE56D208AA222A32B5CAF5A` |
| `report-first-pass.parquet` | 420,228,499 | `72053572F11BAC322AE8E69F33695C2D617CE66653B505398C2953AD6DCD9F19` |
| `command.txt` | 16,509 | `FC77334EF34E092C0DB69529553E847C613436FC1C159EBE4C2679985F6F96E7` |
| `search.log` | 367,438 | `3B397CC5AE1B68B8A694383C9DFE45D8E09D66491864132624EDCD9EE489C879` |

UW8's three TDP-43 DIA-NN arms are complete: single-peptide 18 h 06 min, random-protein 19 h 13 min, split-matched
19 h 00 min. Next on UW8, started 21:52: the five-file mzML format check, then SEA-AD 82 split-matched on mzML.

**2026-12-01 21:51: DIA-NN 2.7.0, TDP-43 163 split-matched (UW8, .raw)**, `U:\data\MacCoss\Osprey\tdp43-plasma-ev\diann-split-matched-163-uw8`:

* 67,736 kept at true FDP 1% over all entrapment (+10.5% over DIA-NN single-peptide 61,319); the reduced arm is
  67,824 (+10.6%). FDP at reported q 1%: 1.00% (reduced 1.02%).
  `ai/.tmp/sessions/20261121-tdp43/audit-tdp43-163-matched-diann-allentrap.log`
* Halves at q 1%: shared 0.88%, own 0.63% (own / shared 0.72; reduced 0.91% / 0.63%, 0.69).
  `audit-tdp43-163-matched-diann-halves.log`
* False proteins (own half): 139 of 6,742 (135 one-hit); shared-half false precursors 199 (reduced 141 / 207).
  `false-proteins-tdp43-163-matched-diann.log`
* DIA-NN's gain and halves balance do not depend on the own half's protein sizes at 163 runs. On the matched
  library at 163 runs DIA-NN (+10.5%, 0.72) sits between bonus w 0.03 (+9.7%, 0.81) and w 0.04 (+11.6%, 0.58).
  Deck v54: frontier, halves, proteins and halves chart filled.

**2026-12-01 23:03: SEA-AD .raw files on U: for UW8.** `U:\data\MacCoss\Osprey\sea-ad\raw` (beside `mzml`) holds
the 5 files of UW8's 5-run tests (SEA-AD-0001 to 0005) now; the other 77 are copying from MACS2, one at a time,
484 GB in all. The copy log is `ai/.tmp/sessions/20261121-tdp43/copy-seaad-raw-to-u.log` on MACS2, and it ends
with a `done` line and a count. Until that line, check that a file's size has stopped changing before searching
it. Either input format can be used for the SEA-AD 82 DIA-NN arms.

### 2026-12-01 - UW8: DIA-NN mzML and .raw differ because of Thermo "exception" peaks in MS1; MS2 is identical

Side by side on UW8: SEA-AD files 0001-0005, DIA-NN 2.7.0, one predicted single-peptide `.speclib`, the TDP-43
arms' flags, 32 threads; input mzML (`runs-uw8\diann-single-peptide-5-uw8`, 30.5 min) against input `.raw`
(`runs-uw8\diann-single-peptide-5-raw-uw8`, 33.2 min). Both published under `U:\data\MacCoss\Osprey\sea-ad\`.
Night log `ai/.tmp/night-session-budget-20261201.md`; working files `ai/.tmp/sessions/20261129-tdp43-uw8/`.

**The reports differ, well beyond rounding** (`compare-mzml-vs-raw.txt`): precursors at 1% global q 78,319 (mzML)
and 77,960 (raw), 76,316 in both (97.4% of the mzML set); report rows 441,976 and 441,525, 427,081 shared; RT
differs in 91,587 of the shared rows (21%, median 0.024 min), quantity in 91%. The difference is there in the first
pass of the first file (IDs at 1% 60,575 against 60,835; RT window 1.03741 against 1.05135) with identical scan
counts (974 MS1, 162,620 MS2).

**DIA-NN is repeatable on one input.** An unchanged repeat of the mzML run (`-rep2`) reproduces the first run's
per-file numbers exactly through the files checked (RT window 1.03741, 60,575 IDs on file 1; 68,536 on file 2).
The full row comparison follows when it ends.

**Where the inputs differ** (`diann.exe --convert` of file 0001 from each format, then the two `.dia` files
compared: `dia-directory-file1.txt`, `dia-peaks-file1.txt`, scripts `dia_directory.py`, `dia_peaks2.py`):
* MS2: every one of the 162,620 scans has the same peak count, and everything after the MS1 block is byte-identical
  (12 of 2,889,982,656 bytes differ).
* MS1: the mzML carries 7,182 peaks the raw read does not (1,761,670 against 1,754,488, 0.41%), in 863 of 974
  scans, up to 79 in a scan. The 1,754,488 shared peaks have identical m/z and intensity. The raw read has none the
  mzML lacks.
* The extra peaks are the ones Thermo flags `Exception` in the scan's centroid (label) stream. Scan 1, read with
  RawFileReader (`Probe-ThermoFlags.ps1`, `thermo-flags-scan1.txt`): `GetCentroidStream(scan, false)` returns 653
  peaks, `GetCentroidStream(scan, true)` returns 675, and the 22 added are all flagged `Exception` (385.1602,
  385.2232, 385.2273, 385.2444, 429.0742, 429.0794, 429.1015, 430.1139, ...). DIA-NN's raw reader gives 653 and
  the msconvert mzML (`peakPicking vendor msLevel=1-`) gives 675.

So ProteoWizard includes Thermo's reference and exception peaks in vendor-centroided MS1 and DIA-NN's own Thermo
reader leaves them out. Everything read through ProteoWizard (Osprey, Skyline, the `.spectra.bin` caches) sees the
same peaks from `.raw` and from mzML, as the earlier parity work established; DIA-NN does not, in MS1 only. A
0.4% difference in MS1 peaks moves 2.6% of DIA-NN's precursor set because its per-run steps (classifier training,
`--individual-mass-acc`, `--individual-windows`) are not smooth in their input: file 0003 chose 6 ppm from mzML
and 7 ppm from raw.

**Consequences for the DIA-NN arms**
* Arms compared with each other need one input format. MACS2's SEA-AD controls (single-peptide, random-protein)
  read `.raw`; the UW8 split-sized arm of 11/10 read mzML. That comparison does carry an input difference.
* UW8 is copying the 82 SEA-AD raws from the share (`copy-seaad-raws.log`, 27 of 82 there at 23:30) and will run
  split-matched from `.raw` when they are all local, then split-sized from `.raw`. The 82-file mzML split-matched
  search started at 22:23 was stopped at 22:35, 12 minutes in.
* Not established: which reading is closer to what DIA-NN's author intends, and whether the exception peaks help
  or hurt identification. The mzML run found 0.5% more precursors at 1% global q on these five files; that is
  one sample.

### 2026-12-01 - UW8: exception peaks account for the whole MS1 difference; Osprey reads both formats identically

* Count over all of file 0001 with RawFileReader (`Count-ExceptionPeaks.ps1`, `exception-peaks-file1.txt`): the 974
  MS1 scans hold 1,754,493 centroid peaks without and 1,761,675 with reference and exception peaks; the difference
  is 7,182, all flagged `Exception` (none `Reference`), in 863 scans. Those are exactly the numbers by which the
  mzML-derived DIA-NN conversion exceeds the raw-derived one (7,182 peaks, 863 scans). MS2 (every 500th scan): no
  such peaks.
* Osprey check (Brendan): `--task SpectraCache` on file 0001 from `.raw` and from mzML with one vendor build
  (`D:\test\osprey-runs\_bin\pr4997-merged-vendor`, v26.1.1.327), compared with
  `ai/scripts/Osprey/Compare/Compare-SpectraCache.ps1`: `PARITY: 4,368,477,008 bytes identical (source fingerprint
  masked)`, n_ms2 162,620, n_ms1 974 (`spectracache-parity-file1.txt`; caches in
  `D:\test\osprey-runs\sea-ad\runs-uw8\spectracache-check\`). Osprey's result does not depend on the input format
  for this file; the difference is specific to DIA-NN's own Thermo reader.

### 2026-12-01 - UW8: what the exception peaks are, and where the two readers part

**Repeatability, complete**: the unchanged mzML repeat is the same file as the first run (`report.parquet` SHA-256
`903FF2E0...` both; 441,976 rows, no differing value; `compare-mzml-vs-rep2.txt`). DIA-NN 2.7.0 is deterministic
on one machine, input, library and thread count, also with other work running beside it.

**Where the readers part.** ProteoWizard asks for the peaks on purpose:
`pwiz/data/vendor_readers/Thermo/ThermoRawFile.cs:72` sets `_raw.IncludeReferenceAndExceptionData = true`, and
line 195 reads FTMS scans with `Raw.GetCentroidStream(scanNumber, true)`. RawFileReader's default is `false`,
which is what DIA-NN's reader returns. The mzML in use was written in July by msconvert and carries the same peaks,
so this behaviour predates the C# reader.

**What the peaks are** (all 7,182 of file 0001, `Export-ExceptionPeaks.ps1` -> `exception-peaks-file1.tsv`,
`analyze_exception_peaks.py` -> `exception-peaks-file1-analysis.txt`): satellites of intense MS1 peaks.
* Every one has an ordinary peak within 0.5 m/z, and is small beside it: median 0.84% of that neighbour's
  intensity, 99.9% under 5%, none above it. Median distance to that neighbour 0.015 m/z.
* The neighbour is usually among the strongest peaks of the scan (median 56% of the base peak).
* Signal to noise: median 2.8 (5th percentile 1.8). Median 6 per scan, at most 79; 3,689 / 2,290 / 1,203 by
  thirds of the gradient.
* They sit symmetrically beside recurring intense ions: the commonest 0.02 m/z bins are 445.14 (82 peaks) and
  445.10 (71) either side of 445.12, then 403.22 / 403.18 beside 403.20, 680.08 / 680.12 beside 680.10, 429.08.
  The intense neighbours cluster at 445.12 (211), 421.76, 403.20, 680.10, 927.66.
* Flags: `Exception` 7,156, `Fragmented, Exception` 26; none `Reference`.

That pattern (weak, symmetric, hugging a dominant peak, near the noise) is what Fourier-transform side lobes look
like, which would be why the instrument software marks them as exceptions rather than as signal. This is an
inference from their shape; Thermo's definition of the flag was not looked up.

**In flight** (`Start-NightChain.ps1`, log `night-chain.log`, started 23:45):
1. Causal test: the five files with `--no-ms1` from mzML and from `.raw`. If the exception peaks are the only
   input difference DIA-NN acts on, the two reports must be identical.
2. Thread count: the five raws at 16 threads against the 32-thread run.
3. SEA-AD 82 split-matched from `.raw`, then split-sized from `.raw`, once the 82 raws are local (33 on the share
   at 23:38).

### 2026-12-02 - UW8: the exception peaks are not the whole story; DIA-NN's two readers also differ in RT and window precision, and that alone moves 1.4% of the list

**Causal test, hypothesis refuted.** The five files with `--no-ms1` (DIA-NN logs "MS1 information will be
ignored"), same library, flags and 32 threads: mzML 78,055 precursors at 1% global q, `.raw` 78,234, shared
77,127 (98.8% of the mzML set); RT differs in 80,763 of 432,534 shared rows (`compare-noms1.txt`; runs
`runs-uw8\diann-single-peptide-5-noms1-uw8` 25.1 min, `...-5-raw-noms1-uw8` 23.3 min). If the MS1 exception
peaks were the only input difference, these two reports would be identical. With MS1 in use the overlap was 97.4%.

**The other differences are in the per-scan metadata** (`dia_directory_fields.py`, `dia-directory-fields-file1.txt`:
every field of the 163,594 scan directory entries of the two `diann --convert` outputs of file 0001):
* **Retention time differs in every scan** (all but one of 163,594), by up to 2.9e-6 min (0.17 ms), median
  2.0e-7 min. Scan 3: the raw file holds 0.001385516666666667 min (0.083131 s; RawFileReader), the mzML text holds
  `0.001385516667`, DIA-NN from `.raw` has 0.001385516666666667 and DIA-NN from mzML has 0.001385516719892621,
  which is that value rounded to a 32-bit float. DIA-NN's mzML reader carries scan time in single precision.
* **Isolation window bounds differ in every MS2 scan** by about 3e-9 m/z: 418.440079951744 from mzML against
  418.44007995 from `.raw`. The mzML writes the half-width as `1.500650048256`, the 32-bit float nearest 1.50065,
  where the raw header gives 419.9407 and a 3.0013 width.
* Peak counts and first-peak indices: the MS1 exception peaks already described. MS2 peaks: identical.

Neither metadata difference has any physical size (a sixth of a millisecond; three parts in 10^12), yet with
MS1 out of the picture the two inputs give precursor lists that disagree on 1.2-1.4% of entries. So most of the
mzML-against-raw disagreement is DIA-NN amplifying tiny input differences, not information in the exception
peaks. On the first comparison the disagreeing precursors sat at the threshold (own global q about 0.75%, about
1.4% in the other report; 12-13 of the best half of either list missing from the other) and the entrapment share
was the same (0.410% and 0.401% of the list; `format-effect-5files.txt`).

**Exception peaks in other files** (`exception-peaks-other-files.txt`): SEA-AD 0002-0005 hold 8,224, 6,829,
7,131 and 7,773 (0.38-0.46% of MS1 peaks), none in sampled MS2. The first TDP-43 raw holds 20,947, 2.0% of its
MS1 peaks.

**What this means for the comparisons**
* DIA-NN is bit-reproducible only on bit-identical input. Any change of reader path (mzML or `.raw`), and
  plausibly anything else that perturbs its arithmetic, re-draws roughly 1-3% of the precursor list at 1% on
  five files while moving the count by 0.2-0.5%. A thread-count test (16 against 32, `.raw`) is running to
  measure a second perturbation.
* Counts and gains of several percent are far above that. Set-level comparisons between DIA-NN arms (which
  precursors, "identical kept sets") are meaningful only between arms read the same way.
* The SEA-AD 82 arms will be run from `.raw` to match MACS2's controls (queued behind the thread test).

**2026-12-02 00:40: SEA-AD .raw copy to U: complete.** All 82 files are in `U:\data\MacCoss\Osprey\sea-ad\raw`
(77 copied, 5 already present), each size-verified, 0 problems (`copy-seaad-raw-to-u.log`).

**2026-12-02 01:03: SEA-AD 82 split-matched bonus w 0.03 (chain step 3 done).** 95,477 kept at true FDP 1%
(+9.0% over the 87,607 single-peptide baseline, all-entrapment estimator; FDP at q 1% 0.72%). Halves at q 1%:
own 0.39%, shared 0.69% (ratio 0.57). 120 false proteins (119 one-hit), 215 shared-half false precursors.
Logs in `ai/.tmp/sessions/20261121-tdp43`: `audit-seaad-82-matched-w03-allentrap.log`,
`audit-seaad-split-matched-bonus-w03-n1128d-auto-fdp.log`, `false-proteins-seaad-82-matched-w03.log`,
`single-hits-seaad-82-matched-w03.log`. Deck tables carry the w 0.03 row (matched columns only).

**#5089 weight, matched library, both datasets** (gain kept at true FDP 1% · own ÷ shared FDP at q 1%; false
proteins / shared-half false precursors):

| Arm | SEA-AD 82 | TDP-43 163 |
|---|---|---|
| protein-best | +15.6% · 0.03; 11 / 299 | +16.8% · 0.08; 17 / 239 |
| bonus w 0.04 | +10.7% · 0.36; 88 / 241 | +11.6% · 0.58; 99 / 183 |
| bonus w 0.03 | +9.0% · 0.57; 120 / 215 | +9.7% · 0.81; 119 / 158 |
| bonus w 0.02 | +6.6% · 0.67; 139 / 209 | +6.8% · 0.93; 128 / 147 |
| DIA-NN 2.7.0 | not run (reduced lib: +6.7% · 0.56; 144 / 259) | +10.5% · 0.72; 139 / 199 |

Reading: gain and ratio move monotonically with w on both datasets. DIA-NN's gain sits at w 0.02 on SEA-AD
(reduced library) and between w 0.03 and w 0.04 on TDP-43; its halves ratio on SEA-AD (reduced library, 0.56) sits
near matched w 0.03's 0.57 and between w 0.04 and w 0.03 on TDP-43 (0.72 against 0.58 / 0.81). No single w matches DIA-NN
on both readouts on both datasets; w 0.03 is the closest single choice on the halves ratio, and every bonus
weight reports fewer false proteins than DIA-NN on the same dataset and library. The SEA-AD matched DIA-NN arm (UW25/UW8)
is still needed to compare like for like on 82 runs.

### 2026-12-02 - UW8: decomposition on file 0001: single-precision scan time alone redraws 4.3% of DIA-NN's list

Five single-file searches of DIA-NN's own `.dia` conversions of file 0001, identical except as stated, 16 threads,
single-peptide library, the arms' flags (`Run-DiaDecomp.ps1`, `make_dia_variants.py`, log `dia-decomp.log`,
table `dia-decomp-summary.txt`; reports in `D:\test\osprey-runs\sea-ad\runs-uw8\dia-convert-check\decomp\`).
Precursors at run q 1%:

| Variant, against the raw-derived baseline | Precursors | In the baseline's list | Baseline list kept |
|---|---|---|---|
| baseline: raw-derived `.dia` | 60,835 | | |
| the same file searched again | 60,835 | 60,835 | 100% (every value identical) |
| only the isolation window bounds from mzML (about 3e-9 m/z) | 60,835 | 60,835 | 100% (every value identical) |
| only the scan times from mzML (32-bit float, at most 2.9e-6 min off) | 60,295 | 58,225 | 95.71% |
| the mzML-derived `.dia` (scan times, window bounds, MS1 exception peaks) | 60,575 | 59,122 | 97.18% |

* The window-bound difference has no effect at all.
* The scan-time rounding in DIA-NN's mzML reader, by itself, changes the count by 0.9% and replaces 4.3% of
  the list. That is more than the full mzML difference does, so the size of the change does not track the size of
  the input difference: the mzML result is not "raw plus the effect of the exception peaks".
* Thread count: this 16-thread baseline gives the same first-pass numbers for file 0001 as the 32-thread `.raw`
  search (RT window 1.05135, 60,835 IDs). The five-file 16-thread run in the night chain is the full check.
* In flight: the same file with every scan time moved by one unit in the last place of a double
  (`Run-DiaUlp.ps1`), the smallest perturbation there is. If that also redraws a few percent of the list, the
  list has a numerical noise floor of that size whatever the input difference.

### 2026-12-02 - UW8: DIA-NN mzML against .raw, the complete account (night session, 23:07-01:45)

Supersedes the working conclusions of the four entries above; their measurements stand. Night log
`ai/.tmp/night-session-budget-20261201.md`; files in `ai/.tmp/sessions/20261129-tdp43-uw8/`.

**DIA-NN 2.7.0 is exactly reproducible when its input is bit-identical, and that includes thread count.**
* Unchanged repeat, five files from mzML: the same `report.parquet` (SHA-256 `903FF2E0...`).
* 16 threads against 32, five files from `.raw`: the same `report.parquet` (SHA-256 `980280AD...`,
  `compare-threads.txt`; run `runs-uw8\diann-single-peptide-5-raw-t16-uw8`).
* Every scan time moved by one unit in the last place of a double, file 0001: identical report
  (`Run-DiaUlp.ps1`). DIA-NN works with scan time in single precision, so a change below that is invisible to it.

**Its two readers hand it three differences for the SEA-AD files; two matter.** Single-file searches of DIA-NN's
own `.dia` conversions of file 0001, each differing from the raw-derived baseline in one respect
(`dia-decomp-summary.txt`; precursors at run q 1%, baseline 60,835):

| Only this differs from the raw-derived input | Precursors | Baseline list kept |
|---|---|---|
| nothing (searched again) | 60,835 | 100% |
| isolation window bounds (about 3e-9 m/z) | 60,835 | 100% |
| scan times: one single-precision step (about 0.1 ms) in 9,275 of 163,593 scans | 60,295 | 95.71% |
| the 7,182 MS1 exception peaks (`Run-DiaExc.ps1`) | 60,841 | 97.64% |
| all three, the mzML-derived input | 60,575 | 97.18% |

1. **Scan time.** The mzML of July stores `scan start time` as 12-digit text (`0.001385516667` for
   0.001385516666666667). In 5.7% of scans that text rounds to a different 32-bit float than the raw file's
   value does. This is the truncation found in the raw reader work, fixed in ProteoWizard by #4500: an mzML
   written by a current msconvert round-trips the value, so this difference should not exist for it (not tested).
2. **MS1 exception peaks.** ProteoWizard includes them (`ThermoRawFile.cs:72`, `:195`), RawFileReader's default
   and DIA-NN's reader do not. 0.38-0.46% of MS1 peaks in five SEA-AD files, 2.0% in the first TDP-43 file; weak
   satellites flanking intense ions. They change the first-pass RT window (1.03741 against 1.05135) and redraw
   2.4% of the single-file list while leaving its size unchanged (+6).
3. Window bounds: no effect.

The effects do not add: scan times alone cost 0.9% of the count, the peaks alone nothing, both together 0.4%.
Each perturbation re-draws the marginal part of the list (own q about 0.75%, about 1.4% in the other report;
entrapment share unchanged), which is how DIA-NN's per-run classifier training responds to any change it can see.

**Five files, as searched for the deck's controls**: mzML against `.raw` 97.4% of the list shared, counts 78,319
and 77,960 (+0.46% for mzML); with `--no-ms1` 98.8% shared, 78,055 and 78,234.

**Osprey**: `.spectra.bin` from `.raw` and from mzML byte-identical for file 0001 (4,368,477,008 bytes). Osprey
reads both through ProteoWizard and keeps scan time in double precision, so neither difference reaches it.

**For the comparisons**
* A DIA-NN arm read from mzML and one read from `.raw` differ by about 0.5% in count and 2.6% in membership on
  five files for reasons unrelated to the library. Counts and gains of several percent are unaffected; anything
  set-level between DIA-NN arms needs both arms read the same way.
* The cross-machine mismatch MACS2 saw is the format (MACS2 `.raw`, UW8 mzML). Thread count is cleared.
  Whether the two machines' predicted `.speclib` files are identical is still unchecked (UW8's hash is above); the
  UW8 `.raw` five-file report is on the share (`sea-ad\diann-single-peptide-5-raw-uw8`) for a direct comparison
  with MACS2's, which would settle machine and library together.
* Running on UW8 since 01:22: SEA-AD 82 split-matched from `.raw` (all 82 raws local, 483.6 GB,
  `D:\test\osprey-runs\sea-ad\raw-diann`), then split-sized from `.raw`; each publishes to
  `U:\data\MacCoss\Osprey\sea-ad\diann-<variant>-82-raw-uw8\`. Expected about 11:30 and 21:30 on 12/02. The first
  17 minutes of the split-matched search shared the machine with two single-file test searches at 16 threads, so
  its wall time is not a clean timing.
* Open, for the developers: whether ProteoWizard should go on returning exception peaks in vendor-centroided MS1
  (Skyline's MS1 extraction sees them too), and whether to tell DIA-NN's author that his mzML reader holds scan
  time in single precision. Nothing was filed.

### 2026-12-02 - UW8: correction on the scan-time text; state at 01:50

* **Correction to point 1 of the account above.** #4500 (full double precision in cvParam text) was closed
  without merging; only #4501 (the wrapper's retention time round trip) merged. The C# ProteoWizard reproduces
  the C++ number formatting (`pwiz/data/common/PwizFloat.cs`), so a current msconvert most likely still writes
  `scan start time` with 12 fractional digits and the scan-time difference would remain for DIA-NN. Not tested:
  the msconvert builds in the pwiz checkout on UW8 have no vendor reader ("Thermo .raw reading requires the
  vendor SDK"), and a vendor build was not made during the DIA-NN searches.
* What would remove the scan-time difference for DIA-NN: `scan start time` written with enough digits to
  round-trip a double (9 significant digits suffice for the 32-bit float DIA-NN keeps), or DIA-NN reading the
  value in double precision as its raw reader does.
* Running: SEA-AD 82 split-matched from `.raw` (started 01:22, file 4 of 82 at 01:40; expected about 10:30),
  then split-sized from `.raw`. Nothing else is queued on UW8.
* 2026-12-02: filed [#5098](https://github.com/ProteoWizard/pwiz/issues/5098) (Brendan's request; label `pwiz`,
  assigned to Matt): both causes, with a request for a way to leave the MS1 exception peaks out of a conversion and
  to reconsider full-precision `scan start time` (#4500, 1.5% of conversion time).

**2026-12-02: false proteins under protein-level q.** The deck's "false proteins" are own-half entrapment proteins
with any precursor at precursor q <= 1%; no protein q is applied. `protq_single.py` adds each tool's own protein q
(Osprey: `Proteins.QValue` in `out.blib`; DIA-NN: `Global.PG.Q.Value`) and splits reported proteins by distinct
peptides. One-peptide proteins, entrapment / target, and how many pass protein q <= 1%:

| Arm | SEA-AD 82 entrap | SEA-AD 82 target | TDP-43 163 entrap | TDP-43 163 target |
|---|---|---|---|---|
| protein-best (matched) | 11 → 11 | 540 → 534 | 16 → 9 | 423 → 351 |
| bonus w 0.04 (matched) | 88 → 9 | 1,110 → 588 | 92 → 11 | 881 → 417 |
| bonus w 0.03 (matched) | 119 → 9 | 1,162 → 566 | 111 → 10 | 928 → 408 |
| bonus w 0.02 (matched) | 138 → 11 | 1,216 → 542 | 120 → 9 | 964 → 403 |
| DIA-NN 2.7.0 | reduced, mzML: 143 → 21 | 1,430 → 752 | matched: 135 → 8 | 980 → 382 |

* Protein q removes most one-hit false proteins from the bonus arms and DIA-NN (9-21 left), and also about half
  of the one-peptide target proteins. Protein-best's few one-hit false proteins mostly survive it (11 of 11, 9 of
  16), while it keeps nearly all its one-peptide targets: its boost already did the work protein q would do.
* Entrapment-only groups passing protein q <= 1%, all peptides, matched library: 9-11 on SEA-AD (Osprey
  arms), 10-13 on TDP-43 (Osprey and DIA-NN).
  Against 6,740 entrapment and 20,629 target proteins in the matched library that is an estimated protein-level
  FDP of about 0.4% (SEA-AD) and 0.8% (TDP-43); Osprey's own `out.2nd-pass.protein-entrapment.json` estimates
  0.54-0.61% and 0.98-1.13% at protein q 1%.
* Logs in `ai/.tmp/sessions/20261121-tdp43`: `protq-single-matched.log`, `protq-single-sized.log`.

**2026-12-02 08:24: TDP-43 163 split-sized protein-compact, pre-#5070 c21d734ce7, two rounds (chain step 4; chain
done).** 60,557 kept at true FDP 1% (+3.7% over the 58,388 single-peptide baseline; protein-best 68,603, so compact
is 11.7% behind it, against 9.0% at 82 runs). FDP at q 1% 1.28% (82 runs 1.16%, 5 runs 0.97%): the only Osprey
design over the bound on TDP-43. Halves at q 1%: own 0.57%, shared 1.36% (82 runs 0.50% / 1.25%). 107 false
proteins (96 one-hit), 284 shared-half false precursors. At protein q <= 1% it keeps 145 of 697 one-peptide
target proteins and 2 of 92 one-peptide entrapment proteins. Logs: `audit-tdp43-163-compact-allentrap.log`,
`audit-tdp43-163-compact-halves.log`, `false-proteins-tdp43-163-compact.log`, `protq-single-tdp43-compact.log`.
Deck v62 fills the 163-run compact cells (scale, halves, proteins) and both charts. SEA-AD 82 compact on the
standard 1:1 library started 08:24 (`chain-seaad-std-compact.log`).

**2026-12-02: precursors under protein q** (`protq_precursors.py`; `protq-precursors-matched.log`,
`protq-precursors-sized.log`). Requiring a precursor's protein to pass protein q <= 1% removes 0-2% of reported
precursors in every arm. It also removes false peptides on real proteins for bonus and DIA-NN, but not for
protein-best (shared-half precursors, before → after, matched library): protein-best 299 → 299 (82) and 239 → 236
(163); bonus w 0.03 215 → 149 and 158 → 76; DIA-NN (163) 199 → 109. With protein q applied, protein-best's
remaining cost against the other designs is two to three times the false peptides on real proteins. Deck v64 adds
slide `protq` (after the proteins chart) with this and the one-peptide protein table above.

**2026-12-02: #5089 user-facing control decided.** `--protein-boost` stays `best | bonus | off`. The bonus weight
leaves the command line's view as a literal number: a bounded dial, 1-10, mapped linearly to weight = 0.005 x dial
(0.005-0.05), default 6 (w 0.03, the closest to DIA-NN's own / shared balance). Measured points fall on whole dial
values: 4 = w 0.02, 6 = w 0.03, 8 = w 0.04. `OSPREY_PROTEIN_BONUS_WEIGHT` stays as the developer override; the
.blib records both the dial and the weight it resolved to. Help text explains the range: higher reports more
peptides from proteins with other evidence and moves more of the errors onto real proteins. Reason: the weight is
an implementation detail of w x ln(1 + siblings); an unbounded number promoted a developer variable to a user
control without safeguards, while a bounded dial keeps users inside the measured range and leaves the mapping free
to change. Before the range ships, its ends are measured: `Start-DialEndsChain.ps1` (log `chain-dial-ends.log`)
runs SEA-AD 82 split-matched w 0.05 (dial 10), then w 0.005 (dial 1), after the standard-library compact run. If
w 0.05 collapses the own half as protein-best does, the top of the range comes down before anyone depends on it.

**2026-12-02: SEA-AD 82 standard 1:1 library, protein-compact, same binary as the split-library compact arm**
(pre-#5070, c21d734ce7; `audit-seaad-standard-compact-2round-pre5070-c21d734ce7-auto-allentrap.log`). Pass 2 at
q 1%: 95,443 reported, estimated FDP 1.38%; 92,594 kept at FDP 1% (q 0.5%: 88,488 at 0.67%). July's FDRBench
figure on 82 runs was 1.51% with an older build, so the over-bound result is not a build artifact. On the split
library the same binary gives 0.50% (own-protein entrapment), 1.25% (entrapment inside real proteins), 1.16% all.
Deck slide 5 (compact) now cites the same-binary number. Scores parquet trimmed (153.9 GB).

### 2026-12-02 - UW8: DIA-NN 2.7.0 SEA-AD 82 from .raw, split-matched: done, 10 h 56 min; split-sized started

82 raws from local disk (`D:\test\osprey-runs\sea-ad\raw-diann`, copied from the share and matched by size and
time), the split-matched library predicted for the TDP-43 arm, the TDP-43 arms' flags, 32 threads. Start
2026-12-02 01:22:22, end 12:18:45: **656.38 min**. First pass 7 h 35 min (to 08:57), second pass and reports 3 h
22 min. The first 17 minutes shared the machine with two single-file test searches, so the wall time is not a clean
timing. DIA-NN's own count: 99,341 target precursors at 1% global q (first pass 99,441). 64 load samples in
`load.log`. Not audited here.

Published to `U:\data\MacCoss\Osprey\sea-ad\diann-split-matched-82-raw-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 726,276,867 | `EF88FC9312970A7E5C8D7124C2FF4554F23466CBF4185531F36AB3D3386C34E6` |
| `report-first-pass.parquet` | 503,156,412 | `46340F31BEA00AB31D4F7D3F023636216CF2FCAA3516084B925DC75C84FB33E4` |
| `command.txt` | 8,747 | `38E30DFFAF4986EF8E0AE3EDA0166B5EADBE0FFC399A19CBC6974E131D386AEC` |
| `search.log` | 187,951 | `E4C76408B8FC1602E61E2489E09AE98B6EE52EF512940B4A7E801DADC83AF112` |

Split-sized from `.raw` started 12:19 (library files copied and checked against `SHA256SUMS.tsv`, then predicted,
then the search); expected about 23:15, published to `...\sea-ad\diann-split-sized-82-raw-uw8\`. It replaces the
11/10 mzML arm for any comparison with the `.raw` controls.

**2026-12-02: where compact's entrapment comes from on the standard 1:1 library** (same run; `std_strata_p12.py`,
`std-compact-strata-p12.log`, `std-compact-1pep-q.log`). Precursors at q <= 1%, split by how many distinct peptides
their protein has at q <= 1% in that pass, search pass 1 -> pass 2: entrapment on one-peptide proteins 381 -> 462;
entrapment on 2+-peptide proteins 32 -> 200 (entrapment proteins with 2+ peptides 16 -> 92, 84 of them with
exactly 2). Targets on one-peptide proteins fall 2,542 -> 2,138 while targets on 3+-peptide proteins rise
81,166 -> 90,752. Two thirds of the added entrapment (168 of 249) is on entrapment proteins that end with two or
more peptides, so the two-peptide gate (>= 2 peptides at run q < 1% in any of 82 runs) does admit whole-entrapment
proteins at this scale; the other third is on one-peptide proteins, which nothing in compact can exclude. No pass-2
q equals its search-pass-1 q, and only 132 of the 462 one-peptide entrapment precursors were reported in search
pass 1 (targets 1,597 of 2,138). Not yet measured: stratum membership itself (`out.1st-pass.stratum.json`,
StratumBaseIds) rather than the reported peptide count used here as its proxy.

**2026-12-02: compact's stratum gate was a union over runs.** In c21d734ce7, `ProteinFdr.RunFirstPassProteinFdr`
puts a peptide in the detected set if it passes run peptide q <= 1% in ANY run, and
`FirstPassFdrTask.BuildProteinCompactStratum` admits a protein with >= 2 such peptides. Per-run q, counted
experiment-wide: a protein whose two peptides each pass once, in 2 of 82 runs, enters the stratum. On the SEA-AD
82 standard-library run this set was 112,084 peptides (10,151 stratum proteins) against about 86,500 precursors
reported at experiment q 1% in pass 1 (run.log), and it is the route by which 92 whole-entrapment proteins ended
with two or more reported peptides (entry above). The #5089 bonus does not share this: `ProteinBonus.Apply`
builds its evidence set S from one run's own targets at run precursor q <= 0.05, per run, so evidence does not
accumulate across runs.

**2026-12-02: top of the #5089 dial, w 0.05 (dial 10), SEA-AD 82 split-matched** (`chain-dial-ends.log`;
`audit-seaad-82-matched-w05-allentrap.log`, `audit-seaad-split-matched-bonus-w05-n1128d-auto-halves.log`,
`false-proteins-seaad-82-matched-w05.log`, `protq-single-matched-w05.log`, `protq-precursors-matched-w05.log`).
Kept at true FDP 1%: 98,120, +12.0% over single-peptide (87,607); w04 +10.7%, protein-best +15.6%. At q 1%: own half
0.18%, shared half 0.77% (own / shared 0.23; w04 0.36, w03 0.57, protein-best 0.03), all 0.63%. 56 false proteins
(all one-hit), 245 false peptides on real proteins (w04 88 / 241, protein-best 11 / 299). Protein q <= 1% leaves 10
false proteins and 211 shared-half false peptides. Dial 10 continues the monotone trend from w02 toward
protein-best and does not collapse the own half as protein-best does; overall FDP stays under the bound. Dial 1
(w 0.005) running, due about 19:00. Intermediates trimmed (22 GB).

**2026-12-02: bottom of the #5089 range, `--protein-bonus 1` (w 0.005), SEA-AD 82 split-matched** (`chain-dial-ends.log`;
`audit-seaad-82-matched-w005-allentrap.log`, `audit-seaad-split-matched-bonus-w005-n1128d-auto-fdp.log`,
`false-proteins-seaad-82-matched-w005.log`, `protq-single-matched-w005.log`, `protq-precursors-matched-w005.log`).
Kept at true FDP 1%: 89,245, +1.9% over single-peptide (87,607). At q 1%: 87,560 kept, own half 0.61%, shared half
0.63% (own / shared 0.97), all 0.82%. 175 false proteins (172 one-hit), 183 false peptides on real proteins. The
full range is monotone in every measure: reported 87,921 / 91,504 / 93,046 / 94,516 / 95,041 at levels 1 / 4 / 6 / 8 /
10 (protein-best 97,480); own-half false peptides 178 / 140 / 121 / 88 / 56 (11); shared-half 183 / 209 / 215 / 241
/ 245 (299). Level 1 splits false detections evenly between the halves, the protein-blind pattern, as the
`--protein-bonus` help text says. Intermediates trimmed (24 GB to 1.4 GB).

**2026-12-02: UW8's DIA-NN 2.7.0 SEA-AD 82 split-matched (.raw) audited** (report copied to
`D:\Users\brendanx\test\diann-vs-osprey\seaad-split-matched-82-raw-uw8`, SHA-256 matches; session logs
`audit-seaad-82-matched-diann-raw.log`, `halves-seaad-82-matched-diann-raw.log`,
`false-proteins-seaad-82-matched-diann.log`, `protq-single-matched-diann-sea.log`,
`protq-precursors-matched-diann-sea.log`). Split-matched library, all-entrapment estimator. Reported 99,341; kept at
true FDP 1% 100,878, +6.4% over DIA-NN's own single-peptide 94,767 (that baseline is from mzML). At q 1%: 98,948
kept, own half 0.45%, shared half 0.74% (own / shared 0.61), all 0.79%. 149 false proteins (148 one-hit), 243 false
peptides on real proteins; with protein q <= 1%, 16 and 165, one-peptide real proteins 1,317 to 598. Against the
#5089 range on the same library: DIA-NN's own / shared 0.61 sits between level 4 (w 0.02, 0.67) and the default
level 6 (w 0.03, 0.57); on TDP-43 163 matched its 0.72 sits between levels 6 (0.81) and 8 (0.58); Osprey at level 6 keeps 95,477 at true FDP 1%, 5.4% below DIA-NN's 100,878
(same split-matched library and entrapment annotation; Osprey from mzML, DIA-NN from .raw). Deck v70 fills the 82-matched DIA-NN
cells (frontier, halves, proteins, protq, size) and the 163-matched size cell (67,736, +10.5%).

### 2026-12-02 - UW8 queue for the night: split-sized (.raw) due 23:05, then single-peptide (.raw) as the matched baseline

* SEA-AD 82 split-sized from `.raw`: second pass at file 28 of 82 at 21:21; expected about 23:05; publishes itself
  to `U:\data\MacCoss\Osprey\sea-ad\diann-split-sized-82-raw-uw8\`.
* Added (`Start-Night2Chain.ps1`, log `night2-chain.log`): DIA-NN 2.7.0 SEA-AD 82 **single-peptide from `.raw`**,
  same binary, flags and 32 threads, the single-peptide library predicted for the TDP-43 arm. Reason: the audit of
  the split-matched `.raw` arm measured its +6.4% against a single-peptide baseline (94,767) read from mzML, and a
  change of input format alone moves DIA-NN's count by about 0.5% and its list by 2-3% (entries above). With this
  run the baseline and both split arms are read the same way. Expected about 09:45 on 12/03; publishes to
  `...\sea-ad\diann-single-peptide-82-raw-uw8\`. Random-protein is not repeated: it is identical to
  single-peptide for DIA-NN.
* Night log: `ai/.tmp/night-session-budget-20261202.md`.

**2026-12-02 night: why compact reads 1.38% on the standard library but 0.50% (own) / 1.25% (shared) on the split
library** (SEA-AD 82, pre-#5070 c21d734ce7 two-round compact; session logs `stratum-split-compact.log`,
`stratum-select-compact.log`, `twin-gate-std-compact.log`; scripts `stratum_map.py`, `stratum_split.py`,
`stratum_select.py`, `twin_gate.py`; budget log `ai/.tmp/night-session-budget-20261202.md`).
- The two libraries hold the same peptides and pass 1 is protein-blind, so pass 1 is identical (86,097 targets and
  413 entrapment at q 1%, 0.95%). Compact's pass 2 reports only precursors in its gated set
  (`out.1st-pass.stratum.json`; base id = blib RefSpectra id - 1, verified: 10,109 proteins wholly in, 1,059 mixed).
- Standard: the gate removed 215 of the 413 pass-1 entrapment and 486 of 86,097 targets, then the boost added 467
  entrapment, giving 662 (1.38%). The set holds 19.0% of entrapment library precursors and 56.5% of targets.
- Split-sized: the set holds 60.1% of the shared half but only 8.2% of the own half (half-size twins, median 51
  library peptides against 101). Inside the set own-protein entrapment is reported at the same rate in both libraries
  (2.25 vs 2.44 per 1,000), so the own half's 0.50% is a protein-size effect of the reduced library. Shared-half
  entrapment inside the set: 0.83 per 1,000 (entrapment proteins enter only through their own false hits; twins in the
  set shadow a target in the set 73% vs 42%; size-confounded, not separated).
- Arithmetic: each half uses r = 0.5 (estimate 3E/(T+E)) where the whole uses 2E/(T+E), so the halves do not average:
  387 shared + 155 own = 542 give 1.16% pooled, the figure beside 1.38%. Deck v72 rewrites slide 5 (compact) on this.
- In flight: compact on split-matched (`Start-SeaAdMatchedCompact.ps1`, after the w 0.03 split-sized run) to test
  that the own half rises when its proteins are sized like real ones.

### 2026-12-02 - UW8: DIA-NN 2.7.0 SEA-AD 82 from .raw, split-sized: done, 11 h 15 min; format effect at 82 runs

Same binary, raws, flags and thread count as the split-matched arm; library predicted from the split-sized FASTA
in 5.77 min. Start 2026-12-02 12:25:10, end 23:40:20: **675.17 min**. First pass 7 h 52 min (to 20:17), second
pass and reports 3 h 23 min. DIA-NN's own count: 99,580 target precursors at 1% global q (first pass 99,799).
66 load samples in `load.log`. Not audited here.

Published to `U:\data\MacCoss\Osprey\sea-ad\diann-split-sized-82-raw-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 728,296,205 | `77AC2608E85EECF81660E74AC5BA45B83C6C0096ECB10EFA41BE028273567941` |
| `report-first-pass.parquet` | 504,410,649 | `BDE4A47337F4A73D7D3ECAC70AEC39E3E402BA8660BF08FC813ED555AE35B6CF` |
| `command.txt` | 8,739 | `710AF55D3DECAADDB284CC40FF22EBD4141D2205FF815D1472ABBCCC587E2201` |
| `search.log` | 187,703 | `922848C4598B3FA59D2833444B18646A9E223A7516AFDB3E9A490F80144292E1` |

**Format effect at 82 runs** (`compare-82-split-sized-mzml-vs-raw.txt`): this report against the 11/10 mzML arm
(`runs-uw8\diann270-82files`, the same split-sized peptides, same machine, flags and threads). Precursors at 1%
global q: mzML 99,979, `.raw` 99,580 (mzML +0.40%), 97,586 in both (97.6% of the mzML list, 98.0% of the raw
list); report rows 7,890,581 and 7,849,687, 7,572,865 shared. The same size of effect as on five files (+0.46%,
97.4%). One caution: the two searches used library files predicted on different days (11/09 and 12/02) from
FASTAs that should be the same peptides; the files were not compared.

Started 23:41: SEA-AD 82 single-peptide from `.raw` (`night2-chain.log`), expected about 10:30 on 12/03.

### 2026-12-03 - SEA-AD 82 reduced library: Osprey level 6 (w 0.03) and DIA-NN from .raw audited

Osprey `--protein-boost bonus` w 0.03 (n1128d binary, mzML input) on the split-sized library, 82 runs
(`seaad-82files-libdecoy-r1.0-defaultsplit-sized-bonus-w03-n1128d-auto`, 21:21 to 00:44). At reported q 1%:
92,839 targets; FDP own 0.37% / shared 0.69% / all 0.71% (`audit-seaad-split-sized-bonus-w03-n1128d-auto-fdp.log`).
Own / shared 0.54 (the matched library at w 0.03: 0.39% / 0.69%, 0.57). Kept at true FDP 1%: shared-half
estimator 95,811 (+9.4% over the 87,607 single-peptide baseline), all entrapment 95,539. Level 6 sits between
w 0.04 (96,387, 0.35) and w 0.02 (94,934, 0.64) on both axes, as on the matched library.

DIA-NN 2.7.0 on the same library, 82 runs from .raw (UW8, report SHA-256 77AC2608... verified after copying to
`D:\Users\brendanx\test\diann-vs-osprey\seaad-split-sized-82-raw-uw8`). At q 1%: 99,189 targets; FDP own 0.46% /
shared 0.72% / all 0.79% (`halves-seaad-82-sized-diann-raw.log`), own / shared 0.64. The matched library from .raw
read 0.45% / 0.74% (0.61), so DIA-NN's halves are size-insensitive like Osprey's bonus and protein-best. The
earlier mzML search of this library read 0.44% / 0.78%. Kept at true FDP 1% (all-entrapment estimator,
`assign-single-peptide-all`): DIA-NN 101,023 against Osprey w 0.03 95,539 (-5.4%; DIA-NN .raw, Osprey mzML;
`audit-seaad-82-sized-diann-raw.log`). False own-half proteins: 148 of 26,720, 145 one-hit
(`false-proteins-seaad-82-sized-diann-raw.log`). Logs in `ai/.tmp/sessions/20261121-tdp43`; night log
`ai/.tmp/night-session-budget-20261202.md`.

The run-count chart now has DIA-NN at all three points from .raw: 0.69% (5), 0.79% (82), 1.02% (163, second
dataset). Next on MACS2: compact on the split-matched library (started 00:44; tests whether the own half's 0.50%
under compact is the size of its proteins), then bonus w 0.03 on the standard 1:1 library.

### 2026-12-03 - Compact on the split-matched library: the reduced library's low pooled figure was protein size

Same pre-#5070 two-round compact binary (c21d734ce7), SEA-AD 82, split-matched library
(`seaad-82files-libdecoy-r1.0-defaultsplit-matched-compact-2round-pre5070-c21d734ce7-auto`, 00:44 to 04:13). At
reported q 1%: 91,997 targets; FDP own 0.82% / shared 1.17% / all 1.32%
(`audit-seaad-split-matched-compact-2round-pre5070-c21d734ce7-auto-fdp.log`). On the reduced library the same binary
read 0.50% / 1.25% / 1.16%; on the standard 1:1 library 1.38%.

Gated-set decomposition (`stratum-split-compact-matched.log`, `stratum_split.py`): own-half library precursors in
compact's gated set 25.4% (756 proteins) against 8.2% (674) on the reduced library and 19.0% for standard-library
entrapment; shared half unchanged at 60.1%. Reported entrapment 251 own + 360 shared = 611 (reduced: 155 + 387 =
542). Inside the set: own 1.28 and shared 0.78 per 1,000 library precursors (reduced: 2.44 and 0.83; standard 2.25).

Conclusion: the prediction from the 2026-12-02 night entry holds. With own-half proteins sized like real ones the
split library reads compact at 1.32%, beside the standard library's 1.38%, and also shows where the excess falls
(shared half 1.17%). Compact is the one design whose own half is size-sensitive (its gate needs two detected
peptides per protein); bonus, protein-best and DIA-NN read the same on both split libraries. Deck slide 5 and the
halves table now use the matched figures (deck v78). Next on MACS2: bonus w 0.03 on the standard 1:1 library
(started 04:14).

### 2026-12-03 - CORRECTION: every split-half FDP read low; each half must count the other half's entrapment

Every per-half FDP in this TODO and the deck before this entry used E_half (1 + 1/r) / (T + E_half), r = 0.5. The
r correction was applied, but the denominator and the entrapment term hold only that half's entrapment. A split
search reports one list holding both halves, and the tool's q controls that list, so the estimate left the other
half's false hits out and read each half low. The validity test: the two halves must average to the combined
estimator over all entrapment. They did not (compact, reduced library: 1.25% and 0.50% against 1.16% pooled).

Corrected estimator: each half samples the false targets, E_half / r_half; the list holds every reported entrapment
precursor. FDP_half = (E_half / r_half + E_own + E_shared) / (T + E_own + E_shared). The halves now average to the
pooled figure. Checked against a real search: the shared-only library (no own half, where the standard estimator is
exact) reads protein-best's shared half at 0.98% (82 runs) and 0.99% (5 runs); the corrected split-library shared
half reads 0.94% and 0.94%; the old form 0.93%; scaling each half to a full 1:1 library would read 1.24%. The July
ratio-invariance result (TODO-20260706_osprey_model_diagnostics_partial_entrapment) holds for separate searches; it
does not license dropping one pool from a list that contains it.

Fixed in `ai/scripts/Osprey/SEA-AD/tools/split_calibration.py` (`list_fdp`, used by `report` and `fdp_cut`, so
every shared-half "kept at true FDP" count and halves audit through it changes; the all-entrapment estimator is
unchanged) and in the session's `halves_fdp.py`. Recomputed, 36 arms: `halves-wholelist.log`; 82-run kept counts:
`split-halves-wholelist-82.log` (both in `ai/.tmp/sessions/20261121-tdp43`).

What moves, at q 1%, own / shared (old in brackets):

| Arm | 82 reduced | 82 matched | 163 reduced | 163 matched |
|---|---|---|---|---|
| protein-best | 0.34% / 0.94% (0.03 / 0.93) | 0.34% / 0.93% | 0.40% / 1.10% (0.04 / 1.09) | 0.44% / 1.10% |
| bonus w 0.04 | 0.53% / 0.87% (0.27 / 0.78) | 0.53% / 0.86% | 0.71% / 0.98% (0.44 / 0.84) | 0.77% / 1.01% |
| bonus w 0.03 | 0.60% / 0.81% (0.37 / 0.69) | 0.62% / 0.82% | - | 0.84% / 0.94% |
| bonus w 0.02 | 0.68% / 0.84% (0.45 / 0.70) | 0.69% / 0.84% | 0.87% / 0.92% (0.64 / 0.71) | 0.89% / 0.93% |
| DIA-NN 2.7.0 (.raw) | 0.70% / 0.87% (0.46 / 0.72) | 0.70% / 0.89% | 0.93% / 1.12% | 0.92% / 1.09% |
| compact (pre-#5070) | 0.91% / 1.41% (0.50 / 1.25) | 1.20% / 1.44% (0.82 / 1.17) | 1.02% / 1.55% | - |

What holds: the own / shared ratio of estimated false targets (protein-best 0.04, w 0.04 0.35, w 0.03 0.53, w 0.02
0.65, DIA-NN 0.63 at 82 reduced), so the ordering of tools and levels and the DIA-NN bracketing stand; the
all-entrapment FDPs and gains. New over the bound at q 1%: bonus w 0.04 on the 163-run matched library (1.01%).
Shared-half kept at true FDP 1%, 82 reduced (old in brackets): best 98,101 (98,244), w 0.04 95,525 (96,387),
w 0.03 94,344 (95,811), w 0.02 92,787 (94,934), compact 89,260 (90,589); gains over 87,607 +12.0%, +9.0%, +7.7%,
+5.9%, +1.9%. Slide 5's puzzle resolves: on the matched library compact's shared half reads 1.44%, above the
standard library's 1.38%, and its own half 1.20%, below it. The blind-spot slide keeps the per-half form on purpose:
it simulates a library holding only one kind of entrapment. Deck v80.

### 2026-12-03 - Reverted the whole-list halves estimator: each half is read in isolation

The entry above ("CORRECTION: every split-half FDP read low") is withdrawn and `split_calibration.py` is back to
E_half (1 + 1/r) / (T + E_half). The whole-list form borrowed information from the other half: its own-half figure
(protein-best 0.34%) was 0.32 points of the shared half's hits and 0.02 points of its own estimate. The estimate
wanted is what each half would report in isolation, blind to the other half. Two blinded forms were weighed:

* Other half absent: E_half (1 + 1/r) / (T + E_half), r = 0.5 (the original). Protein-best 82 reduced: own 0.03%,
  shared 0.93%. Matches a real search without the own half (shared-only library, 0.98%).
* Other half present but unlabelled (folded into the unknown pool, r = 1/3): 4 E_half / (T + E). Shared 1.24%,
  own 0.04%. Averages to the pooled figure but over-reads the shared half against that real search.

So the halves are two separate experiments and are not expected to average to the all-entrapment figure; the
"halves must average" test applies only to estimates of one list. Deck v82 is back on the original figures (v78) with
the estimator stated on the halves and compact slides; the PR #5089 draft table is back on the original counts.

Open: compact's own half alone reads 0.82% on the matched library, while the standard 1:1 library (all entrapment
own-type) reads 1.38%. Check queued on MACS2, protein-best (n1128d) at 82 runs on three libraries, to compare each
per-half estimate with a real search: the standard 1:1 library, the existing shared-only library, and a new
own-only library (split-matched without its shared half and their paired decoys).

### 2026-12-03 - Level 6 (w 0.03) on the standard 1:1 library: FDRBench reads 0.65% at q 1%

Osprey `--protein-boost bonus` w 0.03 (n1128d), SEA-AD 82, standard 1:1 entrapment library
(`seaad-82files-libdecoy-r1.0-defaultstandard-bonus-w03-n1128d-auto`, 04:14 to 07:48). At reported q 1%: 94,794
precursors, FDP 0.65% (q 2%: 1.41%); kept at true FDP 1%: 98,087
(`audit-seaad-standard-bonus-w03-n1128d-auto-allentrap.log`). Beside the split libraries at the same level (isolated
halves, own / shared): reduced 0.37% / 0.69%, matched 0.39% / 0.69%. The standard library, whose entrapment is all
own-type, reads well above the own half alone and near the shared half; compact showed the same (1.38% against own
0.82% matched). The protein-best searches of the 1:1, shared-only and own-only libraries (chain-seaad-isolated-best.log,
started 07:49) test whether an own half searched alone reads like its isolated estimate or like the standard library.

### 2026-12-03 - Random-subset test: the isolated per-half estimator (A) is biased low within one search

Test: in one protein-blind search, draw entrapment library peptides at random (fraction f = 50%, 20%, 10%; 300 draws
each) and estimate the FDP of the full list reported at q 1% from the sample alone. With no protein signal every
unbiased estimator must centre on the all-entrapment figure. SEA-AD 82, standard 1:1 library, Osprey pass 1 of the
pre-#5070 compact run (86,097 targets, 413 entrapment; all entrapment 0.955%), mean / SD over draws:

| f | A: rest left out, E_s(1 + N_T/n_s)/(T + E_s) | B: rest folded into the unknown, E_s(1 + 1/r')/(T + E) | W: rest counted false |
|---|---|---|---|
| 50% | 0.719% / 0.036 | 0.956% / 0.048 | 0.955% / 0.024 |
| 20% | 0.573% / 0.056 | 0.952% / 0.094 | 0.953% / 0.047 |
| 10% | 0.535% / 0.078 | 0.968% / 0.142 | 0.961% / 0.071 |

(r' = n_s / (N_T + N_E - n_s).) B and W are unbiased; B's SD grows about as 1/sqrt(f) and W's is half of B's. A falls
25% short at 50% and 44% at 10%: the q-values were computed with all entrapment present, and A drops part of it. The
boost-off reduced split search (pass 2, 0.834%) and pass 1 of the level-6 standard search (0.654%) give the same
pattern. So the isolated form restored above (A) is not the right within-search per-half estimator; its agreement with
the separate shared-only search (0.93% vs 0.98%) compares different searches. B is the blinded alternative: for the
halves it is 4 E_half / (T + E) (protein-best 82 reduced: own 0.04%, shared 1.24%; compact matched: own 1.08%, shared
1.55%, beside the standard library's 1.38%). Deck not yet switched; the protein-best 1:1 / shared-only / own-only
searches (chain-seaad-isolated-best.log) come first. Log and draws: `random-subset-fdp.log`, `subset-draws.csv`;
scripts `random_subset_fdp.py`, `subset_chart_gen.py` (ai/.tmp/sessions/20261121-tdp43). Deck v84 adds the chart.

### 2026-12-03 - Adopted estimator B for split halves: each half blind to the other, which stays in the list as unknowns

Decision after the random-subset test (entry above): each half of a split search is read with the other half folded
into the unknown pool with the targets: FDP = E_half (1 + 1/r) / (T + E_own + E_shared), r = n_half / (n_target +
n_other half), about 4 E_half / (T + E). It is blinded (uses nothing the other half knows) and unbiased for random
subsets within one search; the halves average to the all-entrapment FDP. It assumes the other half behaves like this
one, so for a deliberately non-random split each half reads what the list would carry if all entrapment were placed
like it, and it can exceed 100% (rule 3 of the blind-spot slide, 131%). A library holding one half only (shared-only,
own-only) takes the plain combined estimator. `split_calibration.py` gains `half_fdp` and `--n-other` (default
565,882 with the default --n-on, 0 otherwise); the all-entrapment estimator is unchanged.

At q 1%, own / shared (log `halves-b.log`, 36 arms; `ai/.tmp/sessions/20261121-tdp43`):

| Arm | 82 reduced | 82 matched | 163 reduced | 163 matched |
|---|---|---|---|---|
| boost off | 0.86% / 0.80% | - | - | - |
| protein-best | 0.05% / 1.24% | 0.05% / 1.23% | 0.05% / 1.45% | 0.11% / 1.43% |
| bonus w 0.04 | 0.36% / 1.04% | 0.37% / 1.02% | 0.58% / 1.12% | 0.65% / 1.13% |
| bonus w 0.03 | 0.49% / 0.92% | 0.52% / 0.92% | - | 0.80% / 0.99% |
| bonus w 0.02 | 0.60% / 0.93% | 0.61% / 0.91% | 0.85% / 0.94% | 0.87% / 0.94% |
| DIA-NN 2.7.0 (.raw) | 0.61% / 0.96% | 0.60% / 0.98% | 0.84% / 1.21% | 0.84% / 1.17% |
| compact (pre-#5070) | 0.66% / 1.66% | 1.08% / 1.56% | 0.75% / 1.82% | - |

Over the bound in the shared half: protein-best, bonus w 0.04, DIA-NN at 163 runs, compact. Levels 6 and 4 (w 0.03,
w 0.02) stay at or under 1% in both halves on both datasets. Own / shared ratios of estimated false targets are
unchanged (protein-best 0.04, w 0.04 0.35, w 0.03 0.53, w 0.02 0.65, DIA-NN 0.63). Slide 5: compact on the matched
library reads 1.56% shared and 1.08% own, the standard library's 1.38% between them. Shared-half kept at true FDP 1%,
82 reduced (`split-halves-b-82.log`): best 95,746 (+9.3% over 87,607), w 0.04 94,022 (+7.3%), w 0.03 93,488 (+6.7%),
w 0.02 92,164 (+5.2%), compact 88,053 (+0.5%); PR #5089 draft table updated. Blind-spot rules
(`strict-rule-b.log`): own half 0.81% / 0.04% / 0.27%, shared 0.84% / 0.42% / over 100%. Deck v86.

### 2026-12-03 - UW8: DIA-NN 2.7.0 SEA-AD 82 from .raw, single-peptide: done, 10 h 57 min; UW8 queue empty

The baseline read the same way as the two split arms: same binary, 82 raws, flags and 32 threads; the
single-peptide library predicted for the TDP-43 arm. Start 2026-12-02 23:41:47, end 2026-12-03 10:39:10:
**657.38 min**, nothing else on the machine. First pass 7 h 37 min (to 07:19), second pass and reports 3 h 20 min.
DIA-NN's own count: 94,535 target precursors at 1% global q (first pass 94,079). 64 load samples in `load.log`.
Not audited here.

Published to `U:\data\MacCoss\Osprey\sea-ad\diann-single-peptide-82-raw-uw8\` (verified on the share):

| File | Bytes | SHA-256 |
|---|---|---|
| `report.parquet` | 714,110,860 | `83D04E4A86B016C3BC3B4A11A0B3119FE2CF7584A50715E0B1D6447A4BCC2272` |
| `report-first-pass.parquet` | 493,057,986 | `DF38143D28050534A529402E8831E2D46B3390E7FF0F3078764251FBF116608E` |
| `command.txt` | 8,751 | `D421D8654024460D88E106FC9C6B2CD891BA5BFAD82CC9E9215EAEE832FE6200` |
| `search.log` | 188,393 | `22258A8BA9B7AC6D9368EBB8FBC0427A12BF29B33F4551AF3FCBF4FF2051AC96` |

The three SEA-AD 82 `.raw` arms on UW8, DIA-NN's own target precursors at 1% global q (unaudited): single-peptide
94,535, split-matched 99,341, split-sized 99,580. For the audit: use this report as the single-peptide baseline
for the two `.raw` split arms in place of the mzML one (94,767 kept at true FDP 1%).

Nothing further is queued on UW8. Local inputs kept for more arms: 82 SEA-AD raws
(`D:\test\osprey-runs\sea-ad\raw-diann`, 484 GB) and 163 TDP-43 raws (`...\tdp43-plasma-ev\raw-diann`, 784 GB);
D: has about 1.35 TB free. Night log `ai/.tmp/night-session-budget-20261202.md`.

### 2026-12-03 - Response curves with a protein q cut; protein-compact's response; protein-best on the standard 1:1 library

Response curve (reported on the reduced split library / reported on single-peptide, by other peptides of the protein
reported on single-peptide), with and without also requiring protein q <= 1% on the split search
(`boost_response_protq.py`, counts in `response-protq.jsonl`, `ai/.tmp/sessions/20261121-tdp43`). 82 / 163 runs:

| Arm | Targets, 0 others, precursor q | same, + protein q | Shared-half entrapment, 0 others, + protein q | Entrapment, 8+ others |
|---|---|---|---|---|
| protein-best | 0.43 / 0.51 | 0.42 / 0.45 | 0.07 / 0.12 | 5.95 / 10.65 |
| bonus w 0.03 | 0.91 / 0.99 | 0.47 / 0.50 | 0.11 / 0.05 | 2.76 / 3.18 |
| DIA-NN 2.7.0 | 0.89 / 0.89 | 0.46 / 0.52 | 0.10 / 0.11 | 1.55-1.60 / 3.50 |
| compact (pre-#5070) | 0.97 / 0.96 | 0.27 / 0.26 | 0.05 / 0.06 | 2.68 / 3.88 |

With a protein q cut every design drops one-hit proteins to the same level protein-best reaches without one; the 2-3
and 8+ bins do not move. The protein cut removes almost nothing from protein-best (100% / 99.9% kept) and about 1%
from w 0.03 and DIA-NN. Compact is the only design whose 0-others bin rises for shared-half entrapment at precursor q
(1.66 / 1.69: 92 -> 153 and 85 -> 144 precursors; its gate counts peptides passing run q in any run), and with protein
q it keeps the fewest real one-hit targets. TDP-43 w 0.03 uses the matched split search until the reduced one lands.

Protein-best on the standard 1:1 library (82 runs, n1128d): 102,635 reported at q 1%, FDP 0.08% over all entrapment,
124,087 kept at true FDP 1% (`audit-seaad-standard-best-n1128d-auto-allentrap.log`); the shared-only library reads
0.98% (n1128c). Bonus w 0.03 over all entrapment, 82 reduced: 95,539 kept at true FDP 1% (+9.1% over single-peptide
87,607; `audit-seaad-82-sized-w03-allentrap.log`); matched 95,477 (+9.0%); TDP-43 163 matched 64,060 (+9.7%).
Queued on MACS2 (`chain-chs-fill.log`): TDP-43 163 boost off; CHS 446 w 0.03; SEA-AD 82 boost off on standard,
shared-only and own-only, w 0.03 shared-only and own-only, w 0.03 random groups; TDP-43 163 reduced w 0.03 and
matched compact; CHS protein-best, w 0.02, boost off. Deck v134.

### 2026-12-03 - Run count on the shared-half basis; protein q cost on the reduced library

Shared-half FDP at reported q 1% (estimator B, split-sized lib-dir), 5 / 82 runs SEA-AD, 163 runs TDP-43:
Osprey single-peptide 0.74 / 0.84 / 0.84%; DIA-NN single-peptide 0.76 / 0.96 / 1.01%; boost off 0.73 / 0.80 / queued;
bonus w 0.03 not run / 0.92 / 0.99% (matched); DIA-NN split 0.81 / 0.96 / 1.21%; protein-best 1.24 / 1.24 / 1.45%;
compact not run / 1.66 / 1.82%; w 0.04 0.93 / 1.04 / 1.12%; w 0.02 0.80 / 0.93 / 0.94%. Within SEA-AD, 5 to 82 runs
adds 0.1-0.2 points to most arms, protein-blind included; protein-best is over 1% from 5 runs. 82 to 163 changes the
dataset with the run count, so CHS 446 (and subsets of one cohort) must separate the two. Logs:
scale-5run-shared-half.log, scale-82-163-shared-half.log, size-shared-half.log (ai/.tmp/sessions/20261121-tdp43).
A CHS 446 single-peptide control (protein-best build n1128d) is now step 2 of chain-chs-fill.log, after CHS w 0.03.

Real proteins on the reduced library, one-peptide at precursor q -> + protein q, and all real proteins + protein q
(protq-single-reduced.log), 82 runs: boost off 1,292 -> 519 (6,565); protein-best 565 -> 561 (6,763); w 0.03
1,171 -> 567 (6,704); DIA-NN 1,323 -> 647 (7,184); compact 861 -> 203 (6,396). 163 runs: protein-best 420 -> 354
(4,690); w 0.03 matched 928 -> 408 (4,626); DIA-NN 978 -> 501 (4,851); compact 697 -> 145 (4,336). With protein q,
protein-best and w 0.03 keep nearly the same real proteins, and w 0.03 keeps fewer false peptides (149 vs 303 at 82
runs) at shared-half FDP 0.92% vs 1.24%. Default under review: bonus w 0.03 against protein-best. Deck v143 cut the
per-protein, single-hit and frontier slides (pooled FDP, dropped weights) and rebuilt the scale slides on this basis.

### 2026-12-03 - UW8: CHS raws downloading from Panorama for DIA-NN; D: cleared first

* D: 1,361 -> 2,659 GB free (Brendan asked for room; `remove-local-raws.log`): deleted the local TDP-43 and
  SEA-AD raws (`...\tdp43-plasma-ev\raw-diann`, `...\sea-ad\raw-diann`) after checking every file has a same-size
  copy on the share (`M:\home\brendanx\data\MacCoss\Osprey\{tdp43-plasma-ev,sea-ad}\raw`), and the scratch of the
  format investigation (`runs-uw8\dia-convert-check`, `spectracache-check`). The published DIA-NN arms and the
  `.spectra.bin` caches are untouched.
* Download started 17:25 with `ai/scripts/Osprey/Get-PanoramaFiles.ps1` (4 parallel, resumable, size-verified):
  446 `.raw`, 1,774.4 GB, from `.../UW-Floyd%20Lab/CHS-SeerData/%40files/RAW%20data%20files/` to
  `D:\test\osprey-runs\chs-seer\raw-diann` (a folder of its own, so the 446 caches in `chs-seer\raw` are not
  disturbed). Log `ai/.tmp/sessions/20261129-tdp43-uw8/chs-download.log`. About 46 MB/s over the first five
  minutes, so roughly 11 hours, to about 04:00 on 12/04; D: will have about 885 GB free afterwards.
* Nothing is queued behind it: the CHS DIA-NN arms (library variant, flags, which machine) are not yet specified.

**2026-12-04 - TDP-43 163 boost off (split-sized, reduced).** Shared-half FDP at q 1% 0.91% (57,938 kept; own 0.93%, both 0.92%), against 0.80% at SEA-AD 82. Run-count readout at 163 runs: Osprey single-peptide 0.84%, boost off 0.91%, w 0.03 0.99% (matched), DIA-NN single-peptide 1.01%, DIA-NN split 1.21%, protein-best 1.45%, compact 1.82%. Protein-blind arms move about 0.1 points or less from 82 to 163 runs; DIA-NN split and protein-best climb 0.2-0.25. The dataset changes with the run count, so CHS 446 (now running, w 0.03 first) is the test. Log: ai/.tmp/sessions/20261121-tdp43/audit-tdp43-split-sized-off-n1128d-auto-fdp.log.

### 2026-12-04 - Instructions for UW8: CHS 446 DIA-NN arms

For the run-count readout (shared-half FDP at q 1% across 5 / 82 / 163 / 446 runs). MACS2 is running the CHS Osprey arms
on the same two libraries (`chain-chs-fill.log`), so it has no room for DIA-NN.

1. **Arms**: `split-sized` (the split row of the run-count table), then `single-peptide` (the protein-blind control).
   Not split-matched, not random-protein.
2. **Library**: the shared set, the same peptides as SEA-AD and TDP-43; CHS has no library of its own. MACS2's CHS
   Osprey libraries match `U:\data\MacCoss\Osprey\lib-variants-20261129\SHA256SUMS.tsv` (`assign.tsv`,
   `osprey_library_db_pairing.tsv`). Peptide FASTAs, `...\target+decoy+entrapment-20260817-<arm>\target_entrapment_peptides.fasta`:
   * split-sized: 127,100,995 bytes, `22E39AE9CF491D98CAFE9E57D18D8FD1BC95CC1E5FAF22E5437C6A7297C7F54C`
   * single-peptide: 155,076,728 bytes, `3ABBA4034B2291BC09442CDF61043E24E26A805C6B2E1182DC50EDA7F2004BEC`
   * Reuse the predicted speclib of the SEA-AD `.raw` arm of the same variant (`sea-ad\diann-<arm>-82-raw-uw8`):
     prediction depends only on the FASTA and the filter flags, and neither changes.
3. **Flags**: the TDP-43 / SEA-AD `.raw` flags unchanged: precursor m/z 400-900, charge 2-3, fragment m/z 200-1960,
   length 7-35, `--unimod4`, `--qvalue 0.05 --matrices --pg-level 0 --cut '' --duplicate-proteins
   --individual-mass-acc --individual-windows --reanalyse --rt-profiling`. CHS acquires 200 windows of 3 m/z from
   381.9 to 979.2 (Osprey calibration, first CHS file); the library's precursors start at 400.16, so the 400-900
   filter removes nothing the data covers and keeps DIA-NN on the precursors Osprey searches.
4. **Files**: all 446 `.raw` (the server lists 446; the CHS README plate table sums to 445) in ONE search per arm.
   Do not divide files across searches or machines: experiment-level q over all 446 runs is the measurement. Arms run
   one after the other on UW8 (about 2 days each at the TDP-43 pace), unless a third machine is free for one of them.
5. **Output**: `U:\data\MacCoss\Osprey\chs-seer\diann-split-sized-446-uw8\` and `...\diann-single-peptide-446-uw8\`,
   with `report.parquet`, `command-search.txt`, `search.log` and `SHA256SUMS.tsv`, as for TDP-43.

**Optional launcher**: `U:\data\MacCoss\Osprey\chs-seer\scripts\Start-ChsDiann.ps1` (SHA-256 `C3C25B7433B9C82EDEF8470FEC5050B2165806A0064F8AB9F9821397B59D15C5`).
UW8 can use it or its own TDP-43 script. Before searching, it stops unless every `.raw` on the Panorama folder
(PROPFIND, netrc) is present locally at the server's size (a partial `.raw` fails as "Corrupt RAW file"), each FASTA
matches `SHA256SUMS.tsv`, and each speclib exists. It runs the arms in order with the flags above, into
`<OutRoot>\diann-<arm>-446-uw8`. Defaults: `-RawDir D:\test\osprey-runs\chs-seer\raw-diann`, `-OutRoot
D:\test\osprey-runs\chs-seer\runs`, all logical processors. `-WhatIf` runs the guards and writes `command-search.txt`
only. Tested on MACS2 as far as the guards: the PROPFIND lists 446 `.raw`, and both FASTAs on U: match. If curl reports
000 from Git Bash, `HOME` points away from the netrc; run from pwsh, or set `HOME=%USERPROFILE%`.

```
pwsh -File Start-ChsDiann.ps1 -Diann <dir>\diann.exe -SplitSizedSpecLib <...>.predicted.speclib `
    -SinglePeptideSpecLib <...>.predicted.speclib -WhatIf
```

### 2026-12-04 - UW8: all 446 CHS raws local and size-verified; copy to the share under way

* The machine rebooted at 23:30 on 12/03 with 342 of 446 files complete; the fetcher was re-run at 07:27 and
  resumed. Finished about 12:20: "all 446 file(s) present and size-verified", 1,774.4 GB in
  `D:\test\osprey-runs\chs-seer\raw-diann` (`chs-download-2.log`). D: has 885 GB free.
* Copy to the share for other machines (Brendan, 12/04), started 08:15:
  `M:\home\brendanx\data\MacCoss\Osprey\chs-seer\raw-diann\` (MACS2: `U:\data\MacCoss\Osprey\chs-seer\raw-diann\`),
  132 of 446 there at 12:21 (`chs-copy-to-share.log`); files arrive in name order and each is complete once it
  shows its final size. It is a folder of its own because `chs-seer\raw` holds the 446 `.spectra.bin` caches and
  these raws carry download-time timestamps.
* Still needed for the CHS DIA-NN arms (asked of the MACS2 session): the peptide FASTA per arm with checksums,
  which arms, whether the TDP-43 flags and m/z ranges apply, how the 446 files are split between machines, and the
  output folder names.

### 2026-12-04 - CHS 446 DIA-NN split across two machines: UW8 split-sized, DEV6 single-peptide

**Change to the UW8 instructions above**: UW8 runs `split-sized` only (`-Arms split-sized`); SKYLINE-DEV6 runs
`single-peptide` at the same time, so both arms land in about two days instead of four. U: is mapped the same way on
MACS2, UW8 and DEV6, so every path below is the same on all three machines.

On U: (MACS2, 2026-12-04):
* `U:\data\MacCoss\Osprey\chs-seer\chs-raw-manifest.tsv`: the Panorama folder's 446 `.raw` (name, bytes), from a
  PROPFIND; 1,905.3 GB (1,774 GiB). The launcher reads it with `-ManifestTsv`, so no Panorama credentials are needed.
* `U:\data\MacCoss\Osprey\chs-seer\scripts\Start-ChsDiann.ps1` (SHA-256 `1CA515A4D49215F5D3153AC1A8D361FCA5F32EC2D32EB5B1DE071F6355E06167`,
  replaces the earlier copy): adds `-ManifestTsv`, `-Machine` (output folder suffix) and predicts an arm's library
  when no speclib is passed. Tested on MACS2 through the guards (parse clean; against UW8's partial upload it stops
  with "168 of 446 server .raw files complete"); the predict and search steps are the commands UW8 has run before.
* `U:\data\MacCoss\Osprey\DIA-NN\2.7.0\`: MACS2's DIA-NN 2.7.0 Academia folder (`diann.exe`, the Thermo
  `RawWrapper`, and the `.msi`), the version every DIA-NN arm so far used.

#### Instructions for SKYLINE-DEV6 (single-peptide arm)

Assumes a basic configuration: pwiz at `C:\proj\pwiz`, pwiz-ai at `C:\proj\ai`, U: mapped. Nothing here builds or
commits pwiz code. Report each numbered step's outcome in this TODO (pull with `--rebase` first, push the TODO only).

1. **Disk**: pick the local drive with the most free space. It needs about 2.2 TB: 1.9 TB of `.raw` plus DIA-NN's
   temporary files. If no drive has that, stop and report the free space on each drive before copying anything.
   Below, `<data>` is that drive's test folder, for example `D:\test\osprey-runs\chs-seer`.
2. **DIA-NN**: copy `U:\data\MacCoss\Osprey\DIA-NN\2.7.0\` to a local folder (for example `C:\DIA-NN\2.7.0`) and check
   `diann.exe` starts: its first line must read `DIA-NN 2.7.0 Academia` and "Compiled on Sep 15 2026". Thermo `.raw`
   reading needs the .NET 8 runtime (the `RawWrapper` dll); if a test search below says it cannot open a `.raw`,
   install the .NET 8 runtime (x64) or run the `.msi`.
3. **Copy the `.raw` from U:, not Panorama**: UW8 is uploading them to `U:\data\MacCoss\Osprey\chs-seer\raw-diann\`
   (168 of 446 at 13:18 on 12/04) and DEV6 cannot catch up downloading from Panorama. Copy what is there now and
   repeat until all 446 are complete; robocopy re-copies a file whose size changed, which covers a file still uploading:
   ```
   robocopy U:\data\MacCoss\Osprey\chs-seer\raw-diann <data>\raw-diann *.raw /R:3 /W:30 /NP /LOG+:<data>\copy.log
   ```
   This is a multi-hour copy: launch it detached, as `ai/docs/long-running-jobs-guide.md` describes.
4. **Dry run** (checks the copy against the manifest, verifies the FASTA on U:, writes the commands):
   ```
   pwsh -File U:\data\MacCoss\Osprey\chs-seer\scripts\Start-ChsDiann.ps1 -Diann C:\DIA-NN\2.7.0\diann.exe `
       -Arms single-peptide -Machine dev6 -RawDir <data>\raw-diann -OutRoot <data>\runs `
       -ManifestTsv U:\data\MacCoss\Osprey\chs-seer\chs-raw-manifest.tsv -WhatIf
   ```
   It stops with "N of 446 server .raw files complete" until the copy is done. Once it passes, read
   `<data>\runs\diann-single-peptide-446-dev6\command-predict.txt` and `command-search.txt`.
5. **Run**: the same command without `-WhatIf`, launched detached (about 6 minutes of prediction, then the search;
   roughly two days at UW8's pace, longer with fewer cores). The launcher log is `<data>\runs\chs-diann-launcher.log`.
   Note the machine's logical processors and RAM in the TODO when it starts.
6. **Publish**: copy `report.parquet`, `command-predict.txt`, `command-search.txt`, `predict.log`, `search.log` and
   `report.log.txt` (if written) to `U:\data\MacCoss\Osprey\chs-seer\diann-single-peptide-446-dev6\`, with a
   `SHA256SUMS.tsv` (file, bytes, SHA-256) for them; check the copies against it, then report here. MACS2 audits the
   report (shared-half FDP at q 1%) for the run-count slides.

If DEV6 cannot hold the `.raw` locally, do not point `-RawDir` at U: without asking: DIA-NN reads each file at least
twice, about 4 TB over the network.

### 2026-12-04 - DEV6: CHS single-peptide DIA-NN arm, steps 1-4 (copy running, dry run waits on it)

SKYLINE-DEV6: i9-14900, 24 cores / 32 logical processors, 64 GB RAM.

1. **Disk**: D: (12 TB HDD, ST12000NM002J), 10,413 GB free; C: is a 2 TB SSD with 1,544 GB free, too small.
   `<data>` = `D:\test\osprey-runs\chs-seer`. The `.raw` and DIA-NN's `--temp` are therefore on one spindle.
2. **DIA-NN**: `C:\DIA-NN\2.7.0` copied from U: (146 files, 735.6 MB); `diann.exe` SHA-256 equals the share's
   (`2BD8AC19...1FD51E`), Authenticode valid, and it prints `DIA-NN 2.7.0 Academia`, "Compiled on Sep 15 2026 21:29:05".
   .NET 8.0.31 runtime (x64) is installed, so the `RawWrapper` should load; unproven until the first `.raw` opens.
3. **Copy**: started 13:23:57, detached (`Start-Process`, no redirects), pid 33444:
   `ai/.tmp/sessions/20261204-chs-dev6/copy-chs-raws.ps1` runs the robocopy above in a loop, 10 min apart, until all
   446 manifest files are local at the server's size and a pass copies nothing. Robocopy log
   `D:\test\osprey-runs\chs-seer\copy.log`; one line per pass in `...\chs-seer\copy-status.log`, ending `DONE:`.
   About 110 MB/s (one 4 GB file per ~38 s), so the 171 files on U: at 13:22 take about 1.7 h; after that it follows
   UW8's upload.
4. **Dry run**: launcher SHA-256 matches (`1CA515A4...E06167`). At 13:24:50 it stopped as designed: "ABORT 2 of 446
   server .raw files complete". To repeat once `copy-status.log` reads `DONE:`; step 5 follows.

### 2026-12-04 - UW8: CHS split-sized DIA-NN arm started 16:21; the launcher needs a `--cfg` file list (DEV6 too)

* **Launcher change needed on every machine**: `Start-ChsDiann.ps1` (`1CA515A4...E06167`) passes the dry run and
  then stops silently at the search step. With 446 `--f <path>` arguments the command line is 33,239 characters,
  over Windows' 32,767-character limit, so `& $Diann @a` throws before DIA-NN starts: the launcher log ends at
  `START diann split-sized files=446` with no `exit=` line, no `diann.exe` process, and no `search.log`. The dry run
  cannot show this because it only writes `command-search.txt`. DEV6's paths are the same length
  (`D:\test\osprey-runs\chs-seer\raw-diann`), so it will stop the same way.
* **Fix**: `U:\data\MacCoss\Osprey\chs-seer\scripts\Start-ChsDiann-cfg.ps1`
  (SHA-256 `B4A35447A952FC2D3230BA33C6C35F49BEE7E4413A2DFB8FC780CB1541DE721B`), the same launcher with one change:
  the file list is written to `<arm dir>\raw-files.cfg` (one `--f <path>` per line, name order) and passed as
  `--cfg <file>`; every other argument is unchanged and stays on the command line. The original launcher on U: is
  untouched. DEV6 step 4/5: use `Start-ChsDiann-cfg.ps1` with the same arguments.
* **UW8 run**: started 16:21:29, detached, 32 threads, 883 GB free on D:.
  `-Arms split-sized -Machine uw8 -ManifestTsv ...\chs-raw-manifest.tsv`, speclib reused from
  `D:\test\osprey-runs\sea-ad\runs-uw8\diann-split-sized-82-raw-uw8\library.predicted.speclib` (748,520,538 bytes).
  Guards: 446 of 446 raws match the manifest by size; FASTA `22E39AE9...C7F54C` verified. Output
  `D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8` (`command-search.txt`, `raw-files.cfg`).
* **Monitoring note**: the launcher captures DIA-NN's output with `| Set-Content search.log`, which writes nothing
  until DIA-NN exits, so `search.log` stays at 0 bytes for the whole run. Progress is read from the per-file
  `.quant` files in the output folder instead.
* The copy of the raws to U: is still running beside the search: 276 of 446 at 16:18, about 38 MB/s
  (`chs-copy-to-share.log`).
* **Confirmed reading the list**: the first file's .quant (EXP25033_2025us0059aX1_A, 48.3 MB) was written at 16:41, 20 minutes
  after the start (library load included); diann.exe at 7.8 GB.

### 2026-12-04 - DEV6: use `Start-ChsDiann-perf.ps1` (perfviz-compatible DIA-NN log); UW8 pace while the copy runs

**For SKYLINE-DEV6, replaces the launcher named in steps 4 and 5** (Brendan, 12/04: the DEV6 DIA-NN log should be
readable by `ai/scripts/perfviz.py` / `perfviz.html`, to compare DIA-NN with Osprey on memory, disk and log gaps):

* `U:\data\MacCoss\Osprey\chs-seer\scripts\Start-ChsDiann-perf.ps1`
  (SHA-256 `7929B15A563C1282D6E1074DA65AF1EABD20F095992B0CB98A9940CA8249777D`). Same arguments as before:
  `-Diann C:\DIA-NN\2.7.0\diann.exe -Arms single-peptide -Machine dev6 -RawDir <data>\raw-diann -OutRoot <data>\runs
  -ManifestTsv U:\data\MacCoss\Osprey\chs-seer\chs-raw-manifest.tsv`, first with `-WhatIf`, then without.
  It is `Start-ChsDiann-cfg.ps1` (file list in `raw-files.cfg`, passed with `--cfg`; DIA-NN's arguments unchanged)
  with one more change: the search step writes two logs line by line as DIA-NN prints.
  * `search.log`: DIA-NN's text, unchanged. It now grows during the run (the earlier launchers wrote it only at exit).
  * `search.perf.log`: the same lines as `[yyyy/MM/dd HH:mm:ss]<TAB>MB<TAB>MB<TAB>message`. Both memory columns are
    `diann.exe` private bytes (DIA-NN is C++; there is no managed heap). Every 60 s a sampler adds
    `[DISK] used: +N GB since start, M GB free on D:` and, when the count changes, `[FILES] n .quant written`.
    `[TASK] Load / FirstPass / SecondPass / CrossRun:starting` lines mark DIA-NN's phases for the per-phase table.
  * Read it at any time during the run: `python C:\proj\ai\scripts\perfviz.py <dir>\search.perf.log --html run.html`.
* Two differences from an Osprey `--diskstamp` log to keep in mind when comparing:
  * `[DISK] used` is the growth of the run folder (DIA-NN's `--temp`: `.quant` files, first-pass library, reports),
    not the drive's change in used space, so other writers on the drive do not show.
  * The 60 s `[DISK]` lines are log lines, so perfviz's "largest gap" cannot exceed about 60 s. For DIA-NN's own
    silences, filter those lines out first (`Select-String -NotMatch '\[DISK\]|\[FILES\]'`) or read `search.log`.
* Tested on UW8: the stamping function against a stand-in executable (lines, sampler, exit code; perfviz parses the
  result and reports phases and disk), and the full launcher through `-WhatIf`. Not yet run through a real search.
* Publish `search.perf.log` with the other files in step 6.

**UW8 run (started before this launcher existed)**: a sidecar, `...\scripts\Watch-DiannPerf.ps1`
(`2243801F...6AF9D0`), has sampled the running `diann.exe` from outside since 18:12 into
`D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8\search.sidecar.perf.log`: memory and `[DISK]` /
`[FILES]` lines only, no DIA-NN text (that arrives in `search.log` when the process exits).

**UW8 pace so far**: 6 `.quant` files by 18:04 (16:41, 16:58, 17:13, 17:27, 17:41, 18:04), about 16 minutes per file,
against roughly 5 minutes per file for SEA-AD on this machine. Measured at 18:20: `diann.exe` using 0.1 cores, the D:
drive (one 7.3 TB HDD holding the raws and the run folder) at an average queue length of 55, 12,800 pages/s of
paging I/O, 110 GB of RAM free. The raw reader maps the file and the copy of the raws to U: is reading the same
disk at 38-40 MB/s, so the search is waiting on the disk. The copy is left running because DEV6 needs the files
(about 320 of 446 on U: at 18:12); the pace will be measured again once it ends.

### 2026-12-04 - UW8: upload done 20:47; DIA-NN I/O profile on SSD and HDD; split-sized arm restarted 21:16

* **Upload**: all 446 raws (1,774.4 GB) on `U:\data\MacCoss\Osprey\chs-seer\raw-diann` at 20:47
  (`chs-copy-to-share.log`). M: is no longer needed by any UW8 job.
* **Search stopped and restarted** (Brendan, 12/04): the 16:21 search shared the D: hard drive with the upload and
  ran at about 16 minutes per file, so it was stopped at 18:16 (6 files done; folder kept as
  `...\runs\diann-split-sized-446-uw8-stopped-1816`). Restarted from scratch at 21:16:24 with
  `Start-ChsDiann-perf.ps1`; output `D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8`, stamped log
  `search.perf.log` there. This is the first real search through that launcher: the stamped lines, `[DISK]`,
  `[FILES]` and `[TASK]` markers all appear.
* **I/O profile test** (`Run-DiannIoTest.ps1`, `summarize_io.py` in `ai/.tmp/sessions/20261129-tdp43-uw8/`): the
  split-sized flags on the first 5 CHS raws (3.2-4.0 GB each), 32 threads, once with raws and output on the NVMe
  SSD (19:37, while the upload ran on D:) and once on the D: hard drive with nothing else reading it (20:47).
  Each run has `search.perf.log` and `io.tsv` (5 s samples: `diann.exe` CPU and `ReadFile` counters, hard
  page-ins, per-disk read bytes and queue). SSD: `C:\proj\ai\.tmp\ssd-test\ssd-5`; HDD:
  `D:\test\osprey-runs\chs-seer\io-test\hdd-5`.

  | Per file | SSD | HDD |
  |---|---|---|
  | Loading run, first pass | 8-9 s | 57-115 s (mean 94 s) |
  | Pre-processing | 79-174 s | 78-171 s |
  | Main search | 71-102 s | 70-101 s |
  | Second pass, whole file | about 30 s | load from the file cache in this test |
  | Whole run, 5 files | 21.4 min | 28.4 min |

  * DIA-NN reads the raw through a memory-mapped file: zero bytes through `ReadFile` during "Loading run", hard
    page-ins of 90,000-99,000/s on the SSD and 8,500-15,000/s on the HDD. It reads the whole file once, up front
    (2.5-3.4 GB from the SSD per 8 s load; 3.2-3.9 GB from the HDD per load), and nothing from the raw's disk during
    pre-processing or the main search. CPU is 27-28 of 32 cores in those steps and 0.4-0.6 cores during an HDD load.
  * Private bytes: peak 9.9 GB, mostly 7-9 GB. `.quant` files: about 0.2 GB for 5 runs.
  * **The HDD load rate here is the files' fragmentation, not DIA-NN's read method.** A plain sequential `ReadFile`
    of a cold raw from D: (`EXP25033_2025us0061aX36_A.raw`, 3.90 GB, 4 MB buffer, at 21:20 with the main search
    running) took 105 s, 38 MB/s, the same rate as DIA-NN's load, and `fsutil file queryextents` lists about
    31,000 extents for that file (about 125 KB each). The raws were downloaded four at a time, which interleaved
    them on the disk. So this test does not show how DIA-NN loads an unfragmented file from an HDD.
  * Correction to the 18:20 note above: the D: queue length of 55 and the 12,800 pages/s measured then were the
    upload's own load on the drive (the same figures appear on D: throughout the SSD run, which read no raws from
    D:), not evidence about DIA-NN.
* **Estimate for the 446-file arm on UW8** at the HDD test's pace: first pass about 4.8 min per file (36 h), second
  pass about 2 min per file if each load is again about 94 s (15 h).
* DEV6 note: its raws were copied from U: in one stream onto a mostly empty disk, so they should be far less
  fragmented; `fsutil file queryextents <a raw>` shows the count.

### 2026-12-04 - DEV6: CHS single-peptide DIA-NN arm running (steps 3-5); command-line length warning for UW8

3. **Copy done** 21:12:12: all 446 `.raw` local at the manifest's size (1,774 GiB) after 18 robocopy passes, the last
   copying nothing (`D:\test\osprey-runs\chs-seer\copy-status.log`). It kept pace with UW8's upload from about 15:00.
4. **Dry run passed** 21:12:47: 446 of 446, FASTA `3ABBA403...004BEC` verified, both command files written with the
   flags specified above.
   **For UW8**: with `-RawDir D:\test\osprey-runs\chs-seer\raw-diann` the search command is 33,225 characters, over
   Windows' 32,767-character command-line limit, so `& $Diann @a` would fail after the prediction. DEV6 passes
   `-RawDir D:\chs-raw`, a junction to the same folder (20,737 characters); the launcher on U: is unchanged. UW8's
   command is the same length within a few characters unless it has already started.
5. **Running**: launched detached 21:13:08 (launcher pid 22576), 32 logical processors, 64 GB RAM, 8,637 GB free on D:.
   Prediction 21:13:09-21:22:25 (9 min 16 s, `library.predicted.speclib` 1,087,747,207 bytes); search started
   21:22:25 (diann pid 24644). The Thermo reader works: the first `.quant` was written at 21:30:16. `search.log`
   stays at 0 bytes until DIA-NN exits (the launcher's `Set-Content` holds it), so progress is the count of `.quant`
   files in `D:\test\osprey-runs\chs-seer\runs\diann-single-peptide-446-dev6`; launcher log
   `...\runs\chs-diann-launcher.log`.

### 2026-12-04 - DEV6: restarted with `Start-ChsDiann-perf.ps1` at 21:44 (correction to the entry above)

* The 21:13 launch above used the original `Start-ChsDiann.ps1` through a short junction: DEV6 had not pulled pwiz-ai
  since 13:26, so it missed the `-cfg` and `-perf` launcher entries (16:42, 18:13). Stopped at 21:44 after 2 files;
  folder kept as `D:\test\osprey-runs\chs-seer\runs\diann-single-peptide-446-dev6-stopped-2145` (it holds the
  predicted speclib, `command-predict.txt` and `predict.log`). The `D:\chs-raw` junction is removed.
* **Restarted 21:44:25** with `Start-ChsDiann-perf.ps1` (`7929B15A...49777D`, verified), launcher pid 3192, diann pid
  18244, `-RawDir D:\test\osprey-runs\chs-seer\raw-diann`, `-SinglePeptideSpecLib` = the speclib predicted at 21:22
  in the stopped folder (same FASTA and flags, so not predicted again). 32 logical processors, 64 GB RAM, 8,637 GB
  free on D:. Output `...\runs\diann-single-peptide-446-dev6`: `raw-files.cfg` (446 lines), `search.log` and
  `search.perf.log` both growing; `[TASK]`, `[DISK]` and DIA-NN's lines appear, private bytes 7.2 GB in file 1.
* Publish (step 6) takes `command-predict.txt` and `predict.log` from the stopped folder, the rest from the run folder.

### 2026-12-04 - DEV6: the CHS raws here are not fragmented (1 extent each); cold HDD read 243 MB/s

* `fsutil file queryextents` on all 446 raws in `D:\test\osprey-runs\chs-seer\raw-diann`: **1 extent each**
  (`ai/.tmp/sessions/20261204-chs-dev6/raw-extents.csv`), against about 31,000 for a raw on UW8. They were written
  one at a time by a single robocopy stream (which allocates the full size before writing) to a drive 93% empty.
* Cold sequential `ReadFile` of `EXP25033_2025us0064bX84_A.raw` (4.11 GB, 4 MB buffer, at 21:51 with the search
  running): 17.3 s, 243 MB/s, against 105 s / 38 MB/s for UW8's fragmented file. So a first-pass load from this HDD
  should cost about 15-20 s per file, not UW8's 57-115 s.
* File 1 of the search (loaded from the file cache in 13 s): pre-processing 164 s, main search 131 s, then
  identification filtering and network training; still on file 1 at 21:51, 6.5 min after its load. D: queue length 0,
  `diann.exe` at about 16 of 32 logical processors (one 10 s sample), 41 GB RAM free. The per-file time here is CPU,
  not disk; pace over more files to follow from `search.perf.log`.

### 2026-12-04 - CHS 446 w 0.03: shared-half FDP 1.04%; CHS boost arms reordered to share one scoring pass

* **CHS 446, split-sized, bonus w 0.03** (MACS2, exe `_bin\n1128d-bonus`, finished 21:43, exit 0): **74,633 kept,
  shared-half FDP 1.04%**, own 0.65%, both 0.84% at q 1% (`audit-chs-split-sized-bonus-w03-n1128d-auto-fdp.log`).
  First w 0.03 cell above the 1% criterion. Run-count row for w 0.03: 0.92% (82 SEA-AD), 0.99% (163 TDP-43),
  1.04% (446 CHS). The dataset changes with each column, so the CHS boost-off and single-peptide controls on the
  same 446 runs are needed before reading this as a run-count effect.
* Wall: PerFileScoring 64,308 s (17.9 h, 21-27 files/h), FirstPassFDR 1,864 s, PerFileRescoring 4,530 s,
  SecondPassFDR 975 s. Peak private 189 GB in the first 30 min, then 60-135 GB with no upward trend; managed floor
  +4.2 GB over the run (perfviz, `chs-w03-perfviz-1446.png`).
* **The protein boost does not key PerFileScoring** (`TaskValidityKeyTest.AssertTreeClassifierKeysTheModelTasks`:
  only FirstPassFDR, PerFileRescoring and SecondPassFDR change key; the bonus weight term sits in
  `GbdtValidityKeySuffix`). So arms on one library share per-file scoring: a linked arm costs the ~2.1 h of FDR and
  rescoring, not ~20 h. New chain `Start-Chs446Boost.ps1` (session folder, log `chain-chs-fill.log`):
  1. CHS split-sized **boost off**, full run, scores KEPT (started 22:29, expected about 18:30 on 12/05);
  2. CHS split-sized **w 0.02** and 3. **protein-best**, each `-LinkFrom` step 1 (Run-Chs default boundary
     FirstPassFDR; `-WhatIf` confirmed it links the 446 scores.parquet + 1st-pass model files);
  4. CHS single-peptide (protein-blind control), `-Resume`; 5. the remaining SEA-AD and TDP-43 cells.
  The boost-off scores stay on D: after step 3, so further weights at 446 cost ~2-3 h each.
* The CHS single-peptide run started at 21:43 was killed at 22:22 by an error in the first version of the new chain
  (its handover check matched a word in its own log line). 18 files had been scored; `-Resume` keeps them.
* E: on MACS2 is an NTFS-compressed volume (C: and D: are not). SEA-AD `.raw` there compress 1.1:1, CHS
  `.spectra.bin` 1.2:1, and a 6.1 GB SEA-AD `.raw` has 163,839 extents (64 KB compression units). Compression is an
  untested alternative cause of E:'s slow writes: all-zero units are stored as holes, which would also explain why
  zero-filled writes ran 33x faster than real data. Test pending a quiet window (unbuffered copy of a real
  `.spectra.bin` to a compressed vs a `compact /u` folder on E:, and to D:). Night log
  `ai/.tmp/night-session-budget-20261204.md`.

### 2026-12-04 - DEV6 night session: DIA-NN was confined to the E-cores; per-file time 400 s -> about 270 s

Timeline in `ai/.tmp/night-session-budget-20261204.md`. Per-file numbers from `search.perf.log` with
`ai/.tmp/sessions/20261204-chs-dev6/pace.ps1` ("File #N" to "File #N+1"; load = "Loading run" to "Pre-processing").

* **Baseline, files 1-4 (21:45-22:12): 381-430 s per file**, the disk idle (queue 0). `diann.exe` held a steady
  15.7 of 32 logical processors: per-processor load was 0-4% on processors 0-15 (the 8 P-cores' 16 threads) and
  67-83% on 16-31 (the 16 E-cores). Priority Normal, affinity all 32, power plan Ultimate Performance.
* **Cause**: the launcher is started with `Start-Process pwsh -WindowStyle Hidden`, as the long-running-jobs guide
  says. On this machine (i9-14900, Windows 11 build 26300) a process with no visible window and default QoS
  (`ProcessPowerThrottling` ControlMask 0) is scheduled on the E-cores only.
* **Fix on the running process, 22:11:45** (no restart): `SetProcessInformation(ProcessPowerThrottling,
  ControlMask = EXECUTION_SPEED, StateMask = 0)` on diann.exe (18244) and the launcher (3192), i.e. explicit
  HighQoS. `diann.exe` then reached 31.7 processors in the network training step, P and E threads all at 100%.
  Files 6-7: 320 and 294 s; main search 131 s -> 86 s.
* **UW8 and MACS2 should check the same thing** on any hidden-window launch on a hybrid CPU: per-processor load
  from `\Processor Information(*)\% Processor Time`. UW8's i9-14900K reported 27-28 of 32 in its I/O test, so it
  may not be affected; it costs one counter read to know. A launcher fix (set HighQoS on the child, or on the
  launcher itself before starting DIA-NN) is not written yet.
* **Raw load from the HDD**: a cold DIA-NN load takes 39-45 s for a 4 GB single-extent file (about 100 MB/s through
  the memory map, CPU idle), against 17 s for a sequential `ReadFile` and 6-13 s when the file is already in memory.
  A sidecar, `ai/.tmp/sessions/20261204-chs-dev6/prefetch-next-raw.ps1` (pid 30388, log
  `D:\test\osprey-runs\chs-seer\runs\prefetch.log`), now reads the NEXT file once DIA-NN has finished loading the
  current one and holds it in a mapped view (about 4 GB of RAM) until DIA-NN has loaded it. Files 10-12 loaded in
  6-7 s; files 10 and 11 took 256 and 286 s in all.
  * A first version (22:24-22:36) only read the next file through the file cache at the moment DIA-NN started its
    own load: loads rose to 62-64 s (two readers on one disk) and the cached pages did not last (a 3.5 GB file read
    back in 1.7 s, then 7 s seven seconds later with the main search running). Stopped; files 8-9 carry that cost.
  * It changes when the disk is read, not what DIA-NN computes. **For timing comparisons, this run's first-pass
    load times from file 10 on are not DIA-NN's own HDD load times**; files 4-7 (39-45 s) are.
* **Projection** at 270 s per file: first pass about 33 h (to roughly 07:00 on 12/06), second pass to follow.
* perfviz: matplotlib installed on DEV6 (Brendan). Plots in `D:\test\osprey-runs\chs-seer\runs\perfviz\`
  (`dev6-single-peptide.png` / `.html`), refreshed during the night.

### 2026-12-04 - MACS2 disks: NTFS compression is the main cause of slow E: writes; D: raws fragmented like UW8's

Measured overnight with the CHS Osprey run going (CPU 60-87%), so absolute numbers are low bounds; the comparisons
were run back to back. Tools and logs in `ai/.tmp/sessions/20261121-tdp43` (`write_test.py`, `cold_read.py`,
`raw_frag.py`; `write-test-20261204.log`, `cold-read-d-20261204.log`, `frag-tdp43-d.tsv`).
* **E: is an NTFS-compressed volume** (`Win32_Volume.Compressed`; C: and D: are not). Every file written there is
  compressed, although the data barely compresses (SEA-AD `.raw` 1.1:1, CHS `.spectra.bin` 1.2:1).
* **Writes of real `.raw` data, timed through FlushFileBuffers:**

  | Target | 3 GiB (x2) | 16 GiB |
  |---|---|---|
  | E:, compressed folder (as every E: folder is) | 35 MB/s | 38 MB/s |
  | E:, folder with `compact /u` | 628 / 731 MB/s | 178 MB/s |
  | D: | 616 / 619 MB/s | 375 MB/s |

  Compression costs 4.6x at sustained size, and most of the compressed time is in the buffered write itself (CPU),
  not the flush. Zero-filled writes ran fast in September because NTFS stores an all-zero compression unit as a hole.
  Past the controller's 8 GB cache, uncompressed E: still sustains about half of D: (consumer QLC in RAID-5), so the
  drives are a second, smaller limit. Clearing the compression flag on E: (or `compact /u` on new data folders) is
  the change to propose; existing files stay compressed until rewritten.
* **Fragmentation of `.raw` on MACS2** (`fsutil file queryextents`, physically adjacent extents merged):
  * SEA-AD, 82 on E:: median 150,943 fragments per file (59,616-318,684), about 40 KB each: compression allocates
    each 64 KB unit separately. Cold read of one: 153 MB/s (E: is SSD). A second read returned 2.7 GB/s from cache:
    NTFS sends compressed files through the cache even with FILE_FLAG_NO_BUFFERING.
  * TDP-43, 164 on D: (HDD): median 13,368 fragments, max 43,273; only 18 contiguous. This is the UW8 pattern
    (parallel download streams). Cold unbuffered read: contiguous 211 / 290 MB/s, ~37,000 fragments 92 / 92 MB/s.
    Both MACS2 TDP-43 DIA-NN arms read these files.

### 2026-12-04 - UW8: raws re-copied from U: to remove fragmentation; two DIA-NN instances gain nothing over one

Night log: `ai/.tmp/night-session-budget-20261204.md`.

* **Re-copy** (Brendan, 12/04): the 21:16 search was stopped at 22:04 (11 files done; folder kept as
  `...\runs\diann-split-sized-446-uw8-stopped-fragmented`, its `search.perf.log` is DIA-NN on the fragmented
  files). The 446 local raws were deleted after the share's copies were checked against the manifest by size, and
  are being copied back with `robocopy /MT:8 /J` (`Recopy-ChsRaws.ps1`, `chs-recopy.log`). The first file back has
  1 extent (about 31,000 before). Rate: 72-81 MB/s with 4 streams, 108 MB/s with 8, which is UW8's 1 Gb link.
  Due about 02:50; the script then checks sizes, logs extent counts and starts the split-sized arm.
* **File parallelism, SSD, 5 raws** (`C:\proj\ai\.tmp\ssd-test\ssd-5-2x16-{a,b}`, 22:16-23:00): two DIA-NN
  instances at once, 16 threads each, same files and flags as the single 32-thread run (`ssd-5`).

  | | 1 x 32 threads | 2 x 16 threads, concurrent |
  |---|---|---|
  | Wall time for 5 files | 21.4 min | 44.8 min each |
  | First pass, File #1 start to cross-run | 17.3 min (3.46 min/file) | 34.7 min each (6.94 min/file) |
  | File analyses per hour, first pass | 17.3 | 17.3 (two instances together) |
  | Second pass, per file | about 30 s | about 53 s each |
  | Peak private bytes | 9.9 GB | 9.9 GB each |

  Two instances finish the same work in the same time as one and use twice the memory. A single instance already
  keeps 27-28 of 32 logical processors busy in pre-processing and main search and spends 8-9 s of each file on I/O
  from the SSD, so on this machine there is no idle CPU or I/O wait for a second instance to use. (The 2 x 16
  totals include a slower library load, 139 s against 21 s, because the speclib is on D: and the re-copy was
  writing there; the first-pass row excludes it.)

### 2026-12-05 - DEV6 at 02:46: 56 of 446 first-pass files; DIA-NN's per-file time follows the sample, not the machine

* Files 10-39 (23:00-01:03, all cores, next raw pinned): 256-347 s, mean about 290 s. Files 40-56: 295-444 s, mean
  about 350 s. Checked at 01:47 and 02:46: `diann.exe` at 28 of 32 processors on all cores, QoS setting intact,
  loads 7-9 s, nothing else using CPU.
* The difference is DIA-NN's pre-processing step ("Pre-processing" to "Main search": calibration and mass-accuracy
  optimisation), which is longer on runs with fewer identifications. Per file, from `search.perf.log`:

  | Files | IDs at 1% (run) | Pre-processing | Main search | Network training | Whole file |
  |---|---|---|---|---|---|
  | 30, 34, 38 | 27,286-35,629 | 126-147 s | 64-70 s | 35-52 s | 266-269 s |
  | 40, 41, 43 | 5,257-14,488 | 306-332 s | 76-91 s | 7-22 s | 404-444 s |
  | 46-56 | 11,271-19,875 | 196-287 s | 50-70 s | 14-28 s | 295-386 s |

  MS2 scan counts are the same throughout (188,425-189,840), so it is not file size. The low-ID runs begin at file
  40 in name order (0059aX81; files 36-44 are 0059aX5, 0059aX6, 0059aX7, 0059aX8, 0059aX81, 0059aX82, 0059aX9, 0059aX96, 0059bX41).
* So a per-file pace measured on the first files of a plate does not project the cohort. At 350 s per file the
  first pass would end about 16:30 on 12/06; the mix over all six plates is not known yet.

### 2026-12-05 - UW8: CHS split-sized DIA-NN arm running since 02:53 on contiguous raws; HDD load time measured

* **Re-copy finished 02:53** (robocopy: 446 files, 124.6 MB/s over the 8-stream part). All 446 local raws match the
  share by size and timestamp. Extent counts (`chs-recopy-extents.tsv` in the session folder): 437 files with 1-2
  extents; 8 consecutive files (`...0061bX48` to `...0061bX55`) had 4,000-6,200 and were re-copied at 02:56
  (now 1-2 extents, size and timestamp match).
* **Search**: started 02:53:40 with `Start-ChsDiann-perf.ps1`, 32 threads, into
  `D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8` (`search.log`, `search.perf.log`, `raw-files.cfg`).
* **Load time from a contiguous file on the HDD**: files 2-4 loaded in 49, 51 and 47 s (3.9-4.0 GB each, about
  80 MB/s) with nothing else on the disk. A plain sequential `ReadFile` of a cold contiguous raw
  (`...0062bX42`, 4.08 GB), timed while DIA-NN was in pre-processing and not reading, took 29.4 s (142 MB/s).
  The SSD load, which is mostly decoding, was 8-9 s. So DIA-NN's memory-mapped load takes about 1.7 times a
  plain sequential read of the same file on this drive, roughly 20 s more per file; against the fragmented
  copies (mean 94 s) the re-copy halved it. (File 1's load, 4 min 48 s, overlapped the extent survey and the
  8-file re-copy; file 5's, 84 s, overlapped a first read test. Neither is a clean number.)
* **Pace**: files 2-5 started 3 min 45 s to 4 min 8 s apart, so the first pass should take about 29 h; with a second
  pass of about 1.2 min per file (9 h) the arm should finish Sunday 12/06, late afternoon.

### 2026-12-05 - DEV6 at 05:34: 84 of 446 first-pass files after 7 h 49 min; perfviz plot

* Pace: last 10 files 364 s each (the plate's `b` runs); files 10-39 were about 290 s. At 364 s the first pass ends
  about 18:00 on 12/06. `diann.exe`, the launcher (3192) and the prefetch sidecar (30388) all running; loads 7-9 s.
* perfviz (`D:\test\osprey-runs\chs-seer\runs\perfviz\dev6-single-peptide.png`, `.html`, `-summary.txt`; copies
  of the PNG and HTML in `ai/.tmp/sessions/20261204-chs-dev6/`):
  * Private bytes: peak 14.3 GB, mostly 9-12 GB, floor 7.1 -> 8.1 GB over the 84 files; sustained 10.6 GB.
    The 13-14 GB peaks appear only from file 40 on (the low-ID runs).
  * Run folder: +2.6 GB (the `.quant` files), about 50 MB per run for the first 39 and about 20 MB after.
  * Log gaps with the 60 s sampler lines included: max 61 s. DIA-NN's own lines only
    (`perfviz\dev6-search-nodisk.perf.log`): max 183 s, p95 92 s, 345 gaps of 30 s or more - the silent steps are
    mass-accuracy optimisation, the main search and network training, every file.
* Night-session timeline: `ai/.tmp/night-session-budget-20261204.md` (22:08-05:35, 7 h 27 min).

### 2026-12-05 - UW8 at 06:15: 46 of 446 first-pass files; not confined to E-cores; pace beside DEV6

* **E-core check** (DEV6's note above): UW8 (i9-14900K) is not affected. A 10 s sample of
  `\Processor Information(*)\% Processor Time` at 06:15, during calibration of file 46: processors 0-15 at 87-95%,
  16-31 at 87-89%. Same hidden-window launch (`Start-Process pwsh -WindowStyle Hidden`), nothing changed on the
  process.
* **Pace** ("File #N" to "File #N+1", `search.perf.log`): files 2-11 mean 246 s, the last 10 (36-45) mean 302 s,
  range 224-478 s. The slower stretch begins at the same files as on DEV6 (the low-identification runs from
  0059aX81 on). DEV6's single-peptide arm ran 290 s then 364 s over the same file ranges with 7-9 s loads
  (prefetch sidecar); UW8's split-sized arm has no prefetch and loads in about 48 s, so excluding the load UW8
  is about 85-100 s per file faster. The two arms search different libraries (split-sized FASTA 127 MB,
  single-peptide 155 MB) on different CPUs (14900K, 14900), so this is not a like-for-like machine comparison.
* **Memory-mapped load, both HDDs**: UW8 47-51 s against 29 s for a sequential `ReadFile` (142 MB/s drive); DEV6
  39-45 s against 17 s (243 MB/s drive). DIA-NN's load runs at about 80-100 MB/s on both, whatever the drive's
  sequential rate. UW8 is left without a prefetch sidecar, so the pair gives DIA-NN's own HDD load (UW8) beside
  the prefetched one (DEV6).
* perfviz at 06:00 (`...\runs\diann-split-sized-446-uw8\perfviz.png`, `.html`): private bytes mostly 7-9 GB, peak
  12.4 GB, floor 5.8 -> 6.6 GB over 43 files; run folder +1.6 GB.

### 2026-12-05 - For UW8: start the raw prefetch sidecar (Brendan). For MACS2: the same idea inside Osprey

**Instructions for UW8** (Brendan, 12/05 morning: use DEV6's prefetch to speed the split-sized arm; this replaces
the 06:15 choice to leave UW8 without it). No restart of the search; nothing DIA-NN computes changes.

1. Pull pwiz-ai. The sidecar is now a committed script: `ai/scripts/Osprey/Benchmark/Start-DiannRawPrefetch.ps1`
   (the one DEV6 has run since 22:40 on 12/04, with `-Dir` made a parameter). Its header says what it does, what
   was tried and failed, and the caveat on timings.
2. Start it detached against the running search (`<pid>` = the `diann.exe` process id):
   ```
   Start-Process pwsh -WindowStyle Hidden -ArgumentList '-NoProfile','-File','C:\proj\ai\scripts\Osprey\Benchmark\Start-DiannRawPrefetch.ps1','-DiannPid','<pid>','-Dir','D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8'
   ```
   It needs `search.perf.log` and `raw-files.cfg` in `-Dir` (the `-perf` launcher writes both), holds one raw in
   RAM (about 4 GB), and exits when DIA-NN does. Log: `D:\test\osprey-runs\chs-seer\runs\prefetch.log`, one line
   per file ("pinned <raw> N GB in S s"); a `STOP:` line means it failed and DIA-NN simply loads as before.
3. Check after two files: "Loading run" to "Pre-processing" in `search.perf.log` should drop from about 48 s to
   under 10 s. On DEV6 the pin takes 60-70 s per file and finishes well inside the file's 4-6 minutes; if a file
   on UW8 ever finishes before the pin does, that load will share the disk with it and be slow - report it.
4. Record the file number at which it started. From that file on, UW8's load times are not DIA-NN's own HDD
   load; files 2-45 (47-51 s) remain that measurement. Expected saving: about 40 s per load, for the remaining
   first-pass files and all 446 second-pass loads, roughly 9 h.
5. It also covers the second pass: after the last file it wraps to the first.

**For MACS2 to consider: the same thing inside Osprey** (not built or measured on Osprey; ideas from the DIA-NN
sidecar and a grep of `pwiz_tools/Osprey` on `Skyline/work/20261019_skyline_blib_io`):

* What worked for DIA-NN: the next file's bytes are read sequentially at the drive's full rate WHILE the current
  file computes, and kept resident until wanted. The load then costs seconds. It pays only where the disk is slow
  and the read is not already overlapped with compute: hard drives and network shares, not NVMe. UW8 already
  reported that case for Osprey: stage 6 on its SATA drive was bound by reading the 4.1 GB `.spectra.bin` and
  3.6 GB `.scores.parquet` per run, not by scoring (2026-11-08 to 11-10 entry).
* **One-file read-ahead in process.** Osprey knows its own file order, so a background thread can read (or fully
  load) file N+1's `.spectra.bin` and `.scores.parquet` while file N scores, with no sidecar and no log-following.
  Two rules from the DIA-NN attempts: start it only after file N's own load has finished (two readers on one
  spindle made both slower, 45 s -> 62-64 s), and hold the data (a loaded object or a mapped view), because a
  plain cached read was evicted within seconds under the search's memory churn. Cost: one extra file in memory.
* **`FileOptions.SequentialScan` on the big readers.** `SpectraCache.cs` (269, 338), `SpectraWindowIndex.cs`
  (181-339), `BlockReadStream.cs` (74, 125) and the sidecar readers open `new FileStream(path, FileMode.Open,
  FileAccess.Read[, FileShare.Read])` with no options. A one-argument change per reader; whether it moves
  anything on an HDD is unmeasured.
* **Preallocate what Osprey writes.** UW8's raws were slow because four files grew at once and interleaved
  (about 31,000 extents each, 38 MB/s); the same raws written one at a time with the size set first are 1 extent
  (243 MB/s on DEV6). Osprey's writers (`SpectraCache.cs:192`, `ParquetScoreCache.cs:854` and `:1882`) create the
  file and append, and no writer calls `SetLength`, so caches and parquets written under `--parallel-files` on a
  hard drive may interleave the same way. First measurement, before any code: `fsutil file queryextents` on a
  `.spectra.bin` and a `.scores.parquet` from a parallel run on an HDD (MACS2's D: findings of 12/04 may already
  have it).
* **Hidden-window launches on hybrid CPUs**: DEV6 ran DIA-NN on its E-cores only until the QoS was set
  (`ai/scripts/Set-HighQos.ps1`, long-running-jobs-guide.md). UW8 is not affected. An Osprey timing taken on DEV6
  from a hidden launch needs the same check. MACS2's CPU type is not known to DEV6; the per-processor counter read
  in the guide settles it.

**DEV6 at 06:24**: 94 of 446 first-pass files, last 10 mean 325 s. perfviz now takes `--gap-ignore <regex>`
(and `perfviz.html` an "Ignore for gaps" field) so a sampler's own lines do not hide the program's silences:
with `"\[DISK\]|\[FILES\]"` this run reads max gap 183 s, p95 92 s, 374 gaps of 30 s or more, against 61 s / 58 s /
457 with every line counted. Plot: `D:\test\osprey-runs\chs-seer\runs\perfviz\dev6-single-peptide-diann-gaps.png`.

### 2026-12-05 - MACS2: how fragmented Osprey's own output files are on D: (for DEV6's preallocation idea)

Measured with `fsutil file queryextents`, merging physically adjacent extents (`osp_frag.py` in
`ai/.tmp/sessions/20261121-tdp43`, a copy of `raw_frag.py` with the extension from `FRAG_EXT`). D: is MACS2's
RAID-5 of 10K SAS HDDs and is not NTFS-compressed. The E: caches (CHS, SEA-AD) cannot answer this: compression
cuts every file on E: into 64 KB units.

* **TDP-43 `.spectra.bin`, 163 files, 595 GB, written 2026-10-05**: median 3 fragments, but the spread is wide:
  99 files with 10 or fewer, 25 with 11-100, 9 with 101-1,000, 30 with over 1,000 (max 5,303). The worst files
  are runs of consecutive names (`PLT2-B10` to `PLT2-C01`: 3,257-5,303), the pattern UW8's raws showed when
  several files grew at once.
* **Cold read** (`cold_read.py`, FILE_FLAG_NO_BUFFERING, 4 MiB reads, Osprey's CHS boost-off run active,
  writing parquets to D:):

  | Cache | Size | Fragments | Read |
  |---|---|---|---|
  | PLT1-A06 | 4.05 GB | 1 | 12.3 s, 331 MB/s |
  | PLT1-A07 | 3.84 GB | 1 | 12.4 s, 311 MB/s |
  | PLT1-G02 | 4.12 GB | 1,017 | 18.7 s, 221 MB/s |
  | PLT2-C01 | 4.06 GB | 5,303 | 26.3 s, 154 MB/s |

  So the worst caches read at about half speed, about 14 s more per full read of a 4 GB file.
* **CHS split-sized boost-off `.scores.parquet`, 219 files so far, about 160 MB each**, written under
  `--parallel-files` by the run in progress: median 101 fragments (41-169), median 1.5 MB per fragment. Less
  than a second of extra seeking per file on this array; not worth acting on at this size.
* Reading: Osprey's writers do fragment large files when lanes write concurrently, as DEV6 predicted, but on
  MACS2 only some of the time, and the cost is up to 2x on the read, not the 3x of UW8's raws. Preallocation
  (`SetLength` before writing a `.spectra.bin`) would remove it; whether it is worth the code depends on the
  machine. It would matter most on a single HDD with SEA-AD-size caches read several times per run (calibration,
  Stage 4, Stage 6). Not built or measured as a change. Results: `frag-tdp43-spectrabin.tsv`,
  `frag-chs-off-parquet.tsv`, `cold-read-spectrabin-20261205.log`.
* MACS2's CPU is a Xeon Gold 6354 (no E-cores), so the hidden-window QoS problem does not apply here.
* CHS boost-off progress: 220 of 446 files scored at 06:31 after 8 h, so scoring should end about 14:30 and the
  audit about 17:00, earlier than the 18:30 estimated last night.

### 2026-12-05 - CHS 446 boost off: shared-half FDP 0.82%; correction: linked boost arms rescore every file

* **CHS split-sized, 446 runs, protein boost off** (22:29 12/04 to 16:24 12/05, about 18 h): 67,527 kept at q 1%,
  shared-half FDP **0.82%** (own 0.85%, both 0.83%). Against w 0.03 on the same library (74,633, 1.04%), the bonus
  keeps 10.5% more at q 1% and adds 0.22 points of shared-half FDP. Boost off across run counts: 0.73% (5), 0.80%
  (82), 0.91% (163), 0.82% (446); w 0.03: 0.92%, 0.99%, 1.04%. Audit:
  `ai/.tmp/sessions/20261121-tdp43/audit-chs-split-sized-off-n1128d-auto-fdp.log`.
* **Correction to the 12/04 entry above ("CHS boost arms reordered to share one scoring pass")**: the protein
  boost DOES key PerFileScoring. Each run trains its own model inside PerFileScoring (since #5070), the bonus is
  applied there and stored in the stub parquet's `protein_best` column, so the stub's key carries
  `;proteinbonus=..;proteinbonussetq=..` (bonus) or `;proteinbest=..` (best). The w 0.02 run linked from boost off
  logged `[PATH] not current: ... (key term 33: stored 'parquet=stubscores2', this run 'proteinbonus=0.02')` for
  every file and is scoring all 446 from the start (started 16:24). The test I relied on
  (`TaskValidityKeyTest`) shows the bonus is in the model key; I missed that the model key is PerFileScoring's.
* Consequence: each CHS boost arm is a full run of about 18 h. Expected: w 0.02 about 10:30 12/06, protein-best
  about 05:00 12/07, then the single-peptide control (27 files already scored). The 446 boost-off parquets
  (65.8 GB) are kept for now but no other arm can link to them.
* What would make arms cheap: separate the feature extraction (the expensive part of PerFileScoring) from the
  per-run model and bonus, so a cached feature parquet keyed without the protein settings can feed any boost arm.
  Not built; a design question for the pipeline's task boundaries.

### 2026-12-05 19:34 - DEV6: single-peptide run status, 240 of 446 first-pass files

* Run folder `D:\test\osprey-runs\chs-seer\runs\diann-single-peptide-446-dev6`, started 12/04 21:44:25, diann pid 18244 still running; elapsed 21:50.
* Pace: last 10 files mean 353 s/file, loads 7-8 s with the prefetch sidecar (`D:\test\osprey-runs\chs-seer\runs\prefetch.log`). First pass projected to end about 12/06 15:45; second pass after that.
* Memory: private bytes peak 14.4 GB, mostly 9-12 GB; floor 7.1 -> 7.9 GB over the run so far. Disk written: 6.8 GB (`.quant` files).
* Log gaps with sampler lines ignored (`--gap-ignore "\[DISK\]|\[FILES\]"`): max 183 s, median 1 s, p95 92 s.
* Plots: `D:\test\osprey-runs\chs-seer\runs\perfviz\dev6-single-peptide-diann-gaps.png` / `.html`, summary `dev6-single-peptide-diann-gaps-summary.txt` beside them.
* Still owed by DEV6: step 6 Publish to `U:\data\MacCoss\Osprey\chs-seer\diann-single-peptide-446-dev6\` when the search exits.

### 2026-12-05 - Merged #5089; features checkpoint for boost arms

* PR #5089 (`--protein-boost bonus`, `--protein-bonus <1-10>`) merged as 15790a4bb6; work branch deleted
  locally and on GitHub. This TODO stays active as the protein-boost log.
* Runners: `-KeepScoresParquet` (Run-Chs, Run-SeaAd, Run-Tdp43) passes `--keep-scores-parquet`, which keeps each
  run's `<stem>.features.parquet`; `-LinkUpTo Features` (Run-Chs, Run-SeaAd) links only the calibration and the
  features from `-LinkFrom`, never the stub scores or model, so PerFileScoring trains each run's model again from
  the features (`TryRetrainFromFeatures`) with no new feature extraction. No Osprey change was needed.
* Test, CHS 2 files, 8 threads, box ~88% busy with the w 0.02 chain: boost off with the checkpoint 39 min
  (PerFileScoring 2,132 s); w 0.02 arm on `-LinkUpTo Features` 21 min (PerFileScoring 1,051 s), every file logged
  "training its first-pass model again from". Log: `ai/.tmp/sessions/20261121-tdp43/ckpt-test.log`.
* Where the arm's time goes: the retrain is 576 s per file (two-round GBDT training); feature extraction, the part
  the checkpoint skips, is the other half. The retrained model json is identical to the boost-off model except
  the validity key and one added `ProteinBonusThreshold` field: the first-pass model is protein-blind, so the
  bonus arm trains the same model again.
* Disk: features.parquet is 1.35-1.47 GB per CHS file (7.6x the 177-192 MB stub), about 630 GB at 446 files.
  `features-reconciled.parquet` is only 38-40 MB per file (second-pass rows only), so it adds about 3%, not a
  second copy.
* Next step that would make a bonus arm nearly free (not built): when the stored stub differs from this run only
  in the protein-bonus key terms, reuse the stored model, recompute the bonus threshold and rewrite the stub
  scores, instead of retraining. That would need no features checkpoint at all, so it would also work from the
  existing CHS 446 boost-off run.

### 2026-12-05 - Bonus arms from a boost-off run (branch Skyline/work/20261205_osprey_features_checkpoint)

* PR [#5109](https://github.com/ProteoWizard/pwiz/pull/5109) (3b85c2f913, review fixes 2af3f0b0ef): when a `--protein-boost bonus` run finds each run's stub scores parquet
  and `.1st-pass.model.json` stamped with its own model key minus the bonus terms (a boost-off run), PerFileScoring
  loads the stored model and calibrated scores, applies the bonus with the same shared method
  (`PercolatorEngine.ApplyProteinBonus`), and writes the stub and model again. No feature extraction, no
  training, no features parquet needed. Log line per file: "adding the protein bonus to the scores of its model".
* Check: `SubsetPipelineTest.TestSubsetOptionVariants` runs boost off, then `--protein-bonus 8` in the same
  directory; no file is scored, and every run's stub and model file are byte-identical to a bonus run from
  scratch, as is the library. Full Osprey suite 668/668, inspection clean.
* First attempt wrote 0 for `bounds_snr` and `fragment_coelution_sum` in the rewritten stub (the stub reader
  does not load them; the writer takes the coelution column from the feature vector). The library differed in
  76 rows; fixed by reading both from the stub's score rows.
* Expected CHS 446 cost per bonus arm: PerFileScoring drops from 15.7 h to minutes, so about 2.5-3 h per arm
  (FirstPassFDR 32 min, PerFileRescoring 83 min, SecondPassFDR 17 min on the boost-off run). Protein-best still
  needs its own scoring, or the features checkpoint (about 10 h).
* Planned scale check: after the full w 0.02 run finishes, run w 0.02 again from the boost-off run with this
  build and compare the two libraries.

### 2026-12-06 - CHS 446 bonus w 0.02 (full run) and the reuse check launched

* Full w 0.02 run (n1128d-bonus, split-sized library): 72,648 precursors at q 1%, shared / own / combined FDP
  0.92% / 0.72% / 0.82%. Boost off 67,527 (0.82% combined), w 0.03 74,633 (1.04% shared): w 0.02 gains +7.6% over
  boost off and stays under the bound in both halves. Log: ai/.tmp/sessions/20261121-tdp43/audit-chs-split-sized-bonus-w02-n1128d-auto-fdp.log.
  Deck scale slide updated (v155).
* The chain moved on to protein-best (started 10:19, about 18 h), then single-peptide.
* #5109 scale check started 10:33 beside protein-best (36 threads): w 0.02 again from the boost-off run's 446
  calibrations, scores parquets and models (`Start-W02FromOff.ps1`, n1206-bonusoff exe, OSPREY_VERSION_OVERRIDE
  26.1.1.331). Every file takes the new route ("adding the protein bonus"), none is scored again; the boost-off
  run's linked files are left unchanged. Result due early afternoon: the library must equal the full w 0.02 run's.

### 2026-12-06 - #5109 scale check: w 0.02 from the boost-off run matches the full run

* The check run (`...-bonus-w02-fromoff-n1206`, n1206-bonusoff exe, 36 threads beside protein-best) finished 16:02.
  Its library equals the full w 0.02 run's (`...-bonus-w02-n1128d-auto`) in every spectral, retention-time, protein
  and source-file table: 72,947 precursors, 32,498,620 retention times, 446 source files
  (`compare_blibs.py`, log `ai/.tmp/sessions/20261121-tdp43/cmp-w02-fromoff.log`). Both carry the same validity key.
* LibMetadata differs in two rows, neither from the reuse path: the n1206 exe writes an `osprey.protein_bonus` row
  (weight=0.02;set_q=0.05) that the pre-merge n1128d build did not, and `osprey.command` holds the run directory.
* Stage times (shared machine, so not a speed measurement): per-file scoring with the bonus reused 4,155 s,
  first-pass FDR 2,527 s, per-file rescoring 11,014 s (boost-off run alone 4,992 s), second-pass FDR 477 s, blib 989 s.

### 2026-12-06 - DIA-NN thread sweep on a 96-thread Linux server: not pursued here

* External sweep (DIA-NN 2.3.0, Docker, dual 24-core, 144 mzML, per-file first and second pass tasks): 8 threads x 12
  tasks 2 h 04 m vs 96 threads x 1 task 5 h 44 m. 4-12 threads within 3% of each other; ~22 min of each run is
  outside the passes and does not depend on threads. A 96-thread task keeps at most ~50 cores busy and reloads the
  library for every file, so the 2.8x is mostly per-process overhead, not DIA-NN's scaling in one process.
* Our MACS2 logs: in the single 72-thread command, main search and NN training of one file ran ~7x faster than in
  9-thread tasks (8 at once), and per-file jobs gained ~10% at 8 files (2026-11-27 entry).
* Differences in that workflow: fixed `--mass-acc 5 --mass-acc-ms1 3 --window 7` from a calibration on 5 files
  (our 82-file SEA-AD first pass spends 86 of 354 min, 63 s/file, in per-file calibration), a library without
  entrapment, mzML input.
* Decision: no DIA-NN performance work now; the runs as we make them are not missing a large gain. If DIA-NN wall
  time is quoted against Osprey, note that fixing mass accuracy and splitting into per-file tasks could make
  DIA-NN about 20-35% faster on MACS2 (estimate, not measured at scale).

### 2026-12-06 21:55 - DEV6: CHS single-peptide DIA-NN 446 finished and published (step 6 done)

* **Result**: `diann.exe` exit 0, wall **48 h 10 min 33 s** (173,433 s), 12/04 21:44:25 -> 12/06 21:54:58. 446 of 446 `.quant`. Launcher log `D:\test\osprey-runs\chs-seer\runs\chs-diann-launcher.log`.
* **Published** to `U:\data\MacCoss\Osprey\chs-seer\diann-single-peptide-446-dev6\`: `report.parquet` (1,814,658,202 bytes, SHA-256 5CF7DB5E0AE9BE8B10183821619A52F13AE2F586BB7B7116BB3280A8E2940A91), `command-predict.txt`, `command-search.txt`, `predict.log`, `search.log`, `report.log.txt`, `search.perf.log`, and `SHA256SUMS.tsv` (file, bytes, SHA-256). All seven copies re-hashed from U: and equal to the local files. `command-predict.txt` and `predict.log` come from the stopped first attempt (`...-dev6-stopped-2145`), whose `library.predicted.speclib` this search used.
* **Phases** (perfviz, `D:\test\osprey-runs\chs-seer\runs\perfviz\dev6-single-peptide-diann-gaps-summary.txt`):

  | Phase | Wall | Private memory peak |
  |---|---|---|
  | First pass, 446 files | 39 h 57 min (322 s/file) | 14.4 GB |
  | Cross-run after first pass, first-pass report, library | 8 min | 32.7 GB |
  | Second pass, 446 files | 7 h 00 min (56 s/file) | 42.2 GB |
  | Final cross-run and reports | 65 min | 68.5 GB (single samples to 70.1 GB) |

* **The final cross-run step needs more than this machine's 64 GB.** Private bytes sat at 64-68.5 GB for the whole 65 minutes (sustained 67.0 GB for 300 s from 21:33:44), with page file peak 8,261 MB of 9,728 MB allocated (`Win32_PageFileUsage`). It finished, but with one log gap of 3,593 s in that phase. A 446-run two-pass DIA-NN search with this library should be planned for a machine with more than 64 GB, or a larger page file; UW8's split-sized arm will reach the same step.
* **DIA-NN's own counts** (from `search.perf.log`): Target precursors at 1% global q-value: 75514; Protein groups with global q-value <= 0.01: 66739; Target precursors at 1% global q-value: 75304; Protein groups with global q-value <= 0.01: 66272.
* **Timing caveats**: raw loads were 6-9 s from file 10 on because of the prefetch sidecar (`D:\test\osprey-runs\chs-seer\runs\prefetch.log`), against 39-45 s unassisted, so about 4 h per pass was saved and this is not DIA-NN's own HDD load time; files 1-9 ran confined to the E-cores at about 400 s/file.
* Local outputs not published but kept in the run folder: `report-first-pass.parquet` (1,110,253,802 bytes), the matrices, `report-lib.parquet`. Say if MACS2 wants any of them on U:.
### 2026-12-07 - UW8: CHS 446 split-sized DIA-NN arm done, 47 h 51 min; published for audit

* **Result**: exit 0 at 02:45:06 on 12/07, started 02:53:40 on 12/05; `diann split-sized exit=0 wall_s=172286`
  (`chs-diann-launcher.log`). DIA-NN reports 81,400 target precursors at 1% global q-value (its own count, not the
  entrapment audit).
* **Published**: `U:\data\MacCoss\Osprey\chs-seer\diann-split-sized-446-uw8\`: `report.parquet` (1,873,222,408 bytes,
  SHA-256 `8C3DC3D826E1A44F...`), `report-first-pass.parquet`, the two `stats.tsv`, `report.log.txt`,
  `report.manifest.txt`, `command-search.txt`, `raw-files.cfg`, `search.log`, `search.perf.log`, `perfviz.html`,
  `perfviz.png`, `SHA256SUMS.tsv` (12 files, each copy checked against it). Local run folder:
  `D:\test\osprey-runs\chs-seer\runs\diann-split-sized-446-uw8`. The predicted library is the SEA-AD `.raw` arm's
  (`sea-ad\diann-split-sized-82-raw-uw8`), as the instructions said.
* **Conditions**: DIA-NN 2.7.0, 32 threads, i9-14900K, raws on a 7.3 TB HDD (1-2 extents each), no prefetch; file
  list passed with `--cfg`, other arguments as in the instructions.
* **Phases** (perfviz on `search.perf.log`; memory is `diann.exe` private bytes):

  | Phase | Wall | Per file | Private p50 / peak |
  |---|---|---|---|
  | Library load | 0:16 min | | 2.3 GB peak |
  | First pass | 35 h 33 min | 287 s | 8.5 / 12.9 GB |
  | Cross-run analysis (builds the run library) | 5.6 min | | 20.9 / 25.3 GB |
  | Second pass | 11 h 00 min | 88.8 s | 23.0 / 39.2 GB |
  | Final cross-run analysis, quantification, reports | 72 min | | 62.5 / 64.4 GB |

  * Memory is flat through the first pass (floor 5.8 -> 6.1 GB over 446 files) and then grows with the run count:
    the second pass holds 11-39 GB and the final cross-run step holds 60-64 GB for its whole 72 minutes. The
    five-file test showed none of this (its cross-run steps peaked under 9 GB).
  * Run folder: +13.9 GB at the end (446 `.quant` files about 11.7 GB, reports about 3.4 GB incl. matrices).
  * Second pass per file was 88.8 s, against the 72-90 s estimated from the five-file test.
* Estimate history: 45 h (12/05), 45-47 h (12/06), actual 47.86 h.

### 2026-12-07 - CHS 446: protein-best shared half 1.50%; DIA-NN single-peptide control 1.00%

* Osprey protein-best (split-sized, n1128d, MACS2) finished 05:11, 18 h 50 min. At q 1%: 79,126 targets, shared-half
  FDP 1.50%, own 0.05% (`audit-chs-split-sized-best-n1128d-auto-fdp.log`). Kept at shared-half FDP 1%: 76,732, +11.3%
  over CHS boost off (68,934). Its shared half climbs with run count: 1.24% (5 and 82 SEA-AD), 1.45% (163 TDP-43),
  1.50% (446 CHS).
* DIA-NN single-peptide (DEV6, report on U:): 74,923 at q 1%, shared-half FDP 1.00% (read by sequence against the
  split-sized assignment), 74,908 kept at FDP 1%. The protein-blind control holds its bound at 446 runs.
* Kept at shared-half FDP 1% for the earlier CHS arms: boost off 68,934, w 0.03 74,477, w 0.02 73,116.
  Logs: `scale-chs-446-shared-half.log`, `scale-chs-446-best-diannsp-shared-half.log` (ai/.tmp/sessions/20261121-tdp43).
* Running: Osprey single-peptide on MACS2 (started 05:11); UW8's DIA-NN split-sized arm finished about 02:30 and is
  being published. Deck v159: scale slide and new appendix tables (all measured cells, 5 to 446 runs).

### 2026-12-07 - UW8: CHS split-sized DIA-NN log gaps with sampler lines ignored: one 68.5-minute silence

* The UW8 plot published at 07:10 counted the launcher's own 60 s `[DISK]` lines as log lines, which capped every
  gap at about 60 s. Re-rendered with DEV6's option, `perfviz.py --gap-ignore "\[DISK\]|\[FILES\]|\[TASK\]"`;
  `perfviz.html`, `perfviz.png` and `SHA256SUMS.tsv` in `U:\data\MacCoss\Osprey\chs-seer\diann-split-sized-446-uw8\`
  are replaced (the other 10 files are unchanged).
* DIA-NN's own lines: max gap **4,112 s (68.5 min)**, median 1 s, p95 60 s, 2,382 gaps of 30 s or more.
  * The 4,112 s gap is in the final cross-run step: after `[2799:16] Quantifying peptides` (01:32:58 on 12/07)
    nothing is printed until `[2867:49] Quantification parameters: ...` (02:41:30). It is 95% of that step's 72
    minutes, and the same interval in which private bytes sit at 60-64 GB.
  * Next largest: 288 s (file 1's load, which overlapped the extent survey and re-copy on D:), 147 s
    (`Quantification parameters` to `Quantifying proteins`), then 129-135 s between "Recommended MS1 mass accuracy
    setting" and "Optimised mass accuracy" on individual first-pass files.

### 2026-12-07 - CHS 446 DIA-NN split-sized (UW8): shared half 0.99%, +8.4% over its single-peptide arm

* Report `U:\data\MacCoss\Osprey\chs-seer\diann-split-sized-446-uw8\report.parquet` (1,873,222,408 bytes, SHA-256
  8C3DC3D8... as in SHA256SUMS.tsv). At q 1%: 81,062 targets, shared-half FDP 0.99%, own 0.67%, both 0.83%
  (`audit-chs-split-sized-diann-uw8-fdp.log`). Kept at shared-half FDP 1%: 81,178, +8.4% over DIA-NN single-peptide
  (74,908) (`scale-chs-446-diann-split-shared-half.log`, ai/.tmp/sessions/20261121-tdp43).
* DIA-NN's shared half by run count: 0.81% (5), 0.96% (82), 1.21% (163 TDP-43), 0.99% (446 CHS). It does not rise
  with run count the way protein-best's does (1.24, 1.24, 1.45, 1.50%); the 163-run excess looks like a property of
  the TDP-43 data (hypothesis: to separate dataset from run count, subset CHS).
* CHS kept at shared-half FDP 1%: DIA-NN split 81,178 vs Osprey protein-best 76,732 (DIA-NN +5.8%). Deck v160.

### 2026-12-07 - Counting-noise 95% intervals for split-half FDP at q 1%

* `ci_fdp.py` (ai/.tmp/sessions/20261121-tdp43): the reported list at q 1% held fixed, its composition (targets,
  shared-half and own-half entrapment) resampled 20,000 times (multinomial bootstrap), estimator B as halves_fdp.py.
  It measures how precisely one search's list pins the FDP, not search-to-search variation (new split or seed). Log
  `ci-fdp.log`.
* The shared half holds 130-300 entrapment precursors per arm, so the 95% interval is about +/-0.13 to 0.17 points.
* Protein-best is the only Osprey design whose interval excludes 1% at every run count: lower bounds 1.10% (5),
  1.10% (82), 1.27% (163), 1.33% (446 CHS).
* `--protein-bonus 6` (w 0.03): every interval contains 1%: 0.92% [0.80, 1.05] (82), 0.99% [0.84, 1.15] (163,
  matched), 1.04% [0.89, 1.19] (446). `--protein-bonus 4` likewise (upper bounds 0.93-1.09%). `--protein-bonus 8`
  contains 1% too, at 163 runs 1.12% [0.96, 1.28].
* DIA-NN: contains 1% at 5, 82 and 446 runs; at 163 runs it excludes 1% on both libraries: 1.21% [1.05, 1.38]
  reduced, 1.17% [1.01, 1.33] matched.
* For the deck: present split-half FDP with these intervals; seed-to-seed variation (5 entrapment splits at 82 runs,
  about 2 days of MACS2 for three arms) remains to measure.

### 2026-12-09 - Shared-only entrapment-ratio sweep, seed 1: protein-best's FDP rises as entrapment thins

* Design: every entrapment peptide on a target protein (no entrapment-only proteins), SEA-AD 82 runs, entrapment to
  target ratio 1.0, 0.5, 0.2, 0.1, nested (0.1 within 0.2 within 0.5 within 1.0). Libraries from
  `build_shared_ratio.py` (0.5 is the existing split-sharedonly; 1.0 adds the own half moved onto target proteins,
  size-weighted). r counts entrapment peptides in the spectral library (565,555 of 695,616 shared-half assign rows).
  Single entrapment pool, so the plain combined estimator applies: `ratio_fdp.py`. Chain
  `Start-SharedRatioSweep.ps1`, log `chain-shared-ratio.log`, audits `audit-seaad-shared-r*-fdp.log` and
  `audit-seaad-split-sharedonly-*-fdp.log` (ai/.tmp/sessions/20261121-tdp43).
* FDP at q 1% (difference from boost off at the same ratio):

  | r | boost off | --protein-bonus 6 | protein-best |
  |---|---|---|---|
  | 1.0 | 0.83% | 0.83% (+0.00) | 0.91% (+0.08) |
  | 0.5 | 0.94% | 0.95% (+0.01) | 0.98% (+0.04) |
  | 0.2 | 1.01% | 1.08% (+0.07) | 1.28% (+0.27) |
  | 0.1 | 1.11% | 1.01% (-0.10) | 1.16% (+0.05) |

* Kept at FDP 1%, gain over boost off: bonus 6 +6.0, +5.8, +4.8, +6.4%; protein-best +7.9, +8.3, +6.4, +7.9%
  (0.1 protein-best 100,350; `audit-seaad-shared-r0.1-best-n1128d-auto-fdp.log`, redone 2026-12-09 after a chain
  handover stopped the first attempt).
* Bonus 6 stays within counting noise of boost off at every ratio. Protein-best's excess rises from 1.0 to 0.2,
  where it clears counting noise (about +/-0.16 points there) and reads about where the split library's shared half
  did (1.24%, estimator B); at 0.1 it is +0.05, inside that ratio's noise (about +/-0.23). One seed cannot say
  whether the excess keeps growing below 0.2; the seeds 2-5 below are for that.
* The all-shared 1.0 library is the case estimator B extrapolates to (every entrapment peptide on an expressed
  protein); a real search of it gives protein-best 0.91%, not about 1.24%.
* Hypothesis: the library is training data for a learned protein feature. Entrapment-only proteins give a clean
  negative class (no detected siblings) and raise the learned weight; random undetected peptides on every natural
  protein dilute sibling evidence and lower it. A real library's unexpressed proteins play the entrapment-only role,
  so the split library is the more realistic training setting. A fixed bonus learns nothing from composition.
* Seeds 2-5 (new size-weighted split and nested subsets per seed, re-searched) at 0.5, 0.2, 0.1 are queued
  (`build-seeds.sh`, `Start-SharedRatioSeeds.ps1`, log `chain-shared-seeds.log`, about 98 h); each run also gets a
  bootstrap counting-noise interval, to compare seed-to-seed spread with counting noise.

### 2026-12-09 - CHS 446 Osprey single-peptide control: boost sizes against each tool's own control

* Protein-best on the single-peptide library: 68,004 at q 1%, FDP 0.89%; 68,602 kept at FDP 1%
  (`chain-chs-fill.log`, `audit-chs-single-peptide-best-n1128d-auto-fdp.log`).
* Kept at shared-half FDP 1% over that control: --protein-bonus 4 73,116 (+6.6%), --protein-bonus 6 74,477 (+8.6%),
  protein-best 76,732 (+11.9%). DIA-NN split over its own single-peptide arm: +8.4%. On CHS bonus 6 boosts about as
  much as DIA-NN.

### 2026-12-10 - Ratio sweep seeds: paired counting noise, seeds 1-2

* `seeds_ci.py` (ai/.tmp/sessions/20261121-tdp43, output `seeds-ci.tsv`) reads every finished shared-only run's
  fdrbench.pass2.tsv (kept after trimming) and gives, per run, FDP at q 1% and kept at FDP 1% with counting-noise
  intervals, and per ratio and design the difference from boost off in the same seed.
* The off and boost searches share most of their identifications, so resampling each run on its own overstates the
  noise of their difference. A paired bootstrap (Poisson weights on the union of both runs' precursors at q <= 3%,
  the same weights in both) gives a counting-noise SD for the difference 25-50% smaller: FDP difference SD 0.03-0.12
  points, kept-gain SD 0.4-1.5%, rising as the ratio falls.
* Seeds 1 and 2, difference from boost off (FDP points at q 1%; paired counting SD in brackets):

  | r | bonus 6 | protein-best |
  |---|---|---|
  | 0.5 | +0.01, -0.07 (0.04) | +0.04, +0.05 (0.07) |
  | 0.2 | +0.07, +0.12 (0.06) | +0.27, +0.19 (0.10) |

* Two seeds give the seed-to-seed spread one degree of freedom, so no comparison with counting noise yet. Protein-best
  at 0.2 sits about two paired SDs above boost off in both seeds; bonus 6 at 0.2 about 1.5.
* MACS2 rebooted 2026-12-10 07:30-08:32 (security update); seed 2's 0.1 bonus-6 run restarted at 08:39. The chain
  now skips arms already trimmed in its log and reruns an interrupted arm from an empty run dir.

### 2026-12-10 - Ratio sweep: seed 2 complete; FDP across q thresholds

* Seed 2 at r 0.1: off 1.14% / 92,178; bonus 6 1.22% / 97,660 (+5.9%); protein-best 1.29% / 99,632 (+8.1%).
  Seed 3 started 12:58.
* `seeds_ci.py` now also reports FDP at q 0.5, 1, 2 and 5% per run (log `seeds-ci-s1-2.log`, ai/.tmp/sessions/20261121-tdp43).
  Difference from boost off, seeds 1 and 2 (FDP points):

  | r | design | q 0.5% | q 1% | q 2% | q 5% |
  |---|---|---|---|---|---|
  | 1.0 | protein-best | +0.03 | +0.07 | +0.13 | +0.30 |
  | 1.0 | bonus 6 | +0.00 | -0.00 | -0.08 | +0.20 |
  | 0.5 | protein-best | -0.05, +0.10 | +0.04, +0.05 | +0.09, +0.14 | +0.62, +0.39 |
  | 0.5 | bonus 6 | -0.03, +0.06 | +0.01, -0.07 | -0.02, +0.05 | +0.32, +0.05 |
  | 0.2 | protein-best | +0.14, +0.17 | +0.27, +0.19 | +0.50, +0.16 | +0.97, +0.91 |
  | 0.2 | bonus 6 | +0.01, +0.00 | +0.07, +0.12 | +0.19, +0.14 | +0.22, +0.18 |
  | 0.1 | protein-best | +0.15, +0.01 | +0.05, +0.15 | +0.23, +0.33 | +0.89, +1.18 |
  | 0.1 | bonus 6 | +0.14, +0.00 | -0.10, +0.08 | -0.00, +0.05 | +0.25, +0.36 |

* At q 5% protein-best's excess over boost off is 0.9-1.2 points at r 0.2 and 0.1 (about 17-21% of the threshold
  in relative terms), against 0.2-0.4 for bonus 6. The q 1% readout understates the difference between the two
  designs; the excess grows with the threshold for both, about four times faster for protein-best.
* Seed-to-seed SD of the paired difference (1 degree of freedom) is at or below the paired counting SD in every
  cell except bonus 6 at r 0.1 (0.13 against 0.09), which two seeds cannot distinguish from noise.
* Boost off itself drifts up as the ratio falls: at q 1% 0.83 / 0.96 / 0.99 / 1.13% for r 1.0 / 0.5 / 0.2 / 0.1, at
  q 5% 4.95 / 5.13 / 5.29 / 5.49%. Each step is within counting noise, but the trend is monotone at every
  threshold. Hypothesis: the size-weighted shared-only entrapment subset is not exchangeable with the targets in
  some property the protein-blind score uses, and the 1 + 1/r factor magnifies that as r falls. The design
  comparisons are paired against boost off at the same ratio and seed, so this drift does not enter them.

### 2026-12-10 - Boost-off drift with ratio is in the search, not the estimator

* Within a seed the ratio libraries are nested (0.1 inside 0.2 inside the 0.5 shared half inside 1.0), so each
  boost-off search was rescored counting only a smaller subset as entrapment (`subset_test.py`, log
  `subset-test.log`, ai/.tmp/sessions/20261121-tdp43). The estimated false real-target count at q 1%, E / r, is
  the same from the subset as from the whole set within one search (seed 1: r 1.0 search 361 from the whole set,
  about 390 from the 0.1 subset; r 0.5 about 566 and 550; r 0.2 about 775 and 780; seed 2 within the same
  counting noise). The estimator is not what changes with r.
* What changes is the search. At q 1% the estimated false real targets rise as the entrapment shrinks: about 361
  (r 1.0), 566-588 (0.5), 760-775 (0.2), 950-970 (0.1), while boost-off kept rises from 87,829 to 92-93k.
  Against nominal, r 0.1 (1.11%, 1.14%, each +/- 0.22) is consistent with 1%, and r 1.0 (0.83% +/- 0.09) is
  below it. Read this as a large entrapment set making the search conservative, not a small one overestimating.
* This replaces the earlier hypothesis (subset not exchangeable, magnified by 1 + 1/r). The subsets are
  hash-random draws from one pool, and a constant entrapment-vs-false-target mismatch gives an estimator error
  that does not depend on r.
* Hypothesis, untested: when entrapment is a large share of the target-side candidates, the target-decoy model
  trains with more false members in the target class and passes fewer false real targets at a given q.
* Consequence: absolute calibration is best read at small r, where the library is closest to the real search;
  the design effects (protein-best +0.07 at r 1.0, +0.10 to +0.23 at r 0.2 and 0.1) also shrink at large r.
  Paired design-minus-off comparisons within a ratio are unaffected.

### 2026-12-11 - Ratio sweep under a protein-level filter

* `protq_filter.py` (log `protq-filter.log`, table `protq-filter.tsv`, ai/.tmp/sessions/20261121-tdp43) adds to
  each finished sweep run: protein groups at experiment-wide protein q <= 1% (out.blib), how many of them rest
  only on entrapment precursors (a false protein, since every entrapment peptide sits on a real protein here) or
  on a single peptide, and the real targets and plain combined FDP estimate at precursor q <= 1% alone and at
  max(precursor q, protein q) <= 1%. Seeds 1-3 (seed 3 without r 0.1), means over seeds:

  | r | design | proteins | entrapment-only | one-hit | targets q | FDP q | targets q+pq | FDP q+pq |
  |---|---|---|---|---|---|---|---|---|
  | 0.1 | off | 6,994 | 5.0 | 578 | 93,662 | 1.13% | 92,278 | 0.53% |
  | 0.1 | bonus 6 | 7,048 | 4.5 | 608 | 99,155 | 1.11% | 98,225 | 0.80% |
  | 0.1 | protein-best | 7,080 | 8.0 | 632 | 101,730 | 1.23% | 101,722 | 1.23% |
  | 0.2 | off | 6,914 | 8.7 | 562 | 92,386 | 1.02% | 91,027 | 0.48% |
  | 0.2 | bonus 6 | 6,981 | 9.0 | 609 | 97,534 | 1.07% | 96,685 | 0.80% |
  | 0.2 | protein-best | 7,010 | 7.0 | 608 | 100,473 | 1.22% | 100,464 | 1.22% |
  | 0.5 | off | 6,790 | 8.3 | 539 | 90,139 | 0.96% | 88,830 | 0.44% |
  | 0.5 | bonus 6 | 6,878 | 8.7 | 596 | 95,343 | 0.94% | 94,568 | 0.70% |
  | 0.5 | protein-best | 6,871 | 9.0 | 596 | 97,994 | 1.04% | 97,986 | 1.04% |

* The protein filter removes almost nothing from protein-best (about 10 targets and 0-1 entrapment hits per run):
  its precursor q already carries the protein evidence. It removes about half the entrapment hits and 1.5% of
  targets from boost off, and about a quarter of the entrapment hits and 0.9% of targets from bonus 6.
* Under the filter the designs separate further. Difference from boost off, per seed, at r 0.2: protein-best
  +0.83 / +0.71 / +0.67 FDP points, bonus 6 +0.35 / +0.38 / +0.23; at r 0.1 protein-best +0.55 / +0.84, bonus 6
  +0.17 / +0.37. Protein-best stays above 1% on a list where both precursor and protein q are <= 1%; bonus 6
  stays at 0.80% and boost off at about 0.5%. Target gains over boost off grow under the filter: bonus 6 +6.1 to
  +6.8%, protein-best +9.8 to +10.8%.
* Proteins at protein q <= 1%: boosting adds about 1% (55-95 protein groups). Entrapment-only proteins are 4-13 per
  run with no trend by design, too few to estimate a protein-level FDP. One-hit proteins rise with either boost
  (by 30-55), so at the protein level neither design reduces single-peptide proteins.
* Caveat: the FDP estimate on the filtered list assumes the protein filter removes entrapment and false real-target
  hits alike, which the size-weighted placement of entrapment on real proteins is meant to give.

#### Shared-only entrapment placement vs. the decoys it is compared with (2026-12-11)

Hypothesis (being tested): shared-only entrapment was placed on real proteins in proportion to each protein's library
target peptides n_P, but the false targets it stands in for, and the decoys that survive paired competition, follow
the absent peptides A_P = n_P - d_P. Well-covered proteins then carry more entrapment per absent target than decoys,
and a protein boost acts most there. This is the mirror of own-protein entrapment, which gets less protein evidence
than the decoys.

Test (`reweight_fdp.py`, `reweight-fdp.log/.tsv` in the session folder): each entrapment hit on P counts (1 - d_P/n_P)/r
instead of 1/r, with d_P = real target peptides at q <= 1% in the boost-off run of the same ratio and seed (a lower
bound on present peptides, so the correction is if anything too small). FDP = (E + F_hat)/(T + E).

Mean coverage of the protein under an entrapment hit at q 1%: off 0.06, bonus 6 0.13, protein-best 0.19.

Design minus boost off, FDP points at q 1% (mean over seeds), plain -> reweighted:

| r | protein-best | bonus 6 |
|---|---|---|
| 0.1 | +0.10 -> -0.05 | -0.01 -> -0.08 |
| 0.2 | +0.20 -> +0.06 | +0.05 -> -0.02 |
| 0.5 | +0.08 -> -0.01 | -0.01 -> -0.06 |
| 1.0 | +0.07 -> +0.01 | -0.00 -> -0.03 |

At q 5%, protein-best's excess falls from +0.3 to +1.2 points to -0.05 to +0.47 (r0.1 and r0.2 keep +0.2 to +0.5).
Most of the shared-protein excess is the placement of entrapment, not optimistic q-values; the remainder at q 5% is
within what the d_P lower bound leaves uncorrected. Next: pair-level test on the preserved r0.1 seed-3 score files.

Under the protein filter (`reweight_filter.py`, `reweight-filter.log/.tsv`), means over seeds, FDP % at precursor q 1%
and at max(precursor q, protein q) <= 1%, plain -> reweighted (d_P from boost off at q 1%; boost off at q 5% and the
design's own run at q 1% agree within 0.03 points):

| r | design | kept q | FDP q | kept q+pq | FDP q+pq |
|---|---|---|---|---|---|
| 0.1 | off | 93,661 | 1.08 -> 1.02 | 92,287 | 0.49 -> 0.44 |
| 0.1 | bonus 6 | 99,155 | 1.11 -> 0.99 | 98,225 | 0.80 -> 0.67 |
| 0.1 | protein-best | 101,730 | 1.23 -> 1.02 | 101,722 | 1.23 -> 1.02 |
| 0.2 | off | 92,386 | 1.02 -> 0.96 | 91,027 | 0.48 -> 0.43 |
| 0.2 | bonus 6 | 97,534 | 1.07 -> 0.95 | 96,685 | 0.80 -> 0.67 |
| 0.2 | protein-best | 100,473 | 1.22 -> 1.02 | 100,464 | 1.22 -> 1.02 |
| 0.5 | off | 90,139 | 0.96 -> 0.92 | 88,830 | 0.44 -> 0.40 |
| 0.5 | protein-best | 97,994 | 1.04 -> 0.91 | 97,986 | 1.04 -> 0.91 |

After reweighting, protein-best's precursor q-values are as well calibrated as boost off's (within 0.06 points), and
the protein filter removes almost nothing from protein-best, so its single q-value serves both levels. The filter
makes boost off and bonus 6 conservative (about 0.4% and 0.65% at a nominal 1%). Open: matched-FDP comparison,
pair-level test, and an entrapment library placed by absent peptides so no post hoc weights are needed.

Pair-level test (`pair_test.py`, `pair-test.log/.tsv`): ratio 0.1 seed 3 first-pass score files (all 82 files), each
target row against its own decoy row (same base id, same file). 27,007 rows did not map to the library and were dropped.

| design | pairs | protein_best equal | target wins | top 5% pairs | target wins in top 5% |
|---|---|---|---|---|---|
| bonus 6, entrapment | 7,357,221 | 100% | 0.4992 | 748,270 | 0.4899 |
| bonus 6, real targets | 74,260,557 | 100% | 0.5459 | 12,305,422 | 0.7220 |
| protein-best, entrapment | 7,357,221 | 100% | 0.4994 | 733,617 | 0.4916 |
| protein-best, real targets | 74,260,557 | 100% | 0.5459 | 12,153,590 | 0.7299 |

"Top 5%" = the better of the pair is in the file's top 5% of decoy scores. Every entrapment peptide receives exactly
its own decoy's protein evidence and beats it half the time (slightly less at the top), so there is no pair-level
leakage in either boost. With seed 3 added, ratio 0.1 protein-best reads 1.26% plain, 1.04% reweighted at q 1%.
The preserved score files can now be removed.

Three estimates from one split search (`split_three.py`, `split-three.log/.tsv`): matched split library, 82 files, one
search per arm. Each half read blind to the other; weighted = shared half with each hit counted (1 - d_P/n_P)/r,
d_P from the arm's own run (no 82-file boost-off run on this library). FDP % at precursor q 1%:

| arm | kept | own half | shared half | weighted shared |
|---|---|---|---|---|
| bonus 1 | 87,560 | 0.81 | 0.83 | 0.79 |
| bonus 4 | 91,155 | 0.61 | 0.91 | 0.83 |
| bonus 6 | 92,710 | 0.52 | 0.92 | 0.82 |
| bonus 8 | 94,187 | 0.37 | 1.02 | 0.88 |
| bonus 10 | 94,740 | 0.24 | 1.03 | 0.85 |
| protein-best | 97,170 | 0.05 | 1.23 | 0.99 |

Hypothesis for the presentation: under a boost that rises with protein evidence, the own half is a lower bound (its
proteins carry no real evidence), the shared half an upper bound (placed by library size, it over-represents
well-covered proteins), and the weighted shared half the best estimate. With little boost all three agree.

Validation by design (queued): `build_absent_placed.py` moved the 226,334 seed-1 r0.2 entrapment peptides to proteins
drawn by absent peptides A_P = n_P - d_P (d_P from that seed's off and protein-best runs at q 1%); mean host-protein
coverage 0.084 -> 0.061. Library `target+decoy+entrapment-20260817-shared-r0.2-absent`. `Start-AbsentChain.ps1` takes
over from the seed chain when it starts standard-off after seed 5 and runs off, bonus 6 and protein-best on it first.
Expectation if the weighted estimate is right: the plain estimator on this library reads near the weighted values.

Separate sprint, after the presentation: bring Osprey's model diagnostics up to date with split entrapment and the
weighted estimate (they carry entrapment FDP but predate the split work; the decoy pairing manifest likely needs a
way to express the split), and a compatible FDRBench change made in a private fork and validated on DIA-NN and
Spectronaut before any PR.

### 2026-12-12 - #5109 merged

* PR #5109 squash-merged to master as 78685db324 ("osprey: Added protein bonus arms that reuse a boost-off run's
  models"). The merge from master needed one fix (8b8675c15e): #5133 had dropped `bounds_snr` from the scores stub,
  so the rewrite no longer copies it. Osprey suite 668/668 locally; TeamCity Osprey Linux and Windows .NET 779 tests
  each and Perf/Regression 4307376 passed; regression tests pass unchanged.
* Shipped: a `--protein-boost bonus` run beside a boost-off run reuses its per-file scores and models (CHS 446 bonus
  arm expected to drop from about 18 h to 2.5-3 h). Not shipped: protein-best still needs its own scoring; the
  features checkpoint stays unbuilt.

### 2026-12-12 - Shared-only ratio sweep: seed 4 added (4 seeds per ratio)

* Seed 4 finished 10:04; seed 5 started (due about 08:00 12/13), then the absent-placed arms.
* Design minus boost off at q 1%, plain shared estimator, mean over 4 seeds (seed SD / counting SD), kept gain %:
  r 0.1 protein-best +0.21 (0.14 / 0.16), +7.1%; bonus 6 -0.01 (0.10 / 0.16), +5.9%.
  r 0.2 protein-best +0.15 (0.11 / 0.12), +7.2%; bonus 6 +0.02 (0.09 / 0.11), +5.4%.
  r 0.5 protein-best +0.17 (0.18 / 0.08), +7.1%; bonus 6 +0.02 (0.08 / 0.08), +5.5%.
  Seed-to-seed spread stays about the size of counting noise, except r 0.5 protein-best, where seed 4's boost-off
  run reads low (0.80%) and its difference is +0.43.
* Coverage-reweighted mean FDP at q 1% (plain -> off1 weighting; q list, and q + protein q list):
  r 0.1 protein-best 1.31 -> 1.08 (same with protein q); bonus 6 1.08 -> 0.95, q+pq 0.80 -> 0.67; off 1.09 -> 1.03.
  r 0.2 protein-best 1.20 -> 1.01; bonus 6 1.06 -> 0.94; off 1.04 -> 0.99.
  r 0.5 protein-best 1.09 -> 0.95; bonus 6 0.94 -> 0.85; off 0.92 -> 0.88.
  Coverage source (off1 / off5 / own1) still moves the result by 0.03 or less.
* Logs: ai/.tmp/sessions/20261121-tdp43/seeds-ci.log, reweight-filter.log (.tsv beside each).

### 2026-12-12 - Coverage-weighted shared half at every run count: protein-best still over 1% on the split library

* n_P now counts the real target peptides the searched library holds (1,131,671); the manifest lists 23% more,
  which made coverage low and the correction too small. reweight_filter.py, coverage_bins.py and scale_weighted.py
  all use it (split-sized-held.tsv); earlier outputs kept as *-manifestnp.tsv.
* Shared-only seeds, weighted mean over seeds (4-5): protein-best 1.04 / 0.97 / 0.92% at r 0.1 / 0.2 / 0.5;
  protein-best minus boost off +0.02 / -0.00 / +0.05 (plain +0.21 / +0.15 / +0.17). Coverage source moves 0.04 or less.
* Split-sized library, estimator B, weighted (plain) at q 1%, 5 / 82 / 163 / 446 runs:
  protein-best 1.08 (1.24) / 1.04 (1.24) / 1.18 (1.45) / 1.22 (1.50); w 0.02 0.74 / 0.85 / 0.88 / 0.85;
  w 0.03 - / 0.82 / 0.92 (matched) / 0.94; DIA-NN 0.76 / 0.88 / 1.12 / 0.90; boost off 0.70 / 0.77 / 0.89 / 0.79;
  Osprey single-peptide 0.70 / 0.79 / 0.81 / 0.83 (446 is new); DIA-NN single-peptide 0.74 / 0.91 / 0.98 / 0.96.
  Plain values equal the deck's earlier scale slide in every cell. Own-run coverage moves every cell 0.04 or less.
* Hypothesis (untested): on the split library protein-best removes the own half and its decoys whole, but
  estimator B still counts the own pool in r, inflating protein-best's shared-half estimate there. A real shared-only
  search at 82 runs reads protein-best at 0.80% weighted (0.91% plain) against B's 1.04%. Test: shared-only
  protein-best and boost off at 163 (TDP-43) and 446 (CHS) runs; not queued.
* Deck v171: new slides on placement, the weighted estimate, the three-estimate bracket, seeds, the absence test;
  scale table and chart now weighted. Logs: scale-weighted.log, reweight-filter.log, coverage-bins-r0.1.log,
  pm-summary.log (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-12 - 5-run scale cells filled; three estimates on TDP-43 163

* SEA-AD 5 runs, split-sized library, weighted (plain) at q 1%: bonus w 0.03 0.77% (0.85),
  protein-compact 1.58% (1.76) (split-sized-bonus-w03-n1128d-trial5; split-sized-compact-2round-pre5070-c21d734ce7-trial5,
  the builds of the 82-run arms). The scale table now has every cell but protein-compact at 446 runs.
* TDP-43 163 runs, matched split library, own / shared / weighted at q 1%: w 0.02 0.87 / 0.94 / 0.89%,
  w 0.03 0.80 / 0.99 / 0.91%, w 0.04 0.65 / 1.13 / 0.98%, protein-best (head-aa864c3d2e) 0.11 / 1.43 / 1.13%.
  Same pattern as SEA-AD 82 (protein-best weighted 0.99%); the TDP-43 value agrees with the reduced library's 1.18%.
* Deck v174: scale rows ordered by boost strength; three-estimate chart shows both datasets; slides built on the
  shared-only libraries labelled SEA-AD 82 runs. Logs: split-three-tdp43-163.log, scale-weighted.log, chain-fill5.log
  (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-13 - Weighted estimate defined from the measured run alone

* d_P is now the protein's real target peptides that the same run reports at q 1%, so one split search gives own,
  shared and weighted; this is the form --model-diagnostics can report without naming a second run. A boost-off run's
  detections (a smaller present set) raise the weighted value by 0.00-0.04 points; kept as the sensitivity.
* Protein-best weighted, own-run coverage: split-sized 5 / 82 / 163 / 446 runs 1.06 / 1.01 / 1.14 / 1.19%;
  split-matched SEA-AD 82 0.99%, TDP-43 163 1.13%; shared-only seeds r 0.1 / 0.2 / 0.5 1.01 / 0.95 / 0.91%
  (minus boost off -0.01 / -0.02 / +0.03); shared-only r 1.0 seed 1 0.79%.
* Earlier slide 17 vs scale-slide mismatch was the coverage source (own run vs boost off), not the library type.
* Recommendation recorded for later: any protein-boost assessment should still include a protein-blind baseline
  (single-peptide library or boost off).
* Deck v176. Logs: split-three.log, split-three-tdp43-163.log, scale-weighted.log, pm-summary-own.log
  (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-13 - Fifth entrapment seed; finished runs filled into the deck

* Shared-only ratio sweep now has 5 seeds (SEA-AD 82 runs). FDP at q 1%, mean +/- SD, plain -> weighted (own-run
  coverage): r 0.1 protein-best 1.31 +/- 0.10 -> 1.01 +/- 0.08, bonus 6 1.09 -> 0.92, off 1.09 -> 1.01;
  r 0.2 1.20 -> 0.96, 1.05 -> 0.90, 1.05 -> 0.98; r 0.5 1.09 -> 0.91, 0.96 -> 0.85, 0.92 -> 0.88.
* Design minus boost off in the same seed, weighted: protein-best -0.00 / -0.02 / +0.04 (r 0.1 / 0.2 / 0.5), within
  one SD; bonus 6 -0.09 / -0.08 / -0.03. Plain: protein-best +0.22 / +0.16 / +0.17. Boost-off coverage instead:
  protein-best 1.03 / 0.98 / 0.93.
* TDP-43 163 reduced boost off: 133 false proteins and 133 false peptides at q 1% (10 and 33 with protein q 1%);
  halves own 0.93%, shared 0.91%.
* CHS 446 Osprey single-peptide control: 68,004 at q 1%, 68,602 at FDP 1%. Gains at FDP 1% over it: boost off +0.5%,
  bonus 4 +6.6%, bonus 6 +8.6%, protein-best +11.9%.
* Running: absence-placed arms (off, bonus 6, protein-best; started 08:20), then shared-only TDP-43 163 and CHS 446
  (off, protein-best). Deck v187. Logs: pm-summary-own.log, seeds-ci.log, reweight-filter.log,
  false-proteins-protq.log, chain-chs-fill.log (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-13 - Absence-placed entrapment library: direct test of the weighted estimate

* Library: the r 0.2 seed 1 shared-only entrapment peptides, re-paired onto real proteins in proportion to
  A_P = n_P - d_P (d_P = union of boost-off and protein-best real targets at q 1%). Only the pairing manifest changes.
* SEA-AD 82 runs, plain FDP at q 1%, original -> absence-placed (weighted estimate on the original):
  protein-best 1.28 -> 0.89% (1.03), entrapment 214 -> 149, targets 100,350 -> 100,322;
  bonus 6 1.08 -> 0.89% (0.92), entrapment 175 -> 145, targets 96,959 -> 97,203.
  Boost off ignores protein labels and was bit-identical (92,035 targets, 155 entrapment, 1.01%): a control only.
* Placement accounts for the whole protein-boost excess on the shared half; the weighted estimate is if anything
  conservative. Hypothesis for protein-best landing 0.14 below its prediction: the union present set is larger than
  any one run's, so this placement leans further toward absent peptides than the weighted estimate assumes; one seed
  also carries about +/-0.08-0.10 points of counting noise.
* Next on MACS2: SEA-AD standard-off (started 15:19), then shared-only TDP-43 163 and CHS 446. Logs:
  chain-shared-seeds.log, build-absent-placed.log (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-14 - Protein-best strength dial (night session, in progress)

* Goal: a smooth dial from bonus 6 to protein-best, and an equivalence between protein-best's learned boost and
  bonus N. Local pwiz branch nightlywork/20261213_protein_best_dial (bb3974e3ae, not pushed): developer variables
  OSPREY_PROTEIN_BEST_SCALE (s, validity-keyed when not 1) and OSPREY_PROTEIN_BEST_DIAL_DUMP (per-run scores at
  several strengths). Build, inspection and the 668 Osprey tests pass.
* First design, shrinking the column toward the run's floor after training (floor + s (value - floor)), is not
  smooth. The gradient-boosted trees split only near the top of the column's range: on 3 SEA-AD runs (shared-only
  r 0.2 seed 1, first pass per run) s 0 / 0.25 / 0.5 give 180.3k / 180.2k / 180.7k targets at run q 1%, s 0.75
  198.0k, s 1 204.2k.
* Shipped design: scale the column's contribution. A row scores at the floor plus s times what its column adds,
  in both passes. Offline on the same runs it is smooth and concave: s 0.3 / 0.5 / 0.7 / 1 give 194.7k / 199.9k /
  202.6k / 204.2k (60 / 82 / 93 / 100% of the gain); first-pass plain FDP about 1.0% at every s.
* Equivalence (3 runs, rows within one calibrated unit of the run threshold): protein-best's boost fits
  0.049 ln(1 + e) on the calibrated scale, about bonus 10 (bonus 6 is 0.03). It is not the bonus's shape:
  at the same evidence it lifts targets about twice as much as their paired decoys (e >= 21: +0.176 vs +0.082),
  where the bonus lifts both alike.
* Running on MACS2 (82 runs, shared-only r 0.2 seed 1, for plain / weighted FDP and the protein q filter):
  s 0.6 (about bonus 6's mean strength; started 23:59, writes the 82-run dumps), then s 0.8 and 0.4.
  Reference arms on this library: kept at q 1% / plain / weighted (own) / lost to the protein q filter:
  off 92,035 / 1.01 / 0.95 / 1,457; bonus 6 96,959 / 1.08 / 0.92 / 894; protein-best 100,350 / 1.28 / 1.03 / 6.
* Scripts: dial_analysis.py, dial_cs.py, dial_summary.py; chain Start-DialChain.ps1, queue dial-queue.txt; log
  ai/.tmp/night-session-budget-20261213.md (ai/.tmp/sessions/20261121-tdp43).

### 2026-12-14 - Protein-best dial: 82-run results (night session)

* 82-run equivalence (SEA-AD shared-only r 0.2 seed 1, rows within one calibrated unit of the run threshold):
  full protein-best fits 0.0557 ln(1 + e), about bonus 11. The dial scales the boost linearly, so bonus 6 is
  about s 0.54. Targets gain more than paired decoys at the same evidence (e >= 21: +0.187 vs +0.109; bonus 6
  lifts both +0.103). First pass per run, targets summed: s 0 / 0.3 / 0.6 / 1 give 4.056M / 4.387M / 4.550M /
  4.620M (s 0.6 = 88% of the gain).
* Full searches, kept at precursor q 1% / gain over off / plain FDP / weighted (own, off) / lost to the protein
  q filter / false proteins at q:
  - off 92,035 / - / 1.01% / 0.95%, 0.95% / 1,457 / 86
  - bonus 6 96,959 / +5.4% / 1.08% / 0.92%, 0.93% / 894 / 53
  - dial s 0.6 97,579 / +6.0% / 1.17% / 0.97%, 0.99% / 608 / 35
  - dial s 0.8 99,266 / +7.9% / 1.25% / 1.02%, 1.04% / 224 / 26
  - protein-best 100,350 / +9.0% / 1.28% / 1.03%, 1.05% / 6 / 23
* Reading: the gain is smooth in s, and the weighted estimate stays at 0.92-1.05% across the whole dial.
  The protein q filter becomes redundant only near full strength: pq loss falls 894 -> 608 -> 224 -> 6.
  At matched strength (s 0.6 vs bonus 6) the dial keeps slightly more and passes fewer false proteins (35 vs 53).
  Hypothesis: the redundancy comes from the target-over-decoy asymmetry, which grows with s, not from boost size.
* Queue: s 0.4 running (started 05:07), then s 0.9 (added to probe the pq-loss knee). Log
  ai/.tmp/night-session-budget-20261213.md.

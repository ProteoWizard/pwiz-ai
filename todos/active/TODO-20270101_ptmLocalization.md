# TODO-20270101_ptmLocalization.md

## Branch Information
- **Branch**: `Skyline/work/20270101_ptmLocalization` (local, no commits yet)
- **Base**: `Skyline/work/20261230_carafesharp_modloss` (PR [#5216](https://github.com/ProteoWizard/pwiz/pull/5216), at 50cf5a2); `master` once that merges
- **Created**: 2027-01-01
- **Status**: In Progress - design settled, no code
- **GitHub Issue**: [#5221](https://github.com/ProteoWizard/pwiz/issues/5221)
- **Module**: `osprey`
- **PR**: (pending)

**Stacked branch.** When #5216 squash-merges, update this branch with `git merge origin/master` and
resolve. Never `rebase --onto` once it has a PR.

## Objective

Tell the user how sure Osprey is of the residue a modification is on, using CarafeSharp's fine-tuned
predictions, and give modified precursors an FDR of their own. Issue #5221 has the full design, the
comparison of other tools and the references; this file holds the plan, the decisions and the progress.

## Decisions (Mike, 2027-01-01)

- **Scope is the evidence score plus per-class FDR.** Resolving a peak into a mixture of isomers comes
  later; the score must keep each placement's own evidence so it can be added.
- **No new output files.** Start by writing the site probability to the existing Osprey output. How it is
  used, in Skyline or elsewhere, is decided later.
- **Synthetic phosphopeptide sets are never ground truth.** They often contain many contaminants. Do not
  calibrate on one or call it decisive.

Proposed from those, not yet reviewed:

- Site probability = an optional `RefSpectra` column in the output `.blib`
  (`BlibSchema.OptionalRefSpectraColumns`), absent when there is nothing to write. Agree the name with Matt,
  since BiblioSpec shares the schema.
- Per-run evidence = columns in the existing `<stem>.scores-reconciled.parquet`.
- Site confidence never enters the peptide's q-value.

## Tasks

### 1. Measure the problem (no product code)
- [x] Decoy share and passing counts per modification class (none, oxidation, phospho) in an Osprey search
      with a phospho library. This decides how urgent the class FDR is; Osprey has no number yet
- [x] How many passing phosphopeptides have more than one allowed site, and how many share a peak with an
      isomer (`NBetterSameBaseSequence` in the model diagnostics)
- [ ] For those, how many site-determining ions the library entry holds, against the full ladder
- [ ] Choose an enriched phospho DIA data set. SEA-AD is not enriched

### 2. Per-class FDR
- [ ] Class = modification set regardless of residue, terminal modifications separate
- [ ] Transferred subgroup FDR (Fu and Qian 2014): the class's share of all decoys, so a small class can
      still be estimated
- [ ] Report class counts in the log. Whether it also filters is a separate decision

### 3. Site evidence, per run (`PerFileRescoring`)
- [ ] Enumerate the allowed placements of an entry's modifications, capped
- [ ] Get full-ladder predicted intensities for every placement (see Risks: released and top-N fragments)
- [ ] Measure each ion's co-elution and fitted amplitude; reuse `TrainingEvidence` and `FragmentLadder`
- [ ] Learn the two distributions, ion present and interference, per run from confident peptides
- [ ] Sum the log-likelihood ratios per placement and write them to the reconciled parquet
- [ ] H3PO4-loss ions as their own channel with their own interference distribution, switchable

### 4. Site probability, over runs (`SecondPassFDR`)
- [ ] Add the evidence over runs, normalize over placements, fit the temperature
- [ ] Write the optional `.blib` column
- [ ] Update `docs/00`, `docs/13` and the algorithm index, and add a document for the method

### 5. Validation
- [ ] Decoy residues (A, L) for the false localization rate, corrected for the number of decoy and real
      residues offered and their distance from the true site
- [ ] Peptides with one possible site, decoy residues offered
- [ ] Calibration: decoy-estimated error among sites at 0.95 and above
- [ ] Ablation at equal FLR: pretrained against fine-tuned, and with and without loss ions. Keep the loss
      channel on only if it helps
- [ ] Agreement with DIA-NN and between replicates, reported as consistency, not accuracy
- [ ] `SubsetPipelineTest` coverage, and output unchanged without variable modifications
      (`regression-parallel.ps1 -Dataset All`)

## Risks found while designing

- **A phospho-loss ion is isobaric with the competing isomer's water loss.** H3PO4 - HPO3 = H2O exactly
  (18.0106 Da), so `b_k - H3PO4` with the site inside equals `b_k - H2O` with it outside. Loss ions also add
  no new site-determining positions: they report on the same bonds as their parents.
- **Siblings lose their fragments.** `LibraryFragmentRelease` drops the spectra of entries that did not
  survive the first pass, which can include the isomers a survivor must be compared with. Retaining whole
  groups costs memory; predicting again costs time and needs the model at rescoring.
- **Top-N library fragments** may leave out the weak site-determining ions.
- **Decoy residues may be too easy to reject.** The model was not trained on phosphate on A or L, so its
  predictions there may be poor and the FLR too low. Real and decoy placements need the same treatment.
- **Gas-phase rearrangement** can put both sites' ions under one peak (Searle et al. 2019).
- **Memory contract.** Nothing may span runs in a per-run task, and a join holds O(distinct entries)
  (`pwiz_tools/Osprey/docs/00-pipeline-architecture.md`, P2 and P3).

## Related work

- #5213 / #5216: the prediction this depends on. #5213 leaves open the site-probability filters for the
  fine-tuning set; this score is what they would filter on.
- #4522 (closed): the co-assignment diagnostic, which counts isomers that share a peak.
- #4391 and `TODO-20260707_modSiteLocalization.md`: Skyline's isomer UI. It left the scoring model out of
  scope, as Osprey work.
- Orion's localizer (private repository, `docs/17-localization.md` and `docs/18-peptidoform-reconciliation.md`):
  the closest prior design, with measurements. Its phosphorylation results are not validated. This repository
  is public, so its numbers are not copied here.

## Progress Log

### 2027-01-01 - Design

* Filed #5221 and created the branch locally from #5216. No code.
* Checked the other tools at their sources. Two corrections to what the design discussion first said:
  Thesaurus does detect co-eluting isomers (IPF and PIQED are the ones that report a single winner), and
  DIA-NN's current documentation has no `PTM.Q.Value`, only `PTM.Site.Confidence` and
  `Site.Occupancy.Probabilities`.
* Next: task 1, starting with the decoy share per modification class.

### 2027-01-01 - Task 1: the decoy share per class, on five SEA-AD runs

The five runs with the most phosphopeptides in the DIA-NN report, searched with the Carafe phospho library
(2,670,699 precursors, 1,796,178 phospho, one phosphorylation each, no oxidation, so the classes are phospho
and other). Generated reversed decoys, #5216 at `6653935`. SEA-AD is not enriched.

First pass, experiment level, the winner of each target-decoy pair at global q <= 1%:

| Class | Targets | Decoys | Decoy share | Targets at the class's own 1% | at 5% |
|---|---:|---:|---:|---:|---:|
| other | 97,140 | 584 | 0.6% | 101,961 | 123,813 |
| phospho | 2,191 | 408 | 18.6% | 959 | 1,345 |

* A global 1% leaves phosphopeptides at about 19%. Transferred subgroup FDR (Fu and Qian) gives 928 at 1%
  and 1,345 at 5%, so this class is large enough that the two methods agree.
* Count decoys in the FIRST pass. The second pass holds only entries the first kept, and its phospho share
  (6 decoys to 2,186 targets) reads as 0.3%: a selection effect, not an error rate.
* DIA-NN on the same runs is consistent with the ranking (agreement, not accuracy: same library, its own
  FDR). Share of Osprey's phospho precursor-runs DIA-NN also reports at any site, by class q: 61% at <= 1%,
  21% at 1-5%, 14% at 5-10%, 9% above 10%. Osprey finds 88% of DIA-NN's 1,623 at any site, 86% at the same.
  DIA-NN's report is of the whole cohort with `--peptidoforms`, so the counts are not like for like.
* Ambiguity, of 3,330 precursor-runs at class q <= 1%: 92% have more than one possible site, and 44% share
  their apex (within 0.05 min) with a passing isomer. The class counts above are therefore peptidoforms, not
  distinct phosphopeptides, and overstate them.
* Not done: site-determining ions per entry against the full ladder.
* Found on the way, fixed on #5216: generated decoys kept the target's H3PO4-loss ions. Every earlier
  phospho search with a loss library and generated decoys is affected. The effect on counts was not measured.

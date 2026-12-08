# TODO-20261011_osprey_protein_fdr.md

## Branch Information
- **Branch**: `Skyline/work/20261011_osprey_protein_fdr`
- **Base**: `master` (a78f88b5a4)
- **Created**: 2026-10-11
- **Status**: In Progress
- **Module**: `osprey`
- **PR**: [#4823](https://github.com/ProteoWizard/pwiz/pull/4823) (opened 2026-10-11, before the full regression finished, at Nick's request)
- **Checkout**: `I:\git_i\sky_ospreyproteinfdr` (git worktree of `I:\git_i\sky_proteinfdr`)
- **Related**: `TODO-20261009_blib_protein_fdr_pep.md` (found the defect while validating the
  global q-value columns; its uncommitted `OSPREY_EXPERIMENT_*` code is the prototype of this
  fix; it still has to be reverted there before that PR). `TODO-20261002_osprey_peptide_fdr_pep.md` (b636c35466, unmerged:
  second-pass peptide q fix + PEPs; touches `ProteinFdr.cs` too, so whichever lands second merges).

## Objective

Make Osprey's reported (second-pass) protein-group q-values calibrated. Measured with natural
Arabidopsis entrapment in a CarafeSharp library, Osprey reported q = 0 for every group with a
true FDP of 6.7% (Astral) and 3.4% (Stellar) at every cutoff.

Base: master, not PR #4717 (CarafeSharp). #4717 touches only `pwiz_tools/CarafeSharp` and
`scripts/misc`; CarafeSharp was only the tool that built the entrapment library.

## Three defects in the second-pass picked-protein FDR
1. Decoys found as `"DECOY_" + target sequence`. Library decoys (`--decoys-in-library`) are not
   named that way: no decoys at all, every q = 0.
2. Only parsimony groups with a detected target compete.
3. Scored from the second-pass pool, after compaction dropped most losing decoys, so decoy
   proteins look weak. Fixing 1 + 2 alone still gave 6.6% FDP at q <= 0.01 on Astral.

## Fix
- `LibraryProteinScores`: best first-pass score per library protein per side, from
  `<blib-stem>.1st-pass.fdr_experiment.bin` (`ExperimentAggregateScore` of every entry_id,
  targets and decoys, pre-compaction; already a declared SecondPassFDR input, so no new
  artifact and no new relay). Decoys filed under their target's accessions by base id.
- `ProteinFdr.ComputeLibraryPickedProteinFdr`: Savitski picked competition over every parsimony
  group plus every ungrouped library protein, ungated.
- `SecondPassFdrTask.ReadFirstPassProteinScores`: missing/unreadable sidecar is fatal.
- First-pass protein FDR (compaction rescue, protein-compact stratum) unchanged.

## Progress
- [x] Implemented, Release + Debug build, 646/646 unit tests, inspection clean (2026-10-11)
- [x] New unit test `TestLibraryPickedProteinFdr`
- [x] Docs: 08-protein-parsimony.md, DIVERGENCES.md (item 9 + 08 table row)
- [x] Stellar entrapment with the branch exe: 4,143 T / 15 E at q <= 0.01, FDP 0.72%,
      identical to the prototype
- [x] Astral entrapment with the branch exe: 6,787 T / 28 E, 0.82%, identical to the prototype
- [x] regression.ps1 -Dataset Stellar vs golden: only protein_fdr fields move (group_qvalue
      1,296/4,448, best_peptide_score 128, is_target_winner 10); blib projection unchanged
- [x] Refreshed goldens (protein_fdr.tsv only); regression-parallel -Dataset All 48 PASS / 0 FAIL in 48 min (2026-10-11)
- [x] Committed 1af19ebadb, pushed, PR #4823 opened; charts in nickshulman/pr-assets pwiz/4823-protein-fdr
- [ ] /code-review on the branch; address Copilot via /pw-respond 4823
- [ ] Port to Rust osprey (maccoss/osprey) - Mike's call

## Validation data
`D:\GlobalQValueDemo\Entrapment\RESULTS.md`; branch runs in
`D:\GlobalQValueDemo\Entrapment\{astral,stellar}-natural\osprey_project_branch\`, exe snapshot
`D:\test\osprey-runs\_bin\proteinfdr-branch`. FDP from `osprey.protein_groups.tsv` (master has no
blib `Proteins.QValue`); entrapment accession contains `_p_target|`, FDP = 2 E / (T + E).

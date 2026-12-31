# TODO-20261230_carafesharp_modloss.md

## Branch Information
- **Branch**: `Skyline/work/20261230_carafesharp_modloss`
- **Base**: `master` (36eaed8)
- **Created**: 2026-12-30
- **Status**: In Progress
- **GitHub Issue**: [#5213](https://github.com/ProteoWizard/pwiz/issues/5213)
- **Module**: `osprey`
- **PR**: (pending)

## Objective

Give CarafeSharp Carafe's phosphorylation mode, so a predicted library carries H3PO4-loss fragments for
phosphopeptides and those loss channels are fine-tuned on Osprey's own evidence. The developer wants this
for Osprey (2026-12-30: "I want to add the phosphate-loss to CarafeSharp as a PR to pwiz ... I want this
for Osprey to use"), in **one PR** covering prediction and fine-tuning together, and CarafeSharp must keep
bit parity with Carafe's Java and Python.

## Background

Carafe's `-mode phosphorylation` (`py/v2/ai.py`, `ai_pred.py` in the Carafe jar) builds AlphaPeptDeep's
`ModelMS2Bert` with `mask_modloss=False` and loads the `phos` checkpoints (`phospho/ms2_phos.pth`,
`phospho/rt_phos.pth`), so the `modloss_nn` branch runs in forward and in training, and it writes eight
fragment columns: `b_z1`, `b_z2`, `y_z1`, `y_z2`, `b_modloss_z1`, `b_modloss_z2`, `y_modloss_z1`,
`y_modloss_z2`. It also drops phosphopeptides below `-ptm_site_prob` (0.75) or above `-ptm_site_qvalue`
(0.01) from DIA-NN's PTM columns.

CarafeSharp ports general mode only (`docs/02-masking.md`, `docs/08-command-line.md`): `--mode` accepts
`general` alone (`NotSupportedException` otherwise), and the modloss branch exists only so the checkpoint's
keys load - its four columns are exact zeros, and `ModelFineTuner`'s `Ms2Loss` counts those zero columns in
its denominator. The docs record why: the phos checkpoints, `mask_modloss=False` training and the site
filters were deferred because Osprey exported neither neutral-loss ions in the fragment ladder nor site
localization scores. Osprey now predicts and scores H3PO4-loss ions in rescoring, localization and its
predicted blib (`Orion`-side equivalents: `NeutralLosses`, `FragmentNetwork`, `ModificationLocalizer`), so
the evidence the export needs exists.

### Why it matters (measured, SEA-AD pilot, 82 Astral runs)

- H3PO4-loss ions are 28-46% of the signal of DIA-NN's phosphopeptide precursors in these runs.
- Over 201 of those precursors, against the measured spectra: median absolute error in the loss share
  0.030 for a Carafe fine-tuned library against 0.051 for the pretrained model; cosine of square roots
  0.986 against 0.975; the fine-tuned prediction was closer to the measurement in 163 of 201 cases. So
  unmasking the branch is only half of it - the fine-tuning of the loss channels is what closes the gap.
- Caveat for the parity work, not for the design: DIA-NN chose its fragments from Carafe's own library, and
  that Carafe run's training data held loss ions at under 0.1% of signal with none in its held-out test
  set, so part of the gain may not be about phosphate at all.

## Tasks

- [ ] Run AlphaPeptDeep's neutral-loss layer and accept `--mode phosphorylation`: `mask_modloss=False` in
      `ModelMs2Bert`, the `phos` checkpoints in `PretrainedModels`, and the mode argument in
      `CarafeCommandLine`
- [ ] Select and write loss fragments as Carafe does: eight fragment types through
      `Ms2TrainingExample`/`PeptdeepConstants`, `CarafeFragmentSelector`, the TSV `FragmentLossType` column
      and the blib `-loss` suffix
- [ ] Add loss ions and site-localization evidence to Osprey's training export, and the site-probability /
      site-q-value filters Carafe applies
- [ ] Fine-tune the loss channels on that export (`ModelFineTuner.Ms2Loss` with the modloss columns
      unmasked)
- [ ] Parity tests against Carafe's Java and Python: exact fragment m/z, and intensities within the
      existing tolerance (predictions match Python to ~6e-6; initial-library fragment lists identical,
      cosine > 0.99999998)
- [ ] General mode output unchanged: the A/B the CCS work used - same inputs, same library, same Osprey
      results, only timestamps and paths differ
- [ ] `/code-review xhigh` before the PR (repo rule), then a draft PR

## Progress Log

### 2026-12-30
- Branched from `origin/master` at 36eaed8. Issue [#5213](https://github.com/ProteoWizard/pwiz/issues/5213)
  opened with this scope; one PR for prediction and fine-tuning together, at the developer's request.
- Read the Carafe jar's `py/v2/ai.py` and `ai_pred.py` for phosphorylation mode, and CarafeSharp's masked
  modloss branch (`ModelMs2Bert`, `Ms2TrainingExample`, `ModelFineTuner`, `PeptdeepConstants`,
  `CarafeFragmentSelector`). No code changes yet.

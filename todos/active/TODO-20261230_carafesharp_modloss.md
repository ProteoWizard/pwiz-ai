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
`ModelMS2Bert` with `mask_modloss=False` and loads the `phos` checkpoints, so the `modloss_nn` branch runs
in forward and in training, and it writes eight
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

- [x] Run AlphaPeptDeep's neutral-loss layer and accept `--mode phosphorylation`: `mask_modloss=False` in
      `ModelMs2Bert`, the `phos` checkpoints in `PretrainedModels`, and the mode argument in
      `CarafeCommandLine`
- [x] Select and write loss fragments as Carafe does: eight fragment types through
      `Ms2TrainingExample`/`PeptdeepConstants`, `CarafeFragmentSelector`, the TSV `FragmentLossType` column
      and the blib `-loss` suffix
- [x] Add loss ions to Osprey's training export (`--training-export-neutral-loss`, format version 4)
- [ ] Site-localization evidence in the export, and the site-probability / site-q-value filters Carafe
      applies
- [x] Fine-tune the loss channels on that export (`ModelFineTuner.Ms2Loss` with the modloss columns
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
- Correction to the Background above, from the pinned v1 archive itself (SHA-256 `75e6037d...`): **there is
  no `phospho/ms2_phos.pth`.** Its members are `generic/ms2.pth`, `generic/rt.pth`, `generic/ccs.pth`,
  `phospho/rt_phos.pth`, `digly/rt_digly.pth`. peptdeep's `load_installed_models("phospho")` takes
  `generic/ms2.pth` + `phospho/rt_phos.pth` + `generic/ccs.pth`; only its newer `load_phos_models()` wants
  `ms2_phos.pth`. And `generic/ms2.pth.param.yaml` records `mask_modloss: false`, `num_frag_types: 8`,
  `num_modloss_types: 4`, with 21 trained `modloss_nn.*` tensors in the checkpoint. **The phospho MS2 model
  IS the generic one with its branch unmasked** - there is no second MS2 checkpoint to load.
- Commit d668214: the model and the fragment m/z. `ModelMs2Bert` runs `modloss_nn[0](in_x) + hidden_x`
  through the decoder when `mask_modloss` is false (peptdeep reads the INPUT there, not the hidden states);
  `Ms2Model` carries the mode and records it in a saved model's metadata;
  `AlphabaseFragmentMz.Calculate(precursor, includeModloss)` adds alphabase's `calc_modloss_mass` and the
  four modloss columns, forward-filled from each terminus and zeroed where no loss reaches the position;
  `CarafeFragmentSelector` chooses from eight columns and names the loss `H3PO4`.
  - `TestPhosphorylationModePrediction`: all 64 values of `LGGNEQVTR` + `Phospho@T`@8 2+ match peptdeep's
    own unmasked output to 2e-5, and an unmodified peptide's four modloss columns are 0 even unmasked.
  - `TestModlossFragments`: the 28 modloss m/z of `SLSMEEPK` + `Phospho@S`@3 match alphabase exactly, as do
    the nearest-modification cases (`Phospho@T`@8 reaches only b8; `Oxidation@M` carries no loss).
- Commit aac7298: `-mode phosphorylation` end to end. `CarafeMode` enum, `LibrarySettings.Mode` /
  `TrainingSettings.Mode`, `InterpretMode` on the command line (other Carafe modes refused BY NAME, so a
  typo cannot silently predict general mode's library), the eight-column path through
  `LibrarySpectrumBuilder`, and `phospho/rt_phos.pth` for a pretrained AlphaPeptDeep RT model (CarafeSharp's
  default RT model is Chronologer, so this is the `-rt_model alphapeptdeep` path only).
  - `-mode` decides the branch even when the model folder's fine-tune was trained in the other mode; the
    mismatch is logged rather than silently following the model, because the library must hold what the run
    asked for.
  - The mode is left out of the validity key in general mode (`JsonIgnoreCondition.WhenWritingDefault`), so
    every library and model predicted before this change stays current instead of re-predicting.
  - Warning when `-mode phosphorylation` is given with no modification that carries a loss. Only `Phospho@S`
    and `Phospho@T` do at alphabase's default importance level; `Phospho@Y` and `Oxidation@M` do not.
  - `TestPhosphorylationModeLibrary`: the same peptides predicted in both modes with the pretrained model -
    general writes 0 loss fragments, phosphorylation writes 557, TSV `FragmentLossType` and blib
    `-H3PO4` annotation counts agree. (Randomly initialized weights predict nothing above the 1e-4 intensity
    floor in the loss channels, so this test needs the pretrained model.)
  - `docs/02-masking.md` and `docs/08-command-line.md` rewritten for the mode; `--mode` help regenerated.
- Gate after each commit: build 0 warnings / 0 errors, ReSharper inspection clean, all 117 tests pass
  (`Build-CarafeSharp.ps1 -SourceRoot D:/GitHub/maccoss/pwiz-modloss -RunTests -RunInspection`).
- Still open: the training export's loss ions and site-localization evidence, the site-probability /
  site-q-value filters, and fine-tuning the loss channels (`Ms2TrainingExample.FRAGMENT_TYPES` is still 4).
  Carafe's own Java could not be re-read this session (no jar on this machine), so two things are assumed
  rather than confirmed: that its HashMap tie-break keys over eight columns the way the generalized
  `row * columns + k + 1` does, and that it writes `H3PO4` as the loss name.
- **Third commit (cce6a24), the fine-tune**: the loss channels train.
  - `Ms2TrainingExample` carries four OR eight fragment columns, inferred from the array length against the
    peptide, so an export without the loss ions still reads as it did.
  - `Ms2Metrics.FillObserved` takes the model's `MaskModloss`. In general mode the four absent columns are
    zero targets counted in the denominator (Carafe parity, unchanged); with the branch running they are
    masked OUT, because an export without loss ions is no evidence of absence and training the channels
    towards zero would undo the pretrained model.
  - `-mode` reaches the fine-tune through `FineTuneOptions.MaskModloss` and `ModelTrainer`, so the model it
    saves predicts in the mode it trained in.
  - `TestModlossTrainingColumns`: a four-column and an eight-column example under both modes.
- **Fourth commit (pending), Osprey's export**: the loss ions are measured.
  - `FragmentLadder.Build(..., includeNeutralLoss)` widens to eight slots a position - alphabase's modloss
    column order - for a peptide carrying a phosphorylation, and only for one: a record's width is its own
    (`TypesPerPosition` = `n_slots / (L - 1)`), so a non-phospho peptide in the same file keeps four slots
    and pays nothing. The loss m/z follow alphabase's nearest-modification forward fill, so a prediction's
    columns and these slots describe the same ion.
  - `SlotOf(annotation, length, typesPerPosition)` maps an H3PO4 library annotation onto its loss slot;
    every other neutral loss still has no slot. `TrainingEvidence` is otherwise slot-generic, so the ladder
    was the only input that had to change - the XIC extraction, flags and polish follow.
  - `--training-export-neutral-loss`, through `TrainingExportConfig.IncludeNeutralLoss`, the one command's
    tuning search, and `PerFileRescoreTask`'s validity key (`loss=`), so an export written without the loss
    ions is not reused for a run that asks for them.
  - `TrainingExportParquet.FORMAT_VERSION` 4; versions 1-3 still read. The per-ion arrays are blobs, not
    parquet lists, so a per-row width needed no writer change - only `RequireLadder`, which now accepts
    either width.
  - CarafeSharp's `OspreyMaskingPolicy` reads the stride from the record instead of assuming four, so a
    loss ion is masked by the rules of the ion it comes from, at that ion's own ordinal.
  - `TrainingEvidenceTest.AssertNeutralLossIonsAreMeasured` pins every lossless m/z, flag and apex intensity
    of a phosphopeptide EQUAL between the two widths - the loss slots change nothing about the four.
  - `FragmentLadderTest.TestNeutralLossLadder`, `OspreyMaskingPolicyTest.TestNeutralLossSlots`;
    `docs/22-training-export.md` (The neutral-loss slots), `docs/20-command-line.md`.
  - Osprey's help pages (en, ja, zh-Hans) regenerated by `TestCommandLineHelpDocumentation`.

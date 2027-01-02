# TODO-20261230_carafesharp_modloss.md

## Branch Information
- **Branch**: `Skyline/work/20261230_carafesharp_modloss`
- **Base**: `master` (rebased onto d48d755 before the PR)
- **Created**: 2026-12-30
- **Status**: PR open, review requested from Brendan
- **GitHub Issue**: [#5213](https://github.com/ProteoWizard/pwiz/issues/5213)
- **Module**: `osprey`
- **PR**: [#5216](https://github.com/ProteoWizard/pwiz/pull/5216)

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
      applies. Not cosmetic: the reference run used `-ptm_site_prob 0.75 -ptm_site_qvalue 0.01`, so a
      CarafeSharp fine-tune from its OWN search would train on a different set of phosphopeptides than
      Carafe did. `InterpretMode` now warns when a command line carries them
- [ ] CarafeSharp reads a DIA-NN search directly (`report.parquet` + spectra), so it can build a phospho
      model from the same search without Carafe preparing the training tables first
- [x] Fine-tune the loss channels on that export (`ModelFineTuner.Ms2Loss` with the modloss columns
      unmasked)
- [x] Parity tests against Carafe's Java and Python: all 8 full-size comparisons pass on Stellar/cpu
      after the change (`Compare-CarafeParity.ps1`, 2026-12-30), `TestFineTuneMatchesCarafe` and
      `TestFragmentMzMatchesCarafe` among them. These pin GENERAL mode against Carafe 2.2.0.
- [x] Phosphorylation-mode parity against a real Carafe phospho run. Carafe 3.0.0.20261106 IS installed
      (`%LOCALAPPDATA%\Carafe`), and its SEA-AD run is at
      `U:\2026-05-SEA-AD-Pilot-MTG\Carafe-phos\carafe_library` - an earlier note here saying no jar on
      this machine runs phospho mode was wrong. `TestPhosphoFineTuneMatchesCarafe`
      (`CARAFESHARP_CARAFE_PHOSPHO`) fine-tunes on that run's own training tables and compares:
      the held-out split is exactly Carafe's (856 spectra, 73,608 fragment values to 1e-12, all eight
      columns), and the unmasked pretrained MS2 model scores what Carafe reports for it -
      PCC 0.9562, COS 0.9591, SA 0.8174, SPC 0.8504, identical to 2e-4
- [x] General mode output unchanged: the Stellar regression PASSES against the committed golden at
      1e-9 (2026-12-30), modes 1, 1c, 4, streamed join and 6, with the CarafeSharp parity run above
- [x] `/code-review xhigh` before the PR (repo rule), then a draft PR - 11 findings, 1 real defect

## Progress Log

### 2026-12-31
- `/code-review xhigh` over the four commits returned 11 findings; each was verified against the code
  rather than applied. One real defect, introduced by this branch's own `Ms2Metrics.FillObserved` fix:
  `OspreyMaskingPolicy.Apply` picks its top slot over EVERY slot and divides all intensities by it, so a
  general-mode fine-tune reading a `--training-export-neutral-loss` export would normalize a phosphopeptide
  to an H3PO4 loss peak and then train only the four lossless columns - that spectrum entering the loss
  scaled to ~0.4 while every other spectrum reaches 1.0 - and `RequireTopIonValid` could reject the whole
  spectrum over a masked loss ion general mode does not train. Fixed by narrowing at the source:
  `TrainingRecord.WithoutNeutralLoss()` hands a masked run the four-slot record it would have had, so the
  top ion, the divisor and the gates are computed over what the run actually trains.
  `OspreyMaskingPolicyTest.TestNarrowedToLossless` pins 0.4 wide and 1.0 narrowed.
- Also acted on: `-mode phosphorylation` now warns that `-ptm_site_prob` / `-ptm_site_qvalue` are unported
  (the mode was refused before this branch, so the silence was unreachable, and the compatibility preamble
  claiming Carafe ignores them too was false for exactly this mode); phospho mode over an export written
  without the loss ions warns instead of saving a model claiming phospho mode with untrained channels;
  stale text corrected (the `slot_order` footer, the `4 * (L - 1)` contract comments, "three settings",
  the missing `.Designer.cs` property, and a comment claiming Osprey reads `-H3PO4` back from a .blib -
  `BlibLoader` ignores `RefSpectraPeakAnnotations` and types every peak from m/z).
- Rejected one finding: widening `FragmentLadder.IsPhospho`'s 0.001 Da fallback to 0.01 Da would type
  Sulfo (79.95682, 0.0095 from phospho's 79.96633) as Phospho. Left at 0.001.
- Making `FragmentTyping` loss-aware so Osprey types a loss peak it loads from a .blib is NOT in this PR:
  it changes the search path and needs its own regression evidence. The corrected comment records what
  the loader does today.
- Gates after the fixes: CarafeSharp 118/118, Osprey 686/686, both inspections clean. Rebased onto
  d48d755 (Skyline UI only, no overlap) and confirmed both solutions build, then pushed and opened
  [#5216](https://github.com/ProteoWizard/pwiz/pull/5216) as a draft.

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
- **Verification after the export commit (fbbc5ab)**:
  - CarafeSharp 118/118, inspection clean. Osprey 686/686, inspection clean (0 issues).
  - The Stellar regression passes against the golden at 1e-9. Its own internal build fails on this
    machine - it drives VS 2022's MSBuild 17.14, below the 18.0 the .NET 10.0.404 SDK needs - so build
    Release with the Osprey wrapper first and pass `-NoBuild`.
  - The full-size Carafe parity comparison on Stellar/cpu: OVERALL PASS, 8 of 8 against Carafe 2.2.0.
  - A late defect found and fixed while writing this up: a GENERAL-mode fine-tune reading an export that
    carries loss ions would have taken those ions as targets for channels the masked branch holds at
    exactly zero - a residual in every batch with a phosphopeptide, and no gradient that could answer it.
    `Ms2Metrics.FillObserved` now reads only the four lossless columns when the branch is masked.
  - Python patches written with `utf-8-sig` had added a UTF-8 BOM to 19 files; Osprey's
    `CodeInspectionTest.TestNoUtf8Bom` caught it. All stripped back to match master.
- Carafe's `-ptm_site_prob` / `-ptm_site_qvalue` filters are still unported, as `docs/02-masking.md`
  already records. CarafeSharp's training set comes from Osprey's export (`OspreyTrainingSet`), with no
  DIA-NN report in the path, so there are no PTM columns to filter on. I briefly rewrote that doc and
  this task around what Osprey would need first (2026-12-31); the goal is the loss-fragment port, so
  both are back as they were and the task is left standing.

### 2026-12-31: phosphorylation parity against a real Carafe phospho run

The developer asked to confirm CarafeSharp builds the same phosphopeptide library as Carafe, trained on
the same DIA-NN search, and to keep that work in this PR: "The PR is meant to add phosphopeptide
predictions to CarafeSharp. It isn't possible without doing a parity check with Carafe. Anything
necessary for that must be in the PR."

The reference is Carafe 3.0.0.20261106's SEA-AD run, `U:\2026-05-SEA-AD-Pilot-MTG\Carafe-phos\carafe_library`
(`-mode phosphorylation -ptm_site_prob 0.75 -ptm_site_qvalue 0.01 -rt_backend rtfoundation`, NCE 27,
Astral). Carafe leaves its whole training set there, so CarafeSharp trains on Carafe's own - the same
search, the same site filtering, the same masked intensities - and only the model and the prediction
are left to differ. Training it from an Osprey search instead would compare two different training sets,
because the site filters are not ported.

- `TestPhosphoFineTuneMatchesCarafe` (`CARAFESHARP_CARAFE_PHOSPHO`): the held-out split is exactly
  Carafe's (856 spectra, 73,608 fragment values to 1e-12, eight columns), the unmasked pretrained model
  scores what Carafe reports to 2e-4, and a full fine-tune (`CARAFESHARP_FINETUNE_FULL=1`, 30 min CPU)
  reaches PCC 0.9764 COS 0.9777 SA 0.8653 SPC 0.8847 against Carafe's 0.9766 / 0.9777 / 0.8652 / 0.8841.
- `TestPhosphoPredictionMatchesCarafe`: predicting from that run's own weights, 4,086 precursors and
  214,288 values over eight columns, max |diff| 2.388E-004. Split by precursor (the developer asked for
  it, 2026-12-31), which is the sharpest result here:

  | Class | Precursors | Lossless max | Lossless p99.9 | Loss max | Loss p99.9 |
  |---|---|---|---|---|---|
  | Without phospho | 2,293 | 5.75E-005 | 2.40E-005 | **0.000E+000** | 0.000E+000 |
  | With phospho | 1,793 | 1.24E-004 | 3.33E-005 | 2.39E-004 | 3.05E-005 |

  Every non-phosphopeptide's four loss columns match Carafe EXACTLY - 61,404 values, difference zero,
  not within a tolerance. That is alphabase's importance gating confirmed against real Carafe output,
  and it means phosphorylation mode leaves a non-phosphopeptide's spectrum untouched. For the
  phosphopeptides the loss columns are no worse than their own lossless ions (2.39E-004 vs 1.24E-004
  max; 3.05E-005 vs 3.33E-005 at p99.9), so the branch predicts as well as the rest of the model.
  Phosphopeptides do differ about twice as much as non-phosphopeptides on LOSSLESS ions - not the
  branch leaking, since `ModelMs2Bert` computes the lossless output first and only concatenates the
  modloss output to it, so unmasking cannot touch those columns.
- That is looser than the 1.5E-005 the pinned Carafe 2.2.0 references meet, so the GENERAL-mode Carafe 3
  run on the same data was measured as a control: 1.284E-004, four columns, no loss branch. The error is
  spread across all eight columns (worst lossless 1.244E-004), so it is the Carafe build, not the
  neutral-loss branch - CarafeSharp predicts through libtorch 2.10 and Carafe through torch 2.5.1.
  `CARAFE3_MS2_MAX_DIFF` records this; the pinned references keep the tight bounds.

Three defects fixed, each silent in a phospho run:

- `CarafeTrainingDirectory` read exactly four fragment columns, so a Carafe phospho training folder lost
  its loss channels and would have trained the branch on nothing. Reader and writer now take the width
  from the file.
- `CarafeFineTuneParityTest.ReadFragmentValues` did the same to the held-out dump.
- `-rt_backend` was refused outright, so no Carafe 3 command line parsed. It is now a compatibility
  option that warns when it names a backend CarafeSharp has no equivalent for.

Not compared, and said so rather than hidden: RT. Carafe used its RT foundation network, which CarafeSharp
has no loader for, and whose held-out split is not even the same size (1009 rows where the shared split
caps at 1000). `ReadsSameRtRows` skips RT for such a run and logs why.

Worth carrying forward: that training set holds only 176 phosphopeptide PSMs of 31,376 - unenriched brain,
matching Orion's note that SEA-AD has few confident phosphopeptides - so the loss channels were fine-tuned
on a thin slice.

### 2026-12-31: the local Osprey gates, in place of TeamCity

Neither the developer nor this session can trigger the TeamCity Osprey Perf/Regression config
(no TeamCity access, no MCP tools for it), so the two local stand-ins were run instead. Both green.

- `regression-parallel.ps1 -Dataset All`, after a Release build through `Build-Osprey.ps1`:
  **49 PASS / 0 FAIL / 0 SKIP in 01:22:22**, both lanes exit 0 - Stellar 5 legs, StellarLibDecoy 18,
  StellarGenDecoyEntrap 12, Astral 14. Output byte-identical to the committed goldens at 1e-9, so the
  phospho work changes nothing in general mode at real-data scale.
- `Test-PerfGate.ps1 -Dataset Stellar`: **PASSED**, total median delta -0.8% (per-rep +2.9, -0.9, -0.8),
  stage1to4 -1.0% (+3.1, -1.0, -1.0). The per-rep deltas disagree in sign, which is noise, not a
  regression. This was worth running rather than assuming: `FragmentLadder.SlotOf` and `IonTypeOf` are
  in the per-fragment scoring inner loop and this branch turned their compile-time `TYPES_PER_POSITION`
  arithmetic into a variable `typesPerPosition` multiply, plus a second modulo in `IonTypeOf`. It costs
  nothing measurable.

The gate had no baseline to compare against - `C:\proj\pwiz-perfbase` did not exist on this machine -
so it was created as a detached worktree at `d48d755`, which is `origin/master` and exactly this
branch's merge base. Keep it: the gate needs it, and advancing it is a deliberate, reviewed step.

A note for anyone reading the diff: `git diff master...HEAD` in the worktree is misleading, because the
local `master` ref is stale at `a030342`. Against `origin/master` the branch is 63 files, +2,329 / -201.

### 2027-01-01: Osprey decoys kept the target's H3PO4-loss ions

Found while starting the localization work. Osprey typed library peaks as primary b and y ions only, so a
phosphopeptide's loss peaks were Unknown, and decoy generation copies an Unknown peak at the target's m/z: the
decoy was scored on its target's real loss ions. Every library format was affected on every load, a `.tsv`
included, since the stated labels are replaced by Osprey's typing. It predates this PR, but a phospho library
from this PR is what exposes it.

- Loss ions of a pS/pT peptide are now typing candidates beside the primary ions. All 43,376,211 peaks of the
  Carafe phospho library are typed (9.1M were not before); 4,445 get another ion than the library states.
- A decoy loss ion the permutation leaves without the site (11.6% of them) takes the H2O loss instead.
- A `.blib`'s summed phosphorylation and N-terminal modification is recognized on the first residue.
- Reader versions are 6, so older scores and derived libraries are rebuilt.
- Two `/code-review` passes. Left as they are, and documented: typed losses count in the consecutive-ion and
  hyperscore features, for targets and decoys alike; N-terminal modifications outside `UniMod.Match`'s list.

Gates on `6653935`: regression All 49 PASS / 0 FAIL, unit tests 687/687, inspection clean. The perf gate on
`9d80c9f` (documentation only after that) was -0.5% in total on Stellar. The three regression libraries hold no
phospho and no loss rows. Five SEA-AD runs search cleanly with the phospho library; the numbers are in
`TODO-20270101_ptmLocalization.md`.

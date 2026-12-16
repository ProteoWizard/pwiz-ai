# TODO-20261215_european_localization.md

## Branch Information
- **Branch**: `Skyline/work/20261215_russian_localization` (2026-12-16: the de/fr/es commits were
  pushed onto the Russian branch at Nick's request; the european_localization branch was deleted)
- **Created**: 2026-12-15
- **Status**: In Progress
- **Module**: `skyline`
- **GitHub Issue**: (none)
- **PR**: [#5157](https://github.com/ProteoWizard/pwiz/pull/5157) (shared with Russian)

## Objective

Add German (`de`), French (`fr`) and Spanish (`es`) translations the same way Russian was added
(TODO-20261215_russian_localization.md): Claude drafts for native-speaker review, imported as
`Needs Review:New resource`, plus the three languages in every language list. Also finish
sourcing every entry of `pwiz_tools/Skyline/Translation/Terminology/TrickyTerminology.md`.

## Done

- Glossaries `pwiz_tools/Shared/Translation/glossary.{de,fr,es}.tsv` (429 / 375 / 408 terms,
  conventions in the leading `#` lines).
- Language lists: ResourcesOrganizer scripts, SkylineTester (German and Spanish checkboxes),
  LocalizedResourcesTest, CodeInspection, help-page test, Osprey tests and console encoding,
  SkylineBatch, PeptideToMoleculeTextMapper, error prefixes `Fehler:` / `Erreur :` in
  CommandStatusWriter and SkylineRunner. FindLanguages skips `fr` when `fr-FR` is listed.
  WatersConnectMethodExportTest and FilterClauseSerializerTest.TestToFilterString use Turkish
  instead of French as the untranslated culture. Built and tested (CodeInspection,
  TestToFilterString, TestFilterClauseSerializer, TestWatersConnectExportMethodDlg,
  TestLocalizedResources). Commit 5a4dff03a1 (local).
- Drafted all 9,688 strings in each language (72 drafting subagents, 24 chunks per language),
  every chunk 0 hard errors in the validator. Imported 2026-12-16: 334 `.de.resx`, 335 `.fr.resx`,
  335 `.es.resx`. Strings equal to the English (333 es, 403 de, 385 fr) stay untranslated.
  French gets U+00A0 before `: ; ! ?` and inside « », including the prefix: TestLocalizedResources
  builds it from the localized colon, so the French error prefix is `Erreur\u00A0:` (code uses
  the escape; CodeInspection rejects a raw U+00A0).
- Consistency pass per language (de 83 rows, fr 217, es 112 changed; decisions in
  `consist-<lang>/decisions.md` in the session folder). Re-imported; TestLocalizedResources and
  CodeInspection pass. Commit 1a636536cc (local). Blank / Double blank: Nullprobe / Leerprobe,
  Blanc / Double blanc, Muestra cero / Doble blanco.
- Terminology research finished for all six languages (`terms-<lang>.json` and
  `terms-<lang>-summary.md` in the session folder) and merged into TrickyTerminology.md
  (300 footnotes; daggers: ru 6, ja 12, zh-Hans 3, fr 2, es 5, de 6).
- Help pages `Documentation/Help/{de,fr,es}` recorded for Skyline and Osprey; help-page tests
  pass. Commit 8dc955d81c (local).
- Feature preview "Localized Skyline" 26.1.2.350 (from 8dc955d81c, unsigned) published 2026-12-16:
  https://proteome.gs.washington.edu/~nicksh/SpecialSkylines/FeaturePreviews/Localized%20Skyline.html
  Same recipe as TODO-20261208_PeakImputationForms.md: temporary ProductName / InstallUrl in
  app.config, `Executables/Installer/build.ps1`, copy the 6 files from `bin/installer` (.json last), revert.
- Test.dll passes under fr-FR (452 tests), de-DE (450) and es-ES (450), 2026-12-16.

## Remaining

- [ ] Possible duplicate access keys on tabbed dialogs (Refine, Tool Options, Build Library,
      Export Method, Peptide/Transition Settings) and es Edit menu 7002/7015: check in the UI.
- [ ] Shared resources with two meanings need splitting in code: "Report" (69), "Target" (314),
      "{0} Peptides" (2028); de 9222 appends " Results" in code ("Peptid Ergebnisse").
- [ ] Osprey lists message languages as "en, ja, zh-Hans" (row 5945): add ru, de, fr, es.
- [ ] TestFunctional / TestTutorial under fr-FR (the nightly culture, now translated), de-DE,
      es-ES; read the product output in each language.
- [ ] The terminology research found the shipped ja and zh-Hans Blank / Double blank reversed, zh-Hans 分用 for
      Demultiplex and "<解决权力>" for resolving power: fix in the ja / zh-Hans resources.
- [ ] English source bugs found while drafting (typos, en-dash CLI flags in the command-line
      help, "Log" shared by a button and an axis prefix, "Target" shared by two meanings):
      listed in the session notes; fix in a separate change.
- [ ] Update translation docs and the proteowizard-translation skill that say the targets are
      ja / zh-Hans only (once the Russian PR merges), and Run-Tests.ps1's -Language help.

## Session notes

Working files (drafts, validator, converter, per-chunk notes and conflicts):
`ai/.tmp/sessions/20261215-delocalize/` (`coordinator-notes.md`, `out/<lang>/`, `check.py`,
`to_csv.py`). Night timeline: `ai/.tmp/night-session-budget-20261215.md`.

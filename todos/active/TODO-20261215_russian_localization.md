# TODO-20261215_russian_localization.md

## Branch Information
- **Branch**: `Skyline/work/20261215_russian_localization`
- **Base**: `master`
- **Created**: 2026-12-15
- **Status**: In Progress (draft PR)
- **Module**: `skyline`
- **GitHub Issue**: (none)
- **PR**: [#5157](https://github.com/ProteoWizard/pwiz/pull/5157) (draft)

## Objective

Add Russian (`ru`) as a third translated language beside Japanese and Chinese: a `.ru.resx`
satellite for every resource set ResourcesOrganizer covers, and Russian in the language lists
of SkylineTester, the tests and the translation pipeline.

## Done

- Drafted 9,631 strings with Claude (20 drafting subagents, one consistency pass), imported
  through `ImportLocalizationCsvFiles.bat` as `Needs Review:New resource`: 335 `.ru.resx` files
  across Skyline, the shared libraries, Osprey and CarafeSharp. 238 strings deliberately stay
  English (identifiers, tokens, names). Confidence: 8,490 high, 1,137 medium, 4 low.
- The drafting brief, drafts, validator and reviewer CSV were session working files on the
  first computer and are not in either repo. Everything needed to continue is in the
  branch: the `.ru.resx` files are the drafts, and the terminology files below record the
  decisions.
- SkylineTester: Russian checkbox on the Tests tab (two-column language box), `ru` in the
  language-name map, forms-tab resx lookup. TestRunner needs no change: `FindLanguages`
  discovers `ru` from the satellite folder.
- `Ошибка:` added to `CommandStatusWriter.ERROR_PREFIXES` and SkylineRunner's `ErrorChecker`;
  `ru` added to LocalizedResourcesTest, CodeInspection's error-prefix check,
  PeptideToMoleculeTextMapper, HelpDocumentationContentTest and Osprey's language lists.
  Osprey switches the console to UTF-8 for `ru` too.
- Recorded `Documentation/Help/ru` for Skyline and Osprey; `--culture` help now lists `ru`.
- ResourcesOrganizer: import added for `localization.ru.csv`, export includes `ru`;
  `UpdateResxFiles.bat` leaves `ru` out until `LastReleaseResources.db` has it.
- Fixed a ResourcesOrganizer import bug found by LocalizedResourcesTest: a CSV record shared by
  several files (no Name) matched typed values too, turning DockStyle `None` into `Нет`.
  Unit test `TestImportLocalizationCsvSkipsTypedValues`.

- Fixed duplicate Russian menu mnemonics (TestKeyboardShortcutHelp) and a test that asserted
  on English text (TestLibraryBuild).
- Fixed a real bug found in Russian: the transition list column-select dialog labeled the
  Spectrum Filter column with a resource the small-molecule reader never accepted, so any
  translation of it broke the paste (TestSpectrumFilterImportError). The same fix for master,
  before ja / zh-Hans translate that string, is committed on
  `Skyline/work/20261215_spectrum_filter_header` (local only, not pushed, no PR yet).
- Terminology checked against Russian literature (IBMC and MSU theses, ЖАХ, Цитология, the
  Russian Ekman et al.): 393 strings revised. Targets «Целевые объекты» (not «Мишени»),
  prediction «предсказание», fold change «кратное изменение», missed cleavage «пропущенный
  сайт расщепления», FDR «доля ложноположительных идентификаций», Da «Да», injection «ввод
  пробы», dwell time «время накопления сигнала», compensation voltage «компенсирующее
  напряжение», search engine «поисковая система».
- `pwiz_tools/Shared/Translation/glossary.ru.tsv`: 228 Russian terms with sources and quotes.
- `pwiz_tools/Skyline/Translation/Terminology/TrickyTerminology.md`: 50 hard terms with
  Skyline's meaning, shipped ru / ja / zh-Hans, and researched fr / es / de recommendations.
  Every researched entry links to the page or passage of its source and has a footnote with
  the evidence. It is the source of truth for these terms (the TSV was removed).
- Blank / Double blank: Skyline's Blank is a "zero" standard (internal standard, no analyte),
  which bioanalytical guidelines call a zero sample; their "blank" is Skyline's Double blank.
  Russian now follows the EAEU rules: Blank «Нулевой образец», Double blank «Холостой
  образец». Same trap in every language (see TrickyTerminology.md).
- Screenshots on the PR (hosted in pr-assets, `pwiz/5157-russian-localization/`).

## Tests run

- TestLocalizedResources, TestDisplayLanguage, CodeInspection, the three help-documentation
  tests: pass.
- Osprey: all 679 tests pass under `ru-RU`.
- ResourcesOrganizer tests: new test passes; `TestEnglishTextChanged` fails on master too.
- After the terminology and Blank changes: TestLocalizedResources, CodeInspection,
  TestKeyboardShortcutHelp and the three help-documentation tests pass in ru and en; Osprey
  679/679 under ru-RU.
- Test.dll, TestData.dll and TestFunctional under `-Language ru` (before the terminology
  changes): the only failures also fail in English on the first computer (console import and
  Thermo .raw tests, TestMixedSrmPrm, TestOptimization, TestLibraryBuild modifications,
  TestPasteMolecules hangs). Worth re-running on a computer where they pass in English.

## Remaining

- [ ] Re-run Test.dll / TestData.dll / TestFunctional under `-Language ru` after the
      terminology changes, ideally on a computer where the environmental failures above pass.
- [ ] Forms in Russian use the English layout; longer labels clip (Transition Settings cuts
      the colon after «Компенсирующее напряжение», tab strips need scroll arrows).
- [ ] Native-speaker review of the drafts. Regenerate a reviewer CSV with ResourcesOrganizer
      (`GenerateLocalizationCsvFiles.bat`); record decisions in `glossary.ru.tsv` and, for the
      hard terms, in TrickyTerminology.md.
- [ ] Terms with no Russian source, held for reviewers: run (прогон vs анализ), protein group
      (группа белков vs белковая группа), peak picking, MS1 filtering, centroided / profile,
      demultiplex, isotope dot product.
- [ ] Shipped ja / zh-Hans renderings that look wrong, listed in TrickyTerminology.md
      ("Shipped renderings to check"): zh Imputation 划定, zh protein group 蛋白质组 in
      glossary.tsv, zh Normalized area 校准后面积, ja missed cleavages inconsistent, and the same
      Blank / Double blank question for ja / zh.
- [ ] Spectrum Filter master fix: push `Skyline/work/20261215_spectrum_filter_header` and open
      a PR when Nick says (it lives only on the first computer; if lost, re-apply commit
      76d705a4ec from this branch without the `.ru.resx` change).
- [ ] More sources: subscription journals (Масс-спектрометрия, eLIBRARY.ru, Annales de
      Biologie Clinique, J Lab Med) need university access; several open repositories
      (CyberLeninka, TDX, Dialnet, Mainz/Kiel theses) block automated reading anywhere.
- [ ] Add `ru` to `LastReleaseResources.db` at the next release, then to `UpdateResxFiles.bat`.
- [ ] Osprey `--culture` help text still says "(en, ja, zh-Hans)".
- [ ] Translation docs (`ai/docs/translation-*.md`) still say ja / zh-Hans only.

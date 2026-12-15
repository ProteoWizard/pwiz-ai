# TODO-20261215_russian_localization.md

## Branch Information
- **Branch**: `Skyline/work/20261215_russian_localization`
- **Base**: `master`
- **Created**: 2026-12-15
- **Status**: In Progress (draft PR)
- **Module**: `skyline`
- **GitHub Issue**: (none)
- **PR**: (pending)

## Objective

Add Russian (`ru`) as a third translated language beside Japanese and Chinese: a `.ru.resx`
satellite for every resource set ResourcesOrganizer covers, and Russian in the language lists
of SkylineTester, the tests and the translation pipeline.

## Done

- Drafted 9,631 strings with Claude (20 drafting subagents, one consistency pass), imported
  through `ImportLocalizationCsvFiles.bat` as `Needs Review:New resource`: 335 `.ru.resx` files
  across Skyline, the shared libraries, Osprey and CarafeSharp. 238 strings deliberately stay
  English (identifiers, tokens, names). Confidence: 8,490 high, 1,137 medium, 4 low.
- Brief, glossary, validator, drafts and the reviewer CSV (low/medium first) are in the session
  work folder, not committed: `brief-ru.md`, `localization.ru.review.csv`.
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

## Tests run

- TestLocalizedResources, TestDisplayLanguage, CodeInspection, the three help-documentation
  tests: pass.
- Osprey: all 679 tests pass under `ru-RU`.
- ResourcesOrganizer tests: new test passes; `TestEnglishTextChanged` fails on master too.

## Remaining

- [ ] Run Test.dll / TestData.dll / functional tests under `-Language ru` and fix failures.
- [ ] Look at forms in Russian: `.ru.resx` carries text only, so forms use the English layout
      and longer Russian labels may clip.
- [ ] Native-speaker review of the drafts (reviewer CSV); record decisions in a Russian glossary.
- [ ] Add `ru` to `LastReleaseResources.db` at the next release, then to `UpdateResxFiles.bat`.
- [ ] Osprey `--culture` help text still says "(en, ja, zh-Hans)".
- [ ] Translation docs (`ai/docs/translation-*.md`) still say ja / zh-Hans only.

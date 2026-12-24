# TODO-20261223_new_document_default_settings.md

## Branch Information
- **Branch**: `Skyline/work/20261223_new_document_default_settings`
- **Base**: `master`
- **Created**: 2026-12-23
- **Status**: Completed
- **GitHub Issue**: none
- **Module**: `skyline`
- **PR**: [#5188](https://github.com/ProteoWizard/pwiz/pull/5188) (merged 2026-12-23)

## Objective

Make `--new` start from Skyline's default settings instead of the user's current settings
(`Settings.Default.SrmSettingsList[0]`), in both `SkylineCmd` and the `RunCommand` of the JSON tool service.

## Why

* Tools which run `SkylineCmd --new` got results which depended on the settings the user last used.
* A FragPipe user reported `SkylineDailyRunner` hanging. Their current settings contained a spectral library.
  `CommandLine.NewSkyFile` built the document from those settings without `ConnectDocument`, so the library never
  got its file and `WaitForDocumentLoaded` waited forever. `--in` does not hang: `OpenSkyFile` connects the document
  and prints a warning for a missing library.

This was first written on 2026-10-08 but never committed. It was rebuilt on current master on 2026-12-23, when the
hang was reproduced again with the old line put back.

## What changed

- [x] `CommandLine.NewSkyFile` uses `SrmSettingsList.GetDefault()`
- [x] `SkylineWindow.NewDocument(bool, SrmSettings)` overload, used by `JsonToolServer` with the default settings.
      File > New still uses the user's current settings.
- [x] Help text for `--new` in English, Japanese and Chinese, and the regenerated help pages
- [x] Description of `startSettings` in the connector's `skyline_new_document`
- [x] `ConsoleNewDocumentDefaultSettingsTest`; `TestJsonToolServerSettings` updated to the new behavior

## Remaining

- [x] TeamCity passed. Copilot had no open issues. No human review.
- [ ] Japanese and Chinese help text checked by a reader of those languages
- [ ] Release note: a `--new` script which relied on the user's current settings now produces a different document
- [ ] The AI Connector ZIP was not rebuilt, because #4546 also changes it. The new description ships with the next
      rebuild.
- [ ] #4546 moves the new-document code of `RunCommand`; whichever PR merges second must keep `GetDefault()`

## Not included

The October work also had an `IJsonToolService.NewDocument(uiMode, startSettings, discardChanges)` method for the
connector to call instead of `RunCommand --new`. That would be a separate change.

## Progress Log

### 2026-12-23

Full Debug build and the enabled command-line, connector and help tests pass, including CodeInspection. The new test
fails with the old code: the first half on the settings, and the library half by hanging.

### 2026-12-23 - Merged

PR #5188 merged as commit 0e0ea6f4e9. `--new` starts from the default settings in `SkylineCmd` and `RunCommand`.
The unchecked items above are follow-ups: checking the Japanese and Chinese help text, and the release note. #4546
carries the same change and the rebuilt connector ZIP.

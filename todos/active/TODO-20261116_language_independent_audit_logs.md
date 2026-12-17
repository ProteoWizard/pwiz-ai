# TODO-20261116_language_independent_audit_logs.md

## Branch Information
- **Branch**: `Skyline/work/20261116_language_independent_audit_logs`
- **Base**: `master`
- **Created**: 2026-11-16
- **Status**: In Progress
- **PR**: (none yet; branch pushed through `df73091cae`)
- **Needed by**: PR #5157 (Russian, German, French, Spanish translations). Plan: land this as its
  own PR first, then merge master into #5157

## Objective

Tutorial audit logs (`TestTutorial/TutorialAuditLogs/<lang>/<Test>.log`, en/fr/tr/ja/zh)
should be producible and verifiable from a run in ANY one language. Entries are stored
language-neutral; each language's log is rendered from them. Only a test that genuinely does
something different per language may opt out (`AuditLogIsLanguageSpecific`).

## Design

- **Harness** (`TestUtil/TestFunctional.cs`): every logged entry is rendered under each of
  en-US, fr-FR, tr-TR, ja, zh-Hans (`LocalizationHelper.CallWithCulture`) into
  `AuditLog/<lang>/`; verify compares all five (reports every differing language, shows the
  diff for the running one); record mode writes all five.
- **Tokens** (new parse indices in `ParseStringType`, single digit so 9 is the last):
  - 7 `number`: invariant decimal, shown in the display culture's format, unquoted
  - 8 `format`: `{8:<base name minus "pwiz.">:<key>|arg|arg}` resource string + args; args are
    log text (may nest tokens); `\` escapes `\ | { }`; runs to first unescaped `}`
  - 9 `list`: items joined with the display culture's CSV separator
- Builder `pwiz.Common.SystemUtil.AuditLogFormat` (CommonUtil, usable from Common);
  parser/renderer `Model/AuditLog/AuditLogTokens.cs` (resolves resources in Skyline, Common,
  CommonUtil, BiblioSpec assemblies by manifest name; tries each assembly with the base name).
- `Model/LabelFormat.cs`: DISPLAY vs AUDIT_LOG formatting for labels shared by tree and log
  (transition, precursor, peptide, custom molecule, spectrum filter).
- `[Track(logValueProperty: ...)]`: a sibling property supplies the logged value for a
  property whose value is localized text (filter operation, optimization, decoy method, ion
  range, score type, view name, IM units).
- `AuditLogTokens.FromLocalizedText`: reverse lookup of a current-language resource string,
  used where only the text is at hand (feature calculator names, form headers fallback).
- Old Skyline shows unknown tokens raw ({7:..}) for entries written by this version; accepted
  by Nick 2026-11-16. `en_expanded`/`en_extra_info` stay plain English.

## Done
- [x] Harness: render/verify/record all languages
- [x] Leak inventory (41 sites) and fixes: transition list paste (numbers, separators,
      column names, counts), node labels (m/z, rank, precursor, loss, charge separator),
      RoundDecimal/picked peak times, MessageInfo doubles, custom molecule names, peptide
      "missed", tool service, decoys, explicit mods, filter ops, MzTolerance, PeptideRankId,
      StandardType, RatioToSurrogate, isotope enrichments default, feature calculators,
      DDA settings, import results optimization, ion range, spectrum filter, score types,
      IM units, document grid paste (parsed values) + view names + column captions,
      candidate peak messages, PasteDlg headers, reintegrate default model
- [x] AuditLogTest.TestAuditLogLocalization token round-trip checks
- [x] 7 tests recorded in en, then pass in fr and ja checking all five logs

- [x] en record sweep batch 1 (8 tests) passed; batch 2 killed by Claude Code for low system
      memory. Its ja/zh diffs showed 3 more leaks, fixed + built: peptide search wizard mods
      ("(fixed)" etc. + mass, `ListBoxModification.AuditLogText`), iRT standard "Automatic"
      (`IrtStandard.AuditLogText`), "Results only" isolation scheme (`IsolationScheme.AuditLogText`)

- [x] Decimal primitives (`{3:..}`) keep their stored digits (`AuditLogTokens.LocalizeNumberText`)
      instead of reparse + `d.ToString(cultureUI)`, which gave 17 digits on .NET 10 vs the stored
      net472-style 15. MethodRefinement ja/zh 202-line diffs gone; logs copied by the killed run
      restored from git. Note: record mode copies only non-"equivalent" logs (numeric tolerance),
      so digit noise rode along only where another real diff forced a copy.

### Session 2026-12-16
- [x] Merged master (`297971859f`, no conflicts). Committed and pushed the fixes below (`895ba115ff`)
- [x] Fixed a FormatException this branch exposed: `Reflector.ToStringInternal` put an object's name
      into a format string, so a name holding a token ("Results only" scheme, `{8:..}`) failed the log
      entry for Run Peptide Search. From the code, a user-typed name with braces fails on master too
- [x] Fixed `{0:TransitionFullScan_}` in the AcquisitionComparison logs: `ResLocalizer` had no name
      for `ProductRes`/`PrecursorRes` when the analyzer is none and the old value is not known.
      Falls back to "Resolution", so no new resource string
- [x] Fixed EncyclopeDIA settings (`AuditParameters`) logging numbers in the current culture. Seen
      only because this computer's Windows decimal symbol was set to an emoji; a custom decimal
      symbol is a good way to find such leaks in an English run
- [x] Checks for the first two in `TestAuditLogLocalization`. Audit log tests passed in en/ja/fr and
      CodeInspection in en, before the EncyclopeDIA fix
- [x] 13 of 48 tutorials recorded in en: AbsoluteQuantification, AcquisitionComparison, AuditLog,
      CEOptimization (and AsSmallMolecules), CustomReports, Dda, DiannSearchDraft, DiaPasef,
      DiaQeDiaNnFullSearchExtra, DiaQeDiaNnDraft, DiaQe, EncyclopeDiaSearchDraft. Only
      AcquisitionComparison changed (the two Resolution lines in each language)

### Session 2026-12-16/17 (macs2, pushed `df73091cae`)
- [x] Recorded the 33 remaining tutorials in en. All pass; reviewed every language diff
- [x] Value token `{10:type|invariant}` (`AuditLogFormat.Value`, `AuditLogTokens.ParseValue` with a registry
      of type names; the parser now reads indices of up to two digits). First type `spectrum_filter`: the log
      stores the invariant filter string and shows `GetText` in each language, which replaces the colon fix.
      DiaSearch Stellar/QE ja/zh logs from an en run now match the committed logs recorded in ja/zh
- [x] Test hook `PrepareAuditLogEntry` + `ReplaceAuditLogText` in `TestFunctional`: a test turns text it knows
      Skyline wrote in the current language into a token. Used by Irt (default replicate name) and MethodEdit
      (default peptide list name ">>peptides1")
- [x] LiveReports: "Add new item to list" logged as a format token (`EditDescription.Message` takes args)
- [x] View names: `SkylineViewContext.GetViewNameLogText(ViewInfo)` tokenizes Document Grid built-in views and
      default main-group reports (OrbiPrm "Peptide Quantification"); `ResultsGridViewContext` keeps its built-in
      names, which are English in every language (Quasar "Replicates")
- [x] Expected changes kept: pasted transition lists lose a trailing blank line; GroupedStudies1 logs only
      the 24 rows the grid read, not all 42 on the clipboard
- [x] TestAuditLogLocalization passes in en/ja/fr; MethodEdit verified (no record) in en and ja
- TestOrbiPrmTutorialDraft no longer exists (dropped from the list)

Recording notes:
- On macs2 this checkout has no `Directory.Build.user.props`: pass `-VendorLicenses` to Build-Skyline.ps1,
  or tutorials that import vendor raw files fail with "Expected document to have results"
- Record without `-EnableInternet` except where a test downloads tools (DIA searches): with internet,
  MethodEdit's inserted proteins get UniProt columns that nightly runs do not have
- Build `-Target TestTutorial` and `-Target TestPerf` as well: the Solution target skips them, and
  stale copies stop the test runner with "Could not load type"
- Run one tutorial per process. Claude Code stopped a run for low system memory again; it was
  resumed after Visual Studio was closed

## Remaining
- [ ] Verify all tutorials in fr, ja, zh, tr without record (one process per test)
- [ ] Rerun CodeInspection
- [ ] Decide on SmallMoleculesQuantificationTutorial (pastes Concentrations_ja/zh.xlsx)
- [ ] ReSharper pass
- [ ] Commit the code and logs, PR
- [ ] After merge, in #5157: merge master (one conflict expected, in
      `ImportTransitionListColumnSelectDlg.cs`), add de, es and ru to `AUDIT_LOG_CULTURE_NAMES`,
      record once. Most fr logs should change too, since French becomes a translated language
- [ ] Later value types: candidates are the remaining `FromLocalizedText` reverse lookups

## Not fixed (by design)
- Exception-path entries (`AuditLogEntry.CreateExceptionEntry`): localized undo description
  passed to ModifyDocument and the .NET stack trace. Fixing needs every ModifyDocument caller.

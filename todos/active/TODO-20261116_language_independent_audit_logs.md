# TODO-20261116_language_independent_audit_logs.md

## Branch Information
- **Branch**: `Skyline/work/20261116_language_independent_audit_logs`
- **Base**: `master`
- **Created**: 2026-11-16
- **Status**: In Progress
- **Checkout**: `I:\git_i\sky_localizedauditlog`
- **PR**: (none yet)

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

## Remaining
- [ ] Record all 48 audited tutorials in en; review every language diff (resume from batch 1 again,
      since batch-1 logs predate the 3 fixes above; launcher `-Language en -Record`)
- [ ] Verify all in fr, ja, zh, tr without record
- [ ] Decide on SmallMoleculesQuantificationTutorial (pastes Concentrations_ja/zh.xlsx)
- [ ] CodeInspection, ReSharper pass, AuditLogSavingTest etc.
- [ ] Commit, PR

## Not fixed (by design)
- Exception-path entries (`AuditLogEntry.CreateExceptionEntry`): localized undo description
  passed to ModifyDocument and the .NET stack trace. Fixing needs every ModifyDocument caller.

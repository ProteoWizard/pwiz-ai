# TODO-20261212_weird_decimal_separator.md

## Branch Information
- **Branch**: `Skyline/work/20261212_weird_decimal_separator`
- **Base**: `master` (249bafce98)
- **Created**: 2026-12-12
- **Status**: In Progress - first fixes committed and pushed; sweep of test DLLs partly done
- **Module**: `skyline`
- **PR**: (pending)

## Objective

Find and fix the places where Skyline assumes the decimal separator is a period or a comma.
Real cultures use a third one: U+066B (Arabic decimal separator) in ar-*, fa-*, ckb, ks, lrc,
mzn, pa-Arab, ps, sd, ur-IN, uz-Arab (48 cultures under .NET 10 ICU). Found by setting the
Windows en-US decimal symbol to an emoji (U+1F600, a surrogate pair); TestRunner's
`new CultureInfo("en-US")` picks up that user override, so every test sees it.

Audit-log tests are expected to fail (they compare en-US logs). Other tests should not.

## Done (commit 1)

- `MassListImporter.IsColumnar` (Model/Import.cs): with a comma column separator it assumed a
  period decimal and parsed with InvariantCulture, so every value failed and
  NegativeIonChromatogramsTest hung behind an error dialog. Now tries the local separator
  whenever it is not a period and not the column separator.
- `MassModification.Parse`: regex `[.,]` rejected other separators; ordinal IndexOf.
- `EditOptimizationLibraryDlg.LibraryGridViewDriver.NormalizeProductIon`: regex `[\.,]`.
- New `TestUtil/DecimalSeparatorScope.cs` (sets thread culture and LocalizationHelper.CurrentCulture
  to a clone with a given separator) and tests MassListInputsArabicDecimalTest,
  NormalizationArabicDecimalTest, TestModificationMatcherArabicDecimal. Each fails without its fix.

## Sweep results (en-US with the emoji decimal symbol)

Logs: `I:\git_i\ai\.tmp\sessions\20261212-01DBprhm\` on the first computer.

**Test.dll** - remaining failures are test expectations:
- ChromatogramExportTest, TestMProphetResultsHandler
- TestExportWithCurrentLanguage (`DsvWriterTest.cs:76-78` assumes en-US output equals invariant)

**TestFunctional.dll** (472 tests, 8 failures):
- TestAssayLibraryImport - audit log, expected
- TestExportChromatogram - en-US expected file
- TestPasteMolecules - custom ion name `Ion [384😀000549/...]`; test only normalizes French (`PasteMoleculesTest.cs:2603`)
- TestReintegrateDlg - `FileEquals` arguments swapped (expected/actual labels reversed)
- TestSynchSiblings - test regex `(\d+[\.\,]\d+)` at `SynchSiblingsTest.cs:245`
- TestMixedSrmPrm, TestOptimization, TestOptimizationAsSmallMolecules - TSQ Vantage .raw, Thermo suspect

**TestData.dll** - hung after test 183 (`WatersImsMseLibraryDriftTimesChromatogramTestAsSmallMolecules`;
the next test's name was never logged). Idle, no windows. Stopped without getting stacks.
- ConsoleExportMProphetTest - test expectation
- Thermo suspects (Vantage / calcurve .raw): ConsoleBadRawFileImportTest, ConsoleImportNonSRMFile,
  ConsoleMultiReplicateImportTest, ConsoleMultiWarnOnFailureImportTest, ConsoleImportFileSameNameTest,
  ConsoleImportAllFilesSameNameTest, ConsoleImportAllSameNameTest, ThermoFormatsTest,
  ThermoCancelImportTest, ThermoRatioTest (+ AsSmallMolecules, AsSmallMoleculeMassesAndNames),
  ThermoNonMatchingRTTest, ThermoMixedPeptidesTest

## Remaining

- [ ] Find the TestData hang: run the tests after #183 alone; attach a debugger
- [ ] Finish TestData.dll (skip= the hung one), then TestTutorial.dll, maybe TestPerf/TestConnected
- [ ] Rerun the Thermo suspects with `-NoVendorReaders` to separate Thermo RawFileReader from Skyline
- [ ] Decide how to handle test-expectation failures. Candidate: AssertEx numeric comparisons
      (`CommonTextUtil.TryParseDoubleUncertainCulture`, `AssertEx.cs:1063` regex `[.,]`, `:1185`, `:1292`)
      also try the current culture; plus fixes in PasteMoleculesTest, SynchSiblingsTest, DsvWriterTest
- [ ] Idea: a TestRunner option to override the decimal separator so nightlies cover this

## Notes

- Console output from tests is buffered until the test ends; instrument with File.AppendAllText.
- Build-Skyline.ps1 refuses to build while TestRunner is running.
- Long `-TestName` comma lists make the log path too long; use `-TestName @listfile`.

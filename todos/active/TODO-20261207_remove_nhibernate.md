# Remove NHibernate: read and write Skyline's SQLite formats with plain SQL

## Branch Information
- **Checkout**: `I:\skygit_core\sky_no_nhibernate` (git worktree of `I:\skygit_core\sky_core_split`)
- **Branch**: `Skyline/work/20261207_remove_nhibernate`, stacked on PR #5078
  (`Skyline/work/20261124_skylinecore_split` @ `eed473b670`). Update it by merging the #5078
  branch (and later master) in; never rebase once pushed.
- **Created**: 2026-12-07
- **Status**: Phase 1 code done and tested, uncommitted; waiting on Nick to review the shared pattern and decide Dapper.AOT
- **PR**: none yet. #5078 must merge first, or open as a draft against the #5078 branch
- **Module**: `skyline`
- **Build**: `pwsh -File I:/skygit_core/ai/scripts/Skyline/Build-Skyline.ps1 -SourceRoot I:/skygit_core/sky_no_nhibernate -VendorLicenses`
  (scripts from `I:\skygit_core\ai`, branch `skylinecore_split`, not `I:\git_i\ai`). The first
  build of a fresh worktree also compiles the native vendor shims and takes several minutes;
  send its output to a log under `I:\skygit_core\ai\.tmp\` and grep it, it is too long to read.

## Why (Nick, 2026-12-07)
NHibernate was the ORM Nick knew in 2008. Skyline uses none of its session features (change
tracking, identity map, lazy loading) and works around it: ProteomeDb inserts with raw
SqliteCommand, IrtDb issues its own UPDATEs. Moving to Microsoft.Data.Sqlite in #5078 needed a
custom `SqliteDriver`, `hbm2ddl.keywords=none` and a hand-written `CreateMissingTables`
(SchemaUpdate cannot read the schema), and hid a behavior: SQLite20Driver ran
`PRAGMA foreign_keys = ON` on every connection. NHibernate also relies on runtime proxies and
reflection, which work against trimming and native AOT (SkylineCmd on Linux, the AOT/WASM work),
and brings Antlr3, Remotion.Linq and Iesi.Collections.

Precedent: #4868 (`394c5e364e`) moved .blib reading and writing onto BiblioSpec.IO
(BlibReader/BlibWriter), deleting 12 NHibernate entities and Dapper. Load time and peak working
set on 265-708 MB libraries were the same within noise (BlibLoadTimingTest).

## Design decisions (Nick + Claude, 2026-12-07)
Nick's two requirements, and how the design meets them:

1. **Strong typing of column names** (what he likes about ORMs: never select a column from the
   wrong table).
   - One record type per table; column names come from it (`nameof(DbIrtPeptide.Irt)` or a
     nested `Columns` class per table), so SQL names its table's columns through the table type.
     BiblioSpec.IO's `BlibSchema` has table-name constants only; columns there are strings. Do
     better here.
   - **Schema test per format**: build an empty database from the format's schema and *prepare*
     (do not run) every SQL statement the format's code issues. SQLite rejects an unknown column,
     or one from a table not in the statement, at prepare time, so a wrong-table column fails a
     test. Run the same statements against databases written by old Skyline versions (test data
     already in the repo) so schema history is covered, which NHibernate mappings never did.
   - NHibernate's own protection was partial anyway: mapping.xml is checked when the session
     factory is built, HQL strings only when they run.
2. **Dapper-level read speed.** Dapper was faster than hand-written SQL because it resolves each
   column's ordinal once per query and reads rows with typed getters (`GetDouble(i)`), where
   hand-written code tends to use `reader["Name"]` per row (name lookup, boxing, Convert).
   - A shared helper does what Dapper does: ordinals resolved once, typed getters, NULL and NaN
     handled as `SqliteValue` does for parameters.
   - Try **Dapper.AOT** (compile-time source-generated mappers, AOT-safe) on the first format.
     Keep it only if its generated code is clearer than the helper; one way of doing this, not two.

Other rules for this work:
- Plain SQL on Microsoft.Data.Sqlite; no ORM, no NHibernate, no runtime Dapper.
- Schema upgrades are explicit code (ALTER TABLE / CREATE TABLE guarded by `PRAGMA table_info`),
  not a side effect. Note: IrtDb.SetRedundant used to run SchemaUpdate, which also added any
  missing columns; #5078 replaced that with CreateMissingTables (tables only).
- **Foreign keys**: NHibernate connections enforce them (`SessionFactoryFactory.GetConfiguration`
  sets `ForeignKeys = true`, matching master's SQLite20Driver); connections opened directly do
  not (`SQLiteConnectionStringBuilderFromFilePath`). The new code must keep enforcement on for
  these formats, or turning it off must be a decision Nick makes, not a side effect.
- Files written by the new code must be readable by released Skyline (same tables, columns,
  types, VersionInfo rows), and files written by old Skyline must read the same. Verify both.
- Catch exceptions by state, not by type lists (Nick): catch the one type you know is thrown,
  or catch `Exception` and decide by state; never add a second type to a catch.
- Measure read time before and after for the formats with big files (protdb, ChromLib, MIDAS)
  as #4868 did.

## What uses NHibernate now (measured 2026-12-07 at `eed473b670`)

| Format | Code | Mapped tables | Notes |
|---|---|---|---|
| Optimization library (.optdb) | `SkylineCore/Model/Optimization/OptimizationDb.cs` | VersionInfo, OptimizationLibrary | smallest; first |
| Ion mobility library (.imsdb) | `SkylineCore/Model/IonMobility/IonMobilityDb.cs` | LibInfo, molecules, ions, ionMobilityValues | 2 relationship mappings |
| iRT database (.irtdb) | `SkylineCore/Model/Irt/IrtDb.cs` | VersionInfo, IrtLibrary, IrtHistory | DocumentXml table already plain SQL; TimeSource column added over time |
| MIDAS library | `SkylineCore/Model/Lib/Midas/MidasLibrary.cs` | LibInfo, ResultsFile, Spectrum | |
| Protein database (.protdb) | `Shared/ProteomeDb/API/*` (ProteomeDb, Digestion, Protein, ProteinMatcher, EntityModel), `Util/DatabaseResource.cs` | ProteomeDbSchemaVersion, ProteomeDbProtein, ProteomeDbProteinName, ProteomeDbProteinAnnotation, ProteomeDbSubsequence | bulk inserts already raw SQL; performance-critical |
| Chromatogram library (ChromLib) | `SkylineCore/Model/Lib/ChromLib/ChromatogramLibrary.cs` + `Data/*` | Peptide, Precursor, Transition, Protein, SampleFile, IrtLibrary, IsotopeModification, PrecursorRetentionTime | biggest: 18 relationship mappings; Panorama chromatogram libraries |
| ResourcesOrganizer (dev tool) | `Executables/DevTools/ResourcesOrganizer/**` | its own | own solution, own NHibernate DLLs in `lib/`; optional, last |

Also touching NHibernate: UI dialogs `EditOptimizationLibraryDlg`, `EditIonMobilityLibraryDlg`,
`EditIrtCalcDlg`, `ViewLibraryPepMatching`, `ExportMethodDlg`; `SkylineCore/Util/UtilIO.cs`;
shared `Shared/Common/Database/NHibernate/*` (SessionFactoryFactory, SqliteDriver,
SessionWithLock, StatelessSessionWithLock, AbstractSessionWithLock). PackageReferences in
Common, ProteomeDb, SkylineCore, Skyline, Test, TestData, TestFunctional csproj files.

## Plan
One format per PR is the default (ask Nick before bundling). Each format: port, schema test,
old-file read test, write-then-read-with-old-schema check, existing tests green.

### Phase 1 - shared pieces + .optdb
- [x] Shared row-reading helper: `Common/Database/SqliteRowReader.cs` (Common, not CommonUtil:
      CommonUtil has no Microsoft.Data.Sqlite). Also in Common/Database: `SqliteConnectionWithLock`
      (replaces SessionWithLock: ReaderWriterLock + connection with ForeignKeys on),
      `StaleRowException` (replaces NHibernate StaleStateException; UPDATE/DELETE by id hitting 0
      rows), `SqliteOperations.OpenConnection(path, foreignKeys)`, `CreateCommand`, `SetParameter`
      (adds `@column` once, reuses it per row, values through `SqliteValue.Of`)
- [x] Per-table record + column-name pattern: record type has `const TABLE` and properties named as
      columns; a static `<Format>Schema` class holds every statement as a `public const string`
      built with `nameof(Record.Column)`; older-format statements in a nested class
      (`OptimizationDbSchema.OldFormat`). Write it up in the PR
- [x] Schema test harness: `TestUtilCore/SqliteSchemaTester.cs` - `StatementsOf(schemaType)`
      (reflection over public consts), `AssertPrepare` (skips CREATE), `DescribeSchema` (PRAGMA
      table_info + index list). Proven to fail on a misspelled column (temporary break, reverted)
- [x] Port OptimizationDb; Dapper.AOT tried in a scratch project (see progress log) - recommend
      drop, needs Nick's decision
- [x] Tests: OptimizationDbTest (3 methods), TestOptimization, TestOptimizationAsSmallMolecules,
      TestFilesTreeForm, CodeInspection all pass

### Phase 2 - .imsdb, .irtdb, MIDAS
- [ ] IonMobilityDb (TestIonMobility, ion mobility library tests)
- [x] IrtDb incl. explicit schema upgrade (IrtFunctionalTest, IrtImportResultsFunctionalTest,
      IrtRemoveDuplicatesFunctionalTest, IrtRedundantDbFunctionalTest, IrtDocumentFunctionalTest,
      TestAddIrtStandards, TestMinimizeIrt, TestSmallMoleculeIrt) - committed 9caae2f786
- [ ] MidasLibrary

### Phase 3 - .protdb
- [x] ProteomeDb (ProteinMetadataBackgroundLoaderTest, TestAssociateProteinVariant,
      background proteome tests); measure digest/load time before and after - see progress log

### Phase 4 - ChromLib
- [ ] ChromatogramLibrary and its 8 mapped classes; measure load time

### Phase 5 - remove NHibernate
- [ ] Delete `Shared/Common/Database/NHibernate/*`, mapping.xml embeds, PackageReferences, the
      Antlr3/NETStandard.Library workarounds in Common.csproj
- [ ] ResourcesOrganizer (optional; own solution)
- [ ] Check the Linux suite (build.sh, bt17) and Wine container still pass

## Gotchas from #5078 (2026-12-07)
- Run-Tests.ps1 names its log file after the whole -TestName list; ~15 names exceed MAX_PATH and
  TestRunner crashes before running a test. Run in batches of about 5.
- TestRunner (Wine container) counts `Assert.Inconclusive` as a failure.
- Bash `sed -i` strips CRs from CRLF files; use Edit, or `unix2dos` after.

## Progress Log

### 2026-12-07 - created
Worktree and branch created from #5078 at `eed473b670`; plan above. Nothing built yet.

### 2026-12-07 - Phase 1 (.optdb) ported, uncommitted
- OptimizationDb on plain SQL; `mapping.xml` + its EmbeddedResource removed; DbOptimization and
  DbVersionInfo lost `virtual`, gained `TABLE`; DbOptimization's parameterless ctor is public.
- Old-format detection is by state now: `OptimizationLibrary` exists but has no `FragmentIon`
  column (was: catch NHibernate GenericADOException from the criteria query).
- CreateOptimizationDb no longer drops existing tables (hbm2ddl "create" did): every caller passes
  a path that does not exist (dialog deletes first; FileSaver temp names).
- .optdb schema versions in test data: `Duplicates*.optdb` (2019) are **v2, Charge INT**;
  `TestFunctional/FilesTreeFormTest.data/Rat_settings.optdb` (2025) is v3 and its PRAGMA schema
  matches what the new code creates exactly. OldConvertible/OldUnconvertible = pre-v2 (Mz column).
- ReSharper -RunInspection does not resolve packages on this branch (17,708 "Cannot resolve
  symbol" errors, MathNet/Microsoft.Data.Sqlite/MSTest); filtered to touched files, the only real
  finding (nested const hiding outer const) was fixed.
- Dapper.AOT 1.1.0 trial (`ai/.tmp/sessions/20261207-nhib1/DapperAotTrial`): needs both the
  Dapper runtime package and Dapper.AOT plus `InterceptorsNamespaces`; generates a per-call-site
  row factory (name hash switch once per query, typed getters - same cost model as
  SqliteRowReader). Reads v2 INT charges fine. But a NaN parameter throws ("Cannot store 'NaN'
  values") and a NULL REAL into a double throws, so SqliteValue semantics would need type
  handlers/wrapper properties; generated code is ~200 lines for one SELECT + one INSERT.
  Recommendation: drop, keep SqliteRowReader. **Nick agreed (2026-12-07): Dapper.AOT dropped.**
- Not committed: this sets the shape every later format copies, so it waits for Nick's review.

### 2026-12-07 - schema classes are instances, inferred from columns (Nick)
- Nick's rules: new `<Format>Schema` classes are **instance** classes (BlibSchema stays static for
  now). A schema comes from a file (`new OptimizationDbSchema(connection)`, inferred from the
  columns via `pragma_table_info`) or is the current format (`new OptimizationDbSchema()`, used to
  create files). **Never infer columns from a VersionInfo/version number**: people write these
  files by hand and the version often does not match the columns. No version parameter until a
  format needs to write an old version; then use SkylineVersion-style named instances
  (`OptimizationDbVersion.V2`, `.CURRENT`, constructible for in-between cases).
- Shared: `Common/Database/SqliteTableSchema.cs` (+ `SqliteColumnSchema`): from a file or
  declared; `HasColumn`, `ColumnsPresent`, `CreateStatement()`. `SqliteRowReader.OptionalOrdinal`
  returns -1 for a column the query does not select; GetString/GetDouble read -1 as NULL.
- OptimizationDbSchema: SELECT/INSERT/UPDATE name only columns the file has (a missing column is
  not read and not written); Id, PeptideModSeq, Type required on read. `HasProductMz` (Mz column)
  marks the old format. `Statements` lists what the code would issue against that file.
- Tests: prepare `schema.Statements` per file (v1/v2/v3/created); created file == Rat_settings
  (PRAGMA) and inferred columns of Rat_settings == declared current; new
  `TestOptimizationDbHandMadeLibrary` (VersionInfo says 99, table lacks FragmentIon/ProductCharge,
  reads and writes). `SqliteSchemaTester.StatementsOf` (reflection) removed.
- Gotcha: SQLite reports a rowid-alias key's type as `INTEGER` regardless of declared case.
- All green: 4 OptimizationDbTest methods, TestOptimization(+AsSmallMolecules), TestFilesTreeForm,
  CodeInspection. Still uncommitted; IrtDb (TimeSource) is the next format on this pattern.

### 2026-12-07 - Phase 1 committed (9a8dede0e8), IrtDb committed (9caae2f786)
- CreateIrtDb writes into existing .blib files, so it drops IrtHistory/IrtLibrary/VersionInfo first
  as NHibernate's create mode did (not DocumentXml, which NHibernate never mapped).
- A SqliteException no longer arrives wrapped in GenericADOException: GetIrtDb now reports "not a
  valid iRT database file"; AssayLibraryImportTest expects that message.

### 2026-12-07 - ProteomeDb (.protdb) ported, uncommitted
- `ProteomeDbSchema` (instance, from columns): the declared current tables match Bacillus.protdb
  (OpenDocWithBackgroundProteomeTest.zip) by PRAGMA, foreign keys included. SqliteTableSchema
  gained `UniqueKeys`, column `Unique`/`References`; DescribeSchema lists foreign keys and skips
  `sqlite_stat*` (ANALYZE output, which differs by SQLite build).
- Upgrade decided by columns (`UpgradeStatements`: metadata columns + version table). The major
  version is still read, only to refuse a newer file (testv9999). GetSchemaVersionMajor/Minor keep
  the "as read until a write connection" behavior TestOlderProteomeDb checks.
- `ProteomeDb.OpenConnection()` (SqliteConnectionWithLock, read lock, cancellable through
  `sqlite3_interrupt`) replaces OpenSession/OpenStatelessSession; Digestion takes it.
  CloseDbConnection, DatabaseResources.ReleaseAll and OpenProteomeDb's isTemporary existed only
  for NHibernate session factories and are gone (Pooling=false: no handle outlives a call).
- LookupProteinMetadata: NHibernate flushed every name it changed at each commit; the port writes
  all untagged names once (UPDATE with Version check, StaleRowException) and each result batch.
- AddFastaFile keyed existing names by the name's id instead of its protein's (wrong lookup; the
  unique Name constraint hid it); now keyed by protein.
- CreateProteomeDb drops its five tables first, as NHibernate's create did (overwrite from the
  Build Background Proteome dialog). Digestion LIKE patterns are parameters now.
- Timing, 20,000 random 400-residue proteins, 3 runs each (NHibernate -> plain SQL):
  add FASTA + digest 15.8-17.8 s -> 16.6-17.5 s (both were raw SQL); 1000-peptide lookup
  126-138 -> 66-74 ms; GetMinimalProteinInfo 48-80 -> 24-29 ms; metadata parse pass 217-282 ->
  51-74 ms; ListProteinSequences + prefix 161-178 -> 32-38 ms.
- Tests green: new ProteomeDbSchemaTest (3), ProteomeDbTest (3), TestTooManyProteinMatches,
  ProteinMetadataFunctionalTests, ProteinMetadataBackgroundLoaderTest, TestBackgroundProteome,
  TestOpenDocWithBackgroundProteome, TestUniquePeptidesDialog/Settings, TestLibraryExplorer,
  TestInsert, TestAssociateProteinVariant, TestAssociateProteins, TestFilesTreeForm,
  TestMethodEditTutorial, TestLibraryExplorerTutorial, TestExistingExperimentsTutorial,
  TestSrmTutorialLegacy, TestDiannGlobalQValueFilter, IrtDb + OptimizationDb unit tests,
  CodeInspection. Gotcha: TestMethodEditTutorial fails with -EnableInternet (real UniProt lookups
  fill metadata its offline audit log lacks); run tutorials offline after building TestTutorial.

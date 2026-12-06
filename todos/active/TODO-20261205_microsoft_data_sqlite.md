# Replace System.Data.SQLite with Microsoft.Data.Sqlite in pwiz_tools

## Branch Information
- **Branch**: `Skyline/work/20261205_microsoft_data_sqlite`
- **Base**: `master`
- **Created**: 2026-12-05
- **Status**: In Progress - converted and tested. cb36bf5145 pushed; 2d2fd0893b (foreign-key
  fix) committed locally, not pushed. No PR (on hold, see Remaining).
- **Module**: `skyline` (also Osprey, BiblioSpec, CarafeSharp, ResourcesOrganizer)
- **PR**: (pending)
- **Checkout**: `E:\Users\nicksh\git_e\sky_microsoft_data_sqlite` (started on `I:\git_i\...`)

## Objective

Microsoft.Data.Sqlite (SQLitePCLRaw e_sqlite3 bundle) runs on more platforms than System.Data.SQLite,
including Android and iOS. Scope chosen by Nick: all of pwiz_tools - Common, ProteomeDb,
BiblioSpec.IO, Skyline and its tests, BlibBuild, Osprey, CarafeSharp, ResourcesOrganizer.

Not in scope: the vendor readers (Bruker, UIMF, Sciex Wiff2), whose binaries require System.Data.SQLite.
System.Data.SQLite.dll therefore still ships with Skyline.

## Behavior differences that drove the code changes

- No bare `?` parameters; a null Value throws (`DBNull.Value` required); NaN throws (System.Data.SQLite
  stored NULL). `SqliteValue.Of` in CommonUtil maps null and NaN to DBNull.
- A command run inside a transaction must have `Transaction` set. `connection.CreateCommand()` inherits
  it; `new SqliteCommand(sql, conn)` does not. BlibWriter's reused prepared commands set it per execute.
- Pooling is on by default and holds the file open; every connection string sets `Pooling=False`.
- No `GetSchema` metadata collections: NHibernate's keyword import (`hbm2ddl.keywords` now `none`) and
  `SchemaUpdate` (IrtDb.SetRedundant; replaced by `SessionFactoryFactory.CreateMissingTables`) failed.
- No NHibernate driver ships for it: `pwiz.Common.Database.NHibernate.SqliteDriver` (and a copy in
  ResourcesOrganizer) mirrors `SQLite20Driver`.
- `GetValue` returns long for every INTEGER (no more byte for TINYINT); `GetInt32` coerces REAL.
- No `LastInsertRowId`, `OpenAndReturn`, `Version`, `Read Only` (use `Mode=ReadOnly`).
- e_sqlite3 turns foreign keys ON (`PRAGMA foreign_keys` = 1); System.Data.SQLite left them off.
  Enforcement is immediate (per statement), and the blib schema declares RetentionTimes.RefSpectraID
  -> RefSpectra(id) non-deferrable. BlibFilter writes RetentionTimes rows during the grouping pass and
  copies the chosen spectra afterwards under their redundant ids (cpp parity), so every insert failed.
  Not a dangling-reference bug: every referenced id is copied. Nick chose `ForeignKeys = false` case
  by case, only where writes meet a declared foreign key: `BlibSqlite.ConnectionString` (BlibWriter),
  common `SessionFactoryFactory` (ion mobility, ChromLib and Midas mappings have many-to-one; kept
  for old-behavior parity, enforcement there untested) and UnreadableBlibTest (DROP TABLE RefSpectra).
  Not on read-only readers, `SqliteRoutine` or ResourcesOrganizer (no foreign keys in its mappings).

## Done
- [x] Mechanical rename over 60 files; csproj PackageReference Microsoft.Data.Sqlite 10.0.11
- [x] BlibWriter/BlibReader/BlibMetadata, ProteomeDb, IrtDb, EncyclopeDiaLibrary, OptimizationDb, tests
- [x] Osprey BlibOutputWriter error codes; BlibGolden.ps1 loads Microsoft.Data.Sqlite + e_sqlite3
- [x] ResourcesOrganizer: NuGet package instead of lib/sqlite DLLs; dead App.config files removed
- [x] Skyline, all Skyline test projects, TestRunner compile
- [x] ResourcesOrganizer tests: same 7/8 as master (TestEnglishTextChanged fails on master too)
- [x] IrtRedundantDbFunctionalTest, TestTableExists pass
- [x] OptimizationDb.ConvertFromOldFormat: unboxing `(int)reader[...]` broke (INTEGER is now long);
      reads by type now. Compiled, not yet tested (OptimizeTest)
- [x] Osprey build + inspection clean; 649 tests passed, none failed, before the run was killed
- [x] Committed and pushed cb36bf5145
- [x] 2026-12-06: foreign-key fix above; BlibReaderTests `ExecuteScalar()!` (CS8605); BlibGolden.ps1
      Add-Type `-CompilerOptions '-nowarn:CS1701'` (Microsoft.Data.Sqlite targets net8's
      System.Data.Common, pwsh 7.6 refs are net10). Committed 2d2fd0893b, not pushed
- [x] Skyline Test.dll 445/445; CodeInspection passed; 58 SQLite-related tests (OptimizeTest, Irt*,
      library/blib/ProteomeDb functional, tutorials that build libraries) all pass, Release
- [x] BiblioSpec 143/143; CarafeSharp 111/111
- [x] Osprey 659 passed, 8 failed - all LibTorch (`torch\cpu` missing from the build output:
      TestTorchRuntimeOptions, TestSubsetLibraryBuild*, TestSubsetPrecursorTable); environmental,
      not checked against master
- [x] Osprey `regression.ps1 -Dataset Stellar` passed (mode1 vs golden, 1c, 4, streamed join, 6)
- [x] Build-Skyline.ps1 default Solution target builds on net10 now

## Remaining
- [ ] Osprey inspection not run: jb (JetBrains.ReSharper.GlobalTools) is not installed on the E:
      machine; run it elsewhere or leave it to TeamCity
- [ ] Push 2d2fd0893b when Nick decides where this work lands
- [ ] ResourcesOrganizer: builds only with `-p:PwizWarningsAsErrors=false` locally (existing CS8618
      in Test/AbstractUnitTest.cs, not from this branch)
- [ ] On hold (Nick, 2026-12-05): no /code-review or PR yet - this may become its own PR or be
      folded into PR #5078

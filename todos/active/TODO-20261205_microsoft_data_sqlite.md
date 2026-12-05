# Replace System.Data.SQLite with Microsoft.Data.Sqlite in pwiz_tools

## Branch Information
- **Branch**: `Skyline/work/20261205_microsoft_data_sqlite`
- **Base**: `master`
- **Created**: 2026-12-05
- **Status**: In Progress - converted, compiles, pushed (cb36bf5145, no PR). Test runs incomplete:
  the first Osprey and Skyline Test.dll runs were killed for low memory, not failures. Resume on
  another machine with the Remaining list below, one heavy job at a time.
- **Module**: `skyline` (also Osprey, BiblioSpec, CarafeSharp, ResourcesOrganizer)
- **PR**: (pending)
- **Checkout**: `I:\git_i\sky_microsoft_data_sqlite`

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

## Remaining (run one at a time; the dev box ran out of memory running two)
- [ ] Osprey: `Build-Osprey.ps1 -SourceRoot <checkout> -Configuration Debug -RunTests -RunInspection`
- [ ] Osprey: `regression.ps1 -Dataset Stellar` - goldens must stay at 1e-9; BlibGolden.ps1 now loads
      Microsoft.Data.Sqlite + e_sqlite3 via Add-Type and calls Batteries_V2.Init (untested)
- [ ] BiblioSpec: `ai/scripts/BiblioSpec/Build-BiblioSpec.ps1 -RunTests` (CompareLibraryContents
      .check goldens; the TINYINT byte workaround was removed)
- [ ] CarafeSharp: `ai/scripts/CarafeSharp/Build-CarafeSharp.ps1 -RunTests -RunInspection`
- [ ] Skyline: Run-Tests `Test.dll`, then OptimizeTest, IrtTest, library/blib/ProteomeDb functional
      tests (TestFunctional.dll if time allows), CodeInspection
- [ ] ResourcesOrganizer: builds only with `-p:PwizWarningsAsErrors=false` locally (existing CS8618
      in Test/AbstractUnitTest.cs, not from this branch)
- [ ] Build-Skyline.ps1 `-Target Solution` fails on net10 because its project list names
      TestUI\TestUI.csproj, which master does not have; build targets one by one meanwhile
- [ ] /code-review medium, then PR (module `skyline`)

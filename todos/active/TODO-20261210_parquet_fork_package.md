# TODO-20261210_parquet_fork_package.md

## Branch Information
- **Branch**: `Skyline/work/20261210_parquet_fork_package`
- **Base**: `master`
- **Created**: 2026-12-10
- **Status**: In Progress - plan written, decisions below to confirm
- **Module**: `skyline`
- **PR**: (pending)

## Objective

Give pwiz's patched Parquet.Net its own identity (assembly name, namespace, NuGet package id),
built from source in pwiz, so that the packages planned on the SkylineAlgorithms branch (and later
a SkylineCore reports package) can be published to nuget.org and used by programs that also use
the stock Parquet.Net. Land it on master well before any package is published.

## The problem

pwiz uses a fork of Parquet.Net 6.1.0 (source in `uw-maccosslab/developers`,
`skylinedev/Parquet.Net6`; `PATCH-NOTES.md` there) with three patches:

| Patch | Kind | Needed by |
|---|---|---|
| `ThriftCompactProtocolReader.SkipField` recurses into unknown structs | defensive read fix | reading files from newer writers |
| `ParquetRowGroupWriter.PrepareColumnAsync` / `WritePreparedColumnAsync` (prepare columns concurrently, write in order) | **new public API** | Skyline `ParquetReportExporter`, Osprey `ParquetScoreCache` |
| Narrow integer encoders (byte/short) no longer return their pooled buffer before encoding from it | concurrency fix | anything using the API above |

It is deployed as a checked-in `pwiz_tools/Shared/Lib/Parquet/Parquet.dll` with **the same assembly
identity as stock Parquet.Net 6.1.0** (name `Parquet`, AssemblyVersion 6.0.0, FileVersion 6.1.0.0).
`ParquetNet.targets` references the NuGet package with `ExcludeAssets="compile"` for its dependency
graph and swaps the patched dll in over the package's. `Program.IsPatchedParquetNet()` exists only
because the two cannot be told apart.

Inside pwiz this works. In a published package it cannot:

* A consumer that also uses stock Parquet.Net (skyline-prism does) gets one `Parquet.dll` in its
  output, chosen by NuGet/MSBuild conflict resolution between two files with identical versions. If
  stock wins, Skyline's report export and Osprey's score cache fail with `MissingMethodException`;
  if ours wins, the consumer runs on a patched build it never chose.
* The package id `Parquet.Net` belongs to upstream, so the fork cannot be published under it, and a
  loose `Parquet.dll` inside our package collides with theirs.
* The fork's source is in an internal repository, so a public package would ship code its users
  cannot see (SourceLink would point nowhere).

Upstream is not a way out: the read fix (aloneguid/parquet-dotnet#747) was closed unmerged in
May 2026, the prepare/write split is our own design, and on 2026-12-10 the upstream GitHub
repository returned 404 to the API. Latest stable on nuget.org is still 6.1.0 (6.1.1-pre.1, Aug 2026).

## Plan (proposed)

1. **Bring the fork source into pwiz** - `src/Parquet` only (88 files, ~31.6k lines), with upstream's
   MIT `LICENSE`, a NOTICE naming the upstream commit (`c179d97b`, tag 6.1.0), and PATCH-NOTES.
   Proposed location: `pwiz_tools/Shared/Parquet/`. Target `net10.0` only.
2. **Give it its own identity** - assembly `ProteoWizard.Parquet`, root namespace renamed from
   `Parquet` to `pwiz.Parquet` (all of `Parquet.Schema`, `Parquet.Data`, ... follow). A different
   assembly name alone fixes the runtime clash, but a consumer that compiles against both stock and
   ours would hit CS0433 on every shared type name, so the namespace moves too.
3. **Package it** - import `Executables/NuGet/ProteoWizardNuGet.props`, PackageId
   `ProteoWizard.Parquet`, license MIT (not the props default Apache-2.0), description saying it is a
   fork of Parquet.Net 6.1.0 and what differs.
4. **Switch every consumer to a ProjectReference** - Skyline, BiblioSpec, BiblioSpec.IO,
   CarafeSharp.Contracts, CarafeSharp.IO, Osprey.IO, and the test projects that set
   `ReferenceParquetNet`; update `using Parquet...` directives.
5. **Delete the workaround** - `pwiz_tools/Shared/Lib/Parquet/` (dll, xml, `ParquetNet.targets`),
   its imports in the root, `pwiz_tools`, Osprey and CarafeSharp `Directory.Build.targets`,
   `Program.IsPatchedParquetNet()`, and the version-alignment comment in `pwiz/data/msdata/MsData.csproj`
   if it no longer applies.
6. **Fix `created_by` while here** - `Globals.Version`/`GithubSha` are `"${VERSION}"`/`"${GITHUB_SHA}"`
   placeholders that upstream's CI substitutes; our build does not, so Release builds stamp the
   literal placeholders into every file's footer. Set them from the build. Keep the
   `Parquet.Net version X (build Y)` shape: upstream notes Spark is sensitive to it.
7. **Tests** - port the fork's regression tests for the three patches (ThriftTest skip, encoder
   buffer reuse under concurrent prepare) into a pwiz test project; run Skyline's Parquet report
   tests, Osprey's and Carafe's Parquet tests, BiblioSpec's. Parquet output must be byte-identical
   to the current build apart from `created_by`.
8. **Prove coexistence** - a throwaway console app restoring from the local feed that references
   both stock `Parquet.Net` 6.1.0 and `ProteoWizard.Parquet`, writes with ours and reads with
   theirs (and the reverse). This is the scenario that fails today.
9. **Retire the internal fork** - mark `skylinedev/Parquet.Net6` superseded in its BUILD.md once
   master builds from pwiz's copy. The 4.25.0 fork (`skylinedev/Parquet.Net`) stays: the .NET
   Framework release branches use it.

## Decisions to confirm (Nick)

- [ ] Source in pwiz (proposed) vs. a new public repo that publishes the package separately
- [ ] Names: package/assembly `ProteoWizard.Parquet`, namespace `pwiz.Parquet`
- [ ] Third-party code under pwiz's inspections: exclude the folder from CodeInspection /
      ReSharper rules, or bring it to pwiz's standards (it already builds warning-free upstream)

## Risks

- The namespace rename touches every `using Parquet` in consumers; mechanical but wide.
- Upstream's tests are large; port only what covers the patches plus a write/read round trip,
  or the test run grows for no benefit.
- Two non-build files name the current setup and must change with it: the
  `SkylineResources.resx` message "The Parquet.dll at {0} is not the version {1} requires"
  (goes with `IsPatchedParquetNet`), and `scripts/misc/vcs_trigger_and_paths_config.py`, whose
  TeamCity trigger paths include `Shared/Lib/Parquet` for Osprey and CarafeSharp (point them
  at the new source folder). No installer file list names `Parquet.dll`.

## Progress

- 2026-12-10: Investigated, wrote this plan, created the branch from master.

# TODO-20261210_parquet_fork_package.md

## Branch Information
- **Branch**: `Skyline/work/20261210_parquet_fork_package`
- **Base**: `master`
- **Created**: 2026-12-10
- **Status**: In Progress - plan written, decisions below to confirm
- **Module**: `skyline`
- **PR**: (pending)

## Objective

Give pwiz's patched Parquet.Net its own identity (assembly name, namespace, and later a NuGet
package id), so that the packages planned on the SkylineAlgorithms branch (and later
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

## Plan

The source stays in the private `uw-maccosslab/developers` repository (Nick, 2026-12-10); pwiz
keeps consuming a checked-in build. Whether the source moves into ProteoWizard is to be
discussed on the Skyline PR.

1. **Give the fork its own identity, in the private repo** - assembly `ProteoWizard.Parquet`, root
   namespace renamed from `Parquet` to `pwiz.Parquet` (all of `Parquet.Schema`, `Parquet.Data`, ...
   follow). A different assembly name alone fixes the runtime clash, but a consumer that compiles
   against both stock and ours would hit CS0433 on every shared type name, so the namespace moves
   too. Update BUILD.md and PATCH-NOTES.md; version suffix `-osprey4`.
2. **Check in the renamed build** as `pwiz_tools/Shared/Lib/Parquet/ProteoWizard.Parquet.{dll,xml}`,
   replacing `Parquet.{dll,xml}`.
3. **Reference it plainly** - `ParquetNet.targets` becomes a `Reference` to that dll plus ordinary
   `PackageReference`s for the fork's own dependencies (CommunityToolkit.HighPerformance,
   Microsoft.IO.RecyclableMemoryStream, K4os.Compression.LZ4, Snappier, ZstdSharp.Port), with no
   `Parquet.Net` package at all. That removes the `ExcludeAssets="compile"` reference and the target
   that drops the package's dll from copy-local. Update `using Parquet...` in every consumer
   (Skyline, BiblioSpec, BiblioSpec.IO, CarafeSharp.Contracts, CarafeSharp.IO, Osprey.IO, tests).
4. **Delete what only existed because of the shared identity** - `Program.IsPatchedParquetNet()`
   and its resource string, the copy-over comments in the root and `pwiz_tools`
   `Directory.Build.targets`, and the version-alignment comment in `pwiz/data/msdata/MsData.csproj`
   if it no longer applies.
5. **Later, when packages are published** - build `ProteoWizard.Parquet` as a NuGet package from the
   private repo (license MIT, not the props default Apache-2.0; include upstream's LICENSE), publish
   it, and switch pwiz from the checked-in dll to a `PackageReference`, so packages that use it
   (SkylineCore reports) declare it as a dependency instead of carrying a loose dll.
6. **Fix `created_by` while here** - `Globals.Version`/`GithubSha` are `"${VERSION}"`/`"${GITHUB_SHA}"`
   placeholders that upstream's CI substitutes; our build does not, so Release builds stamp the
   literal placeholders into every file's footer. Set them from the build. Keep the
   `Parquet.Net version X (build Y)` shape: upstream notes Spark is sensitive to it.
7. **Tests** - the fork's own tests (ThriftTest skip, plus a test for encoder buffer reuse under
   concurrent prepare if it has none) run in the private repo; in pwiz run Skyline's Parquet report
   tests, Osprey's and Carafe's Parquet tests, BiblioSpec's. Parquet output must be byte-identical
   to the current build apart from `created_by`.
8. **Prove coexistence** - a throwaway console app that references both stock `Parquet.Net` 6.1.0
   and the renamed dll, writes with ours and reads with theirs (and the reverse). This is the
   scenario that fails today.

The 4.25.0 fork (`skylinedev/Parquet.Net`) is untouched: the .NET Framework release branches use it.

## Decisions

- [x] Source stays in the private repo for now (Nick, 2026-12-10). Reason given: avoid people
      forking our copy and diverging Parquet further. To discuss on the Skyline PR. Note for that
      discussion: MIT itself asks only that the copyright and license notice be kept; it does not
      oblige changes to be sent upstream.
- [x] Names: assembly `ProteoWizard.Parquet`, namespace `pwiz.Parquet` (proposed, not objected to)

## Risks

- The namespace rename touches every `using Parquet` in consumers; mechanical but wide.
- Two non-build files name the current setup and must change with it: the
  `SkylineResources.resx` message "The Parquet.dll at {0} is not the version {1} requires"
  (goes with `IsPatchedParquetNet`), and a comment in `scripts/misc/vcs_trigger_and_paths_config.py`
  (its trigger path `Shared/Lib/Parquet` stays right). No installer file list names `Parquet.dll`.

## Progress

- 2026-12-10: Investigated, wrote this plan, created the branch from master.

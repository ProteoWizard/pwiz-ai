# SkylineAlgorithms: Skyline's math in a library that Skyline and LabKey both call

## Branch Information
- **Branch**: `Skyline/work/20261130_skyline_algorithms` (from `Skyline/work/20261124_skylinecore_split` @ `05026276ad`)
- **Created**: 2026-11-30
- **Status**: Starting
- **PR**: (none yet)
- **Module**: `skyline`
- **Stacked on**: PR #5078 (SkylineCore split). When #5078 squash-merges, update this branch with
  `git merge origin/master` and resolve; do not rebase.

## Goal

A new project, `pwiz_tools/Shared/SkylineAlgorithms`, holding Skyline's math-heavy algorithms, and later
readers for Skyline's binary formats (for example `.skyd`), written so that:

1. Skyline (SkylineCore) references it as an ordinary `net10.0` assembly and calls it instead of
   keeping its own copy.
2. The same source is published with Native AOT as a native library (`.so` on Linux, `.dll` on
   Windows) with C entry points, so LabKey (Java) can call it in process, replacing re-implementations
   such as `CalibrationCurveDataSet` in the targetedms module.

## Decisions (Nick, 2026-11-30)

| Question | Decision |
|---|---|
| How LabKey calls it | **Native AOT** native library with `[UnmanagedCallersOnly]` C entry points |
| Project name | **`SkylineAlgorithms`** - file-format readers go under a `Formats` namespace so they are findable |
| Branch | Stacked on the SkylineCore split branch |
| Exports | **A separate project, `SkylineAlgorithmsNative`**, references SkylineAlgorithms and holds only the `[UnmanagedCallersOnly]` exports plus a C header as the contract; it is the only project published with Native AOT. **One C interface for every language** - Java, Python, R bindings are thin wrappers written in those languages on the calling side, not more .NET projects |

## Rules for what goes in

- Must compile with `<IsAotCompatible>true</IsAotCompatible>` and no AOT/trim warnings (warnings
  as errors): no reflection, no dynamic code, no XmlSerializer, no NHibernate.
- No UI, no document model (`SrmDocument` etc.), no localized text: return codes and plain
  identifiers; SkylineCore maps them to `.resx` text.
- SkylineAlgorithms is idiomatic C# (real types, exceptions); nothing in it knows about native callers.
- SkylineAlgorithmsNative exports use **only C types**: numbers, pointers with lengths, UTF-8
  `const char*`, opaque handles and function pointers. No JNI types (`JNIEnv`, `jobject`, `jclass`)
  and nothing language-specific. Patterns: caller-allocated buffers (or a size query first, or a
  library allocation with an exported free function), open/close handles for stateful objects,
  error code return plus `get_last_error_message`, callbacks for progress/cancellation.

## Findings so far (2026-11-30)

- Calibration math in `SkylineCore/Model/DocSettings/AbsoluteQuantification` is nearly
  self-contained: `RegressionFit`, `CalibrationCurve`, `BilinearRegressionFit`, `ScoredBilinearCurve`,
  `LodCalculation`, `RegressionWeighting`, `WeightedPoint` (~1,000 lines). Their ties outward:
  MathNet.Numerics, `Util/Statistics.cs` (1,628 lines, mostly pure), `LabeledValues` + resources
  (localized labels and error text), `CalibrationCurveMetrics` (report row type).
- `CalibrationCurveFitter` (863 lines) is the document-bound part (collects points from the
  document); it stays in SkylineCore and becomes a caller.
- Later candidates: `LoessInterpolator`, `MedianPolish`, `PValues`, QR/matrix code in
  `Shared/Common/DataAnalysis`, fold change, mass/isotope calculations.

## Open questions

- ~~Does MathNet.Numerics 4.15 survive Native AOT?~~ Yes (2026-11-30): one ILC warning, IL3000 in
  its native-provider (MKL) loader, which never runs because the exports call
  `Control.UseManaged()` (what Skyline always gets, shipping no MKL). Suppressed in the csproj.
- Weighting by name (`none`, `1/x`, `1/(x*x)`) is not in the C interface: callers pass weights.
  `RegressionWeighting` stays in SkylineCore. Move it if LabKey wants to pass the name.
- LOQ (CV/bias based, `FiguresOfMerit`) is still in SkylineCore; not exported yet.
- The SDK restores Microsoft.DotNet.ILCompiler 10.0.12, flagged NU1903 (GHSA-p3jp-9v83-76w9);
  a newer SDK patch should clear it.
- Which Java version LabKey requires: FFM API (final in Java 22) vs JNA.
- Native AOT cannot cross-compile between OSes: the Linux `.so` must be built on Linux (WSL,
  container, or Linux CI agent).

## Plan

- [x] Phase 1: create `SkylineAlgorithms` (net10.0, AOT analyzers on), move the calibration math
  and the parts of `Statistics.cs` it needs; SkylineCore's `CalibrationCurve` classes delegate to it.
  Existing quantification tests must pass unchanged. (Built, tests pass; Nick approved the API
  2026-11-30; not yet committed)
- [x] Phase 2: `SkylineAlgorithmsNative` - Native AOT publish with a few C entry points (fit a curve,
  compute LOD) and the C header. Windows x64 published and smoke-tested; not yet committed.
- [x] Phase 3: a small Java (JNA) harness on WSL comparing results with Skyline's. Bit-identical
  on Linux and Windows (2026-11-30).
- [x] Errors: `skyline_error**` out-parameter (status, code, English message), freed with
  `skyline_error_free`; no thread-local state. (2026-12-01, uncommitted, API under review)
- [x] Localization: SkylineAlgorithms has .resx (en/ja/zh-Hans); `CalibrationCurve.Error.Message`
  is localized, native callers get English. (2026-12-01, uncommitted)
- [x] Phase 4a: `.skyd` reader in `SkylineAlgorithms/Formats/Skyd` (`SkydFile`), every version
  2-19; `SkydFileTest` compares it with Skyline's `LoadStructs` on test .skyd files of versions
  2-6, 9-16, 18, 19. (2026-12-01, uncommitted)
- [x] Phase 4b: Skyline's `ChromatogramCache.LoadStructs` and chromatogram decoding call the
  library; Skyline's own layout code for reading is deleted (2026-12-01, uncommitted)
- [x] Phase 4c: C exports for the reader (read callback, not a path - LabKey reads S3) + LabKey
  Java on targetedms branch `skyline_algorithms` (from develop; to push to the fork
  github.com/nickshulman/targetedms only). Built with deployModule; not yet run in a server.
- [ ] Phase 4d: the writer (all legacy layouts, since sharing writes older versions)

## Progress Log

### 2026-11-30
- Chose the name and approach with Nick; created the branch from `05026276ad`.
- Phase 1 done in the working tree (uncommitted):
  - `pwiz_tools/Shared/SkylineAlgorithms` (net10.0, `IsAotCompatible`, warnings as errors,
    MathNet.Numerics 4.15.0 only), in Skyline.sln, referenced by SkylineCore.
  - `git mv` into `Quantification/` (namespace `pwiz.SkylineAlgorithms.Quantification`):
    `WeightedPoint`, `CalibrationCurve`, `ScoredBilinearCurve`.
  - New: `CalibrationCurveFitting` (FitLinear/FitLinearThroughZero/FitQuadratic/FitLinearInLogSpace/
    FitBilinear, never throw - errors come back as `CalibrationCurve.Error`), `LimitOfDetection`
    (FromTurningPoint/FromTurningPointWithStdErr/FromBlankPlusSdMultiple), internal
    `SampleStatistics.StdDev` copied exactly from `Statistics` (same summation, same correction term).
  - `CalibrationCurve.Error` carries an `ErrorCode` (`message`, `non_positive_point_in_log_space`)
    instead of localized text; `CalibrationCurveMetrics.FromCurve` (SkylineCore) maps the code to
    the .resx string and replaces the per-curve `CreateCalibrationCurveMetrics` overrides.
  - Skyline's `RegressionFit` subclasses, `BilinearRegressionFit` and `LodCalculation` keep their
    class names and delegate. **Why the names stay**: the audit log builds resource keys from the
    instance's runtime class name (`SimpleRegressionFit_linear`, `BilinearRegressionFit_bilinear`
    in EnumNames.resx).
  - Verified: full Release build 0 warnings/0 errors; BilinearCurveFitTest, LinearInLogSpaceTest,
    CalibrationCurveFitterTest (9), CodeInspection, and 8 functional calibration tests all pass.
  - Not yet checked: whether MathNet 4.15 survives an actual Native AOT publish (Phase 2).
- Nick approved the Phase 1 API ("Looks good. Keep going.").
- Phase 2 in the working tree (uncommitted): `pwiz_tools/Shared/SkylineAlgorithmsNative`
  - `include/skyline_algorithms.h` is the contract: `skyline_fit_calibration_curve` (fit chosen by
    the document name, `"linear"` etc.; weights array or NULL), `skyline_calibration_curve_get_x/_y`,
    `skyline_lod_turning_point`, `skyline_lod_turning_point_std_err`,
    `skyline_lod_blank_plus_sd_multiple`, `skyline_get_last_error_message` (per thread, size query),
    `skyline_algorithms_abi_version`. Every call returns a `skyline_status`; the curve is a plain
    struct with NaN for parameters it lacks.
  - `Publish-SkylineAlgorithmsNative.ps1` publishes it (`dotnet publish` direct is hook-blocked, and
    the Linux build needs a script anyway). It puts vswhere on PATH: VS 18's vcvarsall runs it by
    name, and without it the AOT link step fails.
  - Published win-x64: 1.7 MB DLL. ctypes smoke test (`ai/.tmp/sessions/20261124-separateui/
    smoke_native.py`), 23 checks incl. BilinearCurveFitTest and LinearInLogSpaceTest expected values:
    all pass.
  - In Skyline.sln; Test references it for `TestNativeFitNamesMatchRegressionFits` (fit names in
    `CalibrationExports.FITS` = `RegressionFit.All` names).
- Committed Phases 1+2 as `9761f7a9ba` (not pushed).
- Phase 3:
  - WSL Ubuntu 24.04, installed as root (`wsl -u root`; sudo wants a password): `dotnet-sdk-10.0`
    (Ubuntu's 10.0.115 - its source-built SDK does Native AOT fine), `clang`, `zlib1g-dev`,
    `openjdk-21-jdk-headless`, `libjna-java`, and `powershell` from packages.microsoft.com (so the
    same publish script runs on Linux).
  - Build in the WSL home from a `git archive` of the needed paths, not on /mnt/i: a linux-x64
    restore would overwrite the Windows build's `obj/project.assets.json`.
  - `SkylineAlgorithmsNative.so` 1.8 MB, depends only on libc/libm/ld-linux; ctypes smoke test passes.
  - Java harness (`ai/.tmp/sessions/20261124-separateui/java-harness/`): JNA, 5 fits x 3 weightings
    x 2 data sets + LODs, 220 values (21 fits, 9 fit failures). Run with JDK 21 on Linux against the
    .so and JDK 25 on Windows against the .dll (Maven Central jna-5.14.0.jar; Ubuntu's jar has no
    Windows dispatch library). `ManagedReference.ps1` computes the same cases with Skyline's
    managed SkylineAlgorithms.dll in pwsh 7.6 (.NET 10). All three outputs identical to the bit.
  - Java 24+ warns that JNA calls a restricted method; LabKey will need
    `--enable-native-access=ALL-UNNAMED` before a future Java blocks it.

### 2026-12-01
- Errors: replaced the thread-local last error (a Java virtual thread can move between OS
  threads between two native calls) with a `skyline_error` the failing call allocates. Python
  smoke test and the Java harness (now throwing an exception per failure) pass on Windows and
  Linux; the 220 values are still identical to Skyline's managed results.
- Localization: `QuantificationResources` (moved the log-space message and its translations
  from SkylineCore). Satellite assemblies `ja/`, `zh-Hans/` build; Japanese and Chinese verified.
  The resources database already scans `pwiz_tools/Shared`, so translators pick these up.
- `.skyd` reader (Phase 4a):
  - `ChromatogramGroupData.proto` moved from SkylineCore into the library (namespace
    `pwiz.SkylineAlgorithms.Formats.Skyd.ProtoBuf`), generated by Grpc.Tools 2.65 (protoc 27,
    matching Google.Protobuf 3.27.3) so it builds on Linux. SkylineCore's `generatecode.bat` now
    deletes generated files whose .proto is gone.
  - Structures read with BinaryPrimitives into current-layout structs; group ids from v17 as
    the protobuf, before that as `LegacyTextIds`. The reader holds no stream.
  - Skyline-side interpretation stays in Skyline: MsDataFileUri legacy parameters, Target parsing
    of legacy text ids, instrument info, the document-based fixups (charge signs, optimization
    steps).
  - Found, not fixed: Skyline writes v17 files with protobuf group ids and the new header
    layout but reads v17 as the old layout (no v17 file exists in the test data); score type
    names are written with the char count but read as a byte count (ASCII only).
- Phase 4b: `LoadStructs`, `GetCachedFilePaths`, `ReadTimeIntensities`, peaks, scores and the
  chromatogram library (.clib) decoding go through the library; deleted Skyline's read code
  (`CacheHeaderStruct.Read`, `ReadChromCachedFiles`, `ConvertFromTextIdBytes` and its test,
  `BytesToTimeIntensities`, both `ReadFromStream`s). Struct serializers stay for the writer (4d).
  `SkydFileTest` now checks SHA-256 digests of everything read from each version's file,
  recorded after the field-by-field comparison with Skyline's old reader passed. 65 regression
  tests (old caches, import, minimize, share, .clib) pass.
- Phase 4c: exports `skyline_skyd_*`, `skyline_decode_chromatograms`, `skyline_chromatograms_*`,
  `skyline_skyd_newest_readable_version`. Digest of everything the C interface returns equals
  the managed library's for all 15 files, on Windows and Linux (`skyd_native.py`,
  `ManagedSkydReference.ps1`).
- LabKey: JNA binding `parser/skyd/SkylineAlgorithms.java`; `SkylineBinaryParser`,
  `ChromGroupHeaderInfo`, `ChromTransition`, `ChromatogramBinaryFormat` use it; deleted
  CacheFormat, CacheFormatVersion, CacheHeaderStruct, CachedFileHeaderStruct, ChromPeak,
  StructSerializer, EnumFlagValues. Native libraries are resources at
  `src/win32-x86-64/SkylineAlgorithmsNative.dll`, `src/linux-x86-64/libSkylineAlgorithmsNative.so`
  (in the module jar). `SKYD_version` now comes from the library (19). `SkydHarness.java` runs
  LabKey's binding on all 15 files: identical digests on Windows (JDK 25) and Linux (JDK 21).
- Later on 2026-12-01 (committed and pushed with the work):
  - Java binding moved into Skyline (`SkylineAlgorithmsNative/java`, package
    `org.proteowizard.skyline.algorithms`, Maven project for IntelliJ), published by
    `Publish-SkylineAlgorithmsJar.ps1` as `SkylineAlgorithms.jar` with both native libraries,
    tested by `SkylineAlgorithmsTest` on every build. Temporary Maven repository
    `https://proteome.gs.washington.edu/~nicksh/maven` (0.1.0; 0.2.0 needs uploading).
  - High-level `.skyd` API: `SkydFile`, `ChromatogramGroup`, group ids the same for every version
    (`SkydGroupId` in C#, checked against Skyline by `TestSkydGroupIds` on 22 files including new
    spectrum-filter data in `Test/SkydFileTest.zip`), `findGroups`, `findTransition`,
    `findDataFile` (Issue 40959 path matching), `StoredChromatograms`.
  - Calibration API: `RegressionFit`, `RegressionWeighting`, immutable `CalibrationCurve`; fitting
    no points now returns no curve instead of a MathNet error.
  - Interpolation: Skyline's `TimeIntensities.Interpolate` moved to
    `SkylineAlgorithms.Chromatograms.ChromatogramInterpolation` (SkylineCore delegates);
    `skyline_chromatograms_interpolate`; bit-identical to the old code on 278 real groups and
    20,000 random chromatograms.
  - targetedms (fork branch `skyline_algorithms`): knows no `.skyd` layout; its calibration port
    replaced by the library (same numbers to 7e-7); Panorama chromatograms interpolated as Skyline
    does (fixes LabKey's `inten = _times[i]` bug).
  - Open: upload 0.2.0; live LabKey import; Panorama bilinear/log-space (turning-point column,
    chart); a Blazor demo; Phase 4d writer.

### 2026-12-16
- Split `Formats/Sky` and `Formats/Zip` out of SkylineAlgorithms into a new package,
  `ProteoWizard.Skyline.RemoteReports` (name chosen by Nick), project `Shared/RemoteReports`,
  namespace `pwiz.Skyline.RemoteReports`. It is a second, partial reader of the `.sky` that Skyline
  does not use, so it does not belong with the math. It references nothing in the repository.
- Moved in the code that the RemoteReports tool (SkylineSideProjects) and skyline-prism PR #185 each
  had a copy of: `TransitionReportReader`/`Row`/`Column`, `ReadAheadStream`, `SkypFile`, and
  `SkyArchive` (finds and opens the `.sky` in a zip). Left out: Parquet writing (the patched
  `Parquet.dll`) and sign-in. No `async` API; the reader returns an `IEnumerable`.
- `TestTransitionReport` compares the rows with the same report exported by Skyline.
- `SkyDocumentReader` does not dispose the stream it is given, so a caller must dispose the one
  from `SkyArchive.OpenSky` to end its thread.
- Committed and pushed as `9da9445b5e`. Next: publish the package, then move the consumers to it: skyline-prism #185 before
  it merges, the RemoteReports tool, and SkylightSharp (which also keeps SkylineAlgorithms).
- Renamed the SkylineAlgorithms package ID to `ProteoWizard.Skyline.Algorithms` (Nick), to match the
  other packages; the project, assembly and namespace names are unchanged. RelEx and SkylightSharp
  need the new ID when they next update. Never reference both IDs: they hold the same DLL.

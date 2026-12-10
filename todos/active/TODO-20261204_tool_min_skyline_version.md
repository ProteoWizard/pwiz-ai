# External tools: tool.json manifest with Skyline version ranges

## Branch Information
- **Branch**: `Skyline/work/20261204_tool_min_skyline_version` (in `I:\git_i\sky_externaltoolversion`)
- **Base**: `master` (last merged in 2026-12-09, `68c69774cd`)
- **Created**: 2026-12-04 (this TODO written 2026-12-09, from the branch's commits)
- **Status**: In Progress - pushed through `21adb4dd8f`, no PR yet
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: (none yet)

## Objective

Let an external tool say which versions of Skyline it works with, and let one tool zip serve
both .NET Framework Skylines and .NET 10 Skylines.

A tool zip may now carry `tool-inf/tool.json` beside its `.properties` files. Skylines that read
it use it; older Skylines and the Tool Store keep reading the `.properties` files. In it the tool
gives a minimum Skyline version, and each menu item a min/before version range and the platforms
it runs on. The Tool Store dialog reads `tool.json` out of the zip on the server with HTTP Range
requests, so it can say that a tool needs a newer Skyline without downloading it.

## Done

- [x] `ToolManifest` (`Model/Tools/ToolManifest.cs`): tool.json classes; `.properties` tools
      convert to the same manifest and go down the same install path. Tool `minSkylineVersion`
      refuses the install; menu items take `minSkylineVersion` / `beforeSkylineVersion`.
      Localizable menu titles (`LocalizedText`), kept in settings as a JSON attribute. `53832e3389`
- [x] Menu item `platforms` ("windows", "macos", "linux"; left out means Windows only). Skyline
      installs only the items for its platform and refuses a tool with none. `dd7facde43`
- [x] Tool Store reads `tool.json` from the zip with Range requests: localized description,
      supported versions, Install disabled when the tool needs a newer Skyline or another
      platform. Zip WebDAV address comes from the tool's icon URL and the download action's file
      name. `dc3556ffa7`
- [x] Zip reading in `pwiz_tools/Shared/CommonUtil/SystemUtil/Zip`: `ZipDirectoryReader` and
      `ZipEntry` (copied from SkylineAlgorithms), abstract `PartialZipReader` with
      `StreamZipReader` and `HttpZipReader` subclasses, `LongRange` record struct. `16251383ae`
- [x] Tool zips carry a net472 exe at the root (what `.properties` point at) and a .NET 10 exe in
      `net10\` (what tool.json points at). Done for the AI Connector and for
      AdvancedEditingCommands, which absorbed SortProteinsTool; its Sort Proteins items are in
      tool.json only. `002f35ad4f`
- [x] AI Connector calls `IJsonToolService` for the methods the running Skyline lists, and the
      legacy `IToolService` otherwise or when the JSON pipe is busy or missing.
      `StartMcpConnection` added to `IJsonToolService`. `de5f94dda1`, `21adb4dd8f`
- [x] Sort Proteins reads its report with `TextFieldParser` (framework class, no extra DLL in
      either build). It is meant as an example for tool authors. `16251383ae`
- [x] Four rounds of code review fixes: `1adbdc3c62`, `e5047615f4`, `404342b404`, `21adb4dd8f`

## Remaining

- [ ] Run `TestToolStoreZipRangeRead` (TestConnected). It is the only test that runs
      `HttpZipReader`, and it has not run since `HttpRangeReader` became that subclass: on this
      machine the working copy points `WebToolStoreClient.TOOL_STORE_URI` at
      `http://localhost:8080` and no LabKey server was up.
- [ ] Run Sort Proteins against a live Skyline after the `TextFieldParser` change. It builds for
      both frameworks; it has not been run.
- [x] `ZipEntry` is a sealed record (2026-12-09). The copy in SkylineAlgorithms
      (`I:\skygit_core\sky_algorithms`, `Formats\Zip`) has the same edit uncommitted; Nick said
      to leave that checkout alone. That copy also still has `ByteRange` and no reader subclasses.
- [ ] `/code-review` on the branch, then open the PR (`skyline:` prefix and label).
- [ ] Publish the tool zips to the Tool Store once Skylines that read tool.json are released.

## Notes

- **Do not commit**: the `TOOL_STORE_URI` switch to localhost in `ToolsUI/ToolStoreDlg.cs`, and
  the untracked `TestConnected/LocalToolStoreScratchTest.cs` and `ToolStoreScratch.zip`. They
  are Nick's local Tool Store debugging.
- **SkylineAiConnector.zip** is built with
  `Build-Skyline.ps1 -Target AiConnector -Configuration Release`. A Debug build is 10.5 MB
  against 6.9 MB and was nearly committed on 2026-12-09. `SkylineMcpTest.EXPECTED_ZIP_VERSION`
  (26.1.2.343) must match the zip's stamp, which changes with the day of the HEAD commit.
- **AdvancedEditingCommands has no wrapper script**; `dotnet build` on its csproj builds both
  frameworks and the zip (the build hook blocks an agent from running it).
- **Records** (asked 2026-12-09): `LongRange` and `ZipEntry` are records. The tool.json classes
  are not:
  Json.NET fills settable properties and they hold lists and dictionaries, which a record
  compares by reference. Types in projects that also build for net472 (SkylineTool, the AI
  Connector, AdvancedEditingCommands) need an `IsExternalInit` polyfill before they can be
  positional records.
- **Tests**: `TestInstallTools`, `TestToolStore`, `TestToolUpdates`, `TestConfigureToolsDlg`,
  `TestSkylineMcp`, `TestJsonToolServer` (has `TestStartMcpConnection`); all but the last were
  run and passed on 2026-12-09 at `21adb4dd8f`.

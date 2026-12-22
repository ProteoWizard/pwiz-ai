# External tools: tool.json manifest with Skyline version ranges

## Branch Information
- **Branch**: `Skyline/work/20261204_tool_min_skyline_version` (in `I:\git_i\sky_externaltoolversion`)
- **Base**: `master` (last merged in 2026-12-09, `68c69774cd`)
- **Created**: 2026-12-04 (this TODO written 2026-12-09, from the branch's commits)
- **Status**: Completed
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5126](https://github.com/ProteoWizard/pwiz/pull/5126) (merged 2026-12-22). Its screenshots are in `nickshulman/pr-assets`,
  `pwiz/5126-tool-json-manifest/`.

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
- [x] Tool Store list shows each tool's name from its tool.json in the UI language; the dialog
      reads every tool's tool.json when it opens. `c64f2f1d17`
- [x] Fixed Chinese: Skyline's Chinese culture is `zh-Hans`, so a translation keyed `zh-CHS` or
      `zh-CN` (children of it) never matched. `LocalizedText.GetText` now also takes a
      translation whose culture is within the UI culture; the tool.json files use `zh-Hans`.
      Found by driving Skyline in Chinese; the old test set the culture to `zh-CHS`. `c64f2f1d17`
- [x] AI Connector description in ja / zh-Hans, Advanced Editing Commands name in ja / zh-Hans
      (Claude first drafts, no native review). `c64f2f1d17`
- [x] `TestToolStoreZipRangeRead` passed 2026-12-09 against the local LabKey Tool Store
      (working-copy `TOOL_STORE_URI` at localhost). Not run against skyline.ms.
- [x] Menu titles follow a language switch (tools installed in English showed ja, then zh
      titles); this needed no change, `TitleTranslations` is saved with the installed tool.

## Remaining

- [ ] Translate the new resource strings (e.g. "Requires {0} version {1} or later."), which
      show in English in the Japanese and Chinese Tool Store dialog.
- [ ] The Tool Store list box is too narrow for longer localized names (clipped in Japanese).
- [ ] Glimpse (`I:\git_i\skyline-glimpse`, local branch `tool-json-manifest`, uncommitted): adds
      tool.json with ja / zh-Hans descriptions and a test that it matches the .properties.
      `build/package-and-verify.ps1` passed. No `minSkylineVersion`: Mike to supply it.
- [ ] No screenshot or live check yet of a tool with Install disabled (needs a newer Skyline or
      another platform); only `TestToolStore` covers it.
- [ ] Run Sort Proteins against a live Skyline after the `TextFieldParser` change. It builds for
      both frameworks; it has not been run.
- [x] `ZipEntry` is a sealed record (2026-12-09). The copy in SkylineAlgorithms
      (`I:\skygit_core\sky_algorithms`, `Formats\Zip`) has the same edit uncommitted; Nick said
      to leave that checkout alone. That copy also still has `ByteRange` and no reader subclasses.
- [ ] `/code-review` on the branch, then mark #5126 ready for review. Also run
      `TestJsonToolServer`, never run on this branch by a session.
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
  run and passed on 2026-12-09 at `21adb4dd8f`, and again with `CodeInspection` before
  `c64f2f1d17`.
- **Local Tool Store for demos**: LabKey at `http://localhost:8080`, folder
  `home/software/Skyline/tools`. It refuses an upload with the version a tool already has;
  replace the zip over WebDAV in the tool's `_tool_<Name>_<Version>/@files` folder instead.
  Helper script and all captures: `ai/.tmp/sessions/20261209-externaltool/`.

## Progress Log

### 2026-12-22 - Merged

PR #5126 merged as commit `cd176d6295`. Skyline reads an optional `tool-inf/tool.json` with version
ranges, platforms and localized text, the Tool Store dialog reads it from the zip on the server, and
Skyline downloads the .NET runtime a tool needs when its own will not do. The unchecked items under
Remaining were not done before the merge; nor were running the .NET 11 AI Connector in Skyline and
`TestToolStoreZipRangeRead` against skyline.ms. No follow-up issues were filed for them.

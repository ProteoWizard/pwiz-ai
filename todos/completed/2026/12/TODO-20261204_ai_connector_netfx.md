# AI Connector back on .NET Framework, MCP server on the runtime Skyline ships

## Branch Information
- **Branch**: `Skyline/work/20261204_ai_connector_netfx` (in `C:\proj\pwiz` on UW25; local commit
  `210a463e5c`, not pushed)
- **Base**: `master`
- **Created**: 2026-12-04
- **Status**: Completed - shipped in Nick's PR #5107 (see the last Progress Log entries); the
  design below is superseded except for the .NET Framework connector window
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5107](https://github.com/ProteoWizard/pwiz/pull/5107) (merged 2026-12-08; Nick's;
  commit `95f7322012`). The local
  branch `Skyline/work/20261204_ai_connector_netfx` was never pushed and is now only a reference
- **Related**: `TODO-20261201_net10_first_daily_release.md` (the private-runtime installer this
  depends on)

## Objective

Skyline 26.1.2 installs with its own .NET 10 runtime in its install folder and no machine-wide
runtime (decided 2026-12-02), so a framework-dependent .NET 10 tool finds nothing to run on.
The AI Connector should just work from that Skyline, with nothing else to install, and from a
.NET Framework Skyline too.

## Design (decided with Brendan, 2026-12-04)

- **The connector window (`SkylineAiConnector.exe`) is .NET Framework 4.7.2 again.** .NET
  Framework is part of Windows, so the connector always starts. It is the program that deploys
  the MCP server, finds a runtime for it and tells the user when there is none, so it must not
  need that runtime itself. On master it had become .NET 10 in the tree-wide retarget
  (`577295a7a3`, 2026-08-28), not by a decision about the connector.
- **The MCP server (`SkylineMcpServer.exe`) stays .NET 10** and looks for its runtime, in order:
  `..\dotnet` beside the deployed server (`%USERPROFILE%\.skyline-mcp\dotnet`), `DOTNET_ROOT`,
  a machine-wide installation. `AppHostDotNetSearch` / `AppHostRelativeDotNet` in its csproj.
- **`.skyline-mcp\dotnet` is a directory junction** the connector makes to the `dotnet` folder
  of the Skyline that started it (found from the Skyline process). No administrator rights.
- **The rule** (`McpServerDeployer.EnsureDotNetRuntime`): a link that still leads to a runtime
  is left alone, whichever Skyline starts the connector, so Skyline and Skyline-daily never
  take the server from each other. A link whose Skyline was uninstalled is replaced. With no
  link, a machine-wide .NET 10 is enough and no link is made; otherwise the link goes to the
  starting Skyline's runtime. No runtime anywhere: the ".NET 10.0 Required" message.
- **Chat app configurations are not touched by any of this.** They hold only the server's path,
  as before. Brendan's constraint: rewriting them forces a restart of the LLM clients, and two
  Skylines must not wrestle over them. Recording the runtime in each client's entry (`env`)
  was considered and dropped for that reason; it would also have needed seven variants (five
  JSON files, two CLIs).
- Not chosen: Skyline setting `DOTNET_ROOT` for the tools it starts (exclusive, so a tool built
  for another .NET version would fail), and the MCP server carrying its own runtime (tens of MB
  in a 2 MB ZIP).

## What changed

- `SkylineTool.csproj`: `net10.0-windows;net472`. The connector talks to Skyline through
  `RemoteClient`, and BinaryFormatter matches types by assembly name, so it needs a .NET
  Framework `SkylineTool.dll` and cannot compile the sources into its own assembly. net472 gets
  `System.Web`, `System.Drawing`, `Microsoft.CSharp` and the `System.Text.Json` package; the
  `System.Runtime.Serialization.Formatters` package is for .NET 10 only.
- `SkylineAiConnector.csproj`: `net472`, `Prefer32Bit` false (it reads the Skyline process's
  path), `System.Text.Json` 8.0.5; publishes the MCP server instead of building it, because
  the SDK applies `AppHostDotNetSearch` only on publish (a build's executable silently keeps
  the machine-wide search; found the hard way on the installer). Both projects exclude a
  leftover Jam `Properties\AssemblyInfo.cs` (CS0579 in a checkout Jam once ran in).
- `ChatAppRegistry.cs`: the `Skyline/skyline_26_1_1` version (no `ArgumentList` or
  `EnumerationOptions` on .NET Framework). The registration logic is unchanged.
- `McpServerDeployer.cs`, `MainForm.cs`: the runtime link and its rule.
- `SkylineAiConnector.zip` rebuilt (2.3 MB, 26.1.2.338); `EXPECTED_ZIP_VERSION` updated.
- pwiz-ai: `Build-Skyline.ps1 -Target AiConnector` no longer forces `-f net10.0-windows`.

## Verification so far (UW25, 2026-12-04)

- [x] `Build-Skyline.ps1 -Target AiConnector` and the Skyline build both succeed
- [x] `TestSkylineMcp` passes against the rebuilt ZIP
- [x] The published server reports "Embedded app-relative .NET path: '..\dotnet'", search
      options 14, and falls back to the machine-wide runtime when there is no link
- [x] Mechanism, before building on it: no link -> machine-wide; link -> linked runtime;
      dangling link -> the server fails (no fallback), which is what the rule repairs
- [x] `ai/.tmp/sessions/20261201-daily-release/Test-ConnectorRuntimeLink.ps1` drives the built
      `EnsureDotNetRuntime` against temporary folders: 7 cases pass (nothing anywhere; machine-wide
      only; first link; second Skyline leaves it; uninstall then repair; dangling link removed
      when machine-wide exists; removing a link never deletes its target)
- [x] The connector window starts on the .NET Framework CLR, 64-bit
- [ ] From a Skyline: connect, deploy, link, and a chat app starting the server. Not run here
      (UW25 has a machine-wide .NET 10, so no link is made). Brendan's Windows Sandbox run

## Remaining

- [ ] Sandbox run with the private-runtime Skyline-daily 26.1.2.336 and the ZIP installed from
      disk (`https://skyline.ms/software/Skyline-test-net10/SkylineAiConnector.zip`)
- [ ] Turn the link-rule script into a test in the tree
- [ ] `tool-inf/info.properties` and `docs/index.html` still say the .NET 10.0 Desktop Runtime
      is required; reword for "included with Skyline-daily 26.1.2 and later"
- [ ] A user-visible message when the link cannot be made (a profile on a volume without
      junction support)
- [ ] `/code-review`, then the PR; ask Matt to review
- [ ] Tool Store: publish after 26.1.2 ships; the listing's requirement line changes

## Progress Log

### 2026-12-04 - Session start
* Brendan asked whether the connector could stay on .NET Framework; it had been ported in the
  tree-wide retarget. Rebuilt it as net472 with `SkylineTool` multi-targeted.
* Replaced the planned per-client `env` entry with the link beside the deployed server after
  Brendan's rule that a working client configuration is never rewritten.
* Nick (lab meeting) expected the default installer to embed .NET 10 already. It embeds
  Microsoft's runtime installer and runs it (per-machine, UAC, slow); the private-runtime
  installer embeds the runtime's files. Same download size, no second installer.

### 2026-12-05 - Moved into PR #5107
* Nick's #5107 compiles the MCP server with Native AOT: one native executable, no .NET runtime,
  ZIP 2 -> 6 MB. That removes the reason for the runtime link, its rule and the
  `AppHostDotNetSearch` publish: the server has nothing to find, so nothing goes stale when a
  Skyline is uninstalled or two are installed. Dropped all of it.
* Kept from this branch, with Brendan and Nick agreeing: the connector window on .NET Framework,
  so the tool keeps working from pre-.NET 10 Skyline-daily releases. Pushed to Nick's branch as
  `95f7322012`: connector `net472`, `SkylineTool` `net10.0-windows;net472`, System.Text.Json
  10.0.0 for net472 (his source-generated `SkylineJsonSerializerContext` compiles there
  unchanged), his Claude Code registration kept with the .NET Framework forms of
  `ArgumentList` / `EnumerationOptions`, the .NET runtime removed from the tool's prerequisites,
  ZIP rebuilt as 26.1.2.339 (6.5 MB). His `DOTNET_ROOT` for tools Skyline starts is untouched.
* Verified on UW25: `-Target AiConnector`, the Skyline build, SkylineMcpTest, the three Upgrade
  functional tests, CodeInspection; the native server lists the same 67 tools; the connector
  window starts on the .NET Framework CLR. Not yet: a sandbox run from a Skyline.
* The Native AOT link failed in the AI session until `vswhere.exe` was on PATH. Not Visual
  Studio (18.12.1, stable) and not the PR: Claude Code's shell sets
  `NoDefaultCurrentDirectoryInExePath`, VsDevCmd.bat runs `vswhere.exe` by name from its own
  folder, and the "not recognized" message lands in the linker path `findvcvarsall.bat`
  returns. With the variable removed the script returns the path cleanly. `Build-Skyline.ps1`
  now clears it. A developer terminal and TeamCity are unaffected.

## Follow-up (Nick and Brendan, 2026-12-05): tool-inf-ex and a minimum Skyline version

The connector window stays .NET Framework only because Skyline releases already in the field
would otherwise start a tool they cannot run. Two changes to the tool-inf specification would
let a tool move on without leaving old releases with a crash:

- **`tool-inf-ex`**: a second description folder that newer Skylines read in preference to
  `tool-inf`. A tool carries both. Old releases see `tool-inf`, whose command only shows a
  message box saying a newer Skyline is needed; new releases see `tool-inf-ex`, whose command
  runs the real executable, which may then depend on .NET 10.
- **A minimum Skyline version in the tool-inf specification**, so that Skyline itself shows
  that message and no backward-compatible message-box program is needed the next time.

Not started; neither is part of #5107.

### 2026-12-08 - Merged

PR #5107 merged as commit `76351c2ef3`. From this TODO it carries the connector window on .NET
Framework with `SkylineTool` multi-targeted; the runtime link and its rule were dropped when
Nick's Native AOT server removed the need for them. The "Remaining" list above is superseded:
the sandbox runs were done against #5107's ZIP (see
`TODO-20261201_net10_first_daily_release.md`, 2026-12-07 and 2026-12-08), and the link-rule
test, the junction message and the runtime wording no longer apply. Deferred, not started: the
`tool-inf-ex` / minimum Skyline version idea above. Connector work continues in
`TODO-20261208_ai_connector_followup.md`.

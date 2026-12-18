# AI Connector follow-up to #5107: registration over an existing install, and no hidden tools

## Branch Information
- **Branch**: `Skyline/work/20261208_ai_connector_followup` (in `C:\proj\pwiz` on UW25)
- **Base**: `master`
- **Created**: 2026-12-08
- **Status**: Completed 2026-12-18 - #5118 merged 2026-12-08 as `a14be5f72c`; see Resolution
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5118](https://github.com/ProteoWizard/pwiz/pull/5118) (merged 2026-12-08)
- **Related**: [#5107](https://github.com/ProteoWizard/pwiz/pull/5107) (merged 2026-12-08, what this
  follows), `TODO-20261201_net10_first_daily_release.md` (the sandbox testing that found these)

## Objective

Finish the AI Connector for the Tool Store after #5107: the fixes Brendan's Windows Sandbox
testing turned up after that PR's last push, and one design change. The ZIP this produces is
the one to publish to the Tool Store; the Skyline-daily 26.1.2 release does not wait for it.

## Tasks

- [x] **Registering Claude when Claude Code already has the server.** Installing over the Tool
      Store connector (Claude Desktop and the `claude` CLI both registered by it) left the
      Claude box unchecked, correctly, since the old Claude Desktop entry is in a folder current
      builds do not read; checking it failed with "claude CLI failed: MCP server skyline already
      exists in user config". `AddToClaudeCode` now removes an existing entry first. Commits
      `a89bc36498` and `d84f5c8b9e` (ZIP 26.1.2.342, pin updated), cherry-picked from the
      commits held back from #5107. Reproduced and verified on UW25 with
      `ai/.tmp/sessions/20261201-daily-release/Test-ReAddClaudeCode.ps1`; `TestSkylineMcp` passes.
      Retested by Brendan in the sandbox 2026-12-08: works.
- [x] **List every tool; explain at call time** (decided by Brendan, 2026-12-08). Today the MCP
      server hides tools the targeted Skyline cannot run (`ToolAvailability`, Nick's #4772,
      2026-10-08, also on the 26.1.1 line): at `tools/list` it reads the `IJsonToolService`
      method names from the `SkylineTool.dll` beside the targeted Skyline and drops tools whose
      `[RequiresJsonToolServiceMethod]` methods are missing; after each tool call it sends
      `tools/list_changed` when the target's methods differ. Seen in the sandbox: 66 of 67 tools
      against 26.1.1.340 (`skyline_show_full_scan` needs `ShowFullScan`, master only), and after
      upgrading Skyline the tool stayed hidden until Claude Desktop was restarted. With Skyline
      and Skyline-daily side by side the list depends on which was targeted when the session
      began, and the hidden direction is silent. Brendan: it also keeps the LLM from explaining
      to the user what is going on, for example when they ask for a tool in Skyline that they
      know exists in Skyline-daily.
      Change: remove the list filter and the change notification in `Program.cs`; keep the
      attributes and use them to make the existing call-time message specific (the missing
      capability, the connected Skyline's version, that a newer Skyline-daily is needed).
      Done in `067905ce3c` (ZIP rebuilt after it, still 26.1.2.342): the two filters,
      `ToolAvailability.cs`, `RequiresJsonToolServiceMethodAttribute.cs`, its 26 uses and
      `SkylineConnection.GetTargetProcessId` are removed; `SkylineTools.MethodNotFoundMessage`
      says the tool is not available in the connected Skyline, to look for a newer one with
      skyline_get_instances / skyline_set_instance, else tell the user an update is needed.
      `TestSkylineMcp` already asserts the exact advertised tool set against the source.
      Not yet seen: the message itself (needs an older Skyline; sandbox, 26.1.1.340 and
      skyline_show_full_scan). Still to do: tell Nick.
- [x] Partial Claude registration shown as the checkbox's third state, with the status line
      "Claude: Skyline is registered for some Claude apps but not all. Click Claude to finish."
      (Brendan chose the tri-state box). `ChatAppRegistry.GetClaudeRegistration` returns a
      `CheckState`; a click on the third state finishes the registration instead of going to
      unchecked and removing it. In `067905ce3c`. Driven on UW25 with
      `ai/.tmp/sessions/20261201-daily-release/Test-ClaudeTriState.ps1` (Indeterminate, click,
      Checked; image `connector-partly-registered.png` beside it).
- [x] **Claude Code installed after Skyline was started was "not installed"** (Brendan, sandbox,
      2026-12-08; it took a Skyline restart). The connector looked for `claude.exe` on its own
      PATH, which is Skyline's, which is that of whatever started Skyline. Not only ClickOnce:
      the common case is Skyline already open when Claude Code is installed; also a browser or
      installer (`/LAUNCH` after an upgrade) that was running before. `FindClaudeCli` now
      searches the process PATH, the user and machine PATH in the registry, and
      `%USERPROFILE%\.localin`, and `RunClaudeCli` starts the full path. `783cc4824e`, ZIP
      `f35a3323ec`. Verified on UW25 with PATH cut to the Windows folders
      (`ai/.tmp/sessions/20261201-daily-release/Test-FindClaudeCli.ps1`): found, registered.
- [ ] Retake `tool-inf/docs` screenshots s-04, s-06, s-07 (two checkboxes and the old dialogs);
      s-05 is no longer referenced.
- [ ] Confirm each `SkylineMcpServer` process exits when its client does (three were running
      after a Claude Desktop restart in the sandbox; one per client is expected). A leftover
      one would lock the file the connector deploys over.
- [x] `/code-review medium` (8 findings, 7 fixed in `641c7b8d9a`, 1 dropped) and PR #5118. TeamCity pending.
- [ ] Sandbox: the final ZIP on ClickOnce 26.1.1.340 over the Tool Store copy, and on
      Skyline-daily 26.1.2.
- [ ] Tool Store publish (after 26.1.2 ships, or sooner: the Tool Store copy, 26.1.1.316, cannot
      register the Chat tab on current Claude Desktop builds).

## Progress Log

### 2026-12-08 - Session start
* #5107 merged as `76351c2ef3`. Branched from it and cherry-picked the two held-back commits.

* Implemented the tool listing change and the tri-state Claude box; `TestSkylineMcp` and
  CodeInspection pass. ZIP in `Skyline-test-net10` for Brendan's sandbox. Nothing pushed yet.

* 2026-12-08: test builds are now numbered one apart regardless of the day (Brendan), with
  `Build-Skyline.ps1 -Target AiConnector -Configuration Release -ConnectorVersion <version>`.
  ZIP 26.1.2.343 (`1e9c1bc6ca`) is the code of `783cc4824e`; server exe 14,499,840 bytes.
* 2026-12-08, Brendan in the sandbox with ZIP 26.1.2.343: on 26.1.1.340 all 67 tools are listed
  and skyline_show_full_scan returns the full "not available in ... needs a newer Skyline"
  message; after upgrading to 26.1.2.340 the tool works. The tri-state Claude box and the
  "already exists" fix also pass, and every upgrade went smoothly. Not yet reported: Claude
  Code installed after Skyline was started.
* 2026-12-08: help page and `info.properties` updated for the single Claude choice (`500df349f1`,
  ZIP 26.1.2.344, 29 files): supported-clients lines, the partly registered state, "Verifying the
  Connection" now asks the AI for the Skyline version instead of walking Claude Desktop settings
  that have moved, troubleshooting rewritten; s-05, s-09, s-10 deleted. Still showing the old
  window: s-04, s-06 (must become the "Close Claude?" prompt), s-07, s-08. Nick will be a
  reviewer on the PR (Brendan), so no separate note to him.
* 2026-12-08: Brendan retook s-02, s-04, s-06, s-07, s-08, s-09, s-10 in `C:\proj\daily` (uncommitted
  there, on the stale `test/pr5107-candidate` branch). Copied into this branch as `1f9b0e1c54`
  (ZIP 26.1.2.345), with the email address at the top of s-09 blanked and the Claude Desktop
  steps restored as Settings > Plugins. Open: s-02 still shows the Tool Store listing of
  26.1.1.316 with the old description (retake after the Tool Store publish); `C:\proj\daily`
  to be moved to `master`.

### 2026-12-08 - Code review and PR #5118
`/code-review medium`, 8 findings. Fixed in `641c7b8d9a`: a Claude-Data folder gets the Claude
Desktop entry even before it holds a config file (an old file elsewhere no longer counts as the
registration); a Claude Code entry already running the deployed server is left alone, so the
remove-then-add only happens when it points elsewhere; `RunClaudeCli` drains output, and kills
and reports a run over 10 s; after a failed attempt that leaves Claude partly registered the
next click removes; `ShowClaudeRegistration` returns the state instead of writing the status
line; `GetPathFolders` (process, user and machine PATH, de-duplicated) serves both
`FindClaudeCli` and `FindCodexExe`; the stale comment in `SkylineMcpTest`. Dropped: a test of
the call-time message, which needs an older Skyline to call. ZIP 26.1.2.342 (6,373,226 bytes),
also in `Skyline-test-net10`. Not tested: the failed-registration path and Codex on the
registry PATH. Nick is the reviewer.

### 2026-12-08 - Nick's review of #5118
Nick left three suggestions on the MCP server part (PR comment, no inline threads); he agrees
with listing every tool.
* **#2, done** (`c81f9d9697`): the tool-unavailable message no longer says to switch instance
  and try again (the call's arguments came from the connected document). Wording approved by
  Brendan: the facts, then a suggestion, not an order, because a model often has another way
  and may be running autonomously. `SkylineTools.ToolUnavailableMessage` lists a newer Skyline
  running (process, document), else one installed but not running, else says none. Seen live
  from ClickOnce 26.1.1.340 on UW25 for the installed and none forms; the running form was not
  seen. "Newer" is by version number only.
* **Found on the way, done** (`84cc736723`, Brendan): `skyline_list_installed` missed installer
  installs "for me" and gave "ClickOnce (auto-update)" as a ClickOnce version. It now reads the
  Uninstall registry entries (new scope `user_installer`) and the newest exe under
  `%LOCALAPPDATA%\Apps.0` for ClickOnce. Verified with a scratch per-user install of 26.1.2.342.
* **#1 and #3, deferred to a separate PR** (Brendan): bring back the reader of each instance's
  `IJsonToolService` methods and the tool-to-method attributes, used at call time only. #1: name
  in the message the running instances that have the tool. #3: have `skyline_get_instances`
  list, per instance, the tools it cannot run (or "unknown" when its SkylineTool.dll cannot be
  read). Not started.
ZIP 26.1.2.342 (6,378,718 bytes) pushed and in `Skyline-test-net10`. Replied to Nick on the PR.

### 2026-12-08 - Merged

PR #5118 merged as commit `a14be5f72c` (17/17 checks green on `3b83393a8a`; Brendan merged, no
recorded review; Nick had not answered the reply to his suggestions). Shipped: every tool
listed with the call-time message and its newer-Skyline facts, `skyline_list_installed` for
per-user installer installs and real ClickOnce versions, the tri-state Claude checkbox, the
"already exists" and stale-PATH fixes, the code review fixes, the help page with Brendan's
screenshots and the expanded "What You Can Do", the Tool Store description. Work branch deleted,
local and remote. The ZIP on master is 26.1.2.342 (6,379,371 bytes), identical to the copy in
`Skyline-test-net10`.

**Not done, why this TODO stays active:**
- [ ] Publish master's `SkylineAiConnector.zip` to the Tool Store (not published yet)
- [ ] Retake `s-02.png` (Tool Store dialog) after the publish; it shows 26.1.1.316 and the old
      description
- [ ] Follow-up PR for Nick's #1 and #3 (instance method reader at call time; unavailable
      tools per instance in `skyline_get_instances`)
- [ ] Confirm each `SkylineMcpServer` process exits when its client does
- [ ] The message form for a newer Skyline running alongside has not been seen live

### 2026-12-18 - Completed

Closed at Brendan's request. The work branch was already deleted when #5118 merged.

## Resolution

**Status**: Completed. PR #5118 merged 2026-12-08 as `a14be5f72c`: registration over an
existing install, every tool listed with a call-time message, `skyline_list_installed` for
per-user installs, the tri-state Claude checkbox, and the help page.

The items under "Not done, why this TODO stays active" were not confirmed done when this was
closed: the Tool Store publish and the `s-02.png` retake after it, the follow-up PR for Nick's
#1 and #3, the `SkylineMcpServer` exit check, and seeing the newer-Skyline message live.

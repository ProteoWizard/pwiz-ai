# AI Connector follow-up to #5107: registration over an existing install, and no hidden tools

## Branch Information
- **Branch**: `Skyline/work/20261208_ai_connector_followup` (in `C:\proj\pwiz` on UW25)
- **Base**: `master`
- **Created**: 2026-12-08
- **Status**: In Progress - two commits local, not pushed; no PR yet
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: (pending)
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
      Not yet retested by Brendan in the sandbox.
- [ ] **List every tool; explain at call time** (decided by Brendan, 2026-12-08). Today the MCP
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
      Check what `SkylineMcpTest` asserts about filtering. Tell Nick.
- [ ] Optional status line when Claude is registered for some Claude apps only ("check the box
      to finish"), for everyone upgrading from the Tool Store connector. Offered to Brendan,
      not decided.
- [ ] Retake `tool-inf/docs` screenshots s-04, s-06, s-07 (two checkboxes and the old dialogs);
      s-05 is no longer referenced.
- [ ] Confirm each `SkylineMcpServer` process exits when its client does (three were running
      after a Claude Desktop restart in the sandbox; one per client is expected). A leftover
      one would lock the file the connector deploys over.
- [ ] `/code-review medium`, PR, TeamCity.
- [ ] Sandbox: the final ZIP on ClickOnce 26.1.1.340 over the Tool Store copy, and on
      Skyline-daily 26.1.2.
- [ ] Tool Store publish (after 26.1.2 ships, or sooner: the Tool Store copy, 26.1.1.316, cannot
      register the Chat tab on current Claude Desktop builds).

## Progress Log

### 2026-12-08 - Session start
* #5107 merged as `76351c2ef3`. Branched from it and cherry-picked the two held-back commits.

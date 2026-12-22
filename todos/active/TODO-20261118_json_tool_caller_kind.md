# JsonToolServer cannot tell an AI Connector (MCP) caller from an external tool

## Branch Information
- **Branch**: `Skyline/work/20261118_json_tool_caller_kind`
- **Base**: `master`
- **Created**: 2026-11-18
- **Status**: In Progress
- **GitHub Issue**: [#5053](https://github.com/ProteoWizard/pwiz/issues/5053)
- **Module**: `skyline`
- **PR**: (not yet - branch pushed 2026-12-07)

## Superseded in part by #4546 (2026-12-22)

Nick decided against caller kinds and per-connection wait limits. #4546 took the multiple connections
(`bd93be0262`) from this branch and removed the limits from the waits in Skyline for every caller instead. The
connection options, the pooled connections and the Message/Instruction split here were not taken. What becomes of
this branch and #5053 is for Nick and Brendan to decide.

## Objective

`JsonToolServer` serves two callers through one pipe and one set of verbs and cannot tell them
apart:

- **The AI Connector (Skyline MCP)** - an LLM behind every call. Wants short, bounded calls that
  return "issued, still finishing, poll" rather than block, and errors as `LlmInstruction`s that
  name the next tool to call.
- **External tools** (`$(SkylineConnection)`) - programs with no AI behind them at run time. Expect
  a call to be done when it returns; text they get back may be shown to a user at Skyline.

Verbs need to know which kind of caller they serve and behave accordingly. Design reference:
`ai/docs/skyline-mcp-design-guide.md`, section 0 "Two kinds of callers".

## Prerequisite (from Nick's issue comment)

The issue assumes a long-lived connection that can carry per-connection attributes. Today:
- `JsonToolServer` accepts **one connection at a time** (`maxNumberOfServerInstances = 1` passed to
  `NamedPipeServerStream`).
- So the MCP opens a new connection per method call and drops it after 30 s whether or not the
  call completed; `JsonToolServer` does extra work to notice a dropped connection.
- PR #4546 fixes methods that do not notice a dropped connection.

Changing to `-1` (unlimited, as the legacy `IToolService` does) is likely the first step, and may
simplify drop detection since the server can accept a new connection while one job runs.

## Tasks

- [x] Change `JsonToolServer` to accept multiple concurrent connections (`maxNumberOfServerInstances = -1`); check interaction with #4546
- [x] Removed `McpConnectorDisconnectTest`: with multiple instances its client B succeeds even without disconnect-cancellation, so it proved nothing. Nick: keep the disconnect detection itself (it frees a request thread stuck on an answer nobody will read)
- [x] MCP keeps its connections open between calls - done as a POOL in `SkylineConnection` rather than one
  connection per session, since MCP calls can arrive concurrently. Only a connection whose last call was answered
  goes back to the pool; one that timed out is closed, because the disconnect is what tells Skyline to abandon the call
- [x] Per-connection settings: `SetConnectionOptions(ConnectionOptions)` instead of a caller-kind flag - each option
  names a behavior (`MaxWaitSeconds` so far), unset = Skyline's default (the external-tool behavior). The MCP sets
  `MaxWaitSeconds = 10` when it opens a connection and tolerates ERROR_METHOD_NOT_FOUND from an older Skyline
- [ ] Waits: bounded + "still finishing" for MCP; complete-or-fail for tools - DONE for `ShowFullScan` only
  (default 120 s, MCP 10 s, stops early if the caller hangs up); other waiting verbs still to convert
- [ ] Error and result text: `LlmInstruction` for MCP, localized user-facing text for tools - plumbing DONE:
  `JsonToolException` (code + `Instruction` + optional `UserMessage`), `ActionResult.Instruction`, JSON-RPC error
  `data` carries the instruction and the Skyline exception chain (client rebuilds it as `SkylineException`), MCP
  prefers the instruction. Verb throws converted to `JsonToolException`, but almost none has a localized
  `UserMessage` yet (only ShowFullScan's "still loading"), so tools still see the LLM text
- [ ] Audit verbs an external tool is likely to call (selection, replicate, show graphs, settings, document ops)
- [ ] Tests for both caller kinds on a representative verb (`ShowFullScan` is a good first one) - existing tests
  updated to `JsonToolException` and the Message/Instruction split; no test yet of the short-wait path, the pooled
  connection, or the error data over the pipe
- [ ] External Tools documentation for the contract
- [ ] `/code-review medium` on the branch before opening the PR

## Regression Test

- **Test name**: TestSkylineMcp (new step `TestConcurrentConnections`)
- **Test project**: TestFunctional
- **Fails on master**: yes - with the instance count set back to 1, the second `Connect` throws TimeoutException
- **Passes on fix**: yes (TestSkylineMcp + TestMcpConnectorDisconnect, 2026-11-18)

## Progress Log

### 2026-11-18 - Session Start

Starting work on this issue. Branch created from origin/master in `sky_mcpconnections`.

Design: Nick chose option 2 - the MCP keeps one connection open for its session and declares its
caller kind once, which needs the server to accept more than one connection.

Done (uncommitted): `JsonToolServer.ServerLoop` now accepts any number of connections, each served
on its own background thread (`ServeConnection`). `_currentLog` became a static `ThreadLocal`
like `_requestCancellation`, since two requests can now run at once. Removed "single-instance"
wording from comments in `SkylineTools.CallTimeout`, `SkylineJsonToolClient` and
`SkylineMcpTest`.

### 2026-12-07 - Committed, merged master, pushed

Commits on the branch (pushed to origin, first push; NO PR yet - Nick: don't open one yet):
- `bd93be0262` Changed JsonToolServer to accept more than one connection at a time
- `45c7fd588f` Added per-connection options and LLM instructions to JsonToolServer errors
- `0f9d9523b9` Merge of origin/master

Merge notes: master now tracks `Pwiz.sln.DotSettings` (the untracked local copy was identical and was
deleted). Conflicts in `JsonUiService.FindFormById` (master made it return null, with "Form not found"
thrown from `ResolveForm`/`WaitForNativeDialog`; took master's and converted its new throws to
`JsonToolException`) and `UiElement.ToTreePath` (kept `JsonToolException`, master's "A path must be..." wording).

After the merge: Debug build with vendor licenses clean (0 warnings); TestSkylineMcp, TestJsonToolServer,
TestJsonToolServerSettings, TestShowFullScanJsonTool, TestRunCommandMcpConnector all pass.

Next: localized `UserMessage`s and bounded waits for the remaining verbs (starting with the audit list),
tests for the MCP short-wait path and error data, External Tools docs, then `/code-review` and the PR.

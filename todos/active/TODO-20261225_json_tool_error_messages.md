# TODO-20261225_json_tool_error_messages.md

## Branch Information
- **Branch**: `Skyline/work/20261225_json_tool_error_messages`
- **Base**: `master`
- **Created**: 2026-12-25
- **Status**: In Progress - first commit is local, not pushed
- **GitHub Issue**: related to [#5053](https://github.com/ProteoWizard/pwiz/issues/5053)
- **Module**: `skyline`
- **PR**: (pending)

## Objective

Errors which `JsonToolServer` sends over JSON-RPC named MCP tools (`skyline_get_open_forms`...), in English. An
external tool may show an error to a user, for whom that is meaningless, and Skyline should not know what the MCP
server calls its tools.

## Design, decided by Nick

- Skyline should not know that the MCP server exists, and certainly not the names of its tools.
- `message` is simple and never changes between versions, so that a program can compare it.
- Skyline sends **no suggestions** about what to call instead. `data` has only a localized error message, which a
  tool can show to its user.

```json
"error": { "code": -32602, "message": "Form not found",
           "data": { "localized_message": "There is no open form 'X:Y'." } }
```

- The MCP server adds its own advice, looked up by `message`: `ERROR_ADVICE` in `SkylineTools.cs`.

## Done

- `ToolsUI/JsonToolException.cs`: `Message` (constant English), `LocalizedMessage`, `Code`. About 160 places which
  threw `ArgumentException`, `InvalidOperationException` or `IOException` throw it. Those which were not
  `ArgumentException` have `Code = ERROR_INTERNAL`, as before.
- `JsonToolServer.GetError` gives any other exception the message "Invalid JSON", "Invalid argument" or "Internal
  error", with the text of the exception as `localized_message`.
- 168 new strings in `ToolsUIResources.resx`. Japanese and Chinese are not translated yet, so they show English.
- The thread which serves requests calls `LocalizationHelper.InitThread()`, so the text is in Skyline's language.
- `SkylineJsonToolClient` sets `JsonRpcException.LocalizedMessage`. It is null from an older Skyline.
- `ShowFullScan`'s result no longer names tools. The MCP server appends which tools show the graph.
- `SkylineAiConnector.zip` was rebuilt (26.1.2.358).

Tests, all passed on the content of the first commit: the 27 functional tests which use the tool service and
CodeInspection in English, and 9 of them in Japanese and French.

## Remaining

- [ ] Read through the new strings as a user would see them. Some still mention code, e.g. "{0} has no static
      Deserialize(XmlReader) method." and "The action 'set_current_cell_address' needs a two-element [column, row]
      array..."
- [ ] No test checks that `SkylineJsonToolClient` reads `localized_message`: `TestSkylineMcp` parses the raw JSON
      itself. No test checks the message for an unexpected exception.
- [ ] No test checks that each key of `ERROR_ADVICE` is a message Skyline sends. It was only checked with a script.
- [ ] Run the ReSharper inspection. Only TeamCity can on Nick's computer, where the local one crashes.
- [ ] Update `ai/docs/skyline-mcp-design-guide.md`: the table near line 30, the note near line 39, and the section on
      `LlmInstruction` near line 99 tell people to name the next tool in Skyline's error text.
- [ ] `/code-review`, then the PR. Ask Nick before pushing.

## Things to know

- **PR #4546** (`Skyline/work/20260806_api_cancel_jobs`) replaces the request handling in `JsonToolServer` with
  `JsonRpcDispatcher` and changes many of the same lines. Whichever merges second has conflicts in `JsonToolServer.cs`,
  `JsonUiService.cs`, `AlertWatchTest.cs`, `JsonToolServerTest.cs`, `SkylineMcpTest.cs` and `ToolsUIResources`. #4546
  also has errors which master does not, such as an unknown job id in `CancelJob`, and its messages still name tools.
- **Installed tools and MCP servers which read only `message`** show just the short text until they are updated.
- A change to the `SkylineTool` or `SkylineMcpServer` sources needs the ZIP rebuilt (`-Target AiConnector`). That also
  rewrites `EXPECTED_ZIP_VERSION` in `SkylineMcpTest.cs`, so build again before testing, and commit both together.
- On master the connector tests call `JsonToolServer` in-process, so they see `JsonToolException`. A client on the pipe
  sees `JsonRpcException`.

## Open question for Nick

#5053 asks for two kinds of callers. #4546 answers its part about waiting and this branch its part about messages, each
without caller kinds. It also asks for External Tools documentation, which neither has. Which PR should say
`Fixes #5053`?

## Progress Log

### 2026-12-25 - Started

The work began in #4546 and was moved here, based on master, at Nick's request.

**Next session handoff**: For detailed startup protocol, read
`ai/.tmp/handoff-20261225_json_tool_error_messages.md` before starting work.

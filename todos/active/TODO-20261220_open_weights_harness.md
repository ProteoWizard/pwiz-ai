# TODO-20261220_open_weights_harness.md

## Branch Information
- **Branch**: `Skyline/work/20261220_open_weights_harness`
- **Base**: `master`
- **Created**: 2026-12-20
- **Status**: In Progress - harness built and measured; designing the Skyline AI Chat Window;
  Method Edit tutorial baseline next
- **GitHub Issue**: (none)
- **Module**: `skyline` (Skyline AI tools)
- **PR**: (none; branch pushed 2026-12-20 for testing on another computer)
- **Related**: `TODO-20261208_ai_connector_followup.md` (Brendan's 2026-12-08 decision for the AI
  Connector: list every tool and explain at call time), ai/docs/skyline-mcp-design-guide.md

## Objective

**Someone on a 32 GB laptop with no GPU, on an airplane with no internet, points a local
open-weight model at a Skyline tutorial and it gets as far as it can, driving Skyline's UI.**

That user has, at best, a ~20-30B mixture-of-experts model with ~3B active parameters
(Qwen3 30B-A3B class, gpt-oss-20b class) at 4-bit, a CPU that reads prompts at very roughly
50-150 tokens/s, and maybe 16-32k of context. A tutorial is the target because it is concrete,
measurable ("step 14 of 31"), and exercises everything: menus, dialogs, settings, imports,
graphs.

## Decisions (Nick, 2026-12-20)

- **The AI Connector and its MCP server stay exactly as they are**, Claude's full-featured path
  (all tools listed, explained at call time, per Brendan's 2026-12-08 decision).
- **New, separate product: the Skyline AI Chat Window** (Nick: "it sounds like maybe the name").
  Our own small chat client plus its own MCP server (called the "Bleeding Edge Skyline MCP
  Server" while designing), whose only goal is to work well for underpowered models and to
  handle which Skyline versions are on the computer. It talks to Skyline only over
  `IJsonToolService`; everything model-facing may be redesigned.
- **Our own client first.** For small models the client matters as much as the server: context
  size, prompt order and caching, thinking, tool-result truncation, the system prompt. And the
  tutorial loop below cannot be done by a third-party chat app. The server stays a normal MCP
  server, so third-party clients still work.
- **UI driving is the most important capability** (tutorials are UI walkthroughs).
- **Remote Skylines: stdio over SSH**, not a network listener, for now. The client's server
  command becomes `ssh host "<server exe>"`; SSH supplies authentication and encryption, and
  the server stays beside Skyline so file paths mean the same thing to both. WSL can run the
  Windows server exe directly (interop). HTTP transport only later, for URL-only clients.
- **Early Access** (checkbox, off by default, also for Skyline-daily users): preview-marked
  tools, full error details, diagnostic logging. For users of a bleeding-edge Skyline-daily,
  possibly a private installer or a TeamCity pull request build. Off by default so a default
  Skyline-daily behaves exactly like the next release and its users test that experience.

### Superseded the same day
- "Skyline ships the model-facing tool shape as data" (`GetCapabilities` / `Invoke` in
  `IJsonToolService`): with Skyline 27.1 and Skyline-daily both installed, one per-user server
  would get its list from whichever Skyline it reached first, and the newer Skyline would decide
  what the release's users see. The shape belongs in the server.
- Reshaping the AI Connector's server: replaced by the separate product.

## Design: Skyline AI Chat Window

### Running a tutorial (the client)
- Split the tutorial (markdown from `GetTutorial`, pinned to the Skyline version) into steps:
  sections and their numbered/bulleted instructions.
- **One fresh conversation per step**: the step's text, a short "where we are" (Skyline's state,
  the last few steps done), and the tools. Skyline holds the real state, so the model needs no
  history; a single conversation would overflow a laptop's context within a few steps.
- Stop a step after N failed attempts and record where it stalled; the run's score is how far
  it got.
- System prompt and tool definitions byte-identical in every conversation (Ollama prefix
  cache); per-step context after them.

### Tools (the server)
- **`skyline_look`**: the front window as compact text - title, any dialog in the way, controls
  with label, type, value, enabled. Images only on request (1-2k tokens each; laptop models see
  poorly).
- **`skyline_act`**: action + target by visible text + value: click, set, choose, check, press a
  key, menu path. **Every act returns the look that follows** ("clicked OK; Peptide Settings
  closed; ..."), after waiting for Skyline to settle, so the model never polls.
- A few non-UI tools that return answers rather than raw material (status with orientation,
  counts/groupings, run a command), each result capped and saying how to get the rest.
- Built on the existing connector verbs, which already address controls by visible text. The
  UI-neutral test layer means the same verbs work in Avalonia Skyline.
- Lessons from the AI Connector measurements that apply: no "Use the Read tool" or file paths
  the model cannot read; cap every result (`run_command --help` was 112k characters); errors
  without stack traces that name the valid values and the one cause Skyline knows; no menus of
  near-duplicate tools (the full 67-tool list was clearly worst).

### Skyline versions
- At startup, list the **union** of what the Skylines on the computer support, fixed for the
  session: Skylines recorded when they launched the new external tool (executable still
  present), plus Skylines running at startup. Read each one's `IJsonToolService` methods from the
  `SkylineTool.dll` beside its executable without loading it, as Nick's `ToolAvailability`
  (#4772) did before #5118 removed it (restore from `a14be5f72c^`); tools declare the methods
  they need. Never list a tool no Skyline on the computer supports: a release-only user must not
  pay for Skyline-daily's extra tools.
- A tool the connected Skyline lacks explains itself when called; `skyline_call` still reaches a
  known but unlisted tool.
- The newest server always wins; a launch from an older Skyline never replaces it.

### Platforms
- Console server, no WinForms; Native AOT on Windows, framework-dependent on macOS/Linux.
- Connection files in a per-platform folder, and they record the pipe/socket's full path: on
  macOS .NET pipes are Unix sockets under `$TMPDIR`, which can differ between a GUI app and an
  SSH session.
- The installing external tool is headless and reports in the Immediate Window, so it works in
  WinForms and Avalonia Skyline.

### To verify
- Over SSH on Windows, the server runs in a non-interactive logon session: check that Skyline's
  pipe permissions allow it.
- Never write anything but MCP to stdout, never prompt, start fast.

### Later
- A path for Early Access users to send developers more information (e.g. submit a failing
  tool call), beyond full error details in the chat.
- HTTP transport (off by default, token, localhost unless allowed).

## Task Checklist

### Completed
- [x] `LocalModelHarness` project in `SkylineMcp/` (added to `SkylineMcp.sln`; not shipped, not
      built by `Build-Skyline.ps1`; build with `dotnet build` of its csproj). Ollama `/api/chat`
      client, MCP stdio host, chat loop, JSONL transcript per task, `summary.tsv`.
      - Always sends `num_ctx` and fails a task whose prompt reaches it: Ollama otherwise drops
        the oldest messages silently (or fails with "no user query found in messages").
      - Counts the server's `Error:`-text results as errors (the server rarely sets `isError`).
      - `--list-tools` measures the real token cost of the offered tool set with the model.
      - `--tools`/`--tools-file` (profiles), `--repeat N` (pass rates), `--compact`
        (`skyline_help` + `skyline_call` over `Tasks/tool-topics.json`), `--orient` (state
        summary in the system prompt), `--var NAME=VALUE` (no machine paths in task files).
- [x] `Tasks/rat-plasma.json`: 9 tasks on the Live Reports tutorial's Rat_plasma.sky.
- [x] Measurements with qwen3.8:27b on an RTX 4090, including the four-way comparison (Findings).
- [x] Harness committed and pushed on this branch (no PR).

### In Progress
- [ ] **Method Edit baseline**: a tutorial mode in the harness that feeds the Method Edit
      tutorial one step per conversation through today's AI Connector tools; record how far
      qwen3.8 gets and where it stalls, scored against the checkpoints in the Method Edit
      tutorial test. The stalls decide what `skyline_look` / `skyline_act` must say.

### Remaining
- [ ] Bleeding Edge Skyline MCP Server: new project; look/act; capped results; orientation;
      version union at startup; stdio.
- [ ] Skyline AI Chat Window client: the tutorial loop above, Ollama, a recommended model.
- [ ] Installing external tool: headless, records the launching Skyline, Early Access checkbox.
- [ ] Skyline facts the orientation needs (e.g. SRM vs full-scan in `DocumentStatus`).
- [ ] **CPU-only measurement**: a 30B-A3B-class model on CPU, time per tutorial step. The
      airplane number.
- [ ] Verify SSH (Windows logon session, macOS `$TMPDIR`) and WSL interop.
- [ ] Airplane package: Ollama Modelfile (base model, `num_ctx`, system prompt distilled from
      transcripts). Fine-tuning only if knowledge failures remain; check model-output terms and
      base-model license first.

## Findings (2026-12-20, qwen3.8:27b Q4_K_M, RTX 4090, num_ctx 32768)

### Tool set comparison on Rat_plasma (AI Connector server, 3 attempts x 9 tasks)

| Condition | Tool tokens | Passed | Total time | Typical prompt | Failures |
|---|---|---|---|---|---|
| Full (67 tools) | 15,687 | 22/27 | ~11.3 min | 16-20k | refine 0/3 (UI verbs, no answer in 20 turns); largest-area 2x context overflow |
| Core (15 tools) | ~3,800 | 27/27 | ~11.0 min | 4-11k | - |
| Compact (core + help/call) | 3,816 | 25/27 | ~9.7 min | 4-10k | one answer omitted "42"; one context overflow |
| Compact + orientation | 3,816 | 26/27 | ~6.7 min | 4-10k | most-peptides miscounted once |

- The full list is clearly worst. Core, compact and compact + orientation do not differ in pass
  rate at this sample size; orientation cut total time 40% vs compact.
- Caveat: the orientation's "results" suggestion names refinement, close to a hint for the
  refine task.
- With the UI tools offered, the model drives menus and keys instead of the CLI for data tasks.
- `skyline_show_full_scan` costs 372 tokens in every session that never uses it (average 234).
- Run folders: the comparison folder under the test data area's openweights-runs.

## Context for Next Session

- Skyline for the harness: a Release build of this branch with `EnableMcpAutoConnect` and
  `CheckedForSettingsToImport` set True in the `user.config` beside the exe (the latter skips
  the startup Import Settings dialog), AI Connector added with `SkylineCmd --tool-add-zip`.
- Test data: extractions under the machine's test data area, passed as `--var DATA=<folder>`;
  run output goes to the test data area too, one folder per run.
- Ollama with `qwen3.8:27b` pulled. The harness starts the AI Connector's installed server by
  default (`--server` for another).

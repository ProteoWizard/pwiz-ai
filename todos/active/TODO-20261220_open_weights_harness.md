# TODO-20261220_open_weights_harness.md

## Branch Information
- **Branch**: `Skyline/work/20261220_open_weights_harness`
- **Base**: `master`
- **Created**: 2026-12-20
- **Status**: In Progress - Skyline AI Chat Window designed (Avalonia external tool, no MCP);
  Method Edit tutorial baseline measured, rerun with more turns under way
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
- **New, separate product: the Skyline AI Chat Window** (Nick: "it sounds like maybe the name"),
  whose only goal is to work well for underpowered models.
- **No MCP.** The chat window is an external tool that Skyline launches. It talks to that one
  Skyline over `IJsonToolService` and to the model (Ollama's chat API) itself; the model only
  ever sees the tool definitions the chat window sends. Because it knows exactly which Skyline it
  serves: no instance selection, no connection-file discovery, no per-user server in
  `.skyline-mcp`, and the tool list is what that Skyline supports (read from its
  `SkylineTool.dll` or the connection). Third-party chat apps keep using the AI Connector.
  (Earlier the same day: our own client plus a separate "Bleeding Edge Skyline MCP Server".)
- **Avalonia, not WinForms**, so it runs on the Mac. Avalonia Skyline will run external tools,
  and #5126 lets a tool declare the platforms it runs on.
- **UI driving is the most important capability**; the target is pointing a model at a tutorial
  and letting it get as far as it can.
- **Remote**: the model may be on another computer (the chat window points at a remote Ollama,
  e.g. a lab server); the chat window itself runs beside its Skyline. (Stdio over SSH was the plan
  for driving a remote Skyline while there was an MCP server; not needed now.)
- **Early Access** (checkbox, off by default, also for Skyline-daily users): preview-marked
  tools, full error details, diagnostic logging. For users of a bleeding-edge Skyline-daily,
  possibly a private installer or a TeamCity pull request build. Off by default so a default
  Skyline-daily behaves exactly like the next release and its users test that experience.

### Superseded the same day
- "Skyline ships the model-facing tool shape as data" (`GetCapabilities` / `Invoke` in
  `IJsonToolService`): with Skyline 27.1 and Skyline-daily both installed, one per-user server
  would get its list from whichever Skyline it reached first, and the newer Skyline would decide
  what the release's users see.
- Reshaping the AI Connector's server; then a separate MCP server with a startup "union" of the
  Skylines on the computer (installed, running, recorded at launch). Both replaced by the
  no-MCP chat window, which serves one Skyline.

## Design: Skyline AI Chat Window

### Running a tutorial
- Split the tutorial (markdown from `GetTutorial`, pinned to the Skyline version) into steps:
  sections and their numbered/bulleted instructions.
- **One fresh conversation per step**: the step's text, a short "where we are" (Skyline's state,
  the last few steps done), and the tools. Skyline holds the real state, so the model needs no
  history; a single conversation would overflow a laptop's context within a few steps.
- Stop a step after N failed attempts and record where it stalled; the run's score is how far
  it got.
- System prompt and tool definitions byte-identical in every conversation (Ollama prefix
  cache); per-step context after them.

### Tools (what the model sees)
- **`look`**: the front window as compact text - title, any dialog in the way, controls with
  label, type, value, enabled; checked lists as checked/unchecked items, list contents, icons by
  their tooltip text. Images only on request (1-2k tokens each; laptop models see poorly).
- **`act`**: action + target by visible text + value: click, set, choose, check, press a key,
  menu path. **Every act returns the look that follows**, after waiting for Skyline to settle
  (including background work such as a library build), so the model never polls.
- A few non-UI tools that return answers rather than raw material (status with orientation,
  counts/groupings, run a command), each result capped and saying how to get the rest.
- Built on the existing `IJsonToolService` connector verbs, which already address controls by
  visible text; the UI-neutral test layer means they work in Avalonia Skyline too.
- Lessons from the AI Connector measurements: no file paths the model cannot read; cap every
  result (`run_command --help` was 112k characters); errors without stack traces that name the
  valid values and the one cause Skyline knows; few tools (the full 67-tool list was worst).

### Later
- A path for Early Access users to send developers more information (e.g. submit a failing
  tool call), beyond full error details in the chat.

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

- [x] Harness tutorial mode (uncommitted): task file names a tutorial markdown and a section per
      task; `sequential` stops at the first failed section; per-task `files` (small text the
      tutorial copies from Notepad, put in the prompt) and `maxTurns`; file-exists checks.
      `Tasks/method-edit.json` (12 sections, counts from `MethodEditTutorialTest`) with
      `Tasks/ui-tools.txt` (24 tools, 6,074 tokens).
- [x] Method Edit baseline, 40 turns per section (Findings).

### In Progress
- [ ] Method Edit rerun with 80 turns per section, to see how far it gets past section 3.

### Remaining
- [ ] Skyline AI Chat Window: Avalonia external tool (platforms declared per #5126); the
      harness's chat loop with a direct `SkylineJsonToolClient` instead of the MCP host; look/act;
      the tutorial loop; Ollama URL setting; a recommended model; Early Access checkbox.
- [ ] Confirm in the Avalonia Skyline branch how external tools are launched there and that they
      get the connection to that Skyline.
- [ ] Skyline facts the tools need: checked state of checked-list items, list box contents, icon
      tooltips, background-work completion; SRM vs full-scan in `DocumentStatus`.
- [ ] **CPU-only measurement**: a 30B-A3B-class model on CPU, time per tutorial step. The
      airplane number. First pass on Rat_plasma done (Findings, 2026-12-21); next: qwen3:30b-a3b
      with `--no-think`, and gpt-oss:20b, both with `--max-seconds`.
- [ ] Server: `skyline_set_selection` with a locator type it does not know (`Peptide:X`) leaks
      KeyNotFoundException, and with `Molecule:X` / `Precursor:X` a NullReferenceException, both
      with stack traces. Say what is wrong and show a valid locator.
- [ ] Server: `run_command` answers an unknown option with "Unexpected argument" only; name the
      nearest valid options (the model invented `--refine`, `--refine-cv-remove-below-cutoff`).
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

### Method Edit tutorial baseline (today's 24 UI tools, 40 turns per section, 1 attempt)

| Section | Turns | Calls | Errors | Max prompt | Time | Result |
|---|---|---|---|---|---|---|
| Getting Started | 28 | 30 | 9 | 18.9k | 66 s | Pass |
| Creating a MS/MS Spectral Library | 35 | 35 | 3 | 11.6k | 51 s | Pass |
| Creating a Background Proteome File | 40 | 49 | 4 | 17.6k | 124 s | Out of turns, state correct |

- Every action needed was right, including four native file dialogs (full paths typed), the
  Build Library wizard, save prompts and an information message. Turns were lost elsewhere:
  - The UI-mode control is an icon in a toolbar; ~15 calls walking `perform_action get_children`
    JSON paths never found "Proteomics interface".
  - Values the tools cannot show: a checked list's value is the item, checked or not; the
    background proteome's FASTA list read as empty. ~10 calls verifying.
  - Polling `get_open_forms` during the library build.
  - C# stack traces in errors; "This did not complete ... drive it with ..." replies invite
    exploration.
- Run folder: the tutorial folder under the test data area's openweights-runs.

## Findings (2026-12-21, CPU only: 2 x Xeon Gold 6354, no GPU, Ollama 0.40.25)

### Speed (one `/api/generate` request with a ~4k-token prompt, 128 tokens out)

| Model | Threads | Prompt read | Generate |
|---|---|---|---|
| qwen3:30b-a3b | auto (72) | 56 tok/s | 5.5 tok/s |
| qwen3:30b-a3b | 8 | 54 tok/s | 7.5 tok/s |
| gpt-oss:20b | auto | 78 tok/s | 6.8 tok/s |
| gpt-oss:20b | 8 | 54 tok/s | 8.7 tok/s |

- Within the laptop range the objective assumes, despite 72 threads; 8 threads is as good for
  prompt reading and faster for generation (harness `--num-thread 8`).
- gpt-oss tokenizes the same text to 1.7x as many tokens as qwen3, giving back most of its
  speed. qwen3 ignored `think: false` on `/api/generate`.

### qwen3:30b-a3b on Rat_plasma (thinking on, 8 threads, 1 attempt x 9 tasks)

| Condition | Passed | Time | Failed |
|---|---|---|---|
| Core (15 tools) | 4/9 | 5 h 05 min | libraries, precursor-mz, most-peptides, select-peptide, refine |
| Compact + orientation | 5/8 (stopped in refine) | ~7 h | precursor-mz, largest-area, select-peptide |

- Far below qwen3.8:27b on the 4090 (core 27/27); model and hardware both changed.
- Thinking is the cost: tasks that go wrong spend 1,400-2,800 thinking tokens per turn
  (~5 min each); refine alone (core) 37k output tokens, 2.3 h, failed. `--no-think` is the
  next measurement.
- Simple questions take 1-4 min; with orientation the counts are answered in one turn.
- Tool errors: invented report names ("Report not found: Peptides / Peptide / PeptideResults /
  Peptide List", ~28); `set_selection` exceptions (see Remaining); invented CLI options.
- Run folder: `20261220-cpu-pass1` under the test data area's openweights-runs (the compact run
  has transcripts but no summary.tsv: it was stopped, and the harness then wrote it only at the
  end; now written after every task).

## Context for Next Session

- Skyline for the harness: a Release build of this branch with `EnableMcpAutoConnect` and
  `CheckedForSettingsToImport` set True in the `user.config` beside the exe (the latter skips
  the startup Import Settings dialog), AI Connector added with `SkylineCmd --tool-add-zip`.
- Test data: extractions under the machine's test data area, passed as `--var DATA=<folder>`;
  run output goes to the test data area too, one folder per run.
- Ollama with `qwen3.8:27b` pulled. The harness starts the AI Connector's installed server by
  default (`--server` for another).
- Harness options added 2026-12-21: `--num-thread`, `--max-seconds` (no new turn after the
  limit); `summary.tsv` rewritten after every task.
- Setting up a fresh machine (found 2026-12-21):
  - SkylineCmd in `bin\x64\Release\net10.0-windows` fails to load
    `System.Configuration.ConfigurationManager` even after a full Release build; install the
    connector with `Skyline-daily.exe --tool-add-zip=<zip> --tool-zip-conflict-resolution=overwrite
    --log-file=<log>` instead.
  - The installed connector's server is `<bin>\Tools\SkylineAiConnector\mcp-server\SkylineMcpServer.exe`;
    pass it with `--server` (`%USERPROFILE%\.skyline-mcp\server` may be stale).
  - Skyline-daily started with a `.sky` path exits (code 0) within 10 s. Start it plainly; a fresh
    `user.config` shows "Select a Default User Interface" and the start page, and `run_command`
    fails while the start page shows ("requires the main Skyline window"). Accept the dialog,
    uncheck "Show start page at startup", open a blank document.
  - The `Deny-DirectBuildTest` hook blocks `dotnet build` of the harness; the developer builds it
    (`! dotnet build <csproj with forward slashes> -c Release`).
- A tutorial run adds "Yeast (Atlas)" and the "Yeast" background proteome to Skyline's saved
  lists (user.config); remove them (Edit List dialogs) before the next run, and use a fresh
  extraction of the tutorial data.

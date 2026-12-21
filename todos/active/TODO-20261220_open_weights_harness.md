# TODO-20261220_open_weights_harness.md

## Branch Information
- **Branch**: `Skyline/work/20261220_open_weights_harness`
- **Base**: `master`
- **Created**: 2026-12-20
- **Status**: In Progress - harness built and measuring; nothing committed or pushed yet
- **GitHub Issue**: (none)
- **Module**: `skyline` (AI Connector / Skyline MCP)
- **PR**: (none)
- **Related**: `TODO-20261208_ai_connector_followup.md` (Brendan's 2026-12-08 decision: the
  server lists every tool and explains at call time, never changing the list mid-session),
  ai/docs/skyline-mcp-design-guide.md

## Objective

**Someone on a 32 GB laptop with no GPU, on an airplane with no internet, can use a local
open-weight model to do something useful in Skyline through the AI Connector.**

That user has, at best, a ~20-30B mixture-of-experts model with ~3B active parameters
(Qwen3 30B-A3B class, gpt-oss-20b class) at 4-bit, a CPU that reads prompts at very roughly
50-150 tokens/s, and maybe 16-32k of context. Today the Skyline MCP server's tool definitions
alone cost 15.7k prompt tokens (measured, qwen3.8:27b), which on that laptop is minutes before
the first answer and half the context. The work: measure what local models get wrong with the
current server, then change the server (and Skyline) so they get it right, keeping the result
just as good for Claude.

## Approach

1. **Measure first.** `LocalModelHarness` (new, beside `SkylineMcpServer`) drives the real MCP
   server with a model served by Ollama, the way a chat app does, and scores tasks on the state
   they leave in Skyline. Every design idea is tried in the harness before it touches the server.
2. **Fix the server where any model would be misled** - these help Claude too.
3. **Move the tool catalog and the orientation into Skyline** (see Design below), so new verbs
   need no MCP release and the model is told what makes sense for the open document.
4. **Package for the airplane user**: a ready Ollama model (base model + Modelfile with
   `num_ctx` and a short system prompt). Fine-tuning only if the harness still shows knowledge
   failures after 2-3.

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
- [x] `Tasks/rat-plasma.json`: 9 tasks on the Live Reports tutorial's Rat_plasma.sky (counts,
      replicates, enzyme, libraries, precursor m/z, most peptides, largest area, select a
      peptide, refine by min peptides), each with ground truth taken from the live document.
- [x] First measurements with qwen3.8:27b on an RTX 4090 (see Findings).

- [x] Four-way comparison, 3 attempts x 9 tasks each (see Findings).

### Remaining
- [ ] Tasks the orientation text was not written alongside: more documents (small molecule,
      DIA with full-scan data, an empty document), more task types, 5+ attempts each.
- [x] **Commit the harness** on this branch (pushed 2026-12-20 for testing on another computer; no PR).
- [ ] Harness: deliver `--orient` as the first tool result instead of appending it to the system
      prompt, and compare first-turn prompt time between the two placements on CPU.
- [ ] **CPU-only measurement**: add `--cpu` (Ollama `num_gpu: 0`), run a 30B-A3B-class model on
      CPU, record time to first answer per condition. This is the airplane number.
- [ ] **Server fixes** (each measured with the harness before/after):
  - [ ] Remove "Use the Read tool" from `skyline_get_document_settings` and
        `skyline_get_report_from_definition` results - Claude-specific; local clients have no
        file tool, and qwen3.8 called `Read` in every run. Return the content (or a bounded part).
  - [ ] Cap every tool result's size and say how to get the rest. `run_command --help` returned
        112,218 characters (~30k tokens) and overflowed a 32k context.
  - [ ] Errors without stack traces, flagged as errors (`isError`), always naming valid values
        ("Report not found: Peak Area" lists none; "Unknown column 'PeptideName'. Did you mean
        'Peptide'?" is the model to copy).
  - [ ] When Skyline knows which cause applies, say only that one. `skyline_show_full_scan` on
        SRM data lists four possible causes; the model tried 12 more turns.
  - [ ] `skyline_get_cli_help` should say how to list its sections (`--help=sections`).
  - [ ] A way to count/group in reports (proteins with < N peptides): the model miscounted 125
        rows by eye.
  - [ ] Re-describe `skyline_perform_action` as the last resort it was meant to be: for a control
        with no reasonable label or in an unusual hierarchy, after the dedicated tools. Its
        description now opens "The most general way to interact with a control", which reads
        as "use this first". Keep it out of the core list.
- [ ] **Reshape the MCP tool list** (no compatibility constraint: 27.1 has not shipped and
      Skyline-daily may change between releases). Each measured with the harness:
  - [ ] "List when the argument is omitted, detail when given": merge `get_cli_help_sections`
        into `get_cli_help(section?)`, `get_report_doc_topics` into `get_report_doc_topic(topic?)`,
        `get_settings_list_types` into `get_settings_list_names(listType?)`,
        `get_available_tutorials` into `get_tutorial(name?)`.
  - [ ] Remove duplicates: `get_document_path` (already in `get_document_status`),
        `get_version` (into status / the instance list), `get_replicate` (mark the active one in
        `get_replicate_names`).
  - [ ] Merge each file/rows report pair: always return a bounded slice of rows, and also write
        a file when `filePath` is given.
  - [ ] Keep get/set pairs separate (read vs change approval) and the accept/cancel dismiss
        tools (they avoid matching localized captions).
- [ ] **Design in Skyline** (Brendan reviews before merge to master; until then we proceed on
      our best guesses for the laptop scenario):
  - [ ] **Two surfaces, two rules.** IJsonToolService is a compiled contract external tools call,
        supported forever: narrow methods, one job each, no mutually exclusive parameter groups.
        The MCP tool list is not compiled against by anything and may change in any release: it
        is shaped for models (merges, optional arguments, topics, core list) by measurement.
  - [ ] **Decision (Nick, 2026-12-20): Skyline ships the model-facing shape as data.**
        `IJsonToolService.GetCapabilities(topic)` returns tool descriptors (name, description,
        JSON schema, topic, core flag) and orientation text from a resource that can change in
        any release without becoming part of the contract. `IJsonToolService.Invoke(name,
        argumentsJson)` executes one. Only these two methods and the descriptor format are
        forever, so keep the format small and generic. Chosen over the MCP server owning the
        shape because knowledge of Skyline stays in Skyline, the shape always matches the
        running Skyline version, and descriptions can be tuned with the harness without
        rebuilding the server.
  - [ ] MCP server becomes a thin proxy: tools from GetCapabilities' core set + `skyline_help`
        (-> GetCapabilities) + `skyline_call` (-> Invoke). The list never changes within a
        session, per the 2026-12-08 decision. A Skyline newer than the server describes its own
        new methods, which removes `PerformAction`'s second role.
  - [ ] Orientation from Skyline: document type, targets/results state, acquisition method
        (SRM vs full scan), open dialog first; suggested topics stated as facts, never as
        instructions; nothing hidden by state. Deliver it as the result of a call (choosing the
        instance / first status), never in the system prompt, so the system prompt and tool
        definitions stay byte-identical across sessions and stay in Ollama's prefix cache.
        Later state changes ride on later tool results (append-only).
  - [ ] Results that describe the new state and what is now possible (design guide section 3).
- [ ] **Airplane package**: Ollama Modelfile (base model, `num_ctx`, system prompt distilled
      from the transcripts); measure against the plain base model.
- [ ] Fine-tuning: only if knowledge failures remain after the above. If so, generate training
      data with the harness (keep transcripts whose checks pass). Check model-output terms
      before using any hosted model's transcripts as training data; base-model license must
      allow redistribution.

## Findings (2026-12-20, qwen3.8:27b Q4_K_M, RTX 4090, num_ctx 32768, one attempt per task)

| Tool set | Tool tokens | Passed | Notes |
|---|---|---|---|
| All 67 tools | 15,687 | 7/9 | most-peptides miscounted; refine wandered into UI verbs |
| 13 core tools | 3,404 | 8/9 | enzyme failed (no settings-list tool in the set); refine found `--refine-min-peptides` |

- With the UI tools offered, the model drives menus and keys instead of the CLI.
- One attempt per task is noise: most-peptides and refine each flipped between core runs.
- `skyline_show_full_scan` costs 372 tokens per turn in every session that never uses it
  (average tool: 234).
- Compact mode works mechanically: the model lists topics, asks for a tool by name, and calls
  it through `skyline_call` with structured arguments.

### Four-way comparison (2026-12-20, same setup, 3 attempts x 9 tasks)

| Condition | Passed | Total time | Typical prompt | Failures |
|---|---|---|---|---|
| Full (67 tools) | 22/27 | ~11.3 min | 16-20k | refine 0/3 (UI verbs, no answer in 20 turns); largest-area 2x context overflow |
| Core (15 tools) | 27/27 | ~11.0 min | 4-11k | - |
| Compact (core + help/call) | 25/27 | ~9.7 min | 4-10k | one answer omitted "42"; one context overflow |
| Compact + orientation | 26/27 | ~6.7 min | 4-10k | most-peptides miscounted once |

- The full list is clearly worst. Core, compact and compact + orientation do not differ in pass
  rate at this sample size; orientation cut total time 40% vs compact (refine: 6 turns / 26 s
  vs 10 / 67 s; count questions answered in one turn from the orientation itself).
- Caveat: the orientation's "results" suggestion names refinement, close to a hint for the
  refine task. Needs tasks written independently of the orientation text.
- Compact (15 core tools + help/call) reaches all 67 tools for 3,816 tokens of definitions
  (measured) instead of 15,687.
- Run folders: the comparison folder under the test data area's openweights-runs.

## Context for Next Session

- Skyline for the harness: a Release build of this branch with `EnableMcpAutoConnect` and
  `CheckedForSettingsToImport` set True in the `user.config` beside the exe (the latter skips
  the startup Import Settings dialog), AI Connector added with `SkylineCmd --tool-add-zip`.
- Test data: a clean extraction of LiveReports.zip under the machine's test data area, passed as
  `--var DATA=<folder>`; run output goes to the test data area too, one folder per run.
- Ollama with `qwen3.8:27b` pulled. The harness starts the AI Connector's installed server by
  default (`--server` for another).

# TODO-20260806_api_cancel_jobs.md

## Branch Information
- **Branch**: `Skyline/work/20260806_api_cancel_jobs`
- **Base**: `master`
- **Created**: 2026-08-06
- **Status**: In review - pushed `cedddf4d9f` 2026-12-28, awaiting CI
- **GitHub Issue**: none
- **Module**: `skyline`
- **PR**: [#4546](https://github.com/ProteoWizard/pwiz/pull/4546)

## Slow calls keep their connection (2026-12-28, `8ef475fd67`, supersedes what is below about the MCP timeout)

Skyline serves any number of connections, so the MCP server no longer has to drop one after 30 seconds to let other
calls in. Dropping it lost the output of `RunCommand`, and cancelled the reading of report rows, so that a report
which took more than 30 seconds could never be read.

- **`SkylineCall`** (in the MCP server; Skyline is unchanged) still answers the model after 30 seconds, because a
  model can do nothing while it waits for a tool. The answer has a call id, and the call goes on with its connection.
- **`skyline_wait_for_call`** waits up to another 30 seconds and returns what the original tool would have. The
  result is kept. A call nobody has asked about for an hour is discarded when the next slow call gets its id.
- **A request which the client cancels** disconnects from Skyline. The server used to ignore the cancellation.
  Cancelling `skyline_wait_for_call` ends only that wait.
- `SkylineConnection.LastLog` is no longer static, because calls overlap.
- **Older Skylines are still disconnected after 30 seconds** (`0a0e17fa03`), because they serve one client at a time
  and a call which kept its connection would lock out every other. `SkylineConnection.IsSingleClient` finds out by
  trying to open a second connection during the slow call. Checked live with 26.1.2.358 (below); it has
  no permanent test. To remove it, delete `IsSingleClient`, its use in `SkylineCall.Run`
  and `SINGLE_CLIENT_MESSAGE`. Nick would like that before 27.1 ships, but `skyline_26_1_1` is single-client too, and
  the connector only asks for 26.1.1.083 or later, so it is safe only once the connector requires a newer Skyline.

`TestSkylineMcp` covers slow calls, with `SKYLINE_MCP_CALL_WAIT_MILLIS` making the wait short. Disconnecting on
cancellation was checked with a script standing in for Skyline, and has no permanent test. Tried live, see below.

A dialog which opens while a call is waiting ends that call with a report of the dialog, even if something else opened
it. That was already so, but calls now wait longer.

Merged master in `94dad8fad0`; the only conflict was `CommandLine.RunBatchCommands`.

### Live tests over the MCP (2026-12-28)

With this branch's build, using a report filtered on `RawIntensities`, which reads every chromatogram:

- A slow report on `10000Peptides.sky` was received with `skyline_wait_for_call`, twice. Other calls worked meanwhile.
- **Found and fixed in `0ccbcdac44`**: a report whose filter excludes nearly all rows stayed at 0% and ignored
  `skyline_cancel_job`, because `StreamingRowItemEnumerator` only checked for a cancel when it returned a row. Exports
  to files had the same bug. Test: `TestCancelStreamingWhenAllRowsFiltered`.
- **Found and fixed in `0ccbcdac44`**: Skyline exiting during a call, including File > Exit, gave the model a JSON
  parsing error. `SkylineJsonToolClient` now throws an `EndOfStreamException`, for which the MCP server says that
  Skyline disconnected. Seen live with File > Exit, before its wording was changed in `95a092923e`.

With an older Skyline (26.1.2.358, one client at a time):

- A slow `RunCommand` was disconnected, and the next calls worked while it went on.
- After slow reading of report rows, Skyline did not respond, because it reads them on its only connection thread and
  does not notice the disconnect. The MCP server cannot fix that, so its message says so (`3d3231f153`).

Changed in `95a092923e`, and both messages seen live:

- A cancelled call gave the model "The operation was canceled" with a stack trace. Skyline now returns the error code
  `ERROR_CANCELLED` (-32800), checked by `TestJsonToolJobs`, and the MCP server says that the call was cancelled.
- The message about Skyline disconnecting no longer says to try again, because Skyline has usually exited.

TeamCity's "Skyline code inspection" failed on two ReSharper warnings in `SkylineMcpTest.cs`, fixed in `fd64395d21`. The
`CodeInspection` test does not find these; `Build-Skyline.ps1 -QuickInspection` does.

Merged master in `cedddf4d9f`, with #5201, which removed the connector's hidden sandbox menu item. When
`SkylineAiConnector.zip` conflicts, rebuild it from the merged source.

## Changes since `02c9acf46a` (2026-12-25, supersedes the sections below where they differ)

- **`CommandLine` is one class again**, used by SkylineCmd and the Immediate Window, with the init properties
  `OwnsProcess` and `ShowUsageIfNothingDone`. Its defaults are what people think of as "the command line". Only
  `ToolServiceCommandLine` is a subclass. `ConsoleCommandLine` and `ImmediateWindowCommandLine` are gone.
- **`JsonRpcDispatcher`** has the pipe, the connections and the JSON-RPC format. It creates a `JsonToolServer` for each
  request, which has the cancellation token of that request.
- **`IUpdatesAsynchronously.IsComplete`** is how a form or graph pane says it has no more work to do. One which failed
  is complete. The heat map, PCA plot, group comparison and report grids used to never become complete after a failure.
- **Nothing listens for errors of the background loaders.** Nick decided that was too complicated. The error's message
  box ends the call, and the user can cancel the command.
- A command fails if the user changed the document after the command got it. What a loader changed does not count.
- `Receiver.IsWaiting` was merged into `IsProcessing`.
- A `RunCommand` which did nothing says so.
- The third Copilot review was addressed in `bd002715d8`, and a code inspection warning from it in `46c9836aef`.

What errors look like, and the names of MCP tools in Skyline's messages, are a separate branch:
TODO-20261225_json_tool_error_messages.md. Whichever merges second has conflicts.

## Current design (2026-12-23, supersedes the sections below where they differ)

Decided by Nick:

- **No caller kinds and no wait limits.** Skyline treats every caller the same. A call returns when its work is
  done, a dialog needs an answer, or the caller disconnects. Only the MCP has a time limit (30 s `CallTimeout`), and
  its timeout message lists the running jobs. This replaces the design tried in
  TODO-20261118_json_tool_caller_kind.md; only its multiple connections were taken.
- **One thread per connection, any number of connections**, replacing the thread per request. A disconnect
  watchdog thread cancels the request token. `McpConnectorDisconnectTest` was removed: it proves nothing now.
- **Graphs**: only reading or showing a particular graph waits, and only for that graph. The Full Scan graph counts
  as loaded once it knows no spectrum is coming.
- **`RunCommand("--in=...")`** waits until the document is loaded. A document whose chromatogram import failed is
  loaded. A loader error ends the wait through `BackgroundLoader.ProgressUpdateEvent`, not only through the message
  box: a caller could dismiss the box before the 30 ms poll saw it, and the command then never returned.
- **Accepting a form which stays open** returns `Completed = false` naming the form, once it is waiting for the user.
  That goes for every Skyline form, such as the Find window. `ILongWaitForm.IsBusy` is how a form says it is still
  working, which is waited for. Implemented by the peptide search wizards and `EncyclopeDiaSearchDlg`.
- **`LongOperationRunner`** makes work which holds the main thread (grid paste, clear and fill down, remove peaks)
  a job. Listing and cancelling jobs never needs that thread, so `GetOpenForms` simply waits for it.

Cancelling a paste keeps the rows already pasted, as one undoable change. That is unchanged by this branch, although
the comment on `BoundDataGridViewPasteHandler.ExecuteOperation` says a cancelled paste changes nothing.

Not covered by a test of its own: the job list in the MCP timeout message, a slow graph not blocking reads of
another, and Cancel during the document load wait. The half-second wait for a window to come to the front before it
is captured is the one time limit left. A native dialog which stays open when accepted (Open on a folder) is probably
still waited for forever: it closes asynchronously, so there is no clean sign that it is staying.

`ai/docs/skyline-mcp-design-guide.md` sections 0 and 1 still describe two kinds of callers. Nick and Brendan need to
agree before that guide, #5052 and #5053 are updated.

## One command at a time, and subclasses of CommandLine (2026-12-23, `02c9acf46a`)

Replaces the "commands which only export" design of `1957c690ec` below. Decided by Nick:

- **One `RunCommand` at a time, always.** `CommandArgs.IsReadOnly`, `ReadOnlyCommandLine` and
  `CommandLine.IsDocumentShared` are gone. An export command no longer runs beside another command or an open dialog.
- **`CommandLine` is abstract**, with `ConsoleCommandLine` (SkylineCmd), `ImmediateWindowCommandLine` and
  `ToolServiceCommandLine` (JSON tool service). They replace `IDocumentOperations`.
- **Parsing and running are separate**: `ParseCommandArgs` returns the `CommandArgs` which `Run` takes.
- **`--culture` belongs to its `CommandArgs`.** Only `ConsoleCommandLine` changes the culture of the process, and it
  restores it.
- **No document lock while a command runs.** Holding `GetDocumentChangeLock()` for the whole command deadlocks: the
  loaders of a document which the command opened, and the thread which saves one, need it. Instead,
  `ToolServiceCommandLine.UpdateWindow` throws "The document was modified in the middle of the operation" if the
  command started from the window's document and that has changed. Commands which replaced the document do not check.
- In a `--batch-commands` file, a line with `--in` after unsaved changes is allowed.

Bugs fixed on the way, both also in master: a command which changed and saved the document applied its changes twice,
and its audit log entry showed only the first argument. The entry now has the arguments of all the batch commands since
the window was last updated, without the value of `--panorama-password`.

Merged master with #5188, so `--new` uses `SrmSettingsList.GetDefault()` here too, in `ToolServiceCommandLine.NewDocument`.

`TestFullScanProperties` failed now and then on one computer: `GraphChromatogram` ignores a click while a modifier key is
down, and the test's simulated click sees the real keyboard. Logging showed Shift down when it failed. The code is the
same in master. A test which clicks a chromatogram waits 12 minutes when that happens.

Not covered by a test: the "modified in the middle" error, canceling a command which already changed the document,
saving after an import, and exporting while the document is loading. A command which changes a document that is still
loading can fail with the "modified in the middle" error; running it again works.

The Perf and Tutorial tests on `1957c690ec` had 18 failures from one leaked `.skyd` stream after
`TestMinimizeResultsPerformance`. #5172 had the same 18 the day before, so they are not from this branch.

## Review with `/code-review medium` (2026-12-22, `45aca88e02`)

Three findings, all confirmed by reading the code and fixed:

- Accepting a form which stays open without being an `ILongWaitForm` waited forever, once the no-progress limit was
  gone. `DialogWatcher.IsWaitingForUser` now covers every form. `DialogResult` counts only for a modal form: the
  Find Next button sets it on the modeless Find window, which does not close.
- A job which a tool started while Skyline was waiting to exit was never cancelled. The wait now calls
  `BackgroundJobs.CancelAll` on each pass. (Replaced after the second Copilot review, below.)
- Run in Background still worked after Cancel, and closed the export dialog as if the export were going on.

`TestJsonToolServer` failed once in the local run, with "Min length must contain an integer" from Peptide Settings
in `TestPasteKeyStroke`. It then passed every repeat run. The cause is not known; keys typed on that computer during
the test are the best guess. Look into it if it turns up on TeamCity or in the nightly tests.

`0b6bd20183` before it removed two unused `using` directives which failed the TeamCity code inspection. TeamCity
passed on that commit.

## Second Copilot review, and commands which only export (2026-12-22, `1957c690ec`)

The `RunCommand` design in this section was replaced on 2026-12-23, see above.

All three threads fixed and resolved:

- **Jobs starting during exit**: `BackgroundJobs.BeginExit` cancels every job, and any new one as soon as it starts,
  until `EndExit`. The wait ends when `HaveAllEnded`, which counts jobs that have not reported progress yet.
- **Simultaneous `RunCommand`s**: the document was read on the connection's thread before the command reached the UI
  thread, so the second of two commands overwrote the first one's change. The dialog check and the read now happen
  together on the UI thread. The first version of the test failed with any code, because its proteins were too short
  to have peptides after the 25 excluded N-terminal residues, and `--import-fasta` removes empty proteins.
- **Row counting** after a report export stops when the job is cancelled.

Nick's design for `RunCommand`: two commands which may change the document never run at the same time, but one which
only reads acts on whatever document is current.

- `CommandArgs.IsReadOnly` goes by the argument names, before anything is processed, since processing `--dir` or
  `--culture` takes effect at once. Every argument has to be in `ReadOnlyArguments`; a new argument counts as changing
  the document until it is added there. `--save`, `--in`, `--report-add`, `--tool-add` and `--batch-commands` are not in it.
- Such a command runs as a job on its connection's thread and never sets the document. `CommandLine.IsDocumentShared`
  makes it leave open the files which Skyline is reading.
- It waits for chromatograms which Skyline is importing, because its own loaders would import them a second time.
- `--culture` and `--save-compact-format` are process-wide. A command without them no longer resets them.

Known limits: an export which runs during a command with `--culture` may use that culture. Other verbs which change the
document (selecting settings list items, reordering, keystrokes) are not kept from running during a command, which can
overwrite their change. Not covered by a test of its own: canceling a Panorama upload or method export, and an export
during a chromatogram import.

## Motivation

A long `IJsonToolService` call could not be got out of. Two gaps:

1. **The server did not notice a client that had gone.** A verb that watches the
   request cancellation itself (anything driving the UI thread through
   `DialogWatcher`) let go when the client disconnected, but a verb with no such
   wait - a report export grinding through rows - had nothing to notice it with,
   and ran on the server's one thread. The pipe server is single-instance, so the
   next connection could not be served until the export finished. The MCP drops
   the pipe after 30 seconds; a two-minute export locked Skyline's tool service
   out for the rest of it.
2. **There was no way to ask what was still running, or to stop it.** The advice
   in the MCP's timeout message was to find the operation's progress dialog and
   press Cancel - which only works for work that has a dialog.

## What changed

**`JobProgressStatus : ProgressStatus`** (`ToolsUI/JobProgressStatus.cs`) - a
`JobId` (GUID) and a fixed `Description`, alongside the inherited Message the
work rewrites as it advances. Being this type is what makes an operation the
client's to control: `SkylineWindow`'s progress list holds everything that
reports progress, and a results import or library build the user started is not
a tool's business to cancel. Identity only - the cancellation is NOT on the
status, which is immutable and freely copied (a new copy per progress update),
leaving no one owner for a `CancellationTokenSource`.

**`JsonToolServer` owns the cancellations** in a static
`Dictionary<Guid, CancellationTokenSource>`. `RunJob(description, work)` creates
the source, registers it under the job id, reports the job to the main window
(status bar + the list `GetRunningJobs` reads), and in its finally reports the
final status and removes + disposes the source. Both the cancel and the disposal
happen under the dictionary's lock, so a source cannot be disposed out from under
a cancel.

**Two new verbs** on `IJsonToolService` (+ `SkylineJsonToolClient`,
`SkylineConnection`, and `skyline_get_running_jobs` / `skyline_cancel_job`):

- `GetRunningJobs()` -> `JobInfo[]` (id, description, message, percent,
  cancel_requested), read from a new `SkylineWindow.ProgressStatuses` snapshot
  filtered with `OfType<JobProgressStatus>()`.
- `CancelJob(jobId)` -> `ActionResult`. `Completed = false` (not an error) when
  no job has that id - the usual cause is that it finished between the list and
  the cancel.

**Every request is served on its own thread.** `HandleRequestWatchingForDisconnect`
starts the request with `ActionUtil.RunAsync` and then waits on the server thread
with `finished.Wait(DISCONNECT_POLL_MILLIS)`, peeking the pipe on each wake. On a
disconnect it cancels the request token and returns while the WORK GOES ON - which
is what frees the single-instance server for the connection that then lists and
cancels the job. This replaced the separate watchdog thread (same two threads per
request as before; the difference is which one can be abandoned). Cancelling the
token could never have freed the server thread on its own: it does not unblock a
thread that is not watching it, and killing the work on disconnect is the wrong
semantics anyway - a 30-second client timeout must not abort a legitimate
two-minute export.

**The four report verbs run as jobs** - `ExportReport`,
`ExportReportFromDefinition`, `GetReportRows`, `GetReportFromDefinitionRows`.
They report progress against the job status, take the job token where they used
to pass `CancellationToken.None`, and report through a `JobProgressMonitor` that
forwards to the main window but answers `IsCanceled` from the token -
`SkylineWindow` reports canceled only when it is closing, so the exporter's
per-row check would never have seen a `CancelJob`. A cancelled export throws
before `saver.Commit()`, so no partial file is left.

`_currentLog` became thread-local, like `_requestCancellation`: an abandoned
request goes on running while the next one is served, and the two must not write
into each other's diagnostic log.

## Verification

- New `JsonToolJobsTest` (TestFunctional), over a real pipe connection: a job
  started through `JsonToolServer.RunJob` is listed with its id/description,
  progress that is NOT a job (a plain `ProgressStatus`) is not listed, `CancelJob`
  stops it, an unknown id reports `Completed = false`, a malformed id is an
  `ERROR_INVALID_PARAMS`, and a finished verb leaves no job behind.
- `TestJsonToolServer`, `TestMcpConnectorDisconnect`, `TestRunCommandMcpConnector`,
  `TestNativeMessageBox`, `TestPrmMcpConnector`, `CodeInspection` all pass.
- ReSharper QuickInspection: zero warnings.

## Remaining

- TeamCity on the current head, then human review.

## Copilot review (2026-11-02, `4985ddaaa2`)

All 5 threads fixed and resolved: `JobProgressMonitor` no longer forwards final
statuses (the exporter reports Complete before `saver.Commit()`, which took the
job out of the list early); `RunJob` reports a failure through `job.Failed` when
the request was abandoned; `RequiresJsonToolServiceMethod` on both job MCP tools;
status-text double-click enabled, progress-bar wiring removed.

That attribute is gone since: #5118 removed it from master on purpose. The MCP lists every tool, and answers for an
older Skyline when a tool is called.

## Review and PR prep (2026-11-02)

Three commits, pushed together as `d94485ac5b..2fadcfcbd7`:

1. **`5f942dc420`** - `RunInBackground` registered the job's cancellation and made
   its first progress report AFTER releasing `_lock`. Work finishing in that gap
   disposes the job (`ObjectDisposedException` reading the token), and a late
   non-final report re-adds a finished job to the status bar
   (`SkylineWindow.UpdateProgress` adds a non-final status it cannot find). Both
   moved inside the lock; `RunWork` sets `_finished` under the same lock before
   `FinishBackgroundJob`. Renamed `btnCancelJob`/`CancelSelectedJob` to
   `btnStopJob`/`StopSelectedJob` to match the button. Restored master's
   `TestFunctional.csproj`: a master merge had rewritten it LF->CRLF (162 lines of
   pure line-ending churn in the PR diff).
2. **`58718d0aab`** - `/code-review medium` over `origin/master...HEAD` (10 findings;
   6 fixed, 4 dropped):
   - Request threads came from `ActionUtil.RunAsync`, which makes FOREGROUND
     threads. An abandoned request whose verb never returns kept the process alive
     with no windows after exit (seen live: a Skyline whose start page was closed
     over the MCP stayed running and had to be killed). Now a `new Thread` with
     `IsBackground = true` running `CommonActionUtil.RunNow`.
   - Exit stopped the jobs before `CheckSaveDocument`, so Cancel at the save prompt
     left Skyline open with its exports already stopped. Split into
     `AskToStopBackgroundJobs` (before the save prompt) and `StopBackgroundJobs`
     (after it).
   - A failure between `RunInBackground` and `PerformWork`'s finally was both
     rethrown to the caller and reported by the job. `PerformWork` no longer
     rethrows once `_backgroundJob` is set.
   - `GetReportRows`/`GetReportFromDefinitionRows` now pass
     `RunJob(..., stopIfAbandoned: true)`: their token is linked with
     `RequestCancellation`, since nobody can receive the rows once the caller has
     gone.
   - The `GetRunningJobs` docs said "only jobs this service/connection started";
     since the registry moved to `BackgroundJobs` it also lists jobs the user
     backgrounded. Docs and the MCP tool description corrected (the tool now tells
     the model not to stop those unless asked); `SkylineAiConnector.zip` rebuilt
     with `dotnet build SkylineMcp.sln -c Release` (26.1.2.306,
     `EXPECTED_ZIP_VERSION` updated).
   - `ExportLiveReportDlg` creates the `FileSaver` after everything that can throw.
   - Dropped: exit prompt during an MCP read (something is running; abandoned
     reads now end), backgrounded error lacking the file name (IO errors carry the
     path), the abandoned-call error text (written to a closed pipe, never read),
     double progress report per tick (trivial cost).
3. **`2fadcfcbd7`** - The exit prompt read "The job 'Exporting report 'Transition
   Results'' is still running" (the description already quotes the report name).
   Now "{0} is still running."; both exit resources renamed after
   `AskToStopBackgroundJobs`.

Verified live over the Skyline MCP on this branch's Debug build:
`TTOF6600_64w.sky` (552,644 transitions x 6 replicates) and `CTOSymposium.sky`
(715,802) from `F:\skydata\pedro`. A backgrounded Transition Results export is
byte-identical to a foreground one; Stop Job, `skyline_cancel_job` and exit-OK
leave no partial file; exit-OK ends the process. A "Raw Chromatograms" report
(RawTimes/RawIntensities) runs far past the MCP's 30 s `CallTimeout`: the accept
on its Save dialog timed out, the next call reached Skyline with the export's
LongWaitDlg still up, Run in Background and `skyline_cancel_job` both worked
over the MCP. The button placement noted below as "not visually confirmed" is
now confirmed. Screenshots in `nickshulman/pr-assets` under
`pwiz/4546-background-jobs/`, embedded in the PR description.

**Capturing a short export's wait dialog:** accepting the Save dialog over the
MCP returns only when the export is done - by design, a verb returns when what it
asked for has finished, when Skyline stops to ask something (a message box), or
when the caller drops the connection (the 30 s timeout, which this branch makes
safe). A LongWaitDlg is progress, not a question, so it does not end the call. An
export shorter than 30 s therefore has no moment to capture over the MCP; a slow
report (RawTimes/RawIntensities columns) reaches its dialog through the timeout.
The shorter-export screenshots used a `BM_CLICK` posted to the Save button from
PowerShell, which is a demo workaround and not a connector defect.

Tests: `TestJsonToolJobs`, `TestLongWaitDlgBackground` (3 loops),
`TestSkylineMcp`, `TestJsonToolServer`, `TestMcpConnectorDisconnect`,
`TestRunCommandMcpConnector`, `CodeInspection`.

## "Run in Background" (second commit)

The job mechanism moved out of `JsonToolServer` into `Util/RunningJobs.cs` so the
UI can use it too: `RunningJobs.Start(description)` hands out a `RunningJob` that
owns the job's `CancellationTokenSource` and, when disposed, reports the final
status that takes the job out of the progress list. `JsonToolServer.RunJob` is now
`using (var job = RunningJobs.Start(...))` around the work; `GetRunningJobs` /
`CancelJob` are thin adapters over `RunningJobs.Running` / `.Cancel`.
`JobProgressStatus` moved to `Util` with it - a job is no longer a tool-service
concept.

`LongWaitDlg` gained a **"Run in Background"** button, shown only when the caller
sets `BackgroundJobDescription`. Pressing it starts a job, registers the job's
token to trip the dialog's own `CancellationTokenSource` (so the work goes on
watching the one token it always had), reports the current message/percentage to
the job, and closes the dialog - which returns `PerformWork` to its caller with
the work still running. From there every `Message` / `ProgressValue` the work sets
is forwarded to the job, so the status bar and the job list follow it; `RunWork`'s
finally ends the job, reporting the exception it failed with (nothing else will -
the caller is gone).

Backgrounding is opt-in because most operations may not be: the work has to be
self-contained (everything that finishes it must happen inside the delegate),
must not apply a result to the document when it lands, and must not ask the user
anything through the broker's ShowDialog. All three are on
`BackgroundJobDescription`'s doc comment.

`ExportLiveReportDlg.ExportReport` is the first caller: the `FileSaver` and its
`Commit` moved inside the work delegate, and the export already reads a document
snapshot, so nothing it does depends on what the user does next.

New `LongWaitDlgBackgroundTest`: the button is absent without a description;
with one, pressing it closes the dialog, returns PerformWork, leaves the job
running with the message and percentage the work reported, and
`RunningJobs.Cancel` stops it.

**Not visually confirmed**: the button's placement (144,102, 115x23, bottom-right
anchored, 6px left of Cancel) is by the numbers - nobody has looked at the dialog
with it showing, and it only appears on an export slow enough to pass the 1500 ms
delay.

## Running Jobs dialog and StartJob (third commit)

`LongWaitDlg.StartJob(parent, delayMillis, jobDescription, performWork)` replaced
the `BackgroundJobDescription` property: backgroundable work now calls a DIFFERENT
method from everything else, which is what carries the contract. `PerformWork`
keeps `[InstantHandle]` (its delegate is finished with by the time it returns);
`StartJob` deliberately does not, because its delegate outlives the call. It
returns `JobOutcome` - `completed` / `canceled` / `backgrounded` - so a caller can
tell "the user cancelled" from "it is still running".

`RunningJobs` -> `BackgroundJobs`, `RunningJob` -> `BackgroundJob`. "Job" over
"Task" deliberately: `Task` is the most overloaded identifier in C#, and a
`BackgroundTasks.Start` returning a `RunningTask` would read as a
System.Threading.Tasks API in a codebase that bans async/await.

`RunningJobsDlg` (Controls) lists Job / Status / Progress on a 500 ms timer, rows
matched by job id and updated in place so the selection survives; "Cancel Job"
cancels the selected one, which then reads "Canceling" until the work stops.
Reached from **Tools > Running Jobs...** and by **double-clicking the status
text** (`statusGeneral`, which needs `DoubleClickEnabled = true` - a
ToolStripItem's default is false). The progress bar was wired too at first, but
it is a native control that never receives a double-click (confirmed with a real
mouse double-click, 2026-11-02), so that wiring was removed.

Two gates came with the menu item, both handled: `RunningJobsDlg` added to
`TestRunnerFormLookup.csv`, and `KeyboardShortcuts.html` re-recorded in
en/ja/zh-CHS (`IsRecordMode`, set back to false). Alt+T,R does not clash.

**Line-ending trap hit here**: `sed -i` under Git Bash rewrites a file with LF.
For .cs files `core.autocrlf` normalizes it away, but `Skyline.csproj` is stored
CRLF and the first commit of this work showed 15,136 changed lines in it. Fixed by
restoring the file from HEAD~1 and re-applying the edits with an editor that keeps
the file's endings. Use the Edit tool or a PowerShell rewrite, not `sed -i`.

## Exit guard, second pass (fifth commit)

Reworked so exiting actually gets you out. `CheckBackgroundJobs`:

1. Nothing running -> close.
2. Some jobs not yet asked to stop -> OK/Cancel prompt. One: "Background jobs must
   be stopped before exiting. The job '{0}' is still running. Do you want to stop
   it?" More: "... Do you want to stop the {0} jobs that are still running?" Cancel
   stays in Skyline; OK calls `CancelAll` and falls through to (3).
3. `WaitForBackgroundJobs` - a `LongWaitDlg` (500 ms delay, so jobs that stop at
   once show nothing) polling until `BackgroundJobs.Running` is empty. Giving up on
   that wait stays in Skyline, with the jobs still stopping. Finishing it closes.

Everything already asked to stop skips straight to (3) - there is nothing left to
ask. The View Jobs button is gone; Tools > Running Jobs and the status-bar
double-click are how you look.

Waiting on the UI thread here is safe because `LongWaitDlg` does not block it:
`ShowDialog` runs a modal message loop, so messages keep pumping for as long as
the dialog is up, and anything a job Invokes is serviced. The one stretch that
does not pump is `PerformWork`'s pre-dialog `completionEvent.WaitOne(delayMillis)`
- but it is bounded by that timeout, so the worst it can cost is a stall of
`delayMillis`, never a deadlock. (An earlier note here claimed a deadlock was
possible: wrong on both counts.)

**"Stop", not "terminate"**: settled after trying "terminate" (a dialog with both
"Cancel Jobs" and "Cancel" is ambiguous, which is what started this). "Stop Job"
in the Running Jobs dialog, "Stopping" in its progress column, "stop" in the exit
prompt. Code names below the UI stay Cancel* (`BackgroundJobs.Cancel`, `CancelAll`)
- cancellation is the mechanism, and "stop" reads as a promise the mechanism
cannot make. The dialog's own button and method are `btnStopJob`/`StopSelectedJob`
(renamed 2026-11-02 to match what the user clicks).

## Exit guard, first pass (fourth commit)

`SkylineWindow.OnClosing` now refuses to close while `BackgroundJobs.Running` is
non-empty, ahead of the save prompt (asking about saving and only then refusing to
close would be worse). A three-button `MultiButtonMsgDlg` says "Skyline cannot
exit while background jobs are still running." with:

- **View Jobs** (default) - opens the Running Jobs dialog
- **Terminate Jobs** - `BackgroundJobs.CancelAll()`
- **Cancel** - stays

It returns false in EVERY branch, including after terminating: terminating is a
request, and the jobs stop at their next cancellation check. Exiting again once
they have gone is what closes the window. The alternative - wait for them and
then continue closing - needs a pumped wait (a job reports progress by Invoking
the UI thread, so a plain blocking wait there would deadlock; `LongWaitDlg` pumps,
which is what makes it safe) and a timeout path. Not worth it for one extra click
in a rare situation, but that is the upgrade if the extra click annoys.

**"Terminate" over "Cancel"**: a dialog with both "Cancel Jobs" and "Cancel" is
ambiguous. The Running Jobs dialog's button changed to "Terminate Job" too, so one
word means stopping a job everywhere and "Cancel" always means cancelling the
dialog. The code names stay Cancel* - it IS cooperative cancellation, and
"Terminate" would over-promise if it named the mechanism.

## Follow-ups (design, not yet scoped)

- **The status-bar cancel button.** `SkylineWindow.IProgressMonitor.IsCanceled`
  still carries a CONSIDER note about a generic cancel button in the status bar.
  The Running Jobs dialog answers it for jobs; the note is about progress that is
  not a job (a results import), which is still only cancellable through whatever
  UI started it.
- **More backgroundable operations.** Report export is the only caller that sets
  `BackgroundJobDescription` so far. Candidates are the other operations that
  write a file and touch nothing else - chromatogram / spectral library exports,
  the various File > Export items - each needing the same check: self-contained
  work, no document change on completion, no mid-operation dialog.

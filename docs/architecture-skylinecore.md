# SkylineCore Architecture

Where the line between the Skyline model and its user interfaces runs, why it is there, and how
to decide which side new code goes on.

## Why SkylineCore exists

Skyline has two user interfaces on top of one model:

| User interface | Entry point | Reports to the user with |
|----------------|-------------|--------------------------|
| **SkylineWindow** (GUI) | `Skyline.exe` / `Skyline-daily.exe` | forms, alerts (`MessageDlg`), progress dialogs |
| **SkylineCmd** (CLI) | `SkylineCmd.exe` | console output through `CommandStatusWriter` |

Until #5078 the model lived in the same assembly as the GUI, so anything that used the model
loaded WinForms, and SkylineCmd ran by loading the GUI assembly. The model was split out
for three reasons:

1. **One model-only DLL for both user interfaces.** `SkylineCore.dll` holds everything that runs
   without a user interface. The GUI and the CLI both reference it; neither is "the real one".
2. **SkylineCmd that runs natively on Linux.** SkylineCore and SkylineCmd target plain `net10.0`
   (no `-windows`, no WinForms, no Windows Desktop runtime), so SkylineCmd runs on Linux without
   Wine.
3. **A clean line for unit testing.** `Test`, `TestData` and `TestUtilCore` are plain `net10.0`
   and reference SkylineCore (and SkylineCmd), not Skyline. A unit test exercises the model with
   neither the GUI nor the CLI on top of it, and can run on Linux. Tests that need the GUI are in
   `TestFunctional`, `TestTutorial`, `TestUI` and `TestPerf`, which reference Skyline.

## The projects

| Project | Target | References | Holds |
|---------|--------|------------|-------|
| `SkylineCore/SkylineCore.csproj` | `net10.0` | Shared libraries (`Common`, `CommonUtil`, `CommonMsData`, `ProteowizardWrapper`, `ProteomeDb`, `PanoramaClient`, BiblioSpec, ...) | The model, `CommandLine`/`CommandArgs`, `Settings` and its lists, string resources |
| `SkylineCmd/SkylineCmd.csproj` | `net10.0` | SkylineCore | The CLI entry point |
| `Skyline.csproj` | `net10.0-windows` | SkylineCore | The GUI: `SkylineWindow`, every form, control, graph and alert |

`SkylineCore`'s root namespace is `pwiz.Skyline` and its folders mirror their old place under
`pwiz_tools/Skyline`, so a type's namespace did not change when it moved.

## The rule: no UI and no direct stream output in the model

The model does not know which user interface is above it. It must not show a dialog, and it must
not write to the console or any other output stream directly, because one of the two user
interfaces would then get output in the wrong place (console text nobody sees under the GUI, or a
dialog nobody can dismiss under the CLI).

The model has two ways to tell the user something:

- **Long operations report through `IProgressMonitor` / `IProgressStatus`**
  (`pwiz_tools/Shared/CommonUtil/SystemUtil/IProgressMonitor.cs`, `ProgressStatus.cs`). The caller
  passes in a monitor; the model calls `UpdateProgress(status)` with a changed status
  (`ChangeMessage`, `ChangePercentComplete`, `ChangeErrorException`, ...) and checks `IsCanceled`.
  The GUI's monitor drives a progress dialog or the status bar; the CLI's writes lines to the
  console.
- **Errors are thrown as exceptions to the caller**, which reports them in its own way: an alert
  in the GUI, console output and an exit code in the CLI. See
  [architecture-error-handling.md](architecture-error-handling.md) for which exception types are
  user-actionable and which are programming defects.

The few process-wide things the model needs from whichever user interface is running go through
`ProgramContext` (`SkylineCore/ProgramContext.cs`): `ProgramContext.UI` is the GUI's `IProgramUI`,
or null when there is none, as in SkylineCmd. Anything added there needs a stated reason, as with
`Program`.

## What enforces the line

| Guard | Catches |
|-------|---------|
| The compiler | SkylineCore is plain `net10.0`: `System.Windows.Forms` and every type in the Skyline UI project simply do not resolve. |
| Platform analyzer CA1416 | Windows-only API calls in plain `net10.0` projects (suppressed only for projects that declare a Windows target; see `pwiz_tools/Directory.Build.targets`). |
| `CodeInspection`: model depends on UI | A `using` of, or qualified reference to, `pwiz.Skyline.Alerts`, `pwiz.Skyline.Controls`, `pwiz.Skyline.*UI`, `System.Windows.Forms` or `pwiz.Common.GUI` in a file declaring `namespace pwiz.Skyline.Model`. |
| `CodeInspection`: SkylineCore namespaces | A file under `SkylineCore/` declaring any namespace other than `pwiz.Skyline`, `pwiz.Skyline.Model.*` or `pwiz.Skyline.Properties`. |
| `CodeInspection`: no `pwiz.Skyline.Util` | Any `namespace` or `using` of the namespace that was split in #5167. |

The stream-output half is enforced by two more `CodeInspection` rules (#5169, open at the time of
writing):

| Guard | Catches |
|-------|---------|
| `CodeInspection`: no console output in the model | `Console.Write`, `WriteLine`, `Out`, `Error` and the like in a file declaring `namespace pwiz.Skyline.Model`. Waived on a line by `// Purposely using Console here`, used for the two test-log helpers (`MemoryDocumentContainer.LogToTestConsole`, `UtilInstall.LogToConsole`). |
| `CodeInspection`: commented-out console output | A commented-out `Console` line in Skyline or SkylineCore that does not end with `// DEBUGGING` or `// TESTING`. Delete leftover debugging output, or tag it to say why it stays. |

For a message with no caller to report it, use `Messages.WriteAsyncUserMessage`
(`pwiz_tools/Shared/CommonUtil/SystemUtil/Messages.cs`): it reaches the Immediate Window in the GUI
and the console in the CLI. Use it sparingly. `Messages.WriteAsyncDebugMessage` is for developer
diagnostics that users should not normally see.

## Namespaces say which side a type is on

| Namespace | Assembly | Meaning |
|-----------|----------|---------|
| `pwiz.Skyline` | SkylineCore (and `Program`, `SkylineWindow` in Skyline) | Process-level: `CommandLine`, `CommandArgs`, `ProgramContext` |
| `pwiz.Skyline.Model.*` | SkylineCore | The model |
| `pwiz.Skyline.Properties` | SkylineCore | `Settings` and resources |
| `pwiz.Skyline.Alerts`, `.Controls.*`, `.*UI` (`EditUI`, `FileUI`, `SettingsUI`, `ToolsUI`, `UtilUI`, ...) | Skyline | The GUI |

There is no `pwiz.Skyline.Util`. It used to hold both model and UI helpers, which let model code
reach UI helpers through one innocent-looking `using`. #5167 split it:

- **`pwiz.Skyline.Model.Util`** (`SkylineCore/Model/Util`) - utilities with no UI dependency:
  `Util.cs`, `UtilIO.cs`, `Extensions/Text.cs` (`TextUtil`), `Extensions/ActionUtil.cs`, ...
- **`pwiz.Skyline.UtilUI`** (`Skyline/UtilUI`) - utilities that need WinForms or a Skyline form:
  `FormEx`, `UtilUI.cs`, ...

## Where does new code go?

1. Does it show, or depend on, a form, control, dialog, graph, clipboard, or anything else in
   `System.Windows.Forms`? It is GUI code: the Skyline project, in the `*UI`, `Controls` or
   `Alerts` folder it belongs with. A helper goes in `UtilUI`.
2. Otherwise it is model code: SkylineCore, under `Model`. A helper goes in `Model/Util`.
3. If it is mostly model code with one UI dependency, split it: the logic in `Model`, taking an
   `IProgressMonitor` or throwing, and a thin caller in the UI project that supplies the dialog.
   Do not move the whole thing to the UI project for the sake of one call.
4. A new command-line argument is model-side (`CommandArgs`, `CommandLine`) and must work from
   SkylineCmd on Linux, so it cannot depend on anything from step 1.

Resource files follow the folder: AssortResources names a folder's file `<Folder>Resources.resx`
in the folder's namespace (`Model/Util` has `UtilResources`; `UtilUI` would get
`UtilUIResources` if it ever needs one).

## History

| PR | Change |
|----|--------|
| #5078 | Moved Skyline's non-UI code into SkylineCore.dll so SkylineCmd runs on Linux |
| #5167 | Split `pwiz.Skyline.Util` into `pwiz.Skyline.Model.Util` and `pwiz.Skyline.UtilUI`; moved SkylineCore's `Controls` folder under `Model`; added the namespace inspections |

Engineering detail: `ai/todos/completed/2026/11/TODO-20261124_skylinecore_split.md` and
`ai/todos/completed/2026/12/TODO-20261218_skyline_util_namespace_split.md`.

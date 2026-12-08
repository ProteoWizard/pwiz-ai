# TODO-20261208_connector_control_fixes.md

## Branch Information
- **Branch**: `Skyline/work/20261208_connector_control_fixes`
- **Base**: `master` (76351c2ef3)
- **Created**: 2026-12-08
- **Status**: In Progress
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: (pending)
- **Checkout**: `I:\git_i\sky_connectorfixes` (fresh clone made for this night session; remove once the PR merges)

## Objective

Port to master the bug fixes made to the AI Connector's WinForms control layer
(`pwiz_tools/Skyline/ToolsUI/UiElement.cs`) on the Avalonia line (`I:\skygit_core\sky_avalonia`,
commits d164c00e07 and 9bfb43ecb9) while building the UI-neutral test layer. Only fixes to existing
connector behavior that a live AI Connector user hits; nothing that serves only the IUiWindow test
layer or adds verbs / addressing modes.

## What was done

Commit 1e64c0c765 (`UiElement.cs`, `JsonToolServer.cs`):

- [x] Caption matching normalizes the caller's text too, so "Add..." matches "&Add..." strictly
- [x] Tab headers are clickable children of a TabControl (named by the tab text)
- [x] List box / checked list box / list view / tree are value elements (set_form_value, get_form_value);
      tree get_options lists the selected node's children; the pick list sets its checks the same way
- [x] A toolbar or menu drop-down item (Document Grid "Reports", "Group/Total") offers its drop-down as
      its menu, so `click_control_menu_item(form, "Reports", "...")` works
- [x] Column header menus: `click_control_menu_item(grid form, "<column caption>", "Sort Descending")`,
      built the way a header click builds it; the error names the columns when nothing matches
- [x] PrecedingLabel walks past the containing panel and hidden controls (first control in a panel)
- [x] An unnamed grid on a form with several grids is the report's main grid (replicate pivot grid)
- [x] A cell click on a link value follows the link (OnCellContentClick)
- [x] get_grid_text, set_current_cell_address and column menus wait (10 s, then a TimeoutException with
      an LLM instruction) for the report to complete, including a fold change grid whose rows are
      recomputed after a live settings change (FoldChangeForm.IsComplete)
- [x] Check box / radio set_value clicks (BM_CLICK, sent) when the state must change, so AutoCheck=false
      boxes (Audit Log "Enable audit logging") run their handlers
- [x] dismiss_with_cancel_button closes a form whose cancel button is hidden (live Edit Group Comparison
      hides `panelButtons`), and hides a HideOnClose docked pane as its tab's close button does
- [x] click_form_button on Find Column waits (10 s) until it is ready to search

Excluded (with reason):
- IUiWindow, SkylineWindowApp/WinFormsUiWindow, CheckItem, SelectGridRows / GridElement.SelectRowsNow:
  test layer only
- `Type[n]` addressing (`TextBox[1]`): new addressing mode
- FindElement fallback to the single unlabeled control of a type: a new disambiguation rule for type
  addressing; left out as unsure
- ListView answering to type names "ListBox"/"CheckedListBox": extends type addressing
- WinFormsUiWindow.GetFormInfo on the UI thread: test layer only

Changed from the Avalonia version: ClickControlMenuItem falls back to `FindElement` (with the column
captions appended to its error) instead of only FindElementOrNull, so naming a menu owner by its type
("TreeView") keeps working; waits are 10 s (design guide: well under the 30 s MCP timeout).

## Reports drop-down "Copy..." investigation

Reported: Manage Reports opened from the Document Grid's Reports drop-down, then "Copy..." then
"Open Report Editor..." failed with "&Copy... has no menu open" (works from File > Export > Report >
Edit list). NOT reproduced on this branch, either in-process or live:
- Throwaway functional test (not committed) driving `JsonToolServer` for both `("", "Reports > Manage
  Reports...")` and `("Reports", "Manage Reports...")`, then Copy... and Open Report Editor..., with
  get_open_forms / get_controls between the steps: passed offscreen and on-screen.
- Live through the skyline MCP (test paused with -AiConnector -ShowUI, Skyline in the background):
  Reports > Manage Reports..., set the ListView to "Peptide Ratio Results", Copy..., get_open_forms,
  get_controls, Copy... > Open Report Editor... opened "ViewEditor:Customize Report" each time.
- Notes: master clicks buttons with PerformClick inside the UI-thread call, so the Copy menu is open when
  click_form_button returns. "Open Report Editor..." is disabled for a view with no row source
  (e.g. "Detailed Log"), which gives "is disabled", not "has no menu open". If it recurs, capture which
  Skyline build and whether the Document Grid was docked or floating.

## Test plan / results

- Build: `Build-Skyline.ps1 -SourceRoot I:\git_i\sky_connectorfixes -VendorLicenses` succeeded
- Connector tests, all pass (logs in `I:\git_i\sky_connectorfixes\pwiz_tools\Skyline\bin\staging\Debug\*.log`):
  TestAlertWatch, TestClickCheckedListMcpConnector, TestClickControlMcpConnector, TestClipboardMcpConnector,
  TestContextMenuMcpConnector, TestFullScanProperties, TestGetControlsMcpConnector, TestGridCellMcpConnector,
  TestIonTypeMenuMcpConnector, TestJsonToolServerSettings, TestJsonToolServer, TestLazyMenuMcpConnector,
  TestMcpConnectorBackgroundDialog, TestMcpConnectorDisconnect, TestMcpConnectorFormThreading,
  TestMcpConnectorShowForm, TestNativeFileDialog, TestNativeMessageBox, TestPerformActionMcpConnector,
  TestPickChildrenMcpConnector, TestPivotListViewMcpConnector, TestPlainGridMcpConnector,
  TestRunCommandMcpConnector, TestSetFormValueMcpConnector, TestSetGridTextMcpConnector,
  TestSetItemMcpConnector, TestShowFullScanJsonTool, TestSkylineMcp
- CodeInspection passes
- Live MCP: column header menu (`click_control_menu_item(Document Grid, "Protein", "Sort Descending")`,
  then get_grid_text showed the rows descending); ListView set_form_value on Manage Reports
- Not run: ReSharper inspection (`tcinspect.ps1`), TestTutorial/TestPerf connector tutorials
  (DiaToSrm, DiaFragPipe), other languages

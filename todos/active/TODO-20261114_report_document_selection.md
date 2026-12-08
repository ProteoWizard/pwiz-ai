# AI Connector cannot select reports into the document (Reports list rejects selection)

## Branch Information
- **Branch**: `Skyline/work/20261114_report_document_selection`
- **Base**: `master`
- **Created**: 2026-11-14
- **Status**: In Progress
- **GitHub Issue**: [#5035](https://github.com/ProteoWizard/pwiz/issues/5035)
- **Module**: `skyline`
- **PR**: (pending)
- **Checkout**: `I:\git_i\sky_reportsettingslist`

## Objective

`skyline_get_settings_list_selected_items("Reports")` and
`skyline_select_settings_list_items("Reports", ...)` throw "Selection is not
supported for settings list: Reports" because `PersistedViews` does not implement
`ISettingsListDocumentSelection`. An LLM therefore cannot save a report with the
document (Settings > Document Settings > Reports, i.e. `DataSettings.ViewSpecList`)
or ask which reports a document carries.

## Tasks

- [ ] Give Reports document selection: get = names in `DataSettings.ViewSpecList`;
      set = resolve names against `PersistedViews` main group, not-found error for
      unknown names, `ChangeDataSettings(ChangeViewSpecList(...))` (mirror
      DocumentSettingsDlg)
- [ ] Either implement `ISettingsListDocumentSelection` on `PersistedViews` or
      adapt in `JsonToolServer.ResolveDocumentSelector`
- [ ] Extend JsonToolServerSettingsTest: add report, select into document, get
      selected, save/reopen, select empty removes from doc but keeps in user list
- [ ] Follow-up: description sentence on `skyline_select_settings_list_items` /
      `skyline_add_report` that selecting under "Reports" saves it with the .sky

## Regression Test

- **Test name**: TestJsonToolServerSettings (TestReportDocumentSelection, TestListDocumentSelection)
- **Test project**: TestFunctional
- **Fails on master**: Lists part verified red with the ListDefList fix stashed (Assert.AreSame failed); Reports part not run on master (the first selection call throws the issue's "Selection is not supported")
- **Passes on fix**: yes, 2026-11-14

## Progress Log

### 2026-11-14 - Session Start

Starting work on this issue. Filed by Brendan (team developer), so no credit line.

* PersistedViews implements ISettingsListDocumentSelection (main group only, like Document
  Settings); an external-tools report is "not found" by design (Nick)
* Not-found error points at skyline_add_report for Reports; tool descriptions say selecting
  under Reports saves with the .sky
* Survey of the other lists: Retention Time Regressions and Ion Mobility Libraries have no
  route; CE/DP/CoV/OptDB/enrichment/isolation scheme only via run_command CLI args. Not filed.
* Fixed Lists data loss: ListDefList.SetSelectedItems replaced document lists with row-less
  saved definitions. Now a list already in the document is kept as is; a newly added one
  starts empty (so remove + re-add clears rows, as Nick specified)
* Listing reports stays a flat main+external list (Nick: behavior fine as is)

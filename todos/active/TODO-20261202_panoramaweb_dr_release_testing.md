# TODO-20261202_panoramaweb_dr_release_testing.md

## Branch Information
- **Repository**: `uw-maccosslab/pweb-tests` (local checkout `~/dev/ai-dev/pweb-tests`)
- **Branch**: `bconn-proteinms/20261202_browser_tests` (pweb-tests)
- **PR**: [uw-maccosslab/pweb-tests#14](https://github.com/uw-maccosslab/pweb-tests/pull/14)
- **Base**: `main`
- **Created**: 2026-12-02
- **Status**: Active (started 2026-12-02)
- **Objective**: Automate the manual checklist that is run on the PanoramaWeb test server
  (`panoramaweb-dr.gs.washington.edu`) each time a new major LabKey release is installed there,
  before the same release goes to panoramaweb.org

## Background

Before a new major LabKey Server release is installed on panoramaweb.org, it is first installed
on the test server `panoramaweb-dr.gs.washington.edu`, and someone works through a list of
testing steps by hand. The steps:

- need the test user to be **logged in**, and
- need a **browser** (the checks are page and UI behavior, not just API responses).

This is slow, repetitive, and easy to do inconsistently between releases. The goal is a
repeatable run that gives a clear pass/fail report per step, so a release can be signed off
quickly and the same checks run the same way every time.

## Scope

**In scope**
- Every step on the current manual checklist that can be checked automatically
- Logging in as the test user without putting the credential in a repo or in a log
- A per-step pass/fail report (with a screenshot for each failure)
- Running against `panoramaweb-dr.gs.washington.edu` on demand, after an upgrade

**Out of scope (for now)**
- Running against production panoramaweb.org
- Steps that change shared data in ways that cannot be undone or cleaned up afterward
- Replacing LabKey's own Selenium test suites (`testAutomation`), which test a dev server

## Phase 1: Initial Test Subset

Start with these seven checks. Base URL: `https://panoramaweb-dr.gs.washington.edu`. All run
as the logged-in test user.

### Test 1: LINCS works (CORS)
- Open `/project/LINCS/GCP/begin.view?`
- Click the **Morpheus** link for **plate 96**
- Pass: Morpheus opens and loads the plate data. The data is fetched across origins, so also
  check the browser console for CORS errors - a blank Morpheus with a CORS error is a failure
- [x] Implemented: `browser/test_lincs_morpheus.py` - PASSES on DR (2026-12-02)

### Test 2: CPTAC response curve query renders
- Open `/CPTAC%20Assay%20Portal/Broad_Carr/CellLysate_TSQQuantiva_IMACMRM/ResponseCurve/query-executeQuery.view?schemaName=targetedms&query.queryName=ResponseCurveQueryV2`
  (changed 2026-12-04 from the Cell_Signaling_Technology/Test_040424 `ResponseCurveQuery-crossjoin` URL)
- Pass: page 200 and every request it makes 200 (no JS errors)
- [x] Implemented: `browser/test_cptac.py` - PASSES on DR (2026-12-04)

### Test 3: R packages installed and R views work
- Open `/00Developer/bdconnoll/panorama-01/targetedms-showList.view?TargetedMSRuns.reportId=db%3A347`
  (R report `db:347`; changed 2026-12-04 from the CPTAC Test_040424 report `db:291`)
- Pass: the R report output (plot image) renders. Fail on R errors in the report output, such
  as a missing package (`there is no package called ...`) or an R execution error
- [x] Implemented: `browser/test_r_report.py` - PASSES on DR (2026-12-04). Checks the plot images
  (`img[src*="reports-streamFile.view"]`) loaded and the page has no `there is no package called`

### Test 4: Sample Manager works
- Open `/MacCoss/LK%20Sample%20and%20Freezer%20Manager/freezermanager-app.view#/items/listing` (Freezer
  Manager "Stored Items"); it only needs to render correctly
- Pass: page clean (monitor), `h1.detail__header--name` "Stored Items", grid `table.read-only-table` with a
  "Sample ID" column and at least one row, `.pagination-info` `data-total` > 0 (3,452 on 2026-12-07; counts not
  pinned)
- `bconn+nonadmin` first got LabKey 403 ("User does not have permission") on the folder; the developer granted
  access on 2026-12-07
- The app cancels and immediately re-sends its `ItemSamples` grid queries (`query-getQuery.api`, page and
  count) while rendering: the first pair ends `net::ERR_ABORTED` about 10 ms after it is sent, the identical
  second pair returns 200. Pass rule extended in `conftest.py`: an `ERR_ABORTED` request is ignored only if an
  identical request (method, URL, body) returned 200 by the end of the test. Checked: a forced abort with no
  retry (route abort on every getQuery) still fails
- [x] Implemented (2026-12-07): `browser/test_freezer_manager.py` - PASSES on DR; full suite (9 tests) passes

### Test 5: Electronic Notebook pages work
- Open `/MacCoss/samplemanager-app.view#/notebooks/108` (notebook "TEI-REX Astral Mouse Disc Test Analysis",
  two entries); find the entry "DIA-NN Search of Quant Data" and download its attachment
- Pass: entry found, the download is named `2025-Astral-CIRT-Disc-Subset.fasta` (~4.3 MB) and its first line
  contains `gi|136429|sp|P00761|TRYP_PIG`. File saved to `test-results/2025-Astral-CIRT-Disc-Subset.fasta`
- Download path: the entry's attachment card (`.attachment-card[title=...]`) -> "Manage Attachment" menu ->
  Download. The entry text also has an inline link to the file, but it is hard-coded to
  `https://panoramaweb.org/MacCoss/notebook-download.view?...entryId=511`, so clicking it on DR downloads from
  production; the test does not use it
- [x] Implemented (2026-12-07): `browser/test_notebook_attachment.py` - PASSES on DR. Wrong entry title fails
  with "Entry ... not found in notebook 108"; wrong expected header fails showing the actual first line

### Test 6: Electronic Notebook printing works
- Open `/MacCoss/samplemanager-app.view#/notebooks/172` (notebook "TPAD Complete Redux Nov 2026"); page must
  load cleanly and show the title
- Then GET `/MacCoss/notebook-exportNotebook.api?exportType=PDF&notebookId=172&respFormat=JSON&fitToPage=false&format=Letter&orientation=Portrait`
  in the same session. It returns the PDF directly (`application/pdf`, ~390 KB, 13 pages) despite
  `respFormat=JSON`; no CSRF header needed for GET
- Validation: HTTP 200, PDF content type, `%PDF-` header, > 0 pages and notebook title in page 1 text (`pypdf`,
  added to `browser/requirements.txt`). PDF saved to `test-results/notebook-172.pdf`
- [x] Implemented (2026-12-04): `browser/test_notebook_print.py` - PASSES on DR (3 runs). Bad notebook id fails
  with "Notebook <id> did not open"
- Side finding: the DR home page (`/home/project-begin.view`, where login lands) requests
  `/_webdav/home/@files/Slides/Blank_600x400.png`, which returns 404. Not covered by any test

### Test 7: Page performance
- Pages: `/MacCoss/System_Suitability/project-begin.view`, `/MacCoss/System_Suitability/Stellar/project-begin.view`,
  `/project/Panorama%20Public/begin.view`
- Per page: first load in a new browser (empty cache), second load in the same browser
- Time = navigation start until the last same-origin request ends (performance timeline; includes webpart
  API calls such as `targetedms-GetQCMetricOutliers.api` and `query-executeSql.api`; third-party excluded)
- History: `perf/page-load-history.csv` committed in pweb-tests (run_id, server, labkey_version from
  `LABKEY.versionString`, runner, page, empty_cache_s, second_load_s). CI uploads it as an artifact, no
  auto-commit
- Report (terminal, `test-results/page-load-report.md`, GitHub job summary): this run vs previous run on the
  same server vs last panoramaweb.org run; >25% slower flagged. Report only, never fails on slowness
- Load timeout 120 s (first System Suitability request after a server restart can take ~40 s)
- [x] Implemented (2026-12-04): `browser/test_page_performance.py` + `browser/perf_history.py` - PASSES on DR.
  First DR baseline (26.11-SNAPSHOT): System_Suitability 5.9 s / 4.9 s, Stellar 3.3 s / 2.0 s,
  Panorama Public 2.1 s / 0.8 s (empty cache / second load)
- Note: the ~40 s first load is server-side (cold after restart), not browser cache; the server was warm
  during these runs. Run test 7 first after an upgrade to capture it
- GA beacons can be cancelled (`net::ERR_ABORTED`) when the test reloads the page; the developer extended
  the GA exception to allow that (GA `/g/collect` only)
- [x] First production rows (2026-12-08, 26.7-SNAPSHOT, `perf/page-load-history.csv`):
  System_Suitability 40.2 s / 4.2 s, Stellar 3.2 s / 2.0 s, Panorama Public 2.2 s / 0.7 s. Committed `7cfb379`
  with the 2026-12-08 DR rows. The 40 s empty-cache
  System_Suitability load is likely the cold first request, not a typical load; as the comparison baseline it
  makes DR look faster on that page

## Progress (2026-12-02): tests 1-3 in pweb-tests

Plan: Playwright for Python + pytest in `pweb-tests/browser/` (own `requirements.txt`), run with
`pytest browser` separately from `bin/run_tests.sh`. Base URL defaults to DR (`browser/pytest.ini`),
override with `--base-url`. Chromium only. New workflow `.github/workflows/run-pweb-browser-tests.yml`.
Docs updated: README.md, docs/running-tests.md, .claude/CLAUDE.md.

Decisions:
- **Login**: LabKey login form once per session (`#email`, `#password`, `.signin-btn`) in an untraced
  context, then `storage_state` reused. Credentials come from `HURL_userName`/`HURL_userPassword`.
  Checked: the password is not in failure traces (the username and session cookies are).
- **Pass rule**: every response in every tab is exactly 200; 3xx allowed when the chain ends in 200; plus no
  failed requests, uncaught JS errors or CORS console errors. **One allowlisted exception**: Google
  Analytics `/g/collect` beacons return 204 (PanoramaWeb `G-HEQZ5J5QEL`, Broad `G-N00LV1E7YB`).
- **User agent**: PanoramaWeb's Apache bot blocking returns 403 to `HeadlessChrome`; tests send the normal
  Chrome UA plus a `pweb-tests` tag (shows up in access logs).
- **Browser mode**: the Broad site (Akamai-style bot filter) returns 403 "Access Denied" to Playwright's
  headless shell even with a changed UA; Chromium new headless (`--browser-channel chromium`) passes.
- **Test 1 selectors**: grid `table.labkey-data-region` with `th[data-column-name="LINCS Data:Plate"]`;
  row = cell exactly `Plate96`; column found by header `data-column-name` ending `:Level 2`. Morpheus link
  is `http://www.broadinstitute.org/...` (301 -> https). Heat map check: first `canvas` visible, non-zero size.
- **Timeout**: Playwright default 30 s.

Results on DR (local, account from `~/.netrc` = `bconn+nonadmin`, `PWEB_INSECURE=true` since the DR cert
chain does not verify locally):
- Test 1 PASS.
- Tests 2-3 first failed (2026-12-02) with LabKey 403: `bconn+nonadmin` cannot read the original
  CPTAC Test_040424 folder. On 2026-12-04 the developer changed both URLs (see Tests 2 and 3 above); with
  the new URLs all three tests PASS on DR with `bconn+nonadmin`. Test 3 moved to its own file,
  `browser/test_r_report.py`, since it is no longer a CPTAC page.
- Negative checks pass: wrong password / missing creds stop the run with a clear message; a 404 from a
  script request and an uncaught JS error each fail the test.

Not done yet:
- [x] Run against production (`--base-url https://panoramaweb.org`) - the developer ran the full suite on
      2026-12-08 with their own production credentials: all tests pass (LabKey 26.7-SNAPSHOT)
- [ ] GitHub Actions run (workflow_dispatch only appears once the workflow is on `main`). CI account
      `bconn+tester` needs read access to Broad_Carr CPTAC, `00Developer/bdconnoll/panorama-01`, /MacCoss
      (notebooks 108 and 172) and `/MacCoss/LK Sample and Freezer Manager`
- [x] Commit and open the PR in pweb-tests (#14)

## Progress (2026-12-04): tests 6 and 7 in pweb-tests

- Test 7 (`browser/test_page_performance.py` + `browser/perf_history.py`) committed `84f7aab`; DR baseline
  in `perf/page-load-history.csv`. Test 6 (`browser/test_notebook_print.py`, adds `pypdf`) committed
  `01d1542`. Both pushed to PR #14; PR description updated for both.
- Full suite (7 tests: 1, 2, 3, 6 and test 7's 3 pages) passes on DR locally.
- Next: tests 4 and 5 need details from the developer (see Open Questions); production run and the
  GitHub Actions run are still open (see "Not done yet" above).

## Progress (2026-12-07): tests 4 and 5 in pweb-tests - Phase 1 complete

- Test 4 (`browser/test_freezer_manager.py`) and test 5 (`browser/test_notebook_attachment.py`), the
  re-sent-abort pass rule in `browser/conftest.py`, and README / running-tests / CLAUDE.md committed `de33f86`
  and pushed to PR #14; PR description updated (tests, pass rule, test plan, CI account access list)
- Full suite (9 tests: tests 1-6 and test 7's 3 pages) passes on DR locally; flake8 clean. Check-run rows in
  `perf/page-load-history.csv` reverted, not committed
- 2026-12-08: production run by the developer passes (see "Not done yet"). Fixed the credentials instructions
  (`source <(bin/get-creds-for-hurl.sh)` never set the variables) in running-tests.md, conftest.py and
  bin/run_tests.sh (commit `b3fa8e1`)
- 2026-12-08: added `pytest-base-url==2.1.0` to `browser/requirements.txt` (commit `680ac41`). Without it
  pytest-playwright 0.10.0 registers a fallback `base_url` fixture as an instance method, which pytest 9.2
  reports as `PytestRemovedIn10Warning` in the warnings summary
- All seven Phase 1 checks are implemented. Remaining: production run (account to be decided), GitHub Actions
  run after merge (CI account access, see "Not done yet"), then the wider checklist tasks below

**Next session handoff**: For detailed startup protocol, read
`ai/.tmp/handoff-20261202_browser_tests.md` before starting work.

## Tasks

- [ ] Find the rest of the manual checklist and copy it here (or link it) - see Open Questions
- [ ] Sort each step into: automatable with a browser / automatable via API / stays manual
- [ ] Choose the approach (see Approach Options); code goes in the `pweb-tests` repo
- [ ] Credential handling for the test user: stored outside the repo (e.g. netrc / an env file
      under `~/.config/`, as in the `panorama-access` skill), never echoed to logs or reports
- [ ] Login flow and a session check (fail fast with a clear message if login fails)
- [ ] Implement checks for the automatable steps, one test per checklist step, named to match
- [ ] Cleanup of anything the tests create (folders, uploaded documents, wiki pages)
- [ ] Report: per-step pass/fail, timing, screenshot + URL on failure, the LabKey version under
      test (read from the server), and a list of the steps that still need a human
- [ ] Docs: how to run it, added under `ai/docs/websites/panoramaweb.org/`
- [ ] Trial run on the next major release alongside the manual checklist; compare the results

## Approach Options

1. **Playwright (Python or TypeScript)** - standalone tests against the live test server.
   Simple to set up, good auto-waiting, built-in screenshots/traces; login state can be saved
   once and reused across tests. Most likely fit for a remote server checklist.
2. **LabKey `testAutomation` (Selenium/Java)** - reuses LabKey's page helpers and the patterns in
   `ai/docs/labkey/labkey-selenium-testing-guide.md`, but that framework assumes a dev server it
   controls (it creates and deletes projects freely), so pointing it at a shared test server
   needs care.
3. **Claude-driven browser run** (Claude in Chrome / built-in browser) following the checklist as
   a slash command - quickest to start and copes with UI changes, but less repeatable and harder
   to treat as a strict pass/fail gate. Could be a first step, or cover the steps that resist
   scripted tests.

Recommendation to evaluate first: Playwright for the scripted checks, with the remaining
judgment-call steps listed in the report for a human (or Claude) to do.

## Open Questions

- Phase 1 details still needed:
  - Test 1: what does a correct Morpheus page look like for plate 96 (expected content to check)?
- Where does the current checklist live (wiki page on skyline.ms / panoramaweb.org, a document,
  an email)? Who owns it?
- Which test user account is used, and who manages its password?
- Do any steps need data already present on the test server (specific folders, Skyline
  documents, Panorama Public submissions)? Is that data reset when the server is refreshed
  from production?
- Should it also run after minor/patch upgrades, or only major releases?

## Success Criteria

- One command runs all automatable checklist steps against `panoramaweb-dr.gs.washington.edu`
  and produces a pass/fail report
- No credentials in the repo, command line history, or report
- The steps left manual are listed explicitly in the report
- Used for at least one real major-release upgrade, with results matching the manual run

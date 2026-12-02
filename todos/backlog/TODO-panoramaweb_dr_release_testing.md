# TODO-panoramaweb_dr_release_testing.md

## Branch Information
- **Repository**: (to be decided - see Open Questions)
- **Branch**: (not started)
- **Base**: (to be decided)
- **Created**: 2026-12-02
- **Status**: Backlog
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
- [ ] Implemented

### Test 2: CPTAC response curve query renders
- Open `/CPTAC%20Assay%20Portal/Cell_Signaling_Technology/Test_040424/ResponseCurve/query-executeQuery.view?schemaName=targetedms&query.queryName=ResponseCurveQuery-crossjoin`
- Pass: the query grid renders with rows, and there is no error message on the page
- [ ] Implemented

### Test 3: R packages installed and R views work
- Open `/CPTAC%20Assay%20Portal/Cell_Signaling_Technology/Test_040424/ResponseCurve/query-executeQuery.view?schemaName=targetedms&query.queryName=ResponseCurveQuery-crossjoin&query.PeptideModifiedSequence~eq=LAS%5B%2B79.966331%5DPELER&query.reportId=db%3A291`
  (R report `db:291`, filtered to peptide `LAS[+79.966331]PELER`)
- Pass: the R report output (plot image) renders. Fail on R errors in the report output, such
  as a missing package (`there is no package called ...`) or an R execution error
- [ ] Implemented

### Test 4: Sample Manager works
- Steps and URL to be defined (see Open Questions)
- [ ] Implemented

### Test 5: Electronic Notebook pages work
- Steps and URL to be defined (see Open Questions)
- [ ] Implemented

### Test 6: Electronic Notebook printing works
- Steps and URL to be defined (see Open Questions). Automating "print" likely means checking
  the print view / PDF export renders, not driving a printer dialog
- [ ] Implemented

### Test 7: Page performance
- Measure time to render for 3 pages (which pages: see Open Questions)
- Store each run's timings with the LabKey version under test, and compare against earlier
  versions. Take several samples per page (first load is cold) and report median
- Pass/fail threshold to be decided (e.g. flag a page more than X% slower than the last release)
- [ ] Implemented

## Tasks

- [ ] Find the rest of the manual checklist and copy it here (or link it) - see Open Questions
- [ ] Sort each step into: automatable with a browser / automatable via API / stays manual
- [ ] Choose the approach (see Approach Options) and the repository it lives in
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
  - Test 4: which Sample Manager folder/pages, and what counts as "works"?
  - Tests 5-6: which Electronic Notebook folder/notebook to use, and how is printing done today
    (browser print, a print view, PDF export)?
  - Test 7: which 3 pages, and where do the previous versions' timings come from (is there a
    record, or does the first automated run set the baseline)?
  - Test 1: what does a correct Morpheus page look like for plate 96 (expected content to check)?
- Where does the current checklist live (wiki page on skyline.ms / panoramaweb.org, a document,
  an email)? Who owns it?
- Which test user account is used, and who manages its password?
- Which repository should hold this (`maccosslab-agents`, `MacCossLabModules`, or a new one)?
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

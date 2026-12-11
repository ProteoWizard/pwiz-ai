---
name: feature-demo
description: Use this skill when asked to demo or walk through Skyline UI - live on the developer's screen with the test paused at each step, as a demo deck, as a feature walkthrough wiki page for the release notes, or as screenshots captured over the Skyline MCP.
---

# Feature Demos and Walkthrough Pages

**Full documentation**: ai/docs/feature-demo-guide.md - read it before the first capture.

## Two kinds of demo - decide which one was asked for

- **Live demo**: the developer sits at the machine and wants to see and click the UI themselves
  ("show me", "walk me through it", "set up a demo", "live", a PR review of UI changes). The test
  runs on their screen and stops at each step; nothing is captured and no deck is made.
- **Presented demo**: the developer is not at the screen (autonomous work, a deck for
  collaborators, a wiki page). The session captures the screens over the Skyline MCP and builds
  the deck or page from them.

When the request does not say which, a developer present in the session wants the live one. Do not
answer a request to see the UI with a deck.

## The live demo in brief

Section 0 of the guide has the detail.

1. List the screens, then write the temporary `PauseTest(@"N. what this screen shows")` calls as a
   patch script in the session folder: one after the test has filled each page and before it
   clicks Next, and one with each prompt open. A pause goes outside `RunUI`, so a block that fills
   a page and clicks Next in one `RunUI` is split in two.
2. Build with `-VendorLicenses`, then launch detached:
   `Run-Tests.ps1 -TestName <Test> -PauseForScreenshots`. Not `-AiConnector`: `-PauseForScreenshots`
   (`pause=-1`) is what keeps an alert from timing out after 10 seconds, so a pause can hold a
   prompt open and the developer can open dialogs the test does not.
3. Tell the developer it is up, what each numbered pause shows, and that Continue on the
   "Pause Test" form moves on. Then wait: do not poll, capture or click. They drive.
4. When they are done, stop the TestRunner if it is still up, revert the pauses and rebuild
   `TestFunctional`. A fix they ask for mid-demo needs the run stopped first: the build script
   refuses to build while a TestRunner is alive.

A tutorial test needs no added pauses: `-PauseForScreenshots -StartingShot N` stops at every
`PauseForScreenShot` from shot N.

## What the presented demo covers

- A short demo deck (a Slides artifact) showing a feature's screens in the order a user meets them
- A feature walkthrough page on skyline.ms, modeled on
  [EncyclopeDiaSearch](https://skyline.ms/home/software/Skyline/wiki-page.view?name=EncyclopeDiaSearch),
  for the release notes to link to
- The screenshots both are built from, captured over the Skyline MCP from the feature's functional test

## The rules that matter most for a presented demo

1. **Screens come from the functional test, at temporary pauses.** `PauseTest()` in the test
   (`PauseAndContinueForm.Show()` inside a static helper), `Run-Tests.ps1 -AiConnector`, then
   `skyline_get_form_image` at each pause and Continue on `PauseAndContinueForm:Pause Test`.
   Which pause is up is the pause form's Message in `skyline_get_open_forms`; do not wait on the
   run log, which prints the description late. Wait for a pause in short fixed steps with that
   listing between them, never with a loop that waits for the run to end: it blocks the session
   while the test sits paused for it. Build with `-VendorLicenses`, or vendor data will not import.
   After driving Skyline yourself at a pause, stop the TestRunner instead of continuing. The
   pauses live in a CRLF-aware patch script in the session folder, are reverted with
   `git checkout --` before any commit, and `TestFunctional` is rebuilt afterwards
   (ai/TESTING.md, "Demos Are Temporary").
2. **Never pause with an alert open**: a test-mode alert times out after 10 seconds and fails the
   test. Resize a scrolling dialog before capturing it.
3. **A capture is a screen copy only when nothing covers the form**; otherwise an off-screen
   render with a square frame. Both get the border repaint since pwiz PR #4934.
4. **The result screen needs data with real peaks.** A test subset made for speed looks terrible;
   pick the peptide by dot products and area through a report, not by eye.
5. **The deck's history slides come from the developer**: dates, PR numbers, and whether the
   feature is merged or released. Merged to master is not shipped.
6. **The page**: CamelCase name, Markdown, one screenshot per numbered step, attachments hidden
   (`show_attachments=False`), drafted in `/home/software/Skyline-dev-private` and moved to
   `/home/software/Skyline` at release. `create_wiki_page`, `attach_wiki_files` and
   `update_wiki_page` in the LabKey MCP; `ai/mcp/LabKeyMcp/scripts/wiki_publish.py` runs the same
   code when the MCP server predates them.

## Related skills

- **skyline-wiki** - the wiki tools, their gotchas and the update workflow (ai/docs/mcp/wiki.md)
- **skyline-screenshots** - tutorial screenshots and ImageComparer, a different workflow with the same border repaint
- **tutorial-documentation** - full tutorials, where a walkthrough page is not enough

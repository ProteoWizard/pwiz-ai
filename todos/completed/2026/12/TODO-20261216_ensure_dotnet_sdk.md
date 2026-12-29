# pwiz: install a missing .NET SDK from the build scripts

## Branch Information
- **Branch**: `Skyline/work/20261216_ensure_dotnet_sdk` (checkout `C:\Dev\BuildTrouble`)
- **Base**: `master`
- **Created**: 2026-12-16
- **Status**: Closed unmerged (2026-12-29)
- **PR**: [#5160](https://github.com/ProteoWizard/pwiz/pull/5160) (closed; remote branch kept)
- **Module**: `pwiz`

## Goal

A VS 2026 update removes a separately installed .NET 10 SDK and leaves only the .NET 11 SDK it
bundles, which `global.json` (10.0.100, rollForward latestFeature) rejects. Brendan reported it on
2026-12-16 (BRENDANX-UW6 nightly failed to build); Brian's machine hit it the same day. Every build
entry point then failed with "dotnet not on PATH", which is wrong: dotnet is on PATH, no SDK
matches global.json.

VS 2026 18.13.2 (Community) offers no ".NET 10 SDK" installer component - only ".NET SDK"
(`Microsoft.NetCore.Component.SDK`, the 11.0.101 SDK) and ".NET 10.0 Runtime" - so the SDK cannot
be kept VS-managed and the problem will recur after updates. VS's own Setup assistant does name
the missing SDK and offer a download link when the solution is opened.

## Design

`scripts/Ensure-DotnetSdk.ps1`, called by all five scripts that used to run `dotnet --version`:

- Check: `dotnet --version` from the global.json directory, so dotnet applies its own resolution
  rules. Fast path prints one line with the resolved SDK.
- Major version and winget id (`Microsoft.DotNet.SDK.<major>`) come from global.json, not
  hard-coded.
- Missing SDK: install with winget only when elevated or when a person can approve UAC (visible
  console window, or `WT_SESSION` for Windows Terminal, whose pseudo-console window is never
  visible). Otherwise - TeamCity, a SkylineTester nightly (CreateNoWindow), or `-NoInstall` -
  fail with a banner naming the winget command and warning not to edit global.json.
- Banners are framed in `=` rules so they stand out in tee'd and TeamCity logs, and colored on a
  console.
- `build.bat` and `pwiz_tools/Skyline/build.bat` may install; `tcbuild.bat`,
  `pwiz_tools/Skyline/tcbuild.bat` and `tc-perftests.bat` pass `-NoInstall`.

Rejected: a per-user, no-admin SDK under %LOCALAPPDATA% via dotnet-install.ps1. It would fix only
the build's own dotnet calls; SkylineTester's later test processes would not inherit the PATH /
DOTNET_ROOT change, and VS would still lack the SDK. Unattended winget was rejected because the
nightly task runs non-elevated (`SkylineNightly.cs` sets InteractiveToken, no RunLevel), so a UAC
prompt would block it until the 23.5 h task limit.

Known edge: SkylineTester started by hand from a Windows Terminal tab inherits `WT_SESSION` and
counts as attended, so its Build tab may show a UAC prompt. Someone is present in that case.

## Tasks

- [x] Helper script and the five call sites
- [x] Unattended path: helper alone, `TEAMCITY_VERSION` set, and real `build.bat` all refuse and
      exit 1 with the banner
- [x] Attended path: Brian's `bs` (piped through tee) detected the console, installed SDK 10.0.405
      via winget with one UAC prompt
- [x] Nightly path: SkylineTester's CommandShell launch flags (UseShellExecute=false,
      CreateNoWindow, redirected output), WT_SESSION removed, unsatisfiable global.json -> refused,
      exit 1 (ai/.tmp/sessions/20261216-ensuresdk/Test-NightlyLaunch.ps1)
- [x] /code-review medium: 7 of 8 findings fixed (751eb041a0); WT_SESSION inheritance dropped
      (UAC shows on the launching user's desktop; the nightly task has no WT_SESSION)
- [x] Full clean build on the final code: both SDK checks one line, 23 pwiz test projects green,
      Skyline build + staging green
- [x] PR #5160
- [x] SkylineNightly: no retry when the build stopped at the SDK check (6cce667ad8). Raised by
      Brendan: RetryTester reran SkylineTester (fresh clone + build) every ~10 min with no attempt
      cap whenever an attempt ran no tests, so a missing SDK looped all night. Now matched by
      `BuildRetry.FindUnretryableFailure` on the "SDK MISSING" / "STILL MISSING" / "dotnet IS NOT ON
      PATH" banners only; compile errors, global.json banners and network failures still retry
      (a later commit can fix them). Test in RunInterruptionTest from the banner captured under a
      SkylineTester-style launch (plain text, no ANSI)
- [x] SkylineNightly: post a failed build to skyline.ms (041ce1d897). A run with no tests whose log
      has "# Building Skyline..." but no "# Build done." gets a `BuildFailed` failure (pass 0,
      test 0, like LeakCheckingIncomplete) carrying the SDK banner, or else the last 30 lines of
      build output; Post accepts XML with a `<failure ` as well as `<test id`. GetRevision now gives
      yy + day-of-year of the HEAD commit date (as PwizVersion.targets), since build.bat prints the
      version banner only after the SDK check and the server needs `Integer.parseInt(revision)`;
      git_hash falls back to `rev-parse --short HEAD`. BuildRetry renamed BuildFailure. Checked
      end to end by running the real `Nightly.Parse` (SkylineNightly.dll loaded in pwsh) on a
      fabricated SDK-missing log: XML had revision 26350, the hash, and the banner; not posted
- [x] /code-review high: 3 findings, all verified and fixed (51a56cc34e). (1) The run-type key
      phrases come from TestRunner, so a failed perf/leak build posted to the standard folder; now
      falls back to the requested RunSpec when testCount == 0 (checked: master/perf parse).
      (2) `SkylineNightly indefinitely` looped on an empty result; a missing SDK now returns the
      stop line from Run() so the loop ends. (3) ESC written by XmlTextWriter as &#x1B; made Post's
      XDocument.Parse throw (reproduced); Describe strips terminal codes, AddBuildFailure applies
      ReplaceInvalidXmlChars
- [ ] Docs: troubleshooting row in ai/docs/new-machine-bootstrap.md (publish to the
      NewMachineBootstrap wiki page); note in new-machine-setup.md that VS 2026 18.13.2 has no
      .NET 10 SDK component

## Progress Log

### 2026-12-16
- Diagnosed the VS update removing the SDK; confirmed no VS-managed .NET 10 SDK component in the
  18.13.2 catalog before and after the update.
- Wrote the helper, wired the five scripts, tested all three paths above.
- Nightly retry: a failed build posted nothing ("No tests found in log"), so the machine only
  showed as missing on skyline.ms. Now posted (see above). Server side read from
  TestResultsController.NIGHTLY_POSTER.ParseAndStoreXML (MacCossLabModules develop): a run with
  0 passes is accepted when revision is an int and `<leaks>`/`<failures>` exist. Not verified: how
  the results pages and the daily report show a 0-test run. Side effect: a leak run with 0 tests
  now posts its LeakCheckingIncomplete failure. Retries for other failures still have no attempt
  cap.

### 2026-12-29
- PR #5160 closed without merging. All CI checks were green; a Copilot review raised two medium
  edge cases in SkylineNightly (a run over 60 minutes skips the stop signal; re-posting a failed
  perf/leak build via parse/post goes to the standard folder). Brian decided the whole change was
  not worth carrying: a VS update removing the .NET 10 SDK is uncommon, and reinstalling the SDK
  by hand when it happens is easy (`winget install Microsoft.DotNet.SDK.10`). The remote branch
  `Skyline/work/20261216_ensure_dotnet_sdk` is kept, so the PR can be reopened if the problem turns
  out to be frequent. The unchecked docs task was dropped with it.

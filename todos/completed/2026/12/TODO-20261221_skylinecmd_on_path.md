# TODO-20261221_skylinecmd_on_path.md

## Branch Information
- **Branch**: `Skyline/work/20261221_skylinecmd_on_path` (in `C:\proj\pwiz`)
- **Base**: `master`
- **Created**: 2026-12-21
- **Status**: Completed
- **Module**: `skyline`
- **PR**: [#5182](https://github.com/ProteoWizard/pwiz/pull/5182) (merged 2026-12-22)

## Objective

Let a user who installs Skyline or Skyline-daily run its command line from any command prompt, the way the
Osprey installer already allows (`osprey --version` in a new prompt), without the two products colliding and
without putting the rest of the install folder on the PATH.

## Background

- Found while testing the first TeamCity test release (2026-12-21): after installing, `SkylineCmd --version`
  does not work in a new prompt. The Skyline installer has no PATH task; Osprey's has
- Both products ship `SkylineCmd.exe`. Adding both install folders to the PATH would let whichever came
  first win, silently. Skyline and Skyline-daily have always been promised to run side by side
- The install folder also holds `msconvert.exe`, `BlibBuild.exe`, `BlibFilter.exe` and about 350 other
  entries, which should not shadow a ProteoWizard install

## Design (agreed with Brendan, 2026-12-21)

- The install folder is unchanged: `SkylineCmd.exe` in both products, as Nick built it
- Each product gets a `cmd` subfolder holding ONE launcher with a name of its own:
  `cmd\SkylineCmd.exe` (Skyline), `cmd\SkylineDailyCmd.exe` (Skyline-daily; follows the existing
  SkylineRunner / SkylineDailyRunner naming). A test build gets its own too (`SkylineDailyTestCmd`)
- The launcher is the standard .NET launcher (apphost) written to start `..\SkylineCmd.dll`: the same
  program, no new code. Brendan's idea: "SkylineCmd is itself already a shim ... could simply be the same EXE
  taught how to find the DLLs in the folder above it"
- An optional installer task, OFF by default, adds `{app}\cmd` to the PATH (user PATH for a per-user install,
  system PATH for an all-users one); uninstall removes it
- "So, they happily co-exist like the UI exes which also have different names. And the old names continue to
  exist in their old locations." (Brendan)

## Evidence gathered before coding (2026-12-21, on the local 26.1.2.354 build output)

- A launcher copy in `cmd\` with the stored name changed to `..\SkylineCmd.dll` ran `--version` and `--help`
  from another directory in both layouts; in the private-runtime layout the host trace showed it used the
  bundled runtime. The runtime folder is resolved relative to the DLL's folder, not the launcher's
- Settings: `PortableSettingsProvider` resolves `user.config` from the folder of `SkylineCore.dll`, not from
  the executable. Tested: `SkylineCmd.exe` and `cmd\SkylineDailyCmd.exe` each ran
  `--new=... --tool-add=... --save-settings`; one `user.config` (beside the executables) held both tools, and
  `--tool-list-export` from either listed both. Result kept at
  `ai/.tmp/sessions/20261210-stubdisk/clitest/user.config.result`. Only the user-owns-the-folder case was run
- `--save-settings` needs a document (`--in` or `--new`); without one SkylineCmd stops with "Use --in to
  specify a Skyline document to open" (not addressed here)

## Tasks

- [x] `scripts/installer/common`: write a launcher for an application DLL in another folder (extend
      `RewriteAppHost.proj` / `PrivateDotNetRuntime.ps1`)
- [x] `build.ps1`: add the launcher to both stages, check that it runs, sign it (a signed build then uses
      12 signatures, not 10)
- [x] `Setup.iss`: PATH task, off by default; remove on uninstall
- [x] Share the PATH code with the Osprey installer rather than copy it
- [x] `Test-Installer.ps1`: launcher present, runs, PATH entry added and removed
- [x] README and TeamCity parameter text (signature count)
- [ ] Build both installers locally, run the installer test, `/code-review medium`, open the PR

## Not in this PR

- A Start Menu "Skyline Command Prompt" (Osprey has one); decide separately
- SkylineRunner still finds Skyline through the ClickOnce `.appref-ms` shortcut
  (`Executables/SkylineRunner/Program.cs`), which an Inno install does not create. Not tested
- An update notice / `--update` for the command line: `TODO-20261220_release_manifest_and_cli_updates.md`

## Progress Log

### 2026-12-21 - Started

Design agreed and evidence above gathered; branch created from master `15e180d0e1`.

### 2026-12-21 - Implemented, local commit ee0729a0d0 (not pushed)

- `scripts/installer/common/RewriteAppHost.proj` takes an optional `AppBinaryName` (a .dll in another
  folder) and an optional runtime folder; `PrivateDotNetRuntime.ps1` gained `Add-DotNetLauncher` (and the
  helpers `Expand-AppHostTemplate`, `Write-DotNetAppHost` that `Add-PrivateDotNetRuntime` now uses too)
- `build.ps1` names the launcher from the product name (`Skyline-daily-test` -> `SkylineDailyTestCmd`), adds
  it to both stages after the private runtime, runs both (`--version`; the private one must use the bundled
  runtime), signs it, and passes `/DCmdLauncherName` to ISCC
- `Setup.iss`: task `addtopath` (unchecked), `ChangesEnvironment=yes`, adds `{app}\cmd` at ssPostInstall,
  removes it at uninstall. An install WITHOUT the task leaves the PATH alone, so a self-update does not undo
  an entry made by hand
- PATH code moved from Osprey's `Setup.iss` to `scripts/installer/common/EnvPath.iss`, included by both
- Two Inno traps hit: a `;` comment is invalid once an include has begun `[Code]`, and `{app}` inside a
  `{ }` Pascal comment ends the comment
- Tested on DEV6: `build.ps1 -TestName test` (26.1.2.355) and `Test-Installer.ps1` on both installers pass
  (launcher alone in `cmd`, runs from another folder, on the private runtime for the default installer,
  PATH entry added and removed). Logs: `ai/.tmp/sessions/20261210-stubdisk/clitest/installer-build.log`,
  `installer-test.log`, `installer-test-nonet.log`. Osprey's `Setup.iss` compiles against a stand-in stage
  with the shared include; a real Osprey install was NOT run
- Not tested: an all-users install, a signed build (12 signatures), the wizard page with the task shown

### 2026-12-21 - PR opened

`/code-review medium` on ee0729a0d0: no important findings. Pushed and opened #5182 against master (Brendan approved).

### 2026-12-22 - All checks green

The "Skyline code inspection" check failed on every PR with 88 NU1902 warnings: NuGet now flags log4net 3.4.0 (GHSA-834f-w75c-wxm6). Fixed on master by #5185 (log4net 3.6.0 in all 16 projects, merged as 0a7c01642a). With master merged in, #5182 pass every check. Waiting for Brendan to test and merge.

### 2026-12-22 - Signed build of the PR tested by Brendan

Brendan ran "Skyline - Build installers" on `pull/5182` with Sign ticked and test name `signed`, and installed
it in a Windows Sandbox: all-users install went to `C:\Program Files`, Digital Signatures present on the right
files, the installer was treated as more trusted than the unsigned one, `SkylineDailySignedCmd --version`
worked from a new command prompt, and the launcher was in `Skyline-daily-signed\cmd`. First signed Skyline
build on TeamCity, and the first test of the all-users install and the wizard's PATH option.

Nick raised that not everyone should be able to produce an artifact signed by University of Washington.
Today anyone who can run "Build installers" can tick Sign. Open: restrict who can run signed builds.

### 2026-12-22 - Merged

PR #5182 merged as commit 9d0988b962. Shipped: the product-named launcher in `<install>\cmd`, the optional
installer PATH task, the launcher signed with the other executables (12 signatures), and the PATH code shared
with the Osprey installer. Brendan also ran a built and signed Osprey installer with the shared code: good.
Not done, left as open questions: SkylineRunner against an Inno install, a Start Menu "Skyline Command Prompt",
whether SkylineCmd's own text should show the launcher's name, and Nick's point about restricting who can
produce a signed build (pool for the signing agent, restricted subproject, protected branches).

# ProteoWizard installer: carry the .NET runtime, as the Skyline installer does

## Branch Information
- **Branch**: `Skyline/work/20261205_pwiz_private_runtime_installer` (was `C:\proj\pwiz` on UW25;
  taken over by Matt 2026-12-17 in worktree `C:\dev\pwiz-privruntime`)
- **Base**: `master`
- **Created**: 2026-12-05
- **Status**: In Progress - taken over 2026-12-17; Wine container check waits on container#38
- **GitHub Issue**: (none)
- **Module**: `pwiz`
- **PR**: [#5108](https://github.com/ProteoWizard/pwiz/pull/5108)
- **Related**: [#5107](https://github.com/ProteoWizard/pwiz/pull/5107) (the Skyline installers this
  follows), `TODO-20261201_net10_first_daily_release.md` (why), `TODO-20261119_release_signing.md`
  (the monthly signed release this changes the signature count of)

## Objective

Make the ProteoWizard installers consistent with the Skyline installers of #5107: installing
ProteoWizard must not need the .NET 10 runtime on the machine, administrator rights, or a
wait on Microsoft's runtime installer.

Requested by Brendan, 2026-12-05: on a support call, asking someone to install ProteoWizard
must not end with "IT has to install .NET 10 first", or with explaining that the installer
has not hung, it is only installing .NET.

## Background

Windows includes .NET Framework and no modern .NET, so almost no user has .NET 10.
`ProteoWizard-Setup` embedded Microsoft's runtime installer and ran it when the runtime was
missing. That installer is per-machine: UAC even for a "for me" install, no install at all
for a user without administrator rights, and minutes during which Setup shows a full
progress bar and does not respond (seen with the first Skyline Inno installer in Windows
Sandbox, 2026-12-02). Skyline moved to carrying the runtime as files; Osprey is published
self-contained and never had the problem.

## What changed

- `scripts/installer/common/PrivateDotNetRuntime.ps1` (new): `Add-PrivateDotNetRuntime` puts
  the pinned .NET 10.0.15 runtime (Microsoft's zips, SHA-512 checked) in `<stage>\dotnet` and
  rewrites every framework-dependent executable in the stage to look there, with the SDK's
  `CreateAppHost` task through `common/RewriteAppHost.proj`; `Assert-PrivateDotNetRuntimeUsed` runs one with the host trace on. Ported from
  #5107's Skyline `build.ps1`, as functions so both installers can use one copy.
- `build.ps1`: a second stage, `stage-privateruntime`, for `ProteoWizard-Setup` and the
  WithVendorSdks installer; the NoNetRuntime installer packs the plain stage as before. The
  build fails unless the staged msconvert's host trace reports the app-relative runtime. Each
  stage is signed after it is complete. The download of Microsoft's runtime installer is gone.
  Parameters and installer names are unchanged (`-Variants Bundled|NoNetRuntime`,
  `-WithVendorSdks`), so `build.bat`, bt83 and the monthly publish job call it as before.
- `Setup.iss`: `/DPrivateRuntime` includes no runtime prerequisite; `/DNoNetRuntime` keeps the
  check; neither is a compile error. `[InstallDelete]` removes `{app}\dotnet` first, so an
  upgrade in place leaves no older runtime behind.
- `Installer.Tests`: the installed msconvert must run on `{app}\dotnet` (host trace).
- `NOTES.md`, `clean.bat`: describe it.

`common/DotNetDesktopRuntime.iss` is untouched: master's Skyline `Setup.iss` still uses its
bundled-installer branch until #5107 merges. After that only the NoNetRuntime check has users.

## Numbers (UW25, unsigned, `489aa03`)

| | Before (NOTES.md) | Now |
|---|---|---|
| `ProteoWizard-Setup` | ~66 MB | 62.5 MB |
| `ProteoWizard-NoNetRuntime-Setup` | ~10 MB | 12.8 MB |
| `ProteoWizard-WithVendorSdks-Setup` | ~104 MB | 87.1 MB |
| Installed (`ProteoWizard-Setup`) | payload + a machine-wide runtime | 745 files, 230 MB |
| Silent per-user install | seconds with .NET 10 present; minutes and UAC without | 4.8 s, always |

A signed release goes from 10 signatures to 14: the four executables in each of the two
stages, three uninstallers, three Setup.exe.

## Verification

- [x] `build.ps1 -WithVendorSdks`: three installers; rewritten: msconvert, MSConvertGUI, msdiff,
      seems; the build's host-trace check passed
- [x] `Installer.Tests`, `Install_PerUser_DeploysAndConvertsVendorFile` (with the new assertion)
- [x] Scratch per-user versioned install: msconvert and msdiff report "Using app-relative
      location"; MSConvertGUI and SeeMS start and have `coreclr.dll` loaded from `{app}\dotnet`;
      uninstall removes `dotnet` (only SeeMS's own `seems.log` stays, as before)
- [x] `/code-review medium`: 9 findings, 7 fixed in `a37367b6be` (below)
- [x] Reinstall over an install replaces the runtime folder; the NoNetRuntime installer over it
      removes it; a `dotnet` folder without the marker survives install and uninstall
- [ ] A machine with no .NET 10 and a standard user (Windows Sandbox)
- [ ] Per-machine install (needs elevation)
- [ ] A signed build (the monthly job on TCA1, or locally)
- [ ] The Wine container (ProteoWizard/container), which installs the WithVendorSdks installer:
      it no longer runs a runtime installer under Wine, and its executables now look in
      `{app}\dotnet`
- [ ] TeamCity on the PR

## Follow-ups

- After #5107 merges: point the Skyline `build.ps1` at `common/PrivateDotNetRuntime.ps1` (one
  pinned version for both products) and drop the bundled-installer branch of
  `common/DotNetDesktopRuntime.iss`.
- A .NET 10 security release is now a reason to raise the pin and release.

## Progress Log

### 2026-12-05 - Session start
* Reviewed Matt's ProteoWizard and Osprey packaging at Brendan's request: ProteoWizard builds
  three installers and its default one still ran Microsoft's runtime installer; Osprey builds
  one, self-contained.
* Implemented and verified as above on UW25.

### 2026-12-05 - Code review and PR #5108
`/code-review medium` returned 9 findings. Fixed (commit `a37367b6be`):
* The rewrite loaded the SDK's `Microsoft.NET.HostModel.dll` into PowerShell, which works only
  when pwsh itself runs on .NET 10 (7.6+); `build.bat` runs this on every vendor-enabled CI
  build. Now the SDK's `CreateAppHost` task runs through `dotnet msbuild`
  (`RewriteAppHost.proj`), which also removes the reflection on `HostWriter`'s signature.
  #5107's Skyline `build.ps1` has the original form and the same exposure.
* An executable skipped by the rewrite went unnoticed: the build now requires every program of
  ours in the rewritten list.
* The runtime check looked only at the host trace line, which is written before the runtime
  starts: the build and the test now also require exit code 0 and the usage text.
* The new test assertion failed for the NoNetRuntime installer (`PWIZ_INSTALLER_PATH`): it now
  asserts the opposite for that variant.
* `[InstallDelete]` removed any `{app}\dotnet`: now only one holding `private-runtime.txt`.
  #5107's Skyline `Setup.iss` has the unguarded form.
* Downloads land under a temporary name and are renamed after the hash check; the apphost
  template is taken from the verified pack each time.
* Stale comments (clean.bat, clean.sh, DotNetDesktopRuntime.iss, the Skyline claim).

Left as they are: the runtime now goes through Inno's solid compression in two passes (build
time; about a minute here for three installers), and signatures 10 -> 14 (inherent in two
stages; in the PR description).

### 2026-12-17 - Taken over (Matt)
* Worktree `C:\dev\pwiz-privruntime`, branch at `180031563b` (17 commits behind master).
* #5107 has merged: master's Skyline `build.ps1` already sources `common/PrivateDotNetRuntime.ps1`,
  so that follow-up is done.
* TeamCity: all green except **ProteoWizard and Skyline Docker container (Wine x86_64)** (build
  4307762). The `ProteoWizard/container` Dockerfile gates the net10 install on
  `C:\Program Files\dotnet\dotnet.exe`, which the runtime installer this PR removes used to write,
  and sets `DOTNET_ROOT=C:\Program Files\dotnet` for the framework-dependent Skyline payload. Needs
  a container-side change that works for both master's installer and this one until merge.
* Updated the PR from master (GitHub update-branch): head `9fd4a39`; bt83 4315432 green.
* Container fix: [ProteoWizard/container#38](https://github.com/ProteoWizard/container/pull/38)
  (`C:\dev\container-privruntime`, branch `Skyline/work/20261217_private_runtime_pwiz_installer`,
  `70f9a05`): no machine-wide runtime
  in the image; `DOTNET_ROOT=C:\pwiz\skyline\dotnet`, the runtime SkylineTester.zip already ships
  (10.0.3, NETCore + WindowsDesktop; every app targets 10.0.0), gated in the payload stage. When
  the installer brought `C:\pwiz\dotnet`, `skyline\dotnet` becomes a symlink to it: one runtime
  (173 MB) either way, where the old image carried two (installer's + Skyline's unused copy).
  Verified locally with both installers, since TeamCity mounts container master for every pwiz build:
  - master's installer (`9706df4`): msconvert and SkylineCmd resolve `C:\pwiz\skyline\dotnet` via
    DOTNET_ROOT; `tctest.sh --vendor Thermo --vendor Waters` 22 passed, 0 failed
  - this PR's installer (`9fd4a39`): msconvert uses app-relative `C:\pwiz\dotnet`, SkylineCmd
    reaches the same runtime through the symlink; same sweep 22 passed, 0 failed
  - both images 5.51 GB (last TeamCity image 5.56 GB)
  The container PR has to merge before this PR's Wine container check can pass.
* Open review comment (Matt, 12-07): `DotNetSearchLocations="AppRelative;Global"` so one signed
  apphost serves both installers (10 signatures, not 14); costs the loud failure when `dotnet` is
  missing, leaving `Assert-PrivateDotNetRuntimeUsed` as the only guard. Not yet addressed.

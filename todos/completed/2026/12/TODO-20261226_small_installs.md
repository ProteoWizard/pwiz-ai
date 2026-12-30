# Small installs of Skyline and Osprey, and Skyline installing Osprey from the skyline.ms release

## Branch Information
- **Branch**: `Skyline/work/20261226_small_installs` (in `C:\proj\pwiz`)
- **Base**: `master` (`c937bdef0c`, the merge of #5186)
- **Created**: 2026-12-26
- **Status**: Completed
- **GitHub Issue**: [#5192](https://github.com/ProteoWizard/pwiz/issues/5192) and
  [#5193](https://github.com/ProteoWizard/pwiz/issues/5193), together on one branch (developer's decision)
- **Module**: `skyline` (the label on both issues; much of the packaging work is under `pwiz_tools/Osprey`)
- **PR**: [#5196](https://github.com/ProteoWizard/pwiz/pull/5196) (merged 2026-12-30)

## Objective

Two issues that share one missing piece, an Osprey package without its own .NET runtime.

**#5193**: Skyline downloads Osprey the first time a user opens Osprey Search. It takes a self-contained zip
from the ordinary TeamCity build of master, unpacks it into its Tools folder and never updates it. The design
was an Osprey without its own .NET runtime, taken from the release on skyline.ms and run on the runtime
Skyline already has.

**#5192**: the full installers (about 100 to 120 MB) stay as they are. The *small* download of each product
should be as small as it can be, about 20 to 30 MB, with the large optional parts (Torch, vendor readers,
prediction models) downloaded the first time they are needed. Osprey has no small form at all today.

Predecessor: `todos/completed/2026/12/TODO-20261220_release_manifest_and_cli_updates.md` (release manifest,
release script, `PublishedVersionChecker`, `CommandLineUpdate`).

## Scope (developer, 2026-12-26, after a design discussion)

The final design is narrower than the two issues suggest. Three things, likely one PR:

1. An Osprey package without .NET, as Skyline has (`NoNetRuntime`).
2. A Skyline Linux download: SkylineCmd without the UI.
3. Skyline always downloads #1 from skyline.ms and runs it on the same .NET as Skyline.

Decided against, with the reason:

- **Osprey inside Skyline's install**: not yet. Skyline has many uses other than DIA proteomics, Osprey must
  prove itself first, and people may prefer another DIA tool. Once a user has chosen Osprey, bringing Torch
  and the models along in its download is not a concern.
- **Torch and models on demand**: follows from the above; not needed now.
- **Vendor readers on demand**: all vendors together are about 12 MB compressed of a 180 MB zip.
- **Osprey loading Skyline's ProteoWizard and vendor DLLs**: only safe when both are built from one commit;
  a separately released Osprey has no compatibility guarantee. Share .NET only.

Measured (local `pwiz_tools/Osprey/dist/Osprey-26.1.1.356-win-x64.zip`, 180 MB compressed): Torch 80 MB,
models 26 MB, vendor readers about 12 MB, everything else (.NET runtime, Osprey, ProteoWizard, other
libraries) about 58 MB.

Per the PR granularity rule, keep building until something is visible to test: Skyline installing a
runtime-less Osprey from a test release.

## Tasks

### 1. Osprey without .NET
- [x] `pwiz_tools/Osprey/package.ps1`: a framework-dependent `win-x64` publish, zipped as
      `Osprey-NoNetRuntime-<version>-win-x64.zip` and, with `-Setup`, `Osprey-NoNetRuntime-Setup-<version>.exe`.
      The release script's name pattern and `"runtime": "none"` already cover both names
- [x] `Installer/Setup.iss` `/DNoNetRuntime`: refuse to install without the .NET 10 runtime (Osprey needs
      `Microsoft.NETCore.App`, not the Desktop runtime `DotNetDesktopRuntime.iss` checks for)
- [x] `tcpackage.bat` builds them; `Publish-InstallerRelease.ps1` Withdraw candidates name the new zip
- [x] `OspreyUpdate`: a runtime-less copy sets `PublishedVersionChecker.NoNetRuntime`, so `--update` stays
      small and a zip copy is given the runtime-less zip (`CommandLineUpdate.GetDownloadUri` passes `false` today)
- [x] Osprey install page on skyline.ms offers the small files

### 2. Skyline Linux download
- [x] Establish what SkylineCmd needs to build and run on linux-x64 without the UI (investigation first)
- [x] Package, manifest entry, install page

### 3. Skyline downloads Osprey
- [x] `OspreyInstaller` / `OspreyHelpers`: read `Osprey.json` from skyline.ms with `PublishedVersionChecker`,
      take the runtime-less zip, verify its SHA-256; no TeamCity download
- [x] A way to follow test releases (the `test` subfolder)
- [x] `ToolDotNetRuntimes.PrepareToStart` in `OspreyHelpers.RunOsprey`
- [x] Update policy (to confirm): a release Skyline pins an Osprey version; a daily takes the newest
      release when Osprey Search opens and replaces an older copy; an installed Osprey is not used
- [x] Download size stated from the manifest
- [x] Tests: `OspreySearchTest` and `OspreyPackageTestUtil` follow the new source; a test detects when it has
      nothing to test
- [x] Rewrite the "Pin the Osprey package" step of `ai/docs/release-guide.md`

### Carried from #5186
- [x] `pwiz_tools/Osprey/docs/20-command-line.md` line 361 still says a version-specific installation is
      updated beside the older one; `--update` now refuses and gives the installer address
- [x] Osprey install page on skyline.ms says Osprey does not update itself
- [ ] `ai/docs/release-guide.md` (about line 230): "release at most once from a given day's commits"

## Progress Log

### 2026-12-26 - Session Start

Branch created from master at `c937bdef0c`. Nothing written yet.

### 2026-12-26 - Item 1 written; Linux findings

Item 1 written, not yet committed: `package.ps1 -NoNetRuntime`, `Setup.iss /DNoNetRuntime` (through
`scripts/installer/common/DotNetDesktopRuntime.iss`, which now takes the shared framework name), the TeamCity
"Osprey Build installers" step, `tcpackage.bat`, the release script's Withdraw names, and `OspreyUpdate`
(`HasOwnRuntime`, `GetZipFileName`) with `CommandLineUpdate.GetDownloadUri` asking for the form the copy is.

Linux investigation (read-only sub-session; code and existing outputs, nothing built):

- SkylineCmd is already UI-free, plain `net10.0`, in-process from SkylineCore (#5078), and TeamCity builds
  and tests it on Linux (`build.sh` runs Test and TestData). No C# change is needed for the basic program.
  What is missing is packaging: nothing publishes SkylineCmd for Linux.
- `Executables/Installer/build.ps1` is Windows-only throughout; a Linux stage comes from a separate
  `dotnet publish` of `SkylineCmd.csproj`, best run on Linux (BlibBuild and BlibFilter build for the host;
  vendor native libraries follow the build machine).
- To settle by trial (WSL): whether BlibBuild/BlibFilter start in a self-contained package on a machine
  without .NET; `Common.csproj:17` lists only Windows RIDs.
- Limited on Linux, not blockers: instrument method export, saved passwords and tokens, the update notice
  (`CommandLineUpdateNotice.FindInstalled` needs the Windows uninstall registry), Agilent/Sciex/Shimadzu
  reading. Needs libicu and, for Waters, glibc 2.32.
- Earlier record: `todos/completed/2026/11/TODO-20261124_skylinecore_split.md` lines 233-241, 307-310, 354-355.

DEFECT FOUND, verified in `pwiz_tools/Osprey/dist/Osprey-26.1.1.356-linux-x64.zip` (built on this Windows
machine): the Linux zip carries the Windows vendor libraries (`timsdata.dll`, `baf2sql_c.dll`,
`MassLynxRaw.dll` with MZ headers, `7za.exe`) and none of `libtimsdata.so`, `libbaf2sql_c.so`,
`libMassLynxRaw.so`; no file has Unix permissions. The TeamCity "Osprey Build installers" config builds both
platforms on Windows the same way, so the released Linux zips are probably the same (not inspected). Likely
cause, not confirmed: `package.ps1` does not pass `-p:PwizTargetIsWindows=false`, which
`scripts/installer/build-linux.sh:25-28` documents. Thermo reading is managed and unaffected.


### 2026-12-26 - Items 1 and 3 written; decisions

Decisions (developer): the Linux packages come from the Linux TeamCity agents, whose builds already pass
the tests that can pass there (BiblioSpec, Thermo and Bruker reading; Agilent accepted as not yet). Osprey
copy policy in Skyline: **pin for a release, newest for a daily or developer build**; an Osprey installed
separately is not used.

Branch commits, local, not pushed:

- `d17416f309` Osprey zip and installer without the .NET runtime. Trial at 26.1.2.360
  (`D:\test\osprey-pkg\nonetruntime`): zip 172.1 MB vs 137 MB; installer 119.7 MB vs 95.2 MB. The
  runtime-less `Osprey.exe --version` runs on this machine's .NET 10. 683/683 Osprey tests
  (`ai/.tmp/sessions/20261210-stubdisk/osprey-build-nonetruntime.log`).
- `e6e31c3669` Linux zip taken from the "Osprey Linux .NET" build of the same commit:
  `package.ps1 -LinuxPackageDir` (checks the execute bit, refuses Windows vendor libraries, requires
  `libtimsdata.so`) and a TeamCity artifact + snapshot dependency in `ProteoWizard_OspreyBuildInstallers.xml`.
  The zip of Linux build 4325806 was verified correct. The dependency itself is untried on TeamCity.

Item 3, written, not yet committed:

- `SkylineCore/Model/Lib/OspreyPackage.cs` (new): finds `Osprey-NoNetRuntime-<version>-win-x64.zip` in
  `Osprey.json` on skyline.ms (`PublishedVersionChecker`; `OSPREY_INSTALL_URL` moves it to a test folder),
  checks SHA-256, unpacks in the Tools folder, registers, removes older packages. "Installed" compares the
  commit in the executable's version resource, so a second release of a day is told apart.
- `PublishedManifest.Releases` / `FindRelease(version)` for the pinned release.
- `OspreyInstaller.EnsureInstalled`: a registered Osprey outside the Tools folder is left alone; a daily
  looks for a newer release once a session, offers it, and goes on with what it has when declined or offline.
- `OspreyHelpers.RunOsprey` calls `ToolDotNetRuntimes.PrepareToStart`. `OSPREY_VERSION` is now 26.1.2.360,
  a placeholder until a release with the runtime-less zip exists; tests keep the TeamCity per-commit build.
- `TestOspreySearch` passes (`ai/.tmp/sessions/20261210-stubdisk/skyline-build-item3.log`); its install
  gate now uses a release folder of its own, so it runs without a network.

Not checked yet: a real download from skyline.ms (needs a release with the new zip in the Osprey `test`
folder); the small installer on a machine without .NET; the Skyline and ProteoWizard installers after the
shared `.iss` change; the TeamCity dependency.

### 2026-12-26 - Item 3 committed; item 2 written and tried under WSL

Branch pushed, tip `540a34b47b`: `9c3bcb2706` (item 3; code inspection zero warnings,
`ai/.tmp/sessions/20261210-stubdisk/skyline-inspect-item3b.log`), `c8681f02bb` (Osprey doc: a
version-specific installation is not updated in place), `540a34b47b` (item 2).

Item 2 as built:

- `pwiz_tools/Skyline/Executables/Installer/package-linux.sh` publishes BlibBuild, BlibFilter and SkylineCmd
  self-contained for linux-x64 into one folder, removes the other platforms' `runtimes`, and writes
  `Skyline[-daily]-<version>-linux-x64.zip` with python3 (keeps the execute bits; the agents may lack `zip`).
  The version is the one `SkylineCmd --version` prints.
- Root `tcbuild.sh` (Core Linux x86_64, bt17) runs it after `build.sh` when the vendor licenses are given.
- `Installer/build.ps1 -LinuxPackageDir` checks the zip (version, executable programs, no Windows files,
  `libtimsdata.so`) and copies it under the build's product name; `Publish-InstallerRelease.ps1 -Mode Describe`
  already lists a `-linux-x64.zip`. "Skyline - Build installers" gets it by artifact + snapshot dependency on bt17.
- Found by trial (WSL worktree `~/dev/pwiz-small-installs`): `Common.csproj` listed only Windows runtime
  identifiers (now only on a Windows build machine); BlibBuild/BlibFilter as references of SkylineCmd need an
  installed .NET (hence their own publish); `SkylineCmd --help` threw when piped on Linux (width 0).
- Trial result: 74.6 MB zip (`D:\test\skyline-pkg\linux-package`); SkylineCmd `--version`, `--help`, a new
  document, BlibBuild and BlibFilter all start under `env -i` (no .NET).
  Logs `ai/.tmp/sessions/20261210-stubdisk/skycmd-linux-package4.log`, `skyline-installer-linuxpkg.log`
  (Windows installer build with `-LinuxPackageDir`, output in `D:\test\skyline-pkg\out`).

Open:

- "Build installers" of both products now waits for the Linux build of the commit.
- The Linux package is stamped "(automated build)" even for a release candidate (`--official` is Windows only).
- The install pages on skyline.ms do not yet offer the Linux Skyline zip or the small Osprey files.
- `ai/docs/release-guide.md` "Pin the Osprey package": rewrite saved as
  `ai/.tmp/sessions/20261210-stubdisk/release-guide-osprey-pin.patch`, to apply when the PR merges.
- Still untried: both TeamCity dependencies; a real Osprey download from skyline.ms; the small Osprey
  installer without .NET; `/code-review` before the PR.

### 2026-12-26 - Code review before the PR

`/code-review medium` on the branch returned seven findings; fixes in `e52c4bb084`:

- Fixed: the Osprey settings page (`OspreyProperties.Run`) started Osprey without `PrepareToStart`.
- Fixed: a package an earlier Skyline downloaded (`Osprey-<version>-win-x64`, registered `AutoInstalled`)
  was taken for the user's own Osprey and never replaced; it is now replaced and its folder removed.
- Fixed: `Install` removed the same-version folder before unpacking; it now unpacks aside and moves the
  package into place whole, putting the old one back when the move fails.
- Fixed: the look for a newer Osprey repeated in a session when offline or declined.
- Fixed: a zip the manifest lists no SHA-256 for was unpacked unchecked; it is now refused.
- Moved the `includedFrameworks` check in `package-linux.sh` after the last publish (the finding itself was
  refuted by the trial zip; rerun logged in `ai/.tmp/sessions/20261210-stubdisk/skycmd-linux-package5.log`).
- Dropped: Linux package stamped "(automated build)" for a release candidate (already open above).

`TestOspreySearch` (now with an earlier-download folder), `TestOspreySearchTuning`, `CodeInspection` pass and
the ReSharper inspection has 0 warnings (`ai/.tmp/sessions/20261210-stubdisk/skyline-review-fixes.log`).

Manual test plan for the developer: artifact "Manual test plan for small installs"
(https://claude.ai/artifact/RvZrYLdyvwiQsaVikTUYNR).

### 2026-12-26 - Installer build 4325697 artifacts checked on UW8 (another session)

Done from a different session and machine (UW8, worktree `C:\proj\pwiz-small-installs`); the main session
needs `git pull` on the branch for `e590638cd7`.

Build 4325697 (Osprey - Build installers #17, `pull/5196`, `3144e1f7ad`): success, six artifacts uploaded.
Downloads in `D:\test\osprey-installers\4325697`.

- The three zips match the SHA-256 values in `release-info.json`. `Osprey.exe --version` from both Windows
  zips prints `Osprey v26.1.2.360 (3144e1f7ad)`; `Osprey.exe` is signed (University of Washington), `7za.exe`
  is unsigned in both.
- **The two Setup `.exe` artifacts return 403 from the load balancer (awselb) over guest access**, while the
  zips and `release-info.json` download. Not worked around, so neither Setup was checked here beyond the
  build log (signed; step 4 installed and ran the full Setup only, not the NoNetRuntime one).
- Linux zip under WSL (Ubuntu 26.04, no dotnet installed): extracts with its modes, `./Osprey --version` and
  `--help` exit 0 (901 help lines). No search was run.
- **The Linux build stamps `-dirty`**: `Osprey v26.1.2.360 (3144e1f7ad-dirty)` against the clean Windows
  string. The Linux build log (4325958) does not show whether a tracked file changed or `git status` failed.
- `createdump` in the Linux zip is mode 744 (as the .NET runtime pack ships it).
- `libhdf5_hl.so` needs `libhdf5.so.103` and `ldd` reports it not found, but the bundled `libhdf5.so` has
  that SONAME, so it resolves once loaded. No change. HDF5 stays: mzMLb (read and write) and the mz5 reader
  (kept for backward compatibility, developer's decision). No `hdf5_hl` API is called from C#.

Commit `e590638cd7` (pushed):

- `version.ps1`: added `Get-OspreyTreeChanges` (the modified tracked files, or a `git status failed` line);
  `Get-OspreyInformationalVersion` takes the `-dirty` marker from it. `package.ps1` prints it as warnings.
- `package.ps1`: `chmod 755` on a staged `createdump` when not on Windows.
- Tried on Windows: modified tree, clean tree, a non-repository path, and `package.ps1 -Rid linux-x64`
  (exit 0). The `chmod` line has not run anywhere yet; the Osprey build and tests were not run.

Next:

- Read the warnings in the next Linux build log, then remove the cause of `-dirty`.
- Confirm `createdump` is 755 in the next Linux zip.
- Decide whether the 403 on `.exe` artifacts matters for how installers reach skyline.ms.
- An install test of the NoNetRuntime Setup is still missing from the installers build.

### 2026-12-27 - First test release with the small files

- Core Linux x86_64 failed on `e52c4bb084`: on the agent the SkylineCmd publish wrote over the self-contained
  BlibBuild files (the review finding the WSL trial had seemed to refute). `3144e1f7ad` publishes SkylineCmd
  first; Core Linux passed on it, python3 and the closing stray-file check included.
- The Linux `-dirty` was `pwiz_tools/Osprey/tcbuild.sh` stored as 644: TeamCity makes it executable to run it.
  `92b84ce4ca` stores it as 755; master merged in the same push (`228e8dc0fb`).
- Osprey - Build installers #19 (4326160, `228e8dc0fb`): artifacts unpacked in
  `D:\test\osprey-installers\4326160`. All five hashes match `release-info.json`; both Setups signed and
  timestamped; both Windows zips and the Linux zip (WSL, no .NET) print `Osprey v26.1.2.360 (228e8dc0fb)`;
  the small zip has no runtime and asks for Microsoft.NETCore.App 10.0.0; `createdump` is 755.
- Osprey - Release to the `test` folder: `Osprey.json` lists the five files with the same sizes and hashes,
  the small ones with `"runtime": "none"` (copy in `ai/.tmp/sessions/20261210-stubdisk/osprey-manifest-test.json`).
- The install wiki page (/home/software/Osprey `install`) took the small installer for its Install button
  (first installer listed). Version 10 matches on the runtime marker, adds Small Installer / Small ZIP rows and
  archive links, and replaces the "does not update itself" note. Developer confirmed the page.

Still untried: the small Setup on a machine without .NET; Skyline downloading the small zip from the test
folder (`OSPREY_INSTALL_URL`); Skyline - Build installers with the Linux SkylineCmd zip.

### 2026-12-28 to 2026-12-30 - Skyline test releases, install pages, test folder by default

- Skyline - Build installers #17 (4326161) failed: the Linux zip was stamped 26.1.2.361 against 26.1.2.360 on
  Windows. `build/PwizVersion.targets` asks git for the commit date with a doubled percent sign, which `sh`
  keeps, so git printed the format text and the version fell back to the build date. The WSL trials had
  passed only because they ran on the commit's own UTC day. `655e6b41d9` uses a single percent sign off
  Windows (`ai/.tmp/sessions/20261210-stubdisk/skycmd-linux-package7.log`, `skyline-version-fix.log`).
- Skyline - Build installers #18 (`655e6b41d9`, `D:\test\skyline-installers\build18-655e6b41d9`): five files
  match `release-info.json`, Setups and the programs in both Windows zips signed, the Linux zip runs under
  WSL with its modes. Released to the `test` folder as 26.1.2.362.
- Install wiki pages (each update approved by the developer; sources in the session folder):
  `/home/software/Skyline-dev-private` `install-daily-test` version 5 to 8 and `/home/software/Osprey`
  `install` version 10 to 13. Files are picked by kind, runtime marker and platform (a missing platform is
  win-x64); order is Installer, ZIP, Small Installer, Small ZIP, Linux ZIP; a hover panel shows the file name,
  the size with a download button and the SHA-256 with a copy button, opening after 0.6 s. The Osprey page
  still reads the `test` folder.
- `6a912e14b4`: a test build looks in the `test` folder without a variable. Osprey gets a `-TestRelease`
  packaging switch (assembly metadata `OspreyTestRelease`) and "Osprey - Build installers" a "Release
  candidate" checkbox, off by default; a Skyline whose own `InstallUrl` ends in `/test/` downloads Osprey
  from Osprey's `test` folder. `OSPREY_INSTALL_URL` still overrides both. The two Skyline Windows zips now
  hold `<product>[-NoNetRuntime]-<version>-win-x64`; their file names are unchanged (developer's decision,
  since a .NET 10 Skyline-daily release already used them). Osprey build, 683 tests and inspection clean
  (`osprey-test-folder.log`); Skyline build, `TestOspreySearch`, `CodeInspection` and full inspection clean
  (`skyline-test-folder.log`).
- Osprey - Build installers #20 and Skyline - Build installers #19 (`6a912e14b4`, version 26.1.2.364,
  `D:\test\osprey-installers\build20-6a912e14b4`, `D:\test\skyline-installers\build19-6a912e14b4`): hashes,
  signatures, zip folders and versions correct on Windows and under WSL; Osprey from both Windows zips
  answers `--check-for-updates` from the `test` folder with no variable set (the real folder has no
  `Osprey.json`). Both released to their `test` folders; manifests list the five files of each with matching
  sizes and hashes, and the 27 files of the three newest releases answer with the listed sizes.
- The developer worked through the manual test plan (artifact "Manual test plan for small installs").

Left for after the merge:

- **The real Osprey folder has no release.** A daily Skyline takes the newest Osprey from
  `.../Osprey/installers/@files/Osprey.json`, which does not exist yet, so make a real Osprey release from
  master (Release candidate checked) before the next Skyline-daily release.
- `OSPREY_VERSION` in `OspreyHelpers.cs` is still the placeholder 26.1.2.360; set it to a real Osprey release
  before a Skyline release build. Apply `release-guide-osprey-pin.patch` to `ai/docs/release-guide.md` and
  describe the "Release candidate" checkbox there.
- Osprey install page: drop `test/` from `OSPREY_DOWNLOAD_ROOT` at the first real release. The real Skyline
  and Skyline-daily install pages still need the Linux row, platform matching, order and hover panel.
- Linux copies of Osprey never count as test builds (they need `OSPREY_INSTALL_URL`); the Linux SkylineCmd
  zip folder of a test build lacks `-test`; Linux SkylineCmd says "automated build" where Windows says
  "developer build".
- #5192's further shrinking (Torch, vendor readers and models on demand) was decided against for now.

### 2026-12-30 - Merged

PR #5196 merged as commit 36eaed8526. Shipped: an Osprey zip and installer without the .NET runtime, with
command-line updates that stay small; Skyline downloading that zip from the skyline.ms release (SHA-256
checked, run on Skyline's .NET, pinned for a release and newest for a daily); a linux-x64 SkylineCmd zip
built on the Linux agents; test builds that read the `test` folder by default. Issues #5192 and #5193 closed
with the merge; the further shrinking in #5192 was decided against. The "Pin the Osprey package" rewrite is
applied to `ai/docs/release-guide.md`. Deferred: the items under "Left for after the merge" above, and the
release guide's "release at most once from a given day's commits" line. Osprey Search stays out of installed
builds (`Install.ShowUnreleasedFeatures`), so the next step is a Skyline-daily release from master through
TeamCity, the bridge copy to `Skyline-daily-net10`, and the real Skyline-daily install page.

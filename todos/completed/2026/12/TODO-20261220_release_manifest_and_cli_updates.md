# TODO-20261220_release_manifest_and_cli_updates.md

## Branch Information
- **Branch**: one per PR. Both are LOCAL ONLY (not pushed, no PR) as of 2026-12-20:
  - PR 1: `Skyline/work/20261220_release_manifest`, in the worktree `C:\proj\pwiz-release`, stacked on #5111's
    branch `Skyline/work/20261207_skyline_signed_release` at `7efa634cf2`. After #5111 is squash-merged:
    `git merge origin/master` (never rebase), then open the PR against master. Do not delete #5111's remote
    branch while a PR is based on it
  - PR 2: `Skyline/work/20261220_update_checker_commonutil`, in `C:\proj\pwiz`, from master `18a91e405a`
- **Base**: `master`
- **Created**: 2026-12-20
- **Status**: Completed
- **Module**: `skyline` (PR 1 and the Skyline parts), `osprey` (the Osprey notice and `--update`)
- **PR**: #5184 (manifest, merged), #5183 (merged), #5191 (releases by commit, merged 2026-12-24), [#5186](https://github.com/ProteoWizard/pwiz/pull/5186) (notice and `--update`, both programs, merged 2026-12-26)

## Objective

One JSON manifest per product, written by the TeamCity release, that serves both the installation web page and
automatic updates, so no install page is edited per release; then update notices and an update command for the
command-line programs (SkylineCmd, Osprey), which have none today.

Follows the release work in `TODO-20261119_release_signing.md` (#5102 merged, #5111 open).

## Background (what exists, 2026-12-20)

- Skyline's update check (`pwiz_tools/Skyline/UtilUI/UpdateChecker.cs`) downloads `<ProductName>.json` from the
  `InstallUrl` folder and reads only its `version` property (`JObject.Parse`, other properties ignored)
- The download page the installer build generates (`Executables/Installer/DownloadPage.html`) fetches the same
  `<ProductName>.json` from beside itself, uncached. Page and update check already share one file
- The Skyline UI (`UpgradeManager.cs`) stores one setting, `Settings.Default.UpdateCheckAtStartup`. It keeps no
  "latest version seen": it checks on a `BackgroundWorker` when the first window comes up and offers the upgrade
  in that session. It runs a downloaded installer only if `AuthenticodeSignature.IsTrustedInstaller` passes
- SkylineCmd reads `Settings.Default` but must not save it: a save rewrites the whole `user.config` and would
  store settings the user did not ask to save. Saving happens only with the existing command-line argument
- Osprey has no settings store and no manifest. Its install wiki page (`/home/software/Osprey`, page `install`)
  lists versions by hand
- Osprey already references `Shared/CommonUtil`, which holds `HttpClientWithProgress`, `IProgressMonitor` and
  Newtonsoft.Json

## Decisions (Brendan, 2026-12-20)

- **One file.** The page and the update check read the same `<Product>.json`. No separate release index
- **Every product's manifest lists all its releases**, Skyline-daily included. Old Skyline-daily releases may be
  discoverable; the Skyline-daily page just does not advertise them and shows the current release only. The
  Osprey and Skyline major-release pages show the archive
- **The check is asynchronous and never delays a run.** A command-line run reports from a local record and
  refreshes that record in the background; a newer version is reported on the next run
- **SkylineCmd never saves `Settings.Default`** for this. The record is a small per-user file
- **The Skyline UI's update stays as it is** (tested, and it carried the .NET 4.7.2 to .NET 10 bridge)
- **The shared code goes all the way down to CommonUtil**, so Osprey uses it too
- **Order**: design the JSON; PR 1 is the web page side; the automatic updates are later PRs

Claude's defaults, not yet confirmed by Brendan: a withdrawn release is removed from the manifest and its files
deleted (no `withdrawn` mark); `notes` is optional and left out until a release step has an address for it.

## Manifest design: `<Product>.json`

```json
{
  "format": 1,
  "product": "Osprey",
  "version": "26.1.1.354",
  "releases": [
    {
      "version": "26.1.1.354",
      "date": "2026-12-20",
      "commit": "18a91e405a5f20d91bb18f80b7896fac9dfa5e65",
      "notes": "https://skyline.ms/...",
      "files": [
        { "name": "Osprey-Setup-26.1.1.354.exe", "kind": "installer", "platform": "win-x64",
          "size": 125371264, "sha256": "..." },
        { "name": "Osprey-26.1.1.354-win-x64.zip", "kind": "zip", "platform": "win-x64", "size": 0, "sha256": "..." },
        { "name": "Osprey-26.1.1.354-linux-x64.zip", "kind": "zip", "platform": "linux-x64", "size": 0, "sha256": "..." }
      ]
    }
  ]
}
```

Skyline's files without a .NET runtime add `"runtime": "none"`.

| Property | Rule |
|---|---|
| `version` (top) | The current release. Unchanged from today: every installed Skyline reads only this |
| `format` | 1. Readers ignore unknown properties; the number rises only for a change old readers cannot survive |
| `releases` | Newest first. The entry matching `version` is current; the rest are the archive |
| `files[].name` | A file name only, resolved against the manifest's own folder, so a `test` folder works unchanged |
| `kind`, `platform`, `runtime` | What the file is, so no reader parses file names. `runtime` omitted when bundled |
| `size`, `sha256` | From the build's `release-info.json` |
| `date`, `commit`, `notes` | For the page. `notes` optional |

Cases: rolling back sets `version` to an earlier entry; withdrawing removes the entry and deletes the files; a
new platform is another file with a new `platform` value; each patch of a major release is an entry.

## PR 1 - the manifest and the pages (web page side)

- [x] `Publish-InstallerRelease.ps1` Release composes `<Product>.json`: reads the published manifest, adds the new
      release with each file's kind, platform, runtime, size and SHA-256, sets `version`, uploads it last
      (temporary name, check, move). A rerun keeps the entry and its date. The build's own manifest stays what
      a hand-made release uses (`8b8543870b`)
- [x] Not needed: `release-info.json` is unchanged. The release measures size from the verified file and takes
      kind, platform and runtime from the file name, in one place (`Get-ManifestFile`)
- [x] The Osprey release writes `Osprey.json`
- [x] `-Mode Withdraw -Version`: out of the manifest first, then the files deleted; the newest release still
      listed becomes current; the last one deletes the manifest (`499f2446c7`). Going back to an earlier version
      is a Release of that build with `-AllowOlder`, as before. NOT done: a TeamCity way to run Withdraw (the
      upload key lives only there). Brendan to decide its shape: a checkbox on the Release configs or its own
      config
- [x] Skyline's generated `DownloadPage.html` takes its links, sizes and SHA-256 from the current entry's files,
      and still works with a manifest holding only the version
- [ ] Osprey install wiki page reads the manifest; with `?test` it reads the `test` folder. WRITTEN, NOT
      PUBLISHED: `ai/.tmp/sessions/20261210-stubdisk/wiki-osprey-install-manifest.html`. Publish it once a test
      release has written `Osprey.json` to the test folder (needs PR 1 merged; until then the live page keeps
      its two hand-edited `TEST` lines)
- [ ] Check the caching headers skyline.ms sends for the JSON (both pages already fetch with `no-store`)
- [ ] `/code-review medium`, then the PR
- [ ] On skyline.ms after merge: the Osprey files already in `installers/@files/test` (353, 354) are in no
      manifest; delete them by hand or let the first test release list only its own

## PR 2 - move the update check to CommonUtil (no behavior change)

- [x] `pwiz.Common.SystemUtil.PublishedVersionChecker` in `Shared/CommonUtil` (`07a6224021`): product name,
      install folder address and running version as arguments; manifest address, fetch, parse, compare, and
      download of a published file to the temporary folder. Skyline's `UpdateChecker` derives from it
- [x] `UpgradeManager`, the upgrade form, the installer names, the browser-download step and running the
      installer stay in Skyline. `UpgradeTest`'s `TestUpdateChecker : UpdateChecker` is unchanged
- [x] The unreadable-manifest message moved from `SkylineResources` to CommonUtil's `MessageResources` (it had no
      ja/zh translation yet)
- [ ] NOT moved, still in Skyline's `UtilUI`: `AuthenticodeSignature` (publisher check), `RegisteredInstallations`
      (is this exe in an installed folder), `PrivateDotNetRuntime`. PR 3/4 need the first two in CommonUtil,
      behind a Windows guard; Linux relies on SHA-256
- [ ] `/code-review medium`, then the PR
- [ ] `TODO-autoqc_inno_installer.md` plans to copy `UpdateChecker` into AutoQC: it can reference this instead

## PR 3 and PR 4 - notice, `--check-for-update`, `--update`, `--update-notice` (one PR: #5186)

Brendan, 2026-12-22: keep building on one branch until something is visible to test, so the notice and
`--update` for both programs are one PR, #5186 (`Skyline/work/20261220_update_notice`).

- [x] Per-user record `<ProductName>.update-check.json`: `latest` (a version, so it stops applying once that
      version runs), `checked` (when an answer was last had), `tried` (when one was last asked for), `notice: "off"`
- [x] WHERE: Skyline beside `user.config` (`PortableSettingsProvider.GetConfigFolder`), removed by the
      uninstaller; Osprey in `%LOCALAPPDATA%\Osprey` (`~/.local/share/Osprey` on Linux), left by the uninstaller
      like the CUDA runtime beside it
- [x] Notice after a run, on stderr, only when stderr is a terminal; background check when the answer is a day
      old, or an hour after an attempt that got none; the notice waits up to 2 s for a check the same run
      started, so even `--version` learns something
- [x] SkylineCmd: only an installed copy (Uninstall registry). Osprey: only a released copy, which
      `package.ps1` marks with assembly metadata `OspreyPackage=<rid>`; a build from source never shows it
- [x] Off switch is an argument, `--update-notice=off|on`, kept in the record (not `UpdateCheckAtStartup`, not
      an environment variable)
- [x] `--check-for-update` (the name chosen over `--check-update`)
- [x] `--update` on Windows: download with progress, SHA-256 against the manifest when it lists one, publisher,
      silent installer in the installation's own mode
- [x] `--update` refuses while another program runs from the installation (both Setup.iss files have
      `CloseApplications=yes`, so the installer would end a running search), for a user who cannot replace an
      all-users installation, and for a copy no installer installed
- [x] Osprey version-specific installation: CHANGED 2026-12-26 (`e6ddaf34e0`). `--update` refuses and gives the
      address of the newer installer; the notice gives that address in place of the command. It no longer
      installs the newer version beside the older one
- [x] Linux and zip copies (Osprey): told the address of the newer zip file. NOT done, by choice: download and
      unpack the zip for them
- [x] Tested on real installs (2026-12-22): the installer does replace the files of the program that started it
- [ ] Update the Osprey install page on skyline.ms, which says Osprey does not update itself (after merge)
- [x] Signed trial: done by the developer 2026-12-25/26 with signed TeamCity test releases of both products,
      each updated to the next several times

## Progress Log

### 2026-12-20 - Design agreed

Designed in the session that reworked #5111. Nothing implemented.

### 2026-12-20 - PR 1 and PR 2 written and tested locally (night session)

Timeline: `ai/.tmp/night-session-budget-20261220.md`.

PR 1, two local commits on `Skyline/work/20261220_release_manifest` (`8b8543870b`, `499f2446c7`). Tested with
folders on disk (`ai/.tmp/sessions/20261210-stubdisk/maniftest`): first release writes the manifest; rerun is
"already current"; a second version lists two; an older one is refused and allowed with `-AllowOlder`; an
unreadable published manifest is refused unless `-AllowOlder`; an old `{ "version" }` manifest is taken over;
the real `Skyline-daily-test` 26.1.2.354 build output releases with sizes and `runtime: none` right; withdraw
of current, non-current, last and unknown versions. Both pages rendered in headless Edge against those
manifests (`pagetest-out`): Osprey page with `?test` (buttons, archive, tooltips), without a manifest ("Coming
soon!"), Skyline page with the new manifest and with a version-only one.

PR 2, one local commit on `Skyline/work/20261220_update_checker_commonutil` (`07a6224021`): full Skyline build
and ReSharper inspection clean (0 errors, 0 warnings, `ai/.tmp/sessions/20261210-stubdisk/pr2-build.log`);
`UpgradeBasicFunctionalTest`, `UpgradeCancelFunctionalTest`, `UpgradeErrorsFunctionalTest` and `CodeInspection`
pass (`pr2-tests.log`). Osprey was not rebuilt (the change to CommonUtil is one new class and one new resource).

Reviews: PR 1 by a review agent on the two commits after #5111's head, 4 findings, all fixed in `d2a8574473`
(Withdraw deleted the manifest when it had no top-level version; a Withdraw whose deleting failed could not be
rerun; a listed release with a non-numeric version was dropped silently; a missing `-WorkDir`). PR 2 by
`/code-review medium`: 1 fixed in `5eabcc5db3` (`DownloadPublishedFile` refuses a name with a folder in it); 1
PRE-EXISTING left for Brendan to decide: the installer is downloaded to a predictable name in `%TEMP%`,
checked for the publisher's signature, and run from that path only after the main window closes, so a process
of the same user could swap it in between. A fix belongs in `UpgradeManager` (hold the file open, or check
again immediately before starting it), not in this move.

Not tested: anything against skyline.ms (the upload key is not on SKYLINE-DEV6), so the WebDAV MOVE over a
live file and the read of a published manifest over HTTP have still never run.

### 2026-12-20 - PR 3 started locally: `UpdateNotice` (night session)

Branch `Skyline/work/20261220_update_notice` in `C:\proj\pwiz`, stacked on PR 2's branch, commit `a19a77ba1a`,
NOT pushed. `pwiz.Common.SystemUtil.UpdateNotice(PublishedVersionChecker, recordFolder)`:
`GetNewerVersion()` reads only the record; `IsRefreshDue()`; `RefreshInBackground()` starts a background
thread (`IsBackground`, so it never holds the process open) only when the record is missing, unreadable, from
the future or older than `CheckInterval` (1 day); `Refresh()` for a check the user asked for. The record is
written under a per-process temporary name and renamed over, because many processes of one user (a cluster)
may write it at once. `TestUpdateNotice` (Skyline `Test`) covers each of those with `HttpClientTestHelper`.
Build, the Upgrade functional tests, CodeInspection and ReSharper inspection (0 warnings) pass:
`ai/.tmp/sessions/20261210-stubdisk/pr3-tests.log`, `pr3-inspect.log`.

Nothing calls it yet. Wiring it into SkylineCmd and Osprey waits on Brendan for:
1. Record location (the WHERE item above)
2. Off switch names
3. What "installed copy" means for Osprey, which has no `RegisteredInstallations` and no install address in
   its settings: propose a constant install address in Osprey plus "the folder holds `unins000.exe`" on
   Windows, and never checking on Linux unless asked with `--check-update`
4. Where the notice goes in Osprey: stderr only, never the `--log-file`, so logs stay comparable

Also found tonight:
- skyline.ms answers HEAD with 401 for a file a guest can GET (WebDAV). PR 1's leftover-file check now reads
  one byte with a Range header instead (`d778f111c5`); checked against the live site without credentials
- The old folder serves `Skyline-daily.json` with `Cache-Control: no-store`. The WebDAV folders send an ETag and
  Last-Modified and no Cache-Control, so a browser may reuse a copy; both pages already fetch with `no-store`.
  The JSON itself in a WebDAV folder is still unchecked: none is published there yet
- Both Inno scripts have `CloseApplications=yes`, `RestartApplications=no`: for `--update`, the installer
  started by the command-line program will ask to close that program if it is still running, so the program
  must start the installer and exit, as Skyline does
- #5111: every check green except the Docker/Wine one, still pending at 23:28. Budget log:
  `ai/.tmp/night-session-budget-20261220.md`

### 2026-12-21 - PR 1 and PR 2 opened

Brendan: "Continue with that work until we have fully green PRs ready for me to test and then merge."

- **PR 1 is #5184** (`Skyline/work/20261220_release_manifest`, worktree `C:\proj\pwiz-release`). Merged master
  after #5172/#5173: `Publish-Replacement` now calls master's `Move-Replacement` (rename, then FileSaver-style
  rename-away, then write-over), `Test-Target` accepts 416, master's skip of `<Product>.html` for a WebDAV
  folder kept. `/code-review medium` afterwards: 4 findings, all verified and fixed in `ef294ec36e`:
  Withdraw of a release a version-only manifest names as current (deleted files, left the manifest) now fails;
  Withdraw of the only listed release needs `-AllowOlder` (it deletes the manifest, and releases published
  before listing would not be gone back to); Release re-reads the manifest before replacing it and stops if it
  changed during the upload; the Osprey release config gained `release.allowolder`. Logs:
  `ai/.tmp/sessions/20261210-stubdisk/manifest-merge-test.log`, `manifest-merge-withdraw.log`,
  `manifest-review-fix-test.log`
- **PR 2 is #5183** (`Skyline/work/20261220_update_checker_commonutil`). Master merged in cleanly; the three
  Upgrade tests and CodeInspection pass (`pr2-tests3.log`); a second `/code-review medium` found nothing
- **PR 3** (`Skyline/work/20261220_update_notice`) stays local, stacked on PR 2: PR 2's branch merged in, build
  and `TestUpdateNotice` + Upgrade tests + CodeInspection pass (`pr3-tests2.log`). Open it after #5183 merges
  (`git merge origin/master` first)
- A `/code-review` started from the worktree reviewed `C:\proj\pwiz` instead (the forked skill used the
  session's primary checkout); naming the branch and worktree in the arguments fixed it

### 2026-12-22 - All checks green

The "Skyline code inspection" check failed on every PR with 88 NU1902 warnings: NuGet now flags log4net 3.4.0 (GHSA-834f-w75c-wxm6). Fixed on master by #5185 (log4net 3.6.0 in all 16 projects, merged as 0a7c01642a). With master merged in, #5183 and #5184 pass every check. Waiting for Brendan to test and merge.

### 2026-12-22 - PR 2 (#5183) merged

PR #5183 merged as commit 3c6d7da96d: `PublishedVersionChecker` in CommonUtil, Skyline's `UpdateChecker`
derived from it, no change in what Skyline does. Branch deleted locally and on GitHub. This TODO stays active:
PR 1 (#5184, the listing manifest) is open and green, and PR 3 (`Skyline/work/20261220_update_notice`) has
master merged in and is being rebuilt and tested before its PR is opened.

### 2026-12-22 - #5186 grew into the whole feature for both programs (night session)

Timeline in `ai/.tmp/night-session-budget-20261222.md`. Commits on `Skyline/work/20261220_update_notice`:
`391e0f9087` (`--update` for SkylineCmd, shared code to CommonUtil), `0071a5cb3f` (Osprey, safeguards).

- **Shared (CommonUtil/SystemUtil)**: `CommandLineUpdate` (what is said and done), `UpdateNotice` (the record),
  `PublishedVersionChecker` + `PublishedManifest` (reads `releases[].files[].sha256` of #5184's manifest and
  still reads `{ "version" }` alone), `UninstallRegistry` and `AuthenticodeSignature` moved down from Skyline
- **Osprey**: `Osprey/OspreyUpdate.cs`, `OspreyConfig.UpdateCommand`, three arguments in the Diagnostics & Info
  group, `OSPREY_INSTALL_URL` (developer variable, for trying against a test folder), docs in
  `docs/20-command-line.md` ("Newer versions")
- **Found by trying it**: a check takes 0.17 s against a local server, but a run as short as `--version` ended
  before it finished and the record's claim then blocked every later run for a day. Fixed with `tried` /
  `RetryInterval` and the wait before the notice
- **Real installs** (unsigned local builds, a local web server as the release folder; files in
  `ai/.tmp/sessions/20261210-stubdisk/update-trial/`): for SkylineDailyTestCmd and Osprey, the notice appears at
  a real console on the first run (`notice-skyline.txt`, `notice-osprey.txt`), `--update` downloads, runs the
  installer silently and the installation is replaced in place (`http.log`), PATH is not touched, and
  `--update` refuses while `7za.exe` runs from the Skyline folder
- **Tests**: Skyline `TestUpdateNotice` + Upgrade tests + CodeInspection (`night-tests2.log`), Osprey 682 tests
  + inspection with zero warnings (`night-osprey-tests2.log`, then `OspreyUpdateTest` in `night-osprey-tests3.log`)

### 2026-12-23 - Review fixes, real 356 to 357 upgrades, pushed (night session, continued)

- **`/code-review high`** of the branch: 10 findings, each checked against the code. Fixed 8 in `f841f7911e`:
  an update command is the whole SkylineCmd run (it used to carry on with the rest of the command line while
  the installer replaced the program); the commands are refused inside Skyline (Immediate Window, tool server);
  the notice is not repeated after a command's own answer; the installer is held open from its checks until it
  runs; a version-specific Osprey passes its optional tasks on and is not installed or told of twice; turning the
  notice off cannot be undone by a check under way. Dropped 2, with reasons: "no build writes the hashes" (they
  come with #5184's manifest) and "Help > Check for Updates does not check the hash" (the UI update stays as it
  is, by decision)
- **Osprey depends on #5184**: `Osprey.json` does not exist yet
  (`https://skyline.ms/_webdav/home/software/Osprey/installers/%40files/Osprey.json` is a 404 on 2026-12-23); the
  Release step writes it only from #5184 on. Until a release is made with that script, a released Osprey's check
  fails quietly and `--check-for-update` says it could not check
- **Real upgrades between two builds** (356 built before midnight, 357 after, from a throwaway local branch;
  manifests listing the installers' SHA-256): Skyline-daily-test and a standard Osprey are replaced in place; a
  version-specific Osprey gets `Osprey 26.1.1.357` beside it with no optional tasks, PATH and Start Menu
  untouched, and its second `--update` says the version is already installed. Linux zip in WSL: the notice gives
  the newer zip's address (`update-trial/linux-trial.log`)
- **Pushed** `f841f7911e` to #5186. Not done without Brendan: the PR's title and description (draft in
  `ai/.tmp/sessions/20261210-stubdisk/pr-5186-body-night.md`), the Osprey install page, a signed trial
- **Known small things, left**: two `--update` runs seconds apart share the installer's temp file name and the
  second says the file is in use; Osprey's notice spells its switch `--update-notice off` (Osprey's own
  convention; `=off` is accepted too) where SkylineCmd's says `--update-notice=off`

### 2026-12-23 - Second review cycle, local commit `f7f58911cd` (not pushed)

- `/code-review medium` over the fix commit: 3 findings, all real, all fixed in `f7f58911cd`:
  a command about newer versions beside other arguments left the rest undone with exit 0 (now refused with
  "Error: --update must be the only argument on the command line.", exit 1, in SkylineCmd and Osprey); a line
  of a `--batch-commands` file could start the installer while later lines ran (refused there); a notice turned
  off could come back on when its record could not be read at the end of a check (off now stays off)
- Tests after it: TestUpdateNotice, the three Upgrade functional tests, CodeInspection, CommandLineUsageTest,
  TestCommandLineHelpDocumentation (`ai/.tmp/sessions/20261210-stubdisk/night-tests6.log`); Osprey 682 tests and
  inspection (`night-osprey-tests5.log`)
- #5186's pushed head is `f841f7911e`; `f7f58911cd` waits for Brendan's word to push
- Timeline: `ai/.tmp/night-session-budget-20261222.md`

### 2026-12-23 - #5184 merged

PR [#5184](https://github.com/ProteoWizard/pwiz/pull/5184) merged as commit `114ff6dfdf`: the Release step composes
the listing `<Product>.json`, Osprey releases publish `Osprey.json`, and `-Mode Withdraw` takes a release back.
Still to do after it: a Skyline and an Osprey test release on TeamCity to see the listing manifest written, the
Osprey install page switched to read it, and a TeamCity way to run Withdraw. This TODO stays active for #5186,
now titled "Added automatic updates from the command line to SkylineCmd and Osprey" (pushed head `f7f58911cd`).

### 2026-12-24 - Releases keyed by commit, staged pages list the archive

Requested by Brendan: several releases in one day must each be listed, not treated as an overwrite.

- `Publish-InstallerRelease.ps1` (pwiz `5559a2dac7`, on the #5186 branch): a release is its commit. The
  first release of a version keeps the build's file names and the `<Product>-<version>` tag; a later one
  of the same version is published as `<Product>-Setup-<version>-<hash10>.exe` (and tag
  `<Product>-<version>-<hash10>`). The manifest gains a top-level `commit` for the current release.
  Withdraw takes `-Commit`. The same commit built again (e.g. unsigned, then signed) is refused until
  its earlier release is withdrawn. Local trial: `ai/.tmp/sessions/20261210-stubdisk/try-commit-key.ps1`,
  log `commit-key-trial2.log` beside it.
- The release config runs the script from master only, so this is testable on TeamCity only after #5186 merges.
- Staged pages on skyline.ms now read the manifest and list every release (short hash shown when two
  share a version): `install-daily-test` in `/home/software/Skyline-dev-private` (v3) and `install` in
  `/home/software/Osprey` (v8). The Osprey page shows "Coming soon!" until a test release writes
  `Osprey.json` to the test folder. Not yet viewed in a browser (extension was not connected).
- NOT done, needs a decision: installed copies still compare versions only and build the installer name
  from the version, so a second same-day release is not seen as an update, and an older copy updating
  gets the first release of that version. Making the clients read `commit` and the file name from the
  manifest touches the shared checker (Skyline UI too), the notice record and Osprey's per-version install.
- At merge: correct `ai/docs/release-guide.md` ("release at most once from a given day's commits").

### 2026-12-24 - Installed copies update to a later release of the same day

Commit `73d5ea0813` on #5186. `PublishedVersionChecker` has `CurrentCommit`; `PublishedManifest.Current`
is a `PublishedRelease` (version, commit, the commits of the other listed releases of that version, files).
A release of the running version is newer only when the manifest lists the running copy's commit as one
it replaced, so a developer build or a withdrawn release is left alone. Installer and zip names of the
current release come from the manifest; the notice record keeps commit, earlier commits and files, so a
later run names the right file without the network. The notice and the Skyline upgrade form show
`<version>-<hash10>` when versions are equal. Osprey's version-specific installation replaces its own
folder for a same-version release (and then checks for programs running from it).

Compatibility: a manifest without commits and copies that read only `version` behave as before. A copy
older than this commit updates to the first release of a version (plain names) and from there to the
later one. Known gap: if the first release of a version is withdrawn while a later one stays, older
copies ask for the plain name and get a 404.

Checked: Osprey 682/682 and inspection clean (`ai/.tmp/sessions/20261210-stubdisk/osprey-build-commit-client.log`);
Skyline TestUpdateNotice, UpgradeBasicFunctionalTest, UpgradeCancelFunctionalTest, CodeInspection,
CommandLineUsageTest (`ai/.tmp/sessions/20261210-stubdisk/skyline-tests-commit-client.log`). Not yet
checked with real installers; no /code-review run on this commit.

### 2026-12-24 - Merged #5191 (release script by commit)

PR #5191 merged as commit `a030342683`. It split the release script, the dev download page and the Osprey
README paragraph out of #5186, because TeamCity runs the release script from master and the test releases
that validate #5186 need it there. `/code-review medium` before opening found seven things; fixed in the
script: one remaining release after a withdrawal written as an object instead of a list, the tag following
the file names when any file takes the hashed name, a rerun after a failed manifest write keeping the names
already uploaded, a release gone back to with `-AllowOlder` placed first among its version, and Withdraw
finding leftovers under either name form with its guard restored. Local trial of thirteen steps against a
folder on disk: `ai/.tmp/sessions/20261210-stubdisk/commit-key-trial5.log`. Not exercised before merge: the
WebDAV path and the tag naming, which need a real release on TeamCity.

Master then merged into #5186 (script from master, this branch's header and README text kept); the trial
output is unchanged (`ai/.tmp/sessions/20261210-stubdisk/commit-key-trial6.log`). This TODO stays active
until #5186 merges.

### 2026-12-24 - What "Build installers" builds from (open question)

Raised by Brendan while starting the #5186 test plan. As far as known (TeamCity defaults, the config settings
were not inspected): the two "Build installers" configs build the latest commit of the chosen branch at the
moment of the click, with no dependency on the test configs, and the release script checks hashes and
signatures only. So nothing in the two clicks ensures the commit passed its tests. The Docker deploy differs:
it publishes from the last successful container build (`ai/docs/release-guide.md`, "Before clicking Deploy").

- To check on TeamCity: Edit configuration > Dependencies (snapshot and artifact) on each config, or the
  Dependencies tab of a finished installer build. Expected empty; not confirmed.
- Candidates for a real release: a snapshot dependency on the test config ("run only if successful"), or the
  release script refusing a non-test release unless every GitHub check on the commit is green (a test release
  would only warn). The script check covers the GitHub checks too. Not decided, not built.
- Decision for the #5186 test plan: test builds are made from whatever was just pushed, without waiting for
  the checks between pushes; the git hash is expected to change from build to build.

Also on #5186: `ec8db5922f` removed an unused using in `Test/UpdateNoticeTest.cs` that failed the TeamCity
Skyline code inspection (RedundantUsingDirective, the most common inspection failure). Idea to follow up
separately: make the compiler report it (`IDE0005` with `EnforceCodeStyleInBuild`), or inspect only changed
files before a push. Not measured.

### 2026-12-26 - Hands-on testing of #5186 and the fixes it produced

The developer tested each test release on a laptop and in a Windows Sandbox (Build installers from the pushed
head, then update from the installed copy). The copy doing the update is the one whose code runs, so each
update-flow fix needed two releases to observe. Commits on the branch since #5191 merged:

- `b4d7215b14` the "must be the only argument" error lists the other arguments it saw.
- `1b0308830e` `--check-for-update` renamed `--check-for-updates` (the wording of Visual Studio, ReSharper
  and the Skyline menu).
- `db65518764` Osprey `--help` follows the console width.
- `cb56df1c2e` license page removed from the Skyline installer (the web pages carry the license; it had shown
  only for an all-users install).
- `61fcc43f5b` release image only when `Install.Type == release` (developer-stamped test builds had shown it).
- `287e7f136f` updating an all-users install asks Windows for administrator rights instead of refusing.
- `510727035a` Osprey download size Skyline states: 150 -> 180 MB.
- `badd9b77c3` download progress: skyline.ms WebDAV sends chunked with no Content-Length, so the size comes
  from the manifest (`PublishedFile.Size`, `PublishedManifest.GetSize`).
- `11de52ff81` the download reports through each program's own progress class (`CommandProgressMonitor` in
  SkylineCmd, `ProgressReporter` in Osprey) via `CommandLineUpdate.BeginDownloadProgress`. A private monitor
  with its own intervals was rejected in review: use the infrastructure in place.
- `fcb07442d1` `build/PwizVersion.targets` uses `git rev-parse --short=10` (TeamCity had shown 7, Osprey 10).
- `8adbdfaa85` `CommandProgressMonitor` keeps its starting status, so the first written line has its percent.
  Affects every SkylineCmd command; 21 Console* tests plus the update tests pass
  (`ai/.tmp/sessions/20261210-stubdisk/skyline-build-first-percent.log`), inspection 0/0
  (`skyline-inspect-first-percent.log` beside it).
- `2513a10df8`, `0cd01a2a51` empty commits to publish a release to update to.

Confirmed by the developer: About image; update from an elevated prompt; progress lines with percent
(`82% - Downloaded 45.0 MB of 54.4 MB`); Osprey and Skyline `--version`; archive tables on the staged pages.
Not yet reported: the UAC prompt from a normal prompt for an all-users install, Osprey's download progress
output, the 10-character hash from a TeamCity build.

Issues filed from the testing: #5192 (small installs with on-demand downloads), #5193 (Skyline installs
Osprey from the skyline.ms release without its own .NET runtime), #5194 (the Skyline-daily icon marker sits
under the Windows shortcut arrow on a desktop shortcut; other overlays use that corner too; a change also
touches the About image and website images).

Still owed before merge: the PR description (license page, image rule, UAC, progress, manifest size, hash
length), `/code-review` on the commits since `73d5ea0813`, PR checks on the current head.

### 2026-12-26 - Last fixes from testing

Five more commits on #5186, each built and tested before its push (logs in `ai/.tmp/sessions/20261210-stubdisk/`):

- `377cd02902` Osprey's update progress lines carry the size downloaded. `ProgressReporter.Report(long, string)`
  takes an optional detail. A detail is generally not wanted (the class exists to replace "N of M" status
  lines); a caller must state its reason in a comment. Here: consistency with SkylineCmd
  (`osprey-build-progress-detail.log`, `skyline-build-progress-detail.log`).
- `698b0b3846` a copy no installer installed is told "Updates are available only for an installed copy. This
  copy was not installed by an installer." (`osprey-build-not-installed.log`, `skyline-build-not-installed.log`).
- `e6ddaf34e0` a version-specific Osprey installation is refused by `--update` and told the address of the
  newer installer. Removed: the sibling folder, `InstallerArguments`, `UninstallRegistry.Entry.SelectedTasks`.
  Reason (developer): less to test, same precedent as a zip copy, and the installer's choices are made again.
- `dbb79203d7` the Osprey installer removes every other Osprey installation of the same scope from the PATH
  before adding its own (`Setup.iss`, `RemoveOtherInstallsFromPath`). Known limits: uninstalling the newer
  one does not put the older one back; a per-user install cannot displace an all-users one on the machine PATH
  (`osprey-build-version-specific2.log`, `skyline-build-version-specific2.log`).
- `d163c04563` Osprey's version line is 26.1.2 (`OSPREY_BRANCH = 2`), matching Skyline-daily. Unchanged on
  purpose: `regression.ps1` pins `26.1.1.0` for its goldens; CarafeSharp's placeholder
  (`osprey-build-version-line.log`).

The developer completed the manual test plan (laptop and Windows Sandbox, signed TeamCity test releases).

### 2026-12-26 - Merged

PR #5186 merged as commit `c937bdef0c`, all 19 checks green on `d163c04563`. With #5184, #5183 and #5191 it
completes this TODO: TeamCity publishes releases with a manifest (already on master before #5186), and
installed copies of Skyline, SkylineCmd and Osprey now find, check and install them.

Not done, carried forward:

- `pwiz_tools/Osprey/docs/20-command-line.md` line 361 still describes a version-specific installation as
  updated beside the older one. Found at merge; needs a small follow-up PR.
- `/code-review` was not run on the commits after `73d5ea0813` (developer chose to merge on tests,
  inspection and hands-on testing).
- Osprey install page on skyline.ms still says Osprey does not update itself.
- `ai/docs/release-guide.md` (about line 230) says release at most once from a given day's commits.
- "Build installers" builds the newest commit, not the newest passing one (2026-12-24 entry).
- Small known items: two `--update` runs seconds apart share an installer temp file name; a withdrawn first
  release of a version gives older copies a 404; `PublishedFile.ToJson` has no callers.
- Issues: #5192 (small installs), #5193 (Skyline installs Osprey from the skyline.ms release), #5194 (icon marker).
- Unchecked boxes under PR 1 and PR 2 above are as they were left when those PRs merged.

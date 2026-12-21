# TODO-release_manifest_and_cli_updates.md

## Branch Information
- **Branch**: (not created) one `Skyline/work/YYYYMMDD_*` branch per PR below
- **Base**: `master`. PR 1 changes `scripts/misc/Publish-InstallerRelease.ps1`, which #5111 also changes: branch it
  from master after #5111 merges, or stack it on `Skyline/work/20261207_skyline_signed_release`
- **Created**: 2026-12-20
- **Status**: Backlog
- **Module**: `skyline` (PR 1 and the Skyline parts), `osprey` (the Osprey notice and `--update`)
- **PR**: (pending)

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

- [ ] `Publish-InstallerRelease.ps1` Release composes `<Product>.json`: reads the published manifest, adds the new
      release at the top with each file's kind, platform, runtime, size and SHA-256, sets `version`, uploads it
      last (temporary name, check, move). The build's own manifest stays what a hand-made release uses
- [ ] `release-info.json` (Describe) records size, kind, platform and runtime per file
- [ ] The Osprey release writes `Osprey.json` (it has no manifest today)
- [ ] A mode to withdraw a release and to set `version` back, so the JSON is never edited by hand
- [ ] Osprey install wiki page reads the manifest; with `?test` it reads the `test` folder. Remove the two `TEST`
      lines and the test notice added 2026-12-20
- [ ] Skyline's generated `DownloadPage.html` takes its links from the current entry's files
- [ ] Check the caching headers skyline.ms sends for the JSON

## PR 2 - move the update check to CommonUtil (no behavior change)

- [ ] Move `UpdateChecker` (fetch, parse, compare, installer names and addresses, download, publisher check) to
      `Shared/CommonUtil`, taking product name, install folder address and running version as arguments
- [ ] `UpgradeManager`, the upgrade form and the browser-download step stay in the Skyline UI
- [ ] Keep the substitution point `UpgradeTest` uses
- [ ] Guard the Windows-only parts (registry test for an installed folder, Authenticode); Linux relies on SHA-256
- [ ] `TODO-autoqc_inno_installer.md` plans to copy `UpdateChecker` into AutoQC: it can reference this instead

## PR 3 - notice for SkylineCmd and Osprey

- [ ] Per-user record `update-check.json` in `Environment.SpecialFolder.LocalApplicationData\<ProductName>\`
      (`%LOCALAPPDATA%` on Windows, `~/.local/share` on Linux), holding the latest VERSION seen (not a flag, so it
      clears itself after an update) and when it was checked. Written by temporary file and rename; failures
      ignored. First check whether Skyline already uses a folder of that name
- [ ] Each run: print one line on stderr at the end if the record names a newer version; if the record is over a
      day old, refresh it on a background thread (no `async`/`await`) that never holds the process open
- [ ] Only an installed copy checks (the existing `Enabled` rule), so build trees, SkylineTester and TeamCity
      agents never check. No check when output is redirected or in an Osprey worker task; nothing in Osprey's log
- [ ] Off switch: SkylineCmd reads `UpdateCheckAtStartup` (never saves); Osprey uses an environment variable
- [ ] The uninstallers delete the record's folder
- [ ] `--check-update`: report installed and published versions and exit

## PR 4 - `--update`

- [ ] Windows: download the installer the manifest names, check SHA-256 and publisher, start it and exit
- [ ] Linux (Osprey): download and unpack the ZIP beside the current folder and say where it is
- [ ] Not tested yet: whether the Inno installer replaces files cleanly while the launching process is exiting
- [ ] Update the Osprey install page, which says Osprey does not update itself

## Progress Log

### 2026-12-20 - Design agreed

Designed in the session that reworked #5111. Nothing implemented.

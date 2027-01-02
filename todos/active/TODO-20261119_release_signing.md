# Automatic code signing of pwiz, Skyline and Osprey releases

## Branch Information
- **Branch**: `Skyline/work/20261119_monthly_release_signing` (worktree `C:\dev\pwiz-signing`) - Phase 1
- **Base**: `master`
- **Created**: 2026-11-19
- **Status**: In progress - Phases 1 and 2 in PR #5063, signed dry run of the monthly job green on
  TCA1 (build 4290393); waiting on merge and the ProteoWizard/web change
- **PR**: [#5063](https://github.com/ProteoWizard/pwiz/pull/5063) (Phases 1-2); [ProteoWizard/web#31](https://github.com/ProteoWizard/web/pull/31)
  (download page; also adds the last 32-bit installer, pinned bt36 build 4290255); later phases get their own PRs
- **Module**: `pwiz` (Phase 1-2); Osprey and Skyline phases carry `osprey` / `skyline`
- **Backlog parent**: `todos/backlog/TODO-release_process_unification.md` ("Signing tenet" and Phase 1
  there; GitHub Releases, Zenodo and website re-pointing stay in the backlog)

## Objective

Every official Windows release is signed on TeamCity with the University of Washington
certificate in DigiCert KeyLocker, without a developer machine in the loop:

| Product | Trigger | What is signed |
|---|---|---|
| pwiz | Scheduled: the monthly publish job (#4905), plus its "release the latest build now" option | Installers rebuilt from the release commit: our executables, each uninstaller, each Setup.exe |
| Osprey | On click: a manually run TeamCity config | Osprey.exe, the Setup.exe and its uninstaller; the win-x64 zip carries the signed exe |
| Skyline (daily, major, patch) | On click: a manually run TeamCity config per channel | Skyline's executables and its installer(s); see Phase 4 for ClickOnce vs the .NET 10 installer |

"On click" means a person decides to release (as today) but TeamCity builds and signs; it replaces
signing in Visual Studio on a release machine (`SignAfterPublish.bat`, `SignManifests`).

## Shared design

- **One signing primitive**: `scripts/misc/Sign-WithKeyLocker.ps1` - signtool through the
  "DigiCert Signing Manager KSP", timestamped, then verifies each file is validly signed by the
  certificate and timestamped. Every product's packaging calls it, for its payload and as Inno's
  sign tool. ClickOnce additionally needs mage (see Phase 4).
- **Rebuild, don't promote.** Signing a finished Setup.exe cannot reach the files Inno compresses
  inside it, or the uninstaller, so a release rebuilds its commit with signing on. Versions come from
  the commit date, so the rebuild carries the tested build's version.
- **One key, one agent.** The DigiCert order has one certificate and one keypair (`key_637015839`,
  thumbprint `586806A1F7B1C85AD63BC46CA599EC4142EBE84A`, expires 2027-02-28), shared by every
  product. Only MacCoss TeamCity Agent 1 (TCA1) has the KeyLocker tools and login; every signing
  config requires that agent.
- **Signing parameters** `sign.key.alias` / `sign.cert.file` are parameters of the signing config
  (today only ProteoWizard_PublishMonthlyRelease). Not project parameters: a PR that changes
  `.teamcity/ProteoWizard/project-config.xml` gets corrupted build logs (see the 2026-12-02 log), so
  project-level settings change only in a PR that needs no TeamCity test runs.
- **One config holds the release build logic.** A PR build of the publish config is the dry run (no
  separate test config to drift from it).
- **Test after building.** The signed installers go through Installer.Tests as a release check
  (`PWIZ_INSTALLER_SIGNING_CERT`) before anything is published or pinned.
- **Executables, not DLLs, for now.** Our own DLLs stay unsigned to keep signature counts low;
  third-party files are never signed. Each packaging step reports unsigned executables it ships.
- **Uninstallers are signed** so uninstalling an "everyone" install does not show "Unknown
  publisher".
- **Unsigned never ships as official.** A release whose signing fails fails the release; it does
  not fall back to the unsigned build.

## TCA1 signing setup (as of 2026-11-30)

- The TeamCity agent runs as `TCA1\maccoss-teamcity`; the KeyLocker login belongs to that account.
- DigiCert KeyLocker tools (smtools) installed; the "DigiCert Signing Manager KSP" registered.
- `SM_HOST` and `SM_CLIENT_CERT_FILE` are user-level environment variables of `maccoss-teamcity`.
  The API key and client certificate password are in that account's Credential Manager
  (`smctl credentials save`), not in environment variables - the KSP reads them from there.
- **The agent must be restarted after changing those variables**: it only passes builds the
  environment it started with. Missing variables fail signtool with `SignerSign() failed.
  (0x8009002d)` "An unexpected internal error has occurred" (build 4285938).
- The public certificate is at `C:\KeyLocker\University of Washington (MacCoss Lab).crt`. DigiCert ONE
  offers it as PEM; it was converted to a single-certificate DER file (`X509Certificate2.Export('Cert')`),
  because a downloaded PEM can carry the chain and signtool's /f wants only our certificate.
- Matt's DigiCert ONE user signs (granted access to the keypair 2026-11-30); no service user.
- Windows SDK signtool 10.0.26100 and Inno Setup 6.7.1 on TCA1; signing takes about 1 s per file.

## Phase 1 - pwiz installer signing and a TeamCity dry run (PR #5063)

- [x] `Sign-WithKeyLocker.ps1`; diagnostics name which SM_* settings are present, never values
- [x] `scripts/installer/build.ps1`: -SignKeyAlias/-SignCertFile (signs MSConvertGUI, msconvert,
      seems, msdiff in staging; Setup.iss SignTool signs uninstaller + Setup.exe), -Variants,
      -AutomatedBuild
- [x] `publish_monthly_release.py --commit-file`
- [x] Dry-run config in the z-testing slot (ProteoWizard_ZTestingSkylineMasterAndPRsWindowsX8664),
      so PR builds can run it before merging; a PR build rebuilds its own commit; NoNetRuntime only,
      6 signatures per run. "test ProteoWizard and Skyline Docker container (Wine x86_64)" deleted.
- [x] `/code-review medium`: 6 findings fixed; ISCC argument regression (bt83 4273772) fixed
- [x] TCA1 set up (see above)
- [x] Signed dry run on `pull/5063`: build 4286214, all 6 signatures verified; the downloaded
      artifact passes `signtool verify /pa /tw`
- [x] Installed the signed installer and checked the installed executables and uninstaller signatures
- [x] The z-testing slot was given back (restored to master's version) once Phase 2 made the publish
      config's own PR builds the dry run
- [ ] Merge #5063 (together with Phase 2)

## Phase 2 - pwiz monthly releases signed (scheduled)

The publish job (ProteoWizard_PublishMonthlyRelease, TCA1 only): plan (`--plan-file`, guest, changes
nothing) -> check out the planned commit (a PR build uses its own) -> `clean.bat` + `build.ps1
-AutomatedBuild -WithVendorSdks -SignKeyAlias -SignCertFile` -> Installer.Tests per-user as a release
check -> release (`--release-plan`): verify the signed installers are the planned version, publish them
(`##teamcity[publishArtifacts]`) and wait until S3 serves them, then pin + tag bt83, tag this build,
write the metadata -> upload the metadata to S3. A commit from before signing is released unsigned with
a warning. A keep rule keeps the default-branch publish builds (they hold the signed installers).

- [x] Publish job rebuilds the planned commit with all three variants signed (10 signatures: 4
      executables + an uninstaller and a Setup.exe per variant; Inno signs the uninstaller per compile)
- [x] Installer.Tests: signature check of the installed executables, uninstaller and Setup.exe, and no
      skips, when `PWIZ_INSTALLER_SIGNING_CERT` is set; extracts its Agilent/Bruker/Thermo/UIMF fixture
      archives itself. Per-user only in the job: TCA1's agent does not run elevated.
- [x] Release metadata points at the signed installers: archive entries gain `artifactsConfig` /
      `artifactsBuildId`, `bt83-monthly.xml` gains `<artifacts config="...">`. Artifacts are at
      `mc-tca-01.s3.us-west-2.amazonaws.com/ProteoWizard/<buildTypeId>/<buildId>/<artifact path>`.
- [x] "Release the latest build now" (daily releases) signs the same way
- [x] `/code-review high` (pwiz + web): 14 findings, all fixed except the deploy order below
- [x] Signed dry run on `pull/5063`: build 4290393 (intact log): 10 signatures, release-check test
      passed, installers published and served by S3, dry-run release and metadata as expected
- [x] Merged ProteoWizard/web#31 2026-12-03, live on www.proteowizard.org (`js/main.js`: reads `config` / `artifactsConfig` / `artifactsBuildId`,
      falls back to bt83). **It must be live before the first signed release**: an old page builds
      bt83 URLs from the archive's `buildId`, which silently serves bt83's unsigned installers
- [ ] First real run after merge: "Release the latest build now" on master, or the next month-end.
      The month #5063 merges in may end on a pre-signing commit, which is released unsigned.
- [ ] Releases from before signing (the seeds, October/November) stay unsigned in the archive; note
      it on the download page or leave it

## Phase 3 - Osprey signed releases (on click) - PR #5102 (merged)

- [x] `pwiz_tools/Osprey/package.ps1 -Sign -SignKeyAlias -SignCertFile`: Osprey.exe in the stage and Inno's
      sign tool through Sign-WithKeyLocker (3 signatures); the PFX / `signtool /a` / OSPREYDEV_SIGN path is gone
      (OSPREYDEV_SIGN without -Sign fails)
- [x] `pwiz_tools/Osprey/Installer/Test-OspreyInstaller.ps1`: per-user versioned install, files + EULAs,
      `Osprey.exe --version`, signatures, uninstall (also after a failed install)
- [x] Superseded 2026-12-20 by two on-click configs (the single "Osprey - Publish signed release" config,
      tested as build 4292140, was never merged):
      - "Osprey - Build installers" (ProteoWizard_OspreyBuildInstallers): any branch, signing a checkbox
        (off by default), installer test, `release-info.json`, artifacts 30 days, no tag
      - "Osprey - Release" (ProteoWizard_OspreyRelease): given a build id, re-checks hashes and signatures,
        uploads over WebDAV to `/home/software/Osprey/installers/@files/` on skyline.ms, tags
        `Osprey-<version>` on GitHub, keeps the packages as its permanent artifacts. Runs the script from
        master only (master-only VCS root, no personal builds); "Test release" checkbox publishes to the
        `test` subfolder with no tag. Both secrets are password parameters of this config.
      - `scripts/misc/Publish-InstallerRelease.ps1` is product-neutral, for Phase 4 to reuse
- [x] Merged #5102 (18a91e405a, 2026-12-20)
- [ ] First TeamCity runs: unsigned master build; test release of it; signed master build + test release;
      dry run of a release; first real release. Not yet exercised anywhere: the password parameters, the
      download from TeamCity, the signature checks on a signed build, the Git tag call
- [ ] Restore the Osprey `install` wiki page before the first release (its two `TEST` lines point at the
      `test` subfolder and unsigned 26.1.1.353); delete the test files in both `installers/@files/test` folders
- [ ] Linux zip: Authenticode does not apply; leave unsigned (or a later GPG/sigstore signature)

## Phase 4 - Skyline signed releases (on click)

A proposal for this phase, with the commands the job would run and the two ways to deploy to
Skyline's fixed install address, is in `TODO-20261201_net10_first_daily_release.md`, "Proposal for
Matt: Skyline releases through TeamCity" (2026-12-06). The official build kind and KeyLocker
signing for the Skyline installer build are in PR #5107.

- [ ] Decide which deliverables to automate first:
      - .NET 10 Skyline: the Inno Setup.exe (TODO-20260903_Net10Installer; its build.ps1 already takes
        -SignToolCommand). The natural target: same pattern as pwiz.
      - .NET Framework Skyline (26.1 line): ClickOnce (signtool + two mage updates per publish, plus
        `SignManifests`), the ZIP and the WiX MSI (unsigned today), published by hand to the T:/M:
        shares. Automating it means TCA1 building the publish, mage-signing, and writing to those
        shares; worth it only if the .NET 10 installer is not about to replace ClickOnce.
- [ ] Skyline installer build: sign Skyline's own executables in staging before ISCC (Skyline /
      Skyline-daily, SkylineCmd, SkylineRunner and the other shipped exes), calling Sign-WithKeyLocker
- [ ] TeamCity config(s) "Skyline - signed release" on TCA1, manual trigger, per channel (daily from
      master, FEATURE COMPLETE/daily from the release branch, major/patch from the release branch);
      publishes the signed artifacts, pins and tags the build
- [ ] Restrict who can run the Skyline release configs (a release is a deliberate act)
- [ ] Release guide (`ai/docs/release-guide.md`, `/pw-release`): replace the Visual Studio signing
      steps with running the config; retire the per-release-folder `SignAfterPublishKey.bat` copies

## Phase 5 - wrap-up

- [ ] Update the backlog TODO (Signing tenet done; what remains)
- [ ] Certificate renewal before 2027-02-28: renew, update `sign.key.alias` / `sign.cert.file` on the
      signing config(s) and the .crt on TCA1, run a dry run
      - The new certificate's CN must be exactly `University of Washington`: every installed
        Skyline (the 26.1 ClickOnce bridge, .NET 10 Skyline-daily from 26.1.2.343) and Osprey runs
        a downloaded installer only if its signer's CN matches its own (`AuthenticodeSignature`).
        A changed CN makes all of them refuse every update, with no fix possible from our side
      - Before the first release on the new key: a test release signed with it, taken as an
        update by a copy signed with the old key (timestamped old signatures stay valid after
        expiry; checked 2027-01-01)

## Open questions

- **Credential**: TCA1 signs unattended with Matt's DigiCert ONE user. A DigiCert ONE service user
  granted the same keypair would make CI signing revocable on its own. Worth it?
- **Accepted risk (2026-12-03): any build on TCA1 can sign.** The KeyLocker login is the agent
  account's (`maccoss-teamcity` user environment variables + Credential Manager), not this config's, and
  TCA1 also builds PRs (bt83, bt209). A PR's code running there, or a PR build of the publish job (which
  signs the PR's own commit as its dry run), can sign with the production key. Accepted because only
  people with TeamCity run permission start builds. Options if that changes: move the login into secure
  parameters on the publish config and sign only on master, or keep TCA1 out of the PR-building pool.
- **Single signing agent**: if TCA1 is down, nothing can be signed. Acceptable, or enroll a second
  agent?
- **Signature budget** (1000/year allocation, shared): pwiz 10 per release (monthly, daily) and per
  PR dry run of the publish job, while a run that plans nothing signs nothing; Osprey about 3 per release; Skyline depends on Phase 4 (ClickOnce today uses about
  650/year). Signing our DLLs later would add about 50 per pwiz release. Likely one $300 top-up.
- **Officialness**: the backlog proposes Help > About / --version report "official" from the
  binary's signature instead of a build flag; in scope here, or stays in the backlog?

## Progress Log

### 2026-11-19 - Session start
* Researched SignAfterPublish.bat and the backlog plan. The first draft signed only the finished
  Setup.exe; switched to rebuilding with signing, because the inner executables and uninstaller stayed
  unsigned.
* Local tests: unsigned NoNetRuntime build matched bt83's version 4.0.26323-ed4baac with "(automated
  build)" executables; ISCC sign-tool quoting with a logging stand-in; Get-AuthenticodeSignature on a
  .tmp name (Inno signs the uninstaller as uninst.e32.tmp); Sign-WithKeyLocker stops at the KSP check
  on a machine without the KeyLocker tools.

### 2026-11-20 - Review fixes and a bt83 regression
* `/code-review medium`: 6 findings fixed (pre-signing commits, stale installers in the persistent
  checkout, batch escaping of the commit log line, signtool lookup, a DLL comment, ISCC /Q hiding
  sign-tool errors).
* The /Q fix concatenated ISCC's arguments on unsigned builds (an if-expression returned "/Q" as a
  string); bt83 4273772 failed with "You may not specify more than one script filename". Fixed in
  2b51f08992.

### 2026-11-23 - Moved to the z-testing slot
* The dry run took over the z-testing config so PR builds can run it; PR builds rebuild their own
  commit. Batch labels avoided: cmd cannot find a label in a script with LF line endings.

### 2026-11-30 - First signed run
* The DigiCert order has one certificate and one keypair, so no separate pwiz key. Matt's user was
  granted access to sign with it. Scope expanded from the pwiz monthly release to pwiz (scheduled),
  Osprey and Skyline (on click).
* Confirmed: a PR build of a config that exists on master runs the branch's settings (the server
  still shows the old z-testing name until merge).
* Build 4285938 failed at the first signtool call with 0x8009002d: the agent (`maccoss-teamcity`)
  had started before `SM_HOST` / `SM_CLIENT_CERT_FILE` were set for that account. Restarting the
  agent fixed it.
* Build 4286214 succeeded: 4 payload executables, the uninstaller and the NoNetRuntime Setup.exe
  signed and verified (6 signatures); `7za.exe` reported as the one unsigned executable. The
  downloaded artifact verifies with Get-AuthenticodeSignature and `signtool verify /pa /tw`.
* Installed it isolated on a dev machine: `/VERYSILENT /CURRENTUSER /INSTALLTYPE=versioned
  /DIR=<scratch> /TASKS=""` writes only the files and its own versioned uninstall entry (every
  shortcut and Explorer verb is task-gated), so an existing standard install is untouched.
  msconvert.exe, MSConvertGUI.exe, seems.exe, msdiff.exe and unins000.exe are Valid,
  signed by University of Washington and timestamped; 7za.exe NotSigned as intended. msconvert runs;
  the silent uninstall removed the folder and the uninstall entry.

### 2026-12-02 - Phase 2 on the same PR
* Kept "rebuild" over extracting bt83's installers or saving its payload: the rebuild is ~3 min on
  TCA1, exact-binary reproduction was not a goal (`global.json` rolls forward the SDK feature band),
  and the signed installers are tested after the build instead.
* Release order guards the failure cases the review found: nothing is pinned or tagged until the
  signed installers are tested and served by S3 (metadata never points at missing files; a build that
  dies cannot leave a month released unsigned). `%system.teamcity.build.tempDir%`, not
  `%teamcity.build.tempDir%`. Personal builds skip planning, so they never sign.
* Installer.Tests in release-check mode hung locally: Windows PowerShell waits on an inherited stdin
  pipe (fixed: own stdin, closed), and a PSModulePath inherited from PowerShell 7 broke
  Get-AuthenticodeSignature (fixed: removed for the child).
* Build logs of PR builds 4290192 and 4290257 were "corrupted": the log index (`buildLog.msg5.i1`)
  held two writers' records, the second restarting at offset 0 into the first's messages. Both builds
  ran on a branch that changed `project-config.xml` (project-level signing parameters); the same
  no-release run without that change (4290363) had an intact log. The parameters moved into the
  publish config.
* Renamed MSConvertGUI-sharp.exe and seems-sharp.exe to MSConvertGUI.exe and seems.exe in #5063;
  Setup.iss [InstallDelete] removes the old -sharp files on an in-place upgrade (tested).
* `/code-review high 5063` (third pass): cancelled publish builds now found (`canceled:any`), S3 polling
  retries network errors, timestamping retried separately (no extra signature), the release test fails
  when its filter matches nothing (`TreatNoTestsAsError`), msconvert output read concurrently in the
  installer test, bench scripts default to msconvert.exe. The TCA1 signing exposure was accepted (above).
* Build 4290393: the full signed dry run, intact log, 10 signatures, test passed in 18 s, ~3 min from
  plan to metadata.

### 2026-12-03 - Phase 2 live, Phase 3 PR
* Phase 2 merged (#5063, e0e1b9e4aa); the first signed daily release ran on master (publish build
  4292109, release-daily-2026-12-03-e0e1b9e) and downloads from the website.
* Phase 3 (Osprey) on Skyline/work/20261203_osprey_signed_release, PR #5102; signed run 4292140 green.
* The per-commit Osprey build's artifacts are in S3 under `ProteoWizard_VersionedConfigs/...` (its Kotlin
  subproject), not `ProteoWizard/...`.

### 2026-12-20 - Phase 3 merged as two configs
* #5102 merged as 18a91e405a: build and release are separate clicks, so installers can be tried between
  them and a branch build can be shared with a collaborator without a release.
* Publishing is LabKey WebDAV with the API key of a deployment account that has Editor on the two
  guest-readable `installers` child folders only (Osprey, Skyline/daily). No domain account or Samba
  share is needed, so the request to GSIT was dropped.
* Checked from a dev machine before merge: upload, rename from `.partial`, guest read-back and rerun
  against skyline.ms; an unsigned 26.1.1.353 installed from the Osprey install page on a clean laptop.
* Phase 4 (#5111) is to be reworked to the same two configs and script. Download folders: daily
  `/home/software/Skyline/daily/installers/@files/`, major `/home/software/Skyline/@files/installers/`
  (superseded 2027-01-01: major is the new container `/home/software/Skyline/installers/@files/`,
  laid out like daily; see "Publish Paths Reference" in release-guide.md).
  The next Skyline-daily is a bridge: InstallUrl moves to the daily folder and its installers also go to
  the old `Skyline-daily-net10` folder by hand.

### 2026-12-21 - #5111 merged (Skyline installer configs)

PR #5111 merged as commit 82ed35022d. "Skyline - Build installers" and "Skyline - Release" are now on master,
with `InstallUrl` naming the daily `installers` folder on skyline.ms; the Samba staging and go-live configs
are gone. The TODO stays active: nothing has run on TeamCity yet. Next, in order: unsigned test build and
test release to `daily/installers/@files/test`; signed test build (a different test name) and test release;
self-update between two signed test builds; release candidate with a dry run; then the bridge release with
the hand copy into `Skyline-daily-net10`. The release manifest work is in
`TODO-20261220_release_manifest_and_cli_updates.md`; its branch has master merged in (3937696ee5, local).
Download tracking on the wiki pages was repaired the same day (the 64-bit Unplugged page had its GA4 call
commented out since 2025-05-28); new pages report `<Product>/<file name>` as `download_path`.

### 2026-12-21 - First Skyline test release failed at the download page; #5172 merged

"Skyline - Build installers" build 4319551 (7 minutes, `Skyline-daily-test` 26.1.2.355, unsigned) passed.
"Skyline - Release" build 4319553 with Test release published the four packages to
`daily/installers/@files/test`, then failed: skyline.ms answered 403 to the WebDAV MOVE with `Overwrite: T`
that puts `Skyline-daily-test.html` in place (no live file existed; cause unknown, the answer's text was not
kept). The manifest was not reached; a `Skyline-daily-test.html.partial` is left in the folder.
PR #5172 merged as 59de2506b2 (with --admin, on Brendan's word, before the checks finished): a replaced file
falls back to FileSaver's way (rename the live file to `.old`, rename the new one into place, put the old one
back on failure), to a rename without overwrite when no live file is there, and to writing over the live
file last; refusals are logged with the server's text. Tested only against a stand-in
(`ai/.tmp/sessions/20261210-stubdisk/test-move-replacement.ps1`). Next: run Release again on 4319551 and read
the log for the 403's reason. The release manifest branch needs `git merge origin/master` again (same region).
Mock-up install page: `/home/software/Skyline-dev-private`, wiki page `install-daily-test` (`&build=<name>`).

### 2026-12-21 - Skyline test release works end to end (#5173)

The rerun after #5172 (build 4319555) failed the same way, and its log gave the cause: skyline.ms answers 403
to EVERY way of putting a `.html` file in a WebDAV folder (MOVE with and without overwrite, direct PUT),
while `.html.partial` uploads. PR #5173 merged as fa230c8120 (--admin, on Brendan's word): a release to a
WebDAV folder no longer uploads the generated `<Product>.html`. That page is Nick's dev test setup for a
department web folder and has no role on skyline.ms (Brendan).
"Skyline - Release" build 4320559, Test release of build 4319551: SUCCESS. Packages "already there", page
skipped and its `.partial` removed, `Skyline-daily-test.json` replaced by the single rename with overwrite
(so that works for `.json`; the FileSaver fallback of #5172 has still never run against skyline.ms), no Git
tag, build tagged `test-Skyline-daily-test-26.1.2.355`. Log:
`ai/.tmp/sessions/20261210-stubdisk/skyline-release-4320559.log`. The manifest is served with ETag and
Last-Modified, no Cache-Control, as `application/octet-stream`. The mock-up page shows 26.1.2.355 (Brendan,
from a phone). Next: install in Windows Sandbox; signed test build under another test name, test release,
self-update between two signed builds; release candidate with a dry run; bridge release.

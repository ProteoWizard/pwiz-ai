# First .NET 10 Skyline-daily release (26.1.2) and the ClickOnce bridge release (26.1.1)

## Branch Information
- **Branch**: the build changes merged to `master` in #5107 (`76351c2ef3`); the bridge changes
  went to `Skyline/skyline_26_1_1` (#5097, #5110). Connector follow-up:
  `Skyline/work/20261208_ai_connector_followup` (`TODO-20261208_ai_connector_followup.md`)
- **Base**: `master` (.NET 10 release) and `Skyline/skyline_26_1_1` (bridge release)
- **Created**: 2026-12-01
- **Status**: Completed 2026-12-18 - Skyline-daily 26.1.2.343 released 2026-12-09 from `master`; see Resolution
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5107](https://github.com/ProteoWizard/pwiz/pull/5107) (.NET 10 installers, official
  build, signing, install URL, signature check; merged 2026-12-08), [#5097](https://github.com/ProteoWizard/pwiz/pull/5097)
  and [#5110](https://github.com/ProteoWizard/pwiz/pull/5110) (bridge, merged)
- **Related**: `TODO-20261119_release_signing.md` (TeamCity signing, PR #5063),
  `TODO-20260903_Net10Installer.md` (the Inno installer),
  `completed/2026/10/TODO-20261005_ClickOnce_Inno_Handoff.md` (the handoff code in 26.1.1)

## Where this stands (2026-12-08, #5107 merged)

- **#5107 is on master as `76351c2ef3`** (squash-merged 2026-12-08, 20/20 checks green on
  `44fefe6bc5`). Everything the release needs is there. Its connector ZIP is 26.1.2.341.
- **Connector follow-up PR, not yet opened:** `Skyline/work/20261208_ai_connector_followup` in
  `C:\proj\pwiz`, see `TODO-20261208_ai_connector_followup.md`. It decides what ZIP goes to
  the Tool Store; it does not block the Skyline-daily release.
- The entries below this line are from 2026-12-06 and still hold, except that "everything is
  in #5107, nothing is on master yet" is now "everything is on master".

### As of 2026-12-06 (end of the UW25 session)

- **Bridge: done.** Skyline-daily 26.1.1.340 is out with `InstallUrl` =
  `https://skyline.ms/software/Skyline-daily-net10/` and the installer signature check. That
  folder does not exist yet (404), so ClickOnce carries on until a manifest is put there.
- **.NET 10 release: everything is in #5107, nothing is on master yet.** The "Build changes
  needed on master" list below is all done in that PR. To release, after it merges: in
  `C:\proj\daily` check out `master` (the clone is on local branch `test/pr5107-candidate`,
  whose top commit is a test-only URL change that must never be pushed or released), run
  `ai/.tmp/sessions/20261201-daily-release/signed-build.ps1` (clean, `bs.bat Release --official`,
  `build.ps1 -Official -SignKeyAlias key_637015839 -SignCertFile <crt>`, `Test-Installer.ps1`;
  about 4 minutes, 10 signatures), confirm the staged `Skyline-daily.dll.config` names
  `Skyline-daily-net10`, then follow "Release steps" below. The manifest goes up last.
- **Tested end to end** in Windows Sandbox, three runs, the last from 309 through the 340
  bridge code to a signed 26.1.2.340 candidate built from #5107.
- **To clean up:** `T:\www\site\skyline.ms\html\software\Skyline-test-net10\` still serves a
  manifest for 26.1.2.340 (read only by test builds); UW6's `Skyline-test-64_26_1_1`.
- **Not started:** the 26.1.2 release notes; the wiki download pages (note: `update_wiki_page`
  now fails with HTTP 400 on the script-bearing pages, see the bridge release entry).
- **Related PRs:** #5108 (ProteoWizard installer, same private runtime), #5102 (Matt's Osprey
  release job, the pattern for "Proposal for Matt" below).

## Objective

Ship the first Skyline-daily built from `master` (.NET 10, version 26.1.2.DDD) with the Inno
Setup installer, signed and labeled as an official build, and move the existing ClickOnce
Skyline-daily users (26.1.1.x, .NET Framework 4.7.2) to it automatically.

Two machines, two releases:

| Machine | Release | Line | Folder |
|---|---|---|---|
| BRENDANX-UW6 (the 4.7.2 release machine; made 26.1.1.309) | **Bridge**: ClickOnce Skyline-daily 26.1.1.DDD | `Skyline/skyline_26_1_1` | its existing `daily` folder |
| The new release machine (this TODO was written there) | **First .NET 10**: Skyline-daily 26.1.2.DDD | `master` | `C:\proj\daily` (new clone of master) |

What is learned here goes to Matt for automating Skyline releases on TeamCity (TCA1), which
`TODO-20261119_release_signing.md` Phase 4 describes.

## The contract between the two releases

Both products read the same small update manifest and must agree on where it is. Everything in
this section is the interface; neither side may change it without the other.

| Item | Value |
|---|---|
| `InstallUrl` (application setting, both lines) | `https://skyline.ms/software/Skyline-daily-net10/` |
| Folder on the web server | `T:\www\site\skyline.ms\html\software\Skyline-daily-net10\` (anonymous, like `Skyline-daily13-64`) |
| `ProductName` (application setting, both lines) | `Skyline-daily` (unchanged) |
| Update manifest | `Skyline-daily.json`, content `{ "version": "26.1.2.DDD" }` |
| Installer | `Skyline-daily-Setup-<version>.exe` (the variant that bundles the .NET 10 runtime) |
| File names | written by `pwiz_tools/Skyline/Executables/Installer/build.ps1` on master; uploaded unrenamed |

**Why the URL changes.** 26.1.1.309 and master both have `InstallUrl` =
`https://skyline.ms/_webdav/home/software/Skyline/daily/@files/`. Every anonymous request under
that folder returns 401 (checked 2026-12-01), and both update checks fetch the manifest without
credentials. LabKey permissions are per container, so making it readable would open all of
`/home/software/Skyline/daily` to Site: Guests, which Brendan does not want. ClickOnce has
always been served from an unadvertised anonymous folder (`Skyline-daily13-64`); the Inno
installer gets the same arrangement.

**Why a bridge release is needed.** `InstallUrl` is application-scoped: compiled into the
assembly and shipped in `Skyline-daily.exe.config` inside the ClickOnce deployment. Nothing a
user or the server can set overrides it, so 26.1.1.309 can never read the manifest and stays on
ClickOnce. A ClickOnce release with the new URL reaches those users as an ordinary ClickOnce
update, and that build then finds the manifest.

**What the bridge build does** (already in 26.1.1.309, `UpgradeManager.cs`, from PR #4773):
at each update check it downloads `<InstallUrl>/Skyline-daily.json` first. If it names a
version newer than itself, the usual upgrade dialog offers it; on accept it downloads
`Skyline-daily-Setup-<version>.exe` to %TEMP%, records the handoff (`InstallerHandoff.Record`:
the ClickOnce uninstall command and `HKCU\Software\MacCossLabUW\ImportSettingsFrom`), runs the
installer with `/SILENT /SUPPRESSMSGBOXES /NORESTART /CURRENTUSER /LAUNCH` and exits. If the
manifest is missing or unreadable, the ClickOnce update runs as before, with no message.

**The manifest is the switch.** The bridge release can be published before the folder holds a
manifest: its check gets a 404 and ClickOnce carries on. Migration of every ClickOnce
Skyline-daily user starts when `Skyline-daily.json` is uploaded to the folder, and not before.
So the order is: bridge release out, .NET 10 installer tested from the folder by hand, manifest
uploaded last, as a deliberate act.

## Bridge release: Skyline-daily 26.1.1.DDD from `Skyline/skyline_26_1_1` (UW6)

Follow "Skyline-daily (beta)" in `ai/docs/release-guide.md`, which still describes this line
(ClickOnce, ZIP, MSI, `Skyline-release-daily` Docker config). What differs this time:

- [x] PR to `Skyline/skyline_26_1_1` changing `InstallUrl` to
      `https://skyline.ms/software/Skyline-daily-net10/` in all three places it lives:
      `pwiz_tools/Skyline/app.config`, `Properties/Settings.settings` and
      `Properties/Settings.Designer.cs` (the `DefaultSettingValue`). `ProductName` stays.
      [#5097](https://github.com/ProteoWizard/pwiz/pull/5097) (merged 2026-12-02 as
      `4f4ef10b80`)
- [x] `UpgradeToInstallerFunctionalTest` and the other `Upgrade*FunctionalTest` pass
**Released 2026-12-06 as Skyline-daily 26.1.1.340** (`6b4e7d3f16`, tag `Skyline-daily-26.1.1.340`):
- [x] The branch's commits since 309 (#5010, #5017, #5026, #5014, #5097, #5110); release notes
      cover the user-visible ones
- [x] Release notes: 309's announcement (thread 76212) had already told users to update for the
      new installer and promised the offer would come, which 309 could not keep (its URL is the
      401 `_webdav` one). So 340's says "please update again", "even if you updated to
      26.1.1.309", in three sentences (Brendan asked for brevity). Announcement
      [76334](https://skyline.ms/home/software/Skyline/daily/announcements-thread.view?rowId=76334);
      MailChimp sent to the Skyline Daily Release segment
- [x] End-to-end handoff tests (three sandbox runs, below), the last against the 340 code with
      the signature check and the back-to-back case from 309
- [x] Version bump commit `Skyline-daily 26.1.1.340 version bump` (`6b4e7d3f16`), after #5110
- [x] Before the real publish: the built `Skyline-daily.exe.config` names `Skyline-daily-net10`,
      no `Skyline-test`; after it, `Skyline-daily13-64\Application Files\Skyline-daily_26_1_1_340`
      checked with `Check-ClickOnceDeployment.ps1`: exe Authenticode-valid (UW), both manifests
      signed and timestamped, digests match, provider
      `https://skyline.gs.washington.edu/software/Skyline-daily13-64/Skyline-daily.application`,
      served `.application` names 26.1.1.340. The config has no `.deploy` suffix
      (`MapFileExtensions` false)
- [x] ZIP (disk publish, 98,002,206 bytes, one root folder) and MSI (95,440,896 bytes, signed UW)
      uploaded to `/home/software/Skyline/daily`
- [x] Download pages `install-disconnected-64` / `install-administrator-64` updated **by hand**
      (Brendan): `update_wiki_page` now gets `HTTP 400: Illegal element <style>` on these
      script-bearing pages, although on 2026-11-05 the MCP saved both. skyline.ms was upgraded
      since (a security fix is suspected) and sign-in is now by API key; Brendan to investigate
- [x] Tag `Skyline-daily-26.1.1.340` pushed
- [x] Docker: release-branch container build 4297850 (`6b4e7d3f16`, 45 tests) succeeded at 22:44;
      **Publish Docker image (Skyline-release-daily)** build 4298092 pushed
      `proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses:skyline_daily_26.1.1.340-6b4e7d3`
      (`sha256:1df88c55b584...`) at 22:50, first try on `pwiz-linux-i-04c8d2c98bfab58ff`

## End-to-end test (planned 2026-12-02)

Signed builds from both machines, published to anonymous folders no user will find, following
the `test-upgrade` wiki page in `/home/development` and the existing `Skyline-test-64_*` folders.
Local changes only: nothing here is pushed.

| Folder (`T:\www\site\skyline.ms\html\software\`) | Built on | Contains | Update check reads |
|---|---|---|---|
| `Skyline-test-64_26_1_1` | UW6 | Signed ClickOnce Skyline-daily 26.1.1.336 | `https://skyline.ms/software/Skyline-test-net10/` |
| `Skyline-test-net10` | UW25 | Signed `Skyline-daily-Setup-26.1.2.DDD.exe` and ZIP; `Skyline-daily.json` last | itself |

`ProductName` stays `Skyline-daily` on both sides, so the real names are exercised
(`Skyline-daily.json`, `Skyline-daily-Setup-*.exe`, the `Skyline-daily.application` uninstall
lookup, Skyline-daily's AppId, `ImportSettingsFrom`). The client therefore must not have a
production Skyline-daily installed: ClickOnce refuses one identity from two locations, and the
Inno installer would upgrade a real copy.

**UW6: ClickOnce test build**
- [ ] Local edits: `InstallUrl` setting = `https://skyline.ms/software/Skyline-test-net10/` in
      `app.config`, `Settings.settings`, `Settings.Designer.cs`; ClickOnce `PublishUrl` =
      `T:\...\Skyline-test-64_26_1_1\`, `InstallUrl` / `UpdateUrl` =
      `https://skyline.gs.washington.edu/software/Skyline-test-64_26_1_1/`; publish version
      26.1.1.336 (matches the build, from HEAD `4f4ef10b80`); `SignManifests` true
- [x] `clean.bat`, `bso.bat` (2026-12-02: `Skyline-daily (64-bit) 26.1.1.336 (4f4ef10b80)`)
- [x] Publish Now (2026-12-02). Signing is automatic: the csproj `AfterPublish` target runs
      `SignAfterPublishKey.bat` (regenerated by jam each build) on `bin\x64\Release\app.publish`
      before VS copies to the publish folder
- [x] Checked 2026-12-02 (`ai/.tmp/sessions/20261201-bridge/Check-ClickOnceDeployment.ps1` on
      UW6): `Skyline-daily.exe` Authenticode-valid (UW, DigiCert timestamp); `.application` and
      `.exe.manifest` signed and timestamped by UW (thumbprint `586806A1...`); the digests they
      record for the exe, its config and the manifest match the files; the published
      `Skyline-daily.exe.config` (no `.deploy` suffix: `MapFileExtensions` is false) names
      `Skyline-test-net10`; all served anonymously. `setup.exe` is signed without a timestamp
      and `SkylineCmd.exe` is unsigned, exactly as in production 26.1.1.309
- [ ] Afterwards: revert all of it, `SignManifests` false, rebuild clean (then the checks above)

**UW25: .NET 10 test build** (local branch `Skyline/work/20261201_net10_release_build` in
`C:\proj\daily`, off master `0e59f73bdf`, never pushed)
- [x] Official build kind and signing in the installer build (`1074a71ff7`, fix `307c1c90df`):
      `build.bat --official`, `build.ps1 -Official -SignKeyAlias key_637015839 -SignCertFile <crt>`.
      `InstallUrl` = `https://skyline.ms/software/Skyline-test-net10/` in the three files is a
      separate test-only commit (`7856ac050b`) to drop before the real PR
- [x] 2026-12-02: `clean.bat`, `bs.bat Release --official`, `build.ps1`, `Test-Installer.ps1`
      passed in 3 minutes (log `ai/.tmp/sessions/20261201-daily-release/signed-build.log` on
      UW25). `SkylineCmd --version`: `Skyline-daily (64-bit) 26.1.2.336 (307c1c90df)`, no
      "developer build". **7 signatures per release**: `Skyline-daily.exe`, `SkylineCmd.exe`,
      `SkylineProcessRunner.exe`, and the uninstaller and Setup.exe of each of the two installer
      variants. Both Setup.exe files and, in an installed copy, the three executables and
      `unins000.exe` are Valid (UW, thumbprint `586806A1...`, timestamped); the installed
      `Skyline-daily.dll.config` names `Skyline-test-net10`. Left unsigned and reported by the
      build: 7za, BlibBuild, BlibFilter, bullseye-sharp, Hardklor, msconvert and the 11 method
      builders
- [x] 2026-12-02: created `Skyline-test-net10` and uploaded `Skyline-daily-Setup-26.1.2.336.exe`
      (115,664,272 bytes) and `Skyline-daily-26.1.2.336.zip`; both served anonymously (200) and
      `Skyline-daily.json` is 404. The manifest (`{ "version": "26.1.2.336" }`) waits in
      `C:\proj\daily\pwiz_tools\Skyline\bin\installer\` for client step 4
- [ ] Optional: a second installer for an in-place upgrade. DDD comes from
      `git log -1 --format=%cs`, so a throwaway local commit dated a day later gives a newer one
- [ ] Afterwards: delete `Skyline-test-net10`; drop the test-only commit

**Client: Brendan's laptop, in Windows Sandbox** (clean Windows, no .NET 10 runtime, so the
bundled runtime is exercised too; closing it discards everything, so stage both folders first
and run the steps in one session). The test is the one upgrade a bridge user meets,
26.1.1.336 ClickOnce to 26.1.2.DDD Inno; the ClickOnce update to the bridge itself is ordinary
ClickOnce and is not retested.
1. [x] Install from `https://skyline.gs.washington.edu/software/Skyline-test-64_26_1_1/setup.exe`;
       note SmartScreen and the publisher shown. Launch (2026-12-02, Windows Sandbox on the laptop)
2. [x] Leave state to check later: a saved document (recent files), the AI Connector from the
       Tool Store (the .NET Framework 26.1.1.316 build; after migration, note whether it still runs
       or 26.1.2, which carries 26.1.2.324 and `EXPECTED_ZIP_VERSION`, asks to update it), a new
       custom report
3. [x] No manifest yet (the state every real bridge user starts in): Help > Check for Updates
       reports no update, with no error (2026-12-02)
4. [ ] Upload `Skyline-daily.json` (fetch it anonymously to confirm); restart or Help > Check for
       Updates: offer of 26.1.2.DDD, accept, "Downloading the Skyline-daily installer", the
       ClickOnce copy exits, silent install, the new Skyline-daily starts
5. [ ] Verify: Help > About shows 26.1.2.DDD; Programs and Features has the Inno Skyline-daily and
       no ClickOnce one (note any ClickOnce removal dialog and what it needed); step 2's state
       carried over and the tool runs; `.sky` opens in it; Start menu shortcut; installed to
       `%LOCALAPPDATA%\Programs\Skyline-daily`; `Get-AuthenticodeSignature` Valid (UW) on the
       installed executables and the uninstaller
6. [ ] Optional: second installer and manifest, Help > Check for Updates, in-place upgrade
7. [ ] Optional: a manifest naming a version with no Setup.exe: the bridge reports the error
       and stays on ClickOnce

## First .NET 10 release: Skyline-daily 26.1.2.DDD from `master` (new machine)

### Machine setup - done 2026-12-01

- `C:\proj\daily`: clone of `master`, submodules initialized, `b.bat` / `bs.bat` / `bo.bat` copied
  from `C:\proj\pwiz` (they carry the vendor license acknowledgment)
- .NET SDK 10.0.404 installed standalone (`winget install Microsoft.DotNet.SDK.10`). A Visual
  Studio update on 2026-11-30 had removed the 10.0.401 SDK it owned and left only 11.0.100,
  which does not satisfy `global.json` (`10.0.100`, `latestFeature` does not cross a major
  version). A standalone SDK is not removed by Visual Studio updates.
- Inno Setup: fetched by the installer build (`scripts/installer/Ensure-InnoSetup.ps1`)
- Drives: T: (web server, `T:\www\site\skyline.ms\html\software`) and M: mapped
- Signing: DigiCert ONE Clients 1.9.0, from which **SMCTL** and the **KSP library** were
  installed (not the PKCS11 or JCE libraries; signtool needs the KSP). Signing in to the app
  with "Standard authentication, https://one.digicert.com" created an API key and client
  certificate and set the user variables `SM_HOST` (`https://clientauth.one.digicert.com`) and
  `SM_CLIENT_CERT_FILE`; the secrets are in the OS credential store. No manual
  `smctl credentials save` was needed. Public certificate downloaded with
  `smctl certificate download --keypair-alias=key_637015839 -f=der` to
  `C:\KeyLocker\University of Washington (MacCoss Lab).crt` (thumbprint
  `586806A1F7B1C85AD63BC46CA599EC4142EBE84A`, expires 2027-02-28).
- Verified: `smctl healthcheck` reports "Can sign: Yes"; a scratch copy of `SkylineCmd.exe`
  signed with signtool through the "DigiCert Signing Manager KSP" in 2.5 s and passes
  `signtool verify /pa /tw`. A process started before the `SM_*` variables were set cannot sign.

### Trial build - passed 2026-12-01 (unsigned, at `41da3b3dee`, 26.1.2.334)

`bs.bat Release`, then `Executables/Installer/build.ps1`, then `Test-Installer.ps1`: about 3
minutes, 0 warnings. Outputs in `C:\proj\daily\pwiz_tools\Skyline\bin\installer\`:
`Skyline-daily-Setup-26.1.2.334.exe` (110 MB), `Skyline-daily-NoNetRuntime-Setup-26.1.2.334.exe`
(53 MB), `Skyline-daily-26.1.2.334.zip` (87 MB), `Skyline-daily.json`, `Skyline-daily.html`.
The installer test did a silent per-user install, ran `SkylineCmd --version`, and uninstalled.

### Build changes needed on master (all in #5107, not yet merged)

- [x] **Official build kind.** `SkylineVersion.targets` stamps only "(developer build)" or
      "(automated build)"; the trial `SkylineCmd --version` printed
      `Skyline (64-bit : developer build) 26.1.2.334 (41da3b3dee)`. Add an official switch that
      drops the suffix, through `build.bat` and the installer `build.ps1`.
- [x] **Signing in the Skyline installer build**, on the pattern of the pwiz installer in PR
      #5063: sign Skyline's own executables in the staging folder before the zip and ISCC, have
      Inno sign the uninstaller and each Setup.exe, report unsigned executables left in the
      payload. Carry an identical copy of `scripts/misc/Sign-WithKeyLocker.ps1` so this PR and
      #5063 merge in either order.
- [x] **`InstallUrl`** on master to the contract value (same three files as the bridge)
- [x] Signed, official build on the new machine; `Test-Installer.ps1`; signatures verified on the
      installed executables and the uninstaller

### Release steps (to become the "Skyline-daily (beta)" section of the release guide)

- [ ] Version comes from the HEAD commit date; there is no bump commit on master
- [ ] Release notes: 353 commits on master since `Skyline-daily-26.1.1.279` (the merge base
      with the 4.7.2 branch), less what 26.1.1.309 and the bridge release already announced
- [ ] Create `T:\www\site\skyline.ms\html\software\Skyline-daily-net10\`; confirm the web server
      serves `.json` and `.exe` from it anonymously
- [ ] Upload the Setup.exe and zip (not the manifest, and not the generated
      `Skyline-daily.html`, which reads the manifest; see "Download pages"); install from the
      folder by hand. Archive copies go to the daily `@files`
- [ ] Manual tests: fresh "for me" and "for everyone" installs, install over a ClickOnce
      Skyline-daily (settings and tools carried over), Koina, Osprey download (the last
      `Osprey Windows .NET` build on master failed at `41da3b3dee`; master dailies take the last
      successful one), upgrade through Help > Check for Updates from an older 26.1.2 install
- [ ] Wiki pages in `/home/software/Skyline/daily` per "Download pages" below: `default`
      becomes the one installer page; `install-disconnected-64` / `install-administrator-64`
      shrink to a pointer to it (or `skyline-daily64zip.url` / `skyline-daily64admin.url` are
      retargeted to `default`)
- [ ] Tag `Skyline-daily-26.1.2.DDD`
- [ ] Docker: **Publish Docker image (Skyline-daily)**, the master config; the master container
      build was green at `41da3b3dee`
- [ ] AI Connector: the committed ZIP is 26.1.2.324 and matches `EXPECTED_ZIP_VERSION`; no
      connector source has changed since. A master-built ZIP needs .NET 10, so publish it to the
      Tool Store only once Skyline-daily users are on 26.1.2
- [ ] Announce (skyline.ms, MailChimp) with a download link
- [ ] Upload `Skyline-daily.json` last: this starts the automatic migration of bridge users.
      Then fetch it anonymously and confirm it names the new version (a forgotten manifest
      breaks nothing visibly; installed copies are just never offered the update)
- [ ] Rewrite the daily section of `ai/docs/release-guide.md` and `/pw-release` for master

## Download pages (decided 2026-12-02)

One Inno Setup.exe per product replaces the ClickOnce web install, the unplugged ZIP and the
administrator MSI: it works offline, offers "for me" and "for everyone", and upgrades in place.

**The page names its version; it never reads the manifest.** Each release edits the page: the
current Setup.exe link (`<ProductName>-Setup-<version>.exe`) and a new archive row. Publishing
(page, announcement) and pushing (the manifest) stay separate acts for every release, so a
release can be announced and downloaded before installed copies are offered it, a rollout can
be staged, and a bad release can be stopped by pulling the manifest without breaking the page.
The build's generated `<ProductName>.html` reads the manifest, so it is not uploaded.

| Page | Becomes |
|---|---|
| `daily/default` | The Skyline-daily installer page (from 26.1.2): Setup.exe button, offline and all-users notes, portable ZIP, no-runtime Setup as a small link. No archive (there has never been one) |
| `daily/install-disconnected-64`, `daily/install-administrator-64` | A few lines pointing to `default` (they hold no archive) |
| New `SkylineInstall_64_27-1` | The Skyline installer page (from 27.1), same registration / sign-in / I Agree flow as today; archive of 27.1+ Setup.exe and ZIP, then links to the two legacy archives |
| `install-64-disconnected`, `install-administator-64` | Kept under the same names, retitled as archives of the ZIP / MSI installers through 26.1, current Download button removed, note pointing to the new page (as was done for 32-bit: `SkylineInstall_32_legacy`) |
| `skyline64zip.url`, `skyline64admin.url` (and daily equivalents) | Retargeted to the installer page |

Files: the anonymous folder holds what the update check needs (current Setup.exe and the
manifest); archive copies of each Setup.exe and ZIP go to `@files/installers` (daily: the daily
`@files`), as ZIP and MSI do now.

## Skyline 26.1 bridge and Skyline 27.1 (decided 2026-12-02)

> **Superseded 2027-01-01 (Brendan):** the 27.1 folder is not the web-server folder
> `Skyline-release_27_1` below but the LabKey container `/home/software/Skyline/installers`
> (`https://skyline.ms/_webdav/home/software/Skyline/installers/%40files/`, `test/` subfolder),
> laid out like the daily and Osprey `installers` folders so "Skyline - Release" on TeamCity can
> publish there. The 26.1 bridge backport compiles in that URL.

Skyline (release) users, about 80% of the user base, need the same ClickOnce-to-Inno bridge.
Skyline and Skyline-daily install side by side: `InstallerHandoff` keys the handoff and the
ClickOnce uninstall on `ProductName`, and `Setup.iss` on master gives each product its own
fixed AppId.

- **27.1 install folder: `https://skyline.ms/software/Skyline-release_27_1/`**
  (`T:\www\site\skyline.ms\html\software\Skyline-release_27_1\`). One folder per release, so the
  manifest stays a per-line switch: a later 28.1 installer and manifest in the 27.1 folder move
  27.1 users on when chosen. ClickOnce could only send an older release's users to the new
  release's install page (a republish whose upgrade URL points at the new release, as the
  `test-upgrade` wiki page in `/home/development` describes); the manifest installs it. No `-64`: the name marks it as an Inno folder, and the `_NN_N` pattern was last used
  by the 32-bit `Skyline-release_20_2`.
- **The 26.1 bridge ships early**, not just before 27.1: ClickOnce users take it only when they
  launch Skyline, and any who have not taken it by 27.1 stay on ClickOnce until they install
  27.1 by hand. It does nothing until a manifest is in the 27.1 folder, and a handoff bug can
  still be fixed with another 26.1 ClickOnce patch. Ship it once the Skyline-daily migration
  has proven the handoff in the field.
- [ ] The bridge is a backport to `Skyline/skyline_26_1`, not a cherry-pick of #5097: that
      branch has no `InstallUrl` setting and no handoff code. Backport #4773 (`4d2c8c5493` on
      `Skyline/skyline_26_1_1`, 9 files, 366 lines) with `InstallUrl` =
      `https://skyline.ms/software/Skyline-release_27_1/`; `ProductName` stays `Skyline`
- [ ] #4773 adds one string, "Downloading the {0} installer"
      (`UpgradeManager_InstallInnoVersion_Downloading_the__0__installer`), with no ja / zh on any
      branch; translate it for the localized release branch
- [ ] ClickOnce Skyline 26.1.0.DDD to `Skyline-release-64_26_1` (the "Skyline (patch)" workflow)
- [ ] Release guide, "Skyline (release)" Phase 2: when `Skyline/skyline_YY_N` is branched from
      master, change `InstallUrl` (and `ProductName`) from the Skyline-daily values to the
      release's folder, in `app.config`, `Settings.settings` and `Settings.Designer.cs`

## Proposal for Matt: Skyline releases through TeamCity (2026-12-06)

Brendan's goal: deploying a Skyline release is something he requests on TeamCity, as he does the
Docker image and as Osprey's #5102 does, not something built on a developer machine. On click,
with his buy-in for every release; not scheduled like ProteoWizard's monthly release.

**What does not change.** `InstallUrl` stays `https://skyline.ms/software/Skyline-daily-net10/`
(a domain we control; the 26.1.1 bridge is frozen on it). Both update clients follow HTTP
redirects (`HttpClientHandler`, default `AllowAutoRedirect`), so what is behind that address
can move later without touching an installed Skyline.

**The difference from ProteoWizard's model.** There, signed installers are the publish build's
artifacts (`mc-tca-01.s3.us-west-2.amazonaws.com/ProteoWizard/<config>/<buildId>/...`) and a small
metadata file at a fixed address (`s3://mc-tca-01/releases/`) names the current one for the
download page. Skyline's manifest is that pointer, but Skyline looks for the installer beside
the manifest, by name, so each release's installers must also land at Skyline's fixed address.

**Job 1: "Skyline - Publish signed release"** (TCA1, manual, a branch parameter; pattern of
`ProteoWizard_OspreyPublishSignedRelease`). On the chosen commit:
```
clean.bat
pwiz_tools\Skyline\build.bat Release --build-only --i-agree-to-the-vendor-licenses --official
pwsh -File pwiz_tools\Skyline\Executables\Installer\build.ps1 -Official -SignKeyAlias %sign.key.alias% -SignCertFile "%sign.cert.file%"
pwsh -File pwiz_tools\Skyline\Executables\Installer\Test-Installer.ps1
```
(`--official`, `-Official` and the signing parameters are in #5107; 10 signatures.) Then publish
`pwiz_tools\Skyline\bin\installer\*.exe`, `*.zip` and `Skyline-daily.json` as artifacts, tag the
build `Skyline-daily-<version>` and keep it. It writes nothing users can see.
Still to add to `Test-Installer.ps1` for a release check: the signatures of the installed
executables, the uninstaller and the Setup.exe (ProteoWizard's Installer.Tests does this under
`PWIZ_INSTALLER_SIGNING_CERT`).

**Deploying the installers to the fixed address**, either:
- **A.** TCA1 copies them to the folder behind it, `\\skyline\data\...\html\software\Skyline-daily-net10\`
  (T: on the release machines). TCA1 is the only agent on the department's private network, and
  already the only signing agent. No web server or product change.
- **B.** skyline.ms redirects that folder to a fixed S3 prefix, and the job uploads there, as
  `ProteoWizard_UploadReleaseMetadataToS3` does for the metadata. Moves hosting off lab storage.

Matt's choice (Brendan, 2026-12-06); the bridge works with either.

**Job 2, or a second manual step: go live.** Publishes `Skyline-daily.json` for a named, tagged
build. Separate from job 1 on purpose: the manifest is what offers the release to every
installed copy, the download page names its version without reading it (see "Download pages"),
so a release can be staged, tested from the folder and announced before it is pushed, and a
rollout can be stopped. This is where Brendan's buy-in is given.

**Outside the jobs for now:** the git tag, the wiki download page, the skyline.ms announcement,
MailChimp. Docker already runs on TeamCity.

**Open:** who may run these configs (also open in `TODO-20261119_release_signing.md`, Phase 4);
whether the Skyline (release) channel is the same config with a parameter or its own.

**The first .NET 10 release is not waiting for this**: Brendan makes it from UW25 into the
folder, as tested. The second release is the target for TeamCity.

## Decisions (Brendan, 2026-12-01)

- Anonymous install folder `https://skyline.ms/software/Skyline-daily-net10/`; the daily
  `@files` folder stays closed to guests
- First .NET 10 release is made from the new machine, signed locally with KeyLocker; TeamCity
  automation follows from what is learned
- Not waiting for PR #5063; it gets a review so it can merge soon
- The bridge release is made on UW6
- (2026-12-02) Skyline ships the .NET runtime inside its install folder (private runtime); no
  machine-wide runtime install and no admin rights
- (2026-12-02) Skyline 27.1 installs from `Skyline-release_27_1`; the 26.1 bridge ships early;
  download pages name their version and never read the manifest (sections above)

## Open questions

- Whether the manifest goes up the same day as the first 26.1.2 release (everyone migrates at
  once) or after a period of email-only adoption. The download-page decision keeps both open
- Whether the bridge build should check the downloaded installer's signature before running it
- Signature budget: a Skyline release as built on 2026-12-02 uses 7 signatures (see the end-to-end
  test), against the shared 1000 a year; whether to also sign the other executables we build

## Progress Log

### 2026-12-01 - Session start (new release machine)
* Cloned master to `C:\proj\daily`; found and fixed the missing .NET 10 SDK; trial unsigned
  build, installer and installer test passed.
* Found the three gaps: the install URL needs a login, no official build kind, no signing on the
  machine. KeyLocker set up and a test signature verified.
* Agreed the contract above and the bridge release on UW6.

### 2026-12-01 - Bridge release started (UW6)
* Confirmed `https://skyline.ms/software/` serves the same T: folder as ClickOnce
  (`Skyline-daily13-64/Skyline-daily.application` 200 on skyline.ms and skyline.gs) and
  `Skyline-daily-net10/Skyline-daily.json` is 404 now. Git Bash `curl` fails TLS here
  (exit 60); `pwsh Invoke-WebRequest` works.
* Opened PR #5097 (`InstallUrl` change on `Skyline/skyline_26_1_1`); the 4 `Upgrade*`
  functional tests pass. Release notes draft in
  `ai/.tmp/sessions/20261201-bridge/release-notes-26.1.1.DDD.md` (local to UW6).

### 2026-12-02 - Bridge InstallUrl merged
PR #5097 merged to `Skyline/skyline_26_1_1` as `4f4ef10b80` (all 11 checks green); work
branch deleted, `C:\proj\daily` on UW6 is back on the release branch at the merge. This
TODO stays active: the bridge version bump, build, 404 check and publish come next, and
the master build changes and the .NET 10 release are not started.

### 2026-12-02 - Skyline 26.1 / 27.1 plan and download pages
* Reviewed the six download pages (3 Skyline, 3 Skyline-daily; saved as
  `ai/.tmp/wiki-skyline.ms--home-software-Skyline*` on UW6). Both main pages read the version
  from ClickOnce `index.html`, so both need rewriting for Inno.
* Decided the 27.1 folder, the early 26.1 bridge and the download-page plan (sections above).
* UW6 is the last .NET 4.7.2 release machine (2018 i7, Windows 10): it makes both ClickOnce
  bridges (Skyline-daily 26.1.1.DDD now, Skyline 26.1.0.DDD later) and retires with 4.7.2.
* Planned the end-to-end test (section above); the bump commit and the real bridge publish
  wait for it. Release notes keep the AI Connector bullet with a link to the bioRxiv preprint
  (https://doi.org/10.64898/2026.11.26.769389).
* Checked: master's version stamp has no zero padding (`PwizVersionDayOfYearRaw`), so the exe,
  the installer file name, the manifest and the bridge's request all agree for DDD < 100.

### 2026-12-02 - End-to-end handoff test, first run (UW25 side)
* Signed, official 26.1.2.336 installer and ZIP uploaded to `Skyline-test-net10`; manifest
  uploaded once the ClickOnce 26.1.1.336 test copy was installed in Windows Sandbox (served
  anonymously as `application/json`).
* The handoff worked: the ClickOnce copy detected 26.1.2.336, downloaded the installer and
  ran it, and the install completed.
* **Runtime step looks hung.** With no .NET 10 runtime, Setup sat for several minutes on
  "Installing .NET 10 desktop runtime..." with a full progress bar, controls disabled and the
  window immovable. `scripts/installer/common/DotNetDesktopRuntime.iss` runs the bundled
  runtime EXE with `/install /quiet /norestart` and waits, so nothing can show progress.
* **Admin rights: not settled by this test, and a release blocker until it is.** No UAC prompt
  appeared, but Windows Sandbox runs as an administrator. The runtime EXE installs per-machine
  (`%ProgramFiles%\dotnet`); the script's own comment says it raises UAC even for a per-user
  install. Requirement (Brendan): installing Skyline must never need admin rights, as with
  ClickOnce. To test: the Setup as a standard user on a machine without .NET 10. Options if it
  prompts: self-contained Skyline for "for me" installs (no machine-wide runtime, and no slow
  step), or a private runtime beside Skyline found by an app-relative search (to verify), with
  the per-machine runtime kept only for "for everyone" installs. Nick to weigh in.
* **AI Connector:** the Tool Store copy (4.7.2 line: net472 connector, .NET 8 MCP server)
  carried over and reported ".NET 8 Required" in the sandbox. Follow 26.1.2 quickly with the
  master-built connector (both projects target `net10.0-windows`) so a new install runs on the
  runtime Skyline already has. The Tool Store listing ("Requires Skyline-daily 26.1.1.083 or
  later and the .NET 8.0 Desktop Runtime") changes to .NET 10.0; Skyline 26.1 cannot use the
  connector at all (no JSON RPC interface), so no one else is affected (Brendan). To settle:
  if Skyline ships its own private runtime, a framework-dependent connector cannot find it
  (the MCP server is started by the chat app, not by Skyline).

### 2026-12-02 - Private-runtime installer experiment (UW25)
Local commits `d86538eb5f` and `98549443c1` (never to be pushed): `build.ps1 -PrivateRuntime`
copies the .NET 10.0.15 runtime (host/fxr, Microsoft.NETCore.App, Microsoft.WindowsDesktop.App;
477 files, 171 MB) into `<stage>/dotnet`, restamps the seven .NET executables to search there,
and compiles one installer that runs no runtime installer. Official, unsigned.

| | Bundled (today) | NoNetRuntime (today) | Private runtime |
|---|---|---|---|
| Setup.exe | 110.3 MB | 53.0 MB | 102.3 MB |
| Portable ZIP | 86.7 MB (needs the runtime installed) | same | 159.3 MB (runs anywhere) |
| Installed | 598 files, 239 MB, plus a machine-wide runtime | same | 1,074 files, 410 MB |
| Silent "for me" install on UW25 | 4.3 s with the runtime present; minutes without (sandbox) | 4.3 s | 8 s, always |
| Admin rights | needed when the runtime is missing | never, but refuses to install without the runtime | never |

* Verified with the host trace (`COREHOST_TRACE`) on a machine that has a machine-wide .NET 10:
  SkylineCmd, msconvert, BlibBuild, BlibFilter, bullseye-sharp, SkylineProcessRunner and
  Skyline-daily all report "Using app-relative location [...Skyline-daily/dotnet]", and the
  running Skyline-daily has `coreclr.dll` loaded from the private folder. Uninstall leaves
  nothing behind.
* `AppHostRelativeDotNet` is applied by the SDK only on publish (`_UpdateAppHostForPublish`); a
  build's executables keep the machine-wide search, and the first attempt silently ran on the
  machine's runtime. The experiment restamps the staged executables with
  `HostWriter.CreateAppHost` (Microsoft.NET.HostModel.dll in the SDK), which is what the publish
  target calls. A real implementation needs that as a build step, and the runtime from
  Microsoft's zip, not from the build machine's install.
* Not done: a run on a machine with no .NET 10 and a standard user (the point of it), signing,
  the method builders (still .NET Framework, unaffected), external tools and the AI Connector.

### 2026-12-02 - Second handoff run: private runtime, decided
* Signed, official private-runtime build (`8177bb2ed8`, 5 signatures: three executables, the
  uninstaller, one Setup.exe) replaced the installer and ZIP in `Skyline-test-net10` under the
  standard names (Setup.exe 107,344,424 bytes). On UW25: Setup.exe and the installed
  executables and uninstaller Valid; `SkylineCmd` reports the app-relative runtime; silent
  install 7.4 s; `Test-Installer.ps1` passed.
* Brendan reran the test in a fresh Windows Sandbox: ClickOnce 26.1.1.336, manifest written,
  upgrade offered and installed. Fast, no hang at the end, no runtime step.
* **Decision (Brendan): Skyline ships the .NET runtime in its own install folder.** No
  machine-wide runtime install, so no admin rights and no slow step.
* To make it real (it is two experimental commits now): restamp the executables as a build
  step, not in the installer script; take the runtime from Microsoft's
  `windowsdesktop-runtime-<ver>-win-x64.zip` with a pinned version and hash, not from the build
  machine; decide whether "for everyone" installs carry it too (one installer and one code
  path if so, and the Bundled / NoNetRuntime variants go away); update `Test-Installer.ps1`
  to fail if an executable resolves a machine-wide runtime; a release now also ships .NET
  security updates, so a runtime update is a reason to release.
* Next on UW25: AI Connector sharing Skyline's runtime (Skyline sets `DOTNET_ROOT` for the
  .NET tools it starts; the connector records it in the chat app's MCP server entry and
  accepts it in its runtime check), with a matching installer and a ZIP to install from disk.

### 2026-12-05 - Switched to PR #5107 (UW25)
* Nick's [#5107](https://github.com/ProteoWizard/pwiz/pull/5107) (draft,
  `Skyline/work/20261204_mcp_server_aot`) implements the private-runtime installers for real
  (pinned Microsoft zips with SHA-512, `HostWriter`, a host-trace check that fails the build),
  download-and-run upgrades, a Native AOT MCP server (ZIP 2 -> 6 MB, no runtime needed), and
  `DOTNET_ROOT` for the tools Skyline starts so the .NET 10 connector window runs. The
  experimental commits and the runtime link of `TODO-20261204_ai_connector_netfx.md` are
  superseded by it; that branch stays as a reference for a .NET Framework connector window.
* Not in #5107: the official build kind, KeyLocker signing, the `Skyline-daily-net10`
  `InstallUrl`. Ported the first two onto its `build.ps1` as local commit `2b43015d51` on
  `test/pr5107` in `C:\proj\daily` (not pushed; #5063 has merged, so
  `Sign-WithKeyLocker.ps1` is in master). A signed release is now **10 signatures**: three
  executables in each of the two stages, two uninstallers, two Setup.exe.
* Signed, official build of the PR with the test URL: 26.1.2.339 (`a6f99fa9ba`), 4 minutes,
  `Test-Installer.ps1` passed ("SkylineCmd ran on the private runtime"). `Skyline-test-net10`
  now holds both Setup.exe, both zips and the PR's `SkylineAiConnector.zip` (the .NET
  Framework prototype is beside it as `SkylineAiConnector-netfx.zip`); the 336 build and the
  manifest were removed, and the manifest is held back.
* PR checks: code inspection has one finding (`UpgradeManager.cs(156)`,
  RedundantLambdaParameterType); the Docker container check was cancelled four times with
  "Could not connect to build agent" (infrastructure).
* Open: whether these contributions go onto Nick's branch or a follow-up PR; whether the
  connector window stays .NET 10 with `DOTNET_ROOT` or goes back to .NET Framework (a .NET 10
  connector in the Tool Store stops working for ClickOnce Skyline-daily users who have not
  migrated and have no .NET 10).

### 2026-12-05 - Contributed to PR #5107 (UW25)
Pushed to Nick's branch, built and tested first (comment on the PR lists them): `120e5dd57f`
official build kind and KeyLocker signing; `4e5df98c55` `InstallUrl` =
`https://skyline.ms/software/Skyline-daily-net10/` and the code inspection fix; `95f7322012`
the connector window back on .NET Framework (see `TODO-20261204_ai_connector_netfx.md`). So
the "Build changes needed on master" items above are all in #5107 now. The combined
`SkylineAiConnector.zip` (6.5 MB, nothing in it needs a .NET runtime) replaced the one in
`Skyline-test-net10`; the signed 26.1.2.339 installers there are from the PR head before
these commits plus the first of them, with the test URL.

### 2026-12-05 - Two fixes to #5107, and the release plan (UW25)
* Pushed `b295e37375` to Nick's branch: the Skyline `build.ps1` now uses
  `scripts/installer/common/PrivateDotNetRuntime.ps1` and `RewriteAppHost.proj` (identical to
  the files in #5108, the ProteoWizard installer PR), so the executable rewrite no longer needs
  pwsh on .NET 10, and `[InstallDelete]` removes `{app}\dotnet` only when it holds the
  `private-runtime.txt` marker. Verified: `bs.bat Release`, `build.ps1`, `Test-Installer.ps1`.
* Plan (Brendan): release the ClickOnce bridge Sunday night PT (2026-12-06), the first .NET 10
  Skyline-daily early the following week once the PRs are merged and the team agrees.
* To decide before the bridge ships, because the bridge freezes it: whether it verifies the
  downloaded installer's signature before running it. It does not today.
* To test before the real manifest goes up: (1) the back-to-back case, a user on a release
  with the old URL who takes the bridge through ClickOnce and is offered 26.1.2 at the next
  startup check, expected to be the common case; (2) the handoff against the installer built
  from #5107 (the two sandbox passes used the earlier experimental build).

### 2026-12-05 - Signature check before a downloaded installer is run (UW25)
Decided (Brendan): close the gap fully, on both lines. Neither line checked: 26.1.1's
`InstallInnoVersion` and #5107's `UpgradeManager.Install` both download the installer to
%TEMP% and run it. ClickOnce verified the publisher of every update itself.

**The check** (`pwiz_tools/Skyline/Util/AuthenticodeSignature.cs`): an installer is run only
if Windows accepts its embedded Authenticode signature (WinVerifyTrust, revocation not
checked) and its signer's name equals the name of the signer of the running Skyline
executable. By name, not by certificate: the certificate is replaced every year now and its
name stays, so this never has ClickOnce's problem of failing to upgrade across a key change.
A Skyline that is not signed itself (a developer or test build) accepts any installer.

**Done on the .NET 10 side**, local commit `3da22cc27a` on `Skyline/work/20261204_mcp_server_aot`
in `C:\proj\pwiz` on UW25, built and tested, **not pushed** (see below):
* `Util/AuthenticodeSignature.cs`; `Shared/CommonUtil/SystemUtil/PInvoke/Wintrust.cs` (the
  P/Invoke must live in the common interop library, and `CodeInspectionTest`'s
  `expectedPInvokeApi` table needs `{ typeof(Wintrust), 1 }`); `Test/AuthenticodeSignatureTest.cs`
  (signed, unsigned, signed-then-altered, same-publisher rule); `UpdateChecker.IsTrustedInstaller`
  (virtual, for the test fakes) called from `UpgradeManager.Install` after the download; one
  string, `UpgradeManager_Install_The_downloaded_installer__0__is_not_signed_by_the_publisher_of__1__and_was_not_run_`.
* The four new tests, the three Upgrade functional tests and CodeInspection pass.
* Against real files: signed Skyline + signed 26.1.2.339 installer accepted (both report
  "University of Washington"); unsigned installer, a Microsoft-signed file and an altered copy
  of the signed installer all refused; unsigned Skyline accepts an unsigned installer.

**Why it is on #5107's branch and not a cherry-pick from `Skyline/skyline_26_1_1`**: master
has no code that runs a downloaded installer until #5107 merges, and UW25 cannot build the
4.7.2 line (its `pwiz-work2` checkout is 17 commits behind and has never been built).

**For the bridge (UW6), a PR to `Skyline/skyline_26_1_1`:**
- [x] Ported in [#5110](https://github.com/ProteoWizard/pwiz/pull/5110) (merged 2026-12-06 as
      `380b738fbe`; branch `Skyline/work/20261206_bridge_installer_signature_check`, deleted). The three files as
      in `3da22cc27a` except the test's signed file: **on .NET Framework `mscorlib.dll` is
      catalog-signed only** (no embedded signature), so `typeof(object).Assembly` reads as
      unsigned and three assertions fail; changed to Json.NET (`typeof(JObject)`), embedded-signed
      on both lines. The .NET 10 copy could take the same change to stay identical. String named
      `UpgradeManager_InstallInnoVersion_...` after the 26.1.1 method
- [x] In `InstallInnoVersion`, after the download and before `handoff.Record(...)`; refused, it
      throws into the existing catch and leaves ClickOnce untouched
- [x] Debug build; `AuthenticodeSignatureTest` (4), the four `Upgrade*FunctionalTest`,
      CodeInspection pass (a first CodeInspection failure was a BOM in an ignored, untracked 2021
      `Model\Prosit\Config\PrositConfig_production.xml` on UW6, stripped by the inspection)
- [x] Against real files with the built 4.7.2 assemblies
      (`ai/.tmp/sessions/20261201-bridge/Test-InstallerTrust.ps1` on UW6): signed ClickOnce
      26.1.1.336 exe + signed 26.1.2.339 installer accepted (both "University of Washington");
      unsigned exe, Json.NET-signed file, altered copy of the signed installer refused; unsigned
      Skyline accepts an unsigned installer
- With the check in the bridge, a signed bridge refuses any installer not signed by
  "University of Washington": test installers must be signed with the real key, as the ones in
  `Skyline-test-net10` are

**Third sandbox run: the back-to-back case, with the check (Brendan, 2026-12-06)**. A user on
the last release, 26.1.1.309, who has not yet taken the bridge when the .NET 10 release goes up:
1. [x] UW6: removed the 26.1.1.336 test deployment from `Skyline-test-64_26_1_1`
2. [x] UW6: ClickOnce test build at tag `Skyline-daily-26.1.1.309`, publish settings only
       pointed at `Skyline-test-64_26_1_1` (its `InstallUrl` stays the 401 `_webdav` URL, as real
       309 users have); publish version 26.1.1.309; install it in a fresh sandbox. Checked:
       `26.1.1.309-6a64424e3a`, exe and both manifests signed by UW, digests match
3. [x] UW25 (2026-12-06): the proposed first .NET 10 release, signed, in `Skyline-test-net10`
       with its manifest (309 cannot see it). 26.1.2.340, built from #5107 at `3da22cc27a`
       (with the signature check) plus the test URL (`d2ced31bf3` on `test/pr5107-candidate` in
       `C:\proj\daily`): official, 10 signatures, both Setup.exe Valid (University of Washington,
       timestamped), `Test-Installer.ps1` passed on the private runtime. The 339 files were
       replaced; `Skyline-daily-Setup-26.1.2.340.exe` (107,449,984 bytes) and the manifest
       `{ "version": "26.1.2.340" }` are served anonymously
4. [x] UW6: ClickOnce test build of #5110 at `08cc5efb9b` (tonight's release code) with the
       test edits applied by hand (the saved patch also carried a VS reformatting of the csproj):
       `InstallUrl` = `Skyline-test-net10` in the three files, ClickOnce publish to
       `Skyline-test-64_26_1_1`, publish version 26.1.1.340
5. [x] Sandbox: 309 offers the ClickOnce update to 340; after it, 340 offers 26.1.2 at once;
       accept: signature check passes, handoff, settings carried over

   Passed (Brendan, 2026-12-06, with the 26.1.2.340 candidate): 309 took the ClickOnce update
   to 340, 340 offered 26.1.2.340, and the upgrade completed. The bridge's signature check
   accepted the installer and did not block it. Noted: 26.1.1.340 -> 26.1.2.340 reads like
   the same upgrade twice; the real releases will differ in their last number and each has
   its own email
### 2026-12-06 - Bridge signature check merged (UW6)
PR #5110 merged to `Skyline/skyline_26_1_1` as `380b738fbe`, with `--admin` (Brendan): the
required "Skyline Release Perf and Tutorial tests" check was never queued for the PR by
TeamCity's smart trigger, so GitHub would have blocked it indefinitely; Core Windows, Skyline
Release Branch x86_64 (1,685 tests), Docker and code inspection passed on the head. The
release-branch inspection needed two fixes to the test: Skyline's ReSharper value analysis is
**Pessimistic** (`Skyline.csproj.DotSettings`), so an unannotated property counts as possibly
null where it is used, and the fallback has to be at the `[NotNull]` call
(`File.ReadAllBytes(SignedFile ?? string.Empty)`); a local `Build-Skyline.ps1 -RunInspection`
(~9 min on UW6) confirmed it before the push. Next: the 26.1.1.340 bump commit, release build
and publish.

### 2026-12-07 - AI Connector: Claude Desktop config moved to Claude-Data (UW25)
Brendan's first sandbox test of the #5107 ZIP (26.1.2.339): the Claude Desktop checkbox
registered, but the Chat tab never listed `skyline`. Cause, found by the Claude Code instance
in the sandbox and confirmed on UW25: current Claude Desktop builds keep
`claude_desktop_config.json` in `%LOCALAPPDATA%\Claude-Data\<package family name>\` (its
README.txt calls `%APPDATA%\Claude` the place of older files). The connector wrote the package
`LocalCache\Roaming\Claude` or `%APPDATA%\Claude` copy, which nothing reads. Not a lost merge:
#5064 carried the November fixes to master, and this breaks the Tool Store 26.1.1.316 too.
* Fix, local commits `c47360759e` and `288298d7aa` on `Skyline/work/20261204_mcp_server_aot` in
  `C:\proj\pwiz`, **not pushed**: `GetClaudeDesktopDataFolders` lists the `Claude-Data\*`
  folders first; with no config file anywhere the entry goes in every existing data folder.
  ZIP rebuilt (Release) as 26.1.2.341, pin updated, `TestSkylineMcp` passes.
* On UW25 the old ZIP chose `Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\Claude\` (file
  absent, "not registered"); the new one finds the existing `Claude-Data\claude_pzs8sxrjxfjjc\`
  file, where `skyline` is registered (`ai/.tmp/sessions/20261201-daily-release/Show-ClaudeDesktopPaths.ps1`).
* `Skyline-test-net10/SkylineAiConnector.zip` is now 341 (6,461,004 bytes); 339 is beside it.
* Open: #5107 (`e240066a23`) enables the Claude Code checkbox whenever `~/.claude.json` exists,
  reversing #5014's PATH condition. The sandbox shows the Code tab does need that registration
  (it does not read Claude Desktop's), so the checkbox stays; its label is to be decided.

### 2026-12-07 - AI Connector: one Claude checkbox (UW25)
Brendan, after more sandbox use: collapse "Claude Desktop" and "Claude Code" into one "Claude"
choice. The Code tab reads Claude Code's `~/.claude.json` and the chat reads Claude Desktop's
config, the Code tab does not see a change until the desktop app is restarted, and restarting
it means finding it in the notification area. Two boxes for that were confusing.
* Local commits `62c8eb030c` (source) and the ZIP rebuild after it, on
  `Skyline/work/20261204_mcp_server_aot` in `C:\proj\pwiz`, **not pushed** (4 ahead of the PR).
* `ChatAppRegistry.IsClaudeInstalled / IsRegisteredInClaude / AddToClaude / RemoveFromClaude`:
  the box is enabled if either app is present, checked only when every present one is
  registered, and writes every present configuration. Claude Code counts as present with
  `~/.claude.json` or `claude` on PATH; `~/.claude.json` is not created for someone who has
  neither.
* One "Close Claude?" OK/Cancel prompt replaces "please close it" followed by "stop it?".
  Only Claude Desktop's processes are stopped. A `claude` session in a terminal is left
  running (it may hold unsaved work); the status line says to restart it.
* ZIP is still 26.1.2.341 (same commit day), 6.46 MB, in `Skyline-test-net10`.
  `TestSkylineMcp` passes; form rendered at
  `ai/.tmp/sessions/20261201-daily-release/connector-one-claude.png`.
* To do: retake `tool-inf/docs` screenshots s-04, s-06, s-07 (they show two boxes and the old
  dialogs; the text is updated and s-05 is no longer referenced); sandbox retest.

### 2026-12-07 - Connector sandbox test passed; pushed to #5107 (UW25)
Brendan's sandbox run (Skyline-daily 26.1.2.340 candidate, no .NET on the machine, ZIP
26.1.2.341): the one "Claude" checkbox registered Skyline for the Chat tab, the Code tab and the
`claude` CLI, closed Claude Desktop through the prompt, and unchecking it removed all three.
Pushed the four commits (`c47360759e`, `288298d7aa`, `62c8eb030c`, `286e9035da`); PR head is
`286e9035da`, CI restarted. Noted by the sandbox's Claude Code, neither blocking:
* Three `SkylineMcpServer` processes after a restart: one per client (chat, Code tab, CLI) is
  expected. Not checked: that each exits when its client does.
* `%APPDATA%\Claude\claude_desktop_config.json` is still written when it exists beside the
  `Claude-Data` one. Deliberate (every existing copy is kept in step); in the sandbox that
  file was probably made by the 339 connector earlier in the same session.
Still untested: the ZIP on ClickOnce 26.1.1.340 (the Tool Store audience that has not migrated),
and the upgrade over a Tool Store copy with its .NET 8 server deployed.

### 2026-12-07 - Connector on Skyline 26.1 (UW25)
Brendan ran the ZIP from Skyline 26.1.0.266 in the sandbox: the "does not support AI
connections" message showed, but "Configure Skyline to connect at startup" was enabled and
checking it showed "Exception has been thrown by the target of an invocation". Fixed in
`83ac87fb11` (ZIP `44fefe6bc5`, still 26.1.2.341): the checkbox is disabled, and the document
line stays hidden, until Skyline has started an AI connection. Retested by Brendan on 26.1 in
the sandbox (no .NET 10): works, checkbox disabled. Pushed; PR head `44fefe6bc5`.
Still untested: the ZIP on ClickOnce 26.1.1.340, and the upgrade over a Tool Store copy.

### 2026-12-08 - Connector over a Tool Store install (UW25)
Brendan installed the ZIP on ClickOnce 26.1.1.340 over the Tool Store connector, with Claude
Desktop and the `claude` CLI both registered by it. The Claude box came up unchecked and
checking it failed: "claude CLI failed: MCP server skyline already exists in user config".
* Unchecked is as designed: the old connector's Claude Desktop entry is in a folder current
  builds do not read, so the registration really is incomplete.
* The failure: `claude mcp add` refuses an existing server. Reproduced on UW25 with the
  previous ZIP (`ai/.tmp/sessions/20261201-daily-release/Test-ReAddClaudeCode.ps1`); fixed in
  `1c07368a56` (remove first when registered), ZIP `f4f07bd900` = 26.1.2.342, pin updated,
  `TestSkylineMcp` passes. Local, **not pushed**; in `Skyline-test-net10` (6,460,924 bytes).

### 2026-12-08 - #5107 merged (UW25)
PR #5107 merged as `76351c2ef3` by Brendan, as its reviewer and with Nick told. Shipped:
private-runtime installers and zips, the official signed build, the `Skyline-daily-net10`
install URL, download-and-run upgrades with the publisher check, the Native AOT MCP server,
the .NET Framework connector window, the Claude Desktop `Claude-Data` fix, the single Claude
checkbox, and the disabled startup checkbox for a Skyline without AI connections. Work branch
deleted, local and remote. Left for the follow-up PR, on
`Skyline/work/20261208_ai_connector_followup`: the "already exists in user config" fix and its
26.1.2.342 ZIP (cherry-picked there as `a89bc36498`, `d84f5c8b9e`), and replacing the MCP
server's tool hiding with always listing every tool. `C:\proj\pwiz` is on that branch;
`C:\proj\daily` is still on `test/pr5107-candidate`.

### 2026-12-08 - Release build 26.1.2.342 (UW25)
`C:\proj\daily` moved to `master` at `f6f747602e` (#5114, merged 12:53 PT, after #5107; its
only shipped change is a comment in `Setup.iss`). `signed-build.ps1`: clean, official build,
signed installers, `Test-Installer.ps1` passed, 3 minutes. Log:
`ai/.tmp/sessions/20261201-daily-release/release-build-26.1.2.342.log`. In
`C:\proj\daily\pwiz_tools\Skylinein\installer`: `Skyline-daily-Setup-26.1.2.342.exe`
(107,452,192), `Skyline-daily-NoNetRuntime-Setup-26.1.2.342.exe` (55,689,024), the two zips
(167,236,839 and 91,064,705), `Skyline-daily.json` = 26.1.2.342, `Skyline-daily.html`. Both
staged configs name `Skyline-daily-net10`; SkylineCmd reports `26.1.2.342 (f6f747602e)` with
no developer-build label; both Setup.exe and the three executables in each stage are Valid,
University of Washington, timestamped. **Nothing uploaded yet.**

### 2026-12-08 - Uploaded 26.1.2.342 without the manifest (UW25)
`/pw-release daily C:\proj\daily` (Brendan). Created
`T:\www\site\skyline.ms\html\software\Skyline-daily-net10\` and copied the two Setup.exe
and two zips; SHA-256 matches the build; all four return 200 anonymously with the right sizes;
`Skyline-daily.json` returns 404, so no installed copy is offered anything yet. Release notes
draft: `ai/.tmp/sessions/20261201-daily-release/release-notes-26.1.2.342.md`. Next: Brendan
installs from the folder and runs the manual tests; then download pages, tag, Docker,
announcement, manifest last.

### 2026-12-08 - Test failures before the release, PR #5120 (UW25)
Brendan's parallel SkylineTester run in `C:\proj\daily` (Docker workers, en/zh/fr, after `clean.bat`)
failed four tests, all from workers sharing the staging folder: TestConfigureToolsDlg (DLL
copied into the shared executable folder; now the per-test tools folder), TestRunInterruption
(asserted an installed runtime; a container has none), TestAlphaPeptDeepUseGpu and
TestDdaSearchDependencyErrors (shared download cache, cold after `clean.bat`). The cache needed
two rounds: the workers run under Hyper-V isolation, and a container goes on being told a
file or folder is not there for about 5 seconds after another creates it (measured with
`ai/.tmp/sessions/20261201-daily-release/mount-probe`). Fix: after a lost rename a worker
installs from its own download, and the parallel server creates the cache folder before the
workers start. Fixed in place in `C:\proj\daily` on `Skyline/work/20261208_parallel_test_races`
(head `6037a1b0bd`, master merged in); the four tests pass in Brendan's rerun. Lesson recorded
in the release guide: fix release-blocking test failures in the `daily` clone. Next: his full
run on this branch, merge #5120, rebuild the release from master and replace the uploaded
26.1.2.342 files (built from `f6f747602e`, before #5112 and #5113).

### 2026-12-08 - Osprey and Carafe removed from the release, PR #5121 (UW25)
Brendan: Osprey and CarafeSharp are not to be released yet, and an installation must not reach
them. Found: File > Search > Osprey Search was visible in a released build (the constructor hid
it unless a developer build, but the UI mode handler, which knows it as a proteomic item, set
it visible again); Build Library offered the Carafe source unconditionally; Koina offered
prediction for a FASTA file, which digests with CarafeSharp (Brendan: a mistake, Skyline should
digest by the user's settings; removed for now); Edit Search Tools listed Osprey. Fix in
`C:\proj\daily` on `Skyline/work/20261208_hide_unreleased_features` (stacked on #5120),
commit `4c557d2a11`: one switch `Install.ShowUnreleasedFeatures` (developer build or under
tests), the menu item removed not hidden, new `TestUnreleasedFeaturesHidden`. Passes with the
Carafe, Osprey, Koina and search tool tests and CodeInspection. Not yet looked at in an
installed official build. Brendan's full five-language parallel run on the #5120 branch
finished with no failures; #5120 is 18/18 green. Release notes: Osprey, Carafe and
AlphaPeptDeep items removed (by Brendan), and a line added that AlphaPeptDeep library building
is removed for now.

### 2026-12-08 - #5120 merged (UW25)
PR #5120 merged as `31f68e12bd` (18/18 green; Brendan's five-language parallel run on the branch
had no failures). Branch deleted in `C:\proj\pwiz`, `C:\proj\daily` and on GitHub. Master was
then merged into the #5121 branch in `C:\proj\daily` (`372e43b07c`, which also brings in
#5118); it now differs from master only by its own five files; `TestUnreleasedFeaturesHidden`,
`TestSkylineMcp` and CodeInspection pass on it; pushed, CI restarted. The release waits on
#5121.

### 2026-12-08 - #5121 checked in an installed build (Brendan, sandbox)
Signed official 26.1.2.342 built from the #5121 branch (`372e43b07c`) with
`Build-SkylineRelease.ps1` (its first real run: 4 minutes) and put in `Skyline-test-net10` with
the manifest set to 26.1.2.342. The sandbox's 26.1.2.340 took it through Help > Check for
Updates: **the first update from one Inno Skyline-daily to another**, and it worked. Osprey
Search, the Carafe source, Koina's FASTA option and the Osprey tool type are gone. The Build
Library layout without the Carafe radio is not ideal; accepted as temporary (Brendan).

### 2026-12-09 - #5121 merged; release is now 26.1.2.343 (UW25)
PR #5121 merged as `6ec4321c05` (19/19 green, checked by Brendan in an installed official
build). The merge commit is dated 2026-12-09, so the release from master is **26.1.2.343**.
Branch deleted in `C:\proj\daily` and on GitHub; `C:\proj\daily` and `C:\proj\pwiz` are on
master at `6ec4321c05`, whose tree is identical to the branch Brendan tested. Release notes and
install page drafts renamed to `release-notes-26.1.2.343.md` and
`wiki-daily-default-26.1.2.343.html` in `ai/.tmp/sessions/20261201-daily-release`. **Not yet
rebuilt:** Brendan had a SkylineTester run going in `C:\proj\daily` at the time, so the release
build waits. `Skyline-daily-net10` still holds the superseded 26.1.2.342 files (built from
`f6f747602e`), with no manifest.

### 2026-12-09 - 26.1.2.343 built and uploaded, manifest held (UW25)
* Release build from master `6ec4321c05` in `C:\proj\daily` with `Build-SkylineRelease.ps1`:
  5 minutes, installer test passed, `Skyline-daily (64-bit) 26.1.2.343 (6ec4321c05)`, both
  staged configs name `Skyline-daily-net10`, both Setup.exe and the three executables in each
  stage Valid, University of Washington, timestamped. Log:
  `ai/.tmp/sessions/20261201-daily-release/release-build-26.1.2.343.log`.
* `Skyline-daily-net10` now holds the four 343 files (Setup 107,464,928; NoNetRuntime Setup
  55,688,544; zips 167,243,002 and 91,070,874), hashes equal to the build, all 200
  anonymously. The 342 files are removed. No manifest (404).
* AI Connector published to the Tool Store by Brendan from master's ZIP; the store's tool
  list reports AI Connector 26.1.2.342, equal to `EXPECTED_ZIP_VERSION`.
* Brendan: full clean rebuild and SkylineTester smoke test on master in `C:\proj\daily`, 3
  languages, all passing.
* TeamCity on master `6ec4321c05`: Core Windows green; "Skyline master and PRs" (bt209, build
  4301722) failed on one test, `TestChromGraphTotal` (en), `Assert.AreEqual` 1 vs 2 at
  `ChromGraphTransformTest.cs:186`; the Docker container build ran green (357 tests) but is
  marked failed for that dependency. The test has no nightly failure history, passed on the
  identical tree in #5121, and passed 30 of 30 runs on UW25 at this commit. bt209 re-run
  queued as build 4301819. A green master build is needed before the Docker publish (Brendan).

### 2026-12-09 - Install pages live, tag pushed (UW25)
* Wiki pages in `/home/software/Skyline/daily` updated through `update_wiki_page`, which worked
  for these pages (it failed with "Illegal element <style>" on 2026-12-06): `default` v38 (the
  one installer page, reviewed by Brendan as `test-default`; the SkylineDailyRunner note
  replaced by one pointing at SkylineCmd.exe), `install-disconnected-64` v247 and
  `install-administrator-64` v127 (short discontinued notices linking to `default`, in the
  style of the retired 32-bit pages). `skyline-daily64zip.url` and `skyline-daily64admin.url`
  still lead to those two pages, which now forward readers on. Test pages `test-default`,
  `test-install-disconnected-64`, `test-install-administrator-64` are still there to delete.
* Tag `Skyline-daily-26.1.2.343` on `6ec4321c05`, pushed.
* bt209 re-run 4301819 on master green (TestChromGraphTotal was intermittent); Docker container
  re-run 4301860 queued.
* Still to do: Docker publish, announcement, MailChimp, **manifest last**.

### 2026-12-09 - Announced on skyline.ms (UW25)
Announcement posted to `/home/software/Skyline/daily`: "Skyline-daily 26.1.2.343 - now on .NET 10
with a new installer", thread
[76351](https://skyline.ms/home/software/Skyline/daily/announcements-thread.view?rowId=76351),
from `release-notes-26.1.2.343.md` as edited by Brendan (no Osprey, Carafe or AlphaPeptDeep
lines; AI Connector lines with "Tools > Update Tools"). Posting no longer sends email. The
`default` page's download section now takes no space until "I Agree" is clicked (v39).
Still to do: MailChimp, Docker publish (container re-run 4301860), **manifest last**.

### 2026-12-09 - Manifest up, email sent, Docker publish blocked (UW25)
* `Skyline-daily.json` naming 26.1.2.343 uploaded to `Skyline-daily-net10` on Brendan's word,
  fetched back anonymously. 26.1.1.340 installs are offered the update from here on.
* MailChimp email sent by Brendan after the manifest and received at the test address
  (15:05 PT). HTML from the new `ai/scripts/Skyline/release-notes-to-email-html.py`; the text
  block has no paragraph spacing, so an empty `<p></p>` goes between paragraphs (guide updated).
* Docker: master had moved four commits past the tag (#5119, #5122, #5115, #5124) and the
  container build of `6ec4321c05` itself had failed, so Brendan chose to publish the latest
  green container, build #18467 at `fe25b091e2` (same version 26.1.2.343). Not published yet:
  - builds 4302636 and 4302675 failed before step 1 on agent `pwiz-linux-i-03e470e84600f6597`
    ("Failed to exec spawn helper" for every child process);
  - build 4302776, pinned to `pwiz-linux-i-00cafc71800eaef75`, failed in the publish script:
    `> SKYLINE_VERSION 2>&1` captures a new stderr line from the .NET 10 image
    ("error: XDG_RUNTIME_DIR is invalid or not set in the environment."), so the tag variable
    holds two lines and `docker tag`/`docker push` fail. Fix: drop `2>&1` in the "Load, tag
    and push to Docker" step. Emailed to Matt by Brendan; re-trigger once the step is changed.
* The container itself checks out: artifact of build 4302114 loaded locally
  (`D:\test\docker-image-26.1.2.343\pwiz-skyline.tbz2`), `wine SkylineCmd --version` gives
  `Skyline-daily (64-bit : automated build) 26.1.2.343 (fe25b09)`, `ProteoWizard MSData
  4.0.26343`; `wine msconvert --help` ends `ProteoWizard release: 4.0.26343 (fe25b09)`.
* Still to do: Docker publish and its DockerHub tag check; delete the three `test-*` wiki
  pages; clean up `Skyline-test-net10`.

### 2026-12-09 - Live update confirmed on two computers (Brendan)
After the manifest went up, Brendan updated two of his computers through the released path: one
already on 26.1.1.340, and one on an earlier Skyline-daily that took the ClickOnce update to
26.1.1.340 and then the update to 26.1.2.343. Both also updated the AI Connector successfully.

### 2026-12-09 - Only the Docker publish is left
Brendan deleted the three `test-*` wiki pages (Claude's account cannot delete). The
`Skyline-test-net10` folder stays: `Skyline-test-*` folders are kept as a starting point for the
next round of installer testing and are cleaned up in a separate effort, not per release.

### 2026-12-18 - Completed

Closed at Brendan's request. PR #5107 merged 2026-12-08 as `76351c2ef3`; the bridge PRs #5097
and #5110 merged to `Skyline/skyline_26_1_1`.

## Resolution

**Status**: Completed. The ClickOnce bridge shipped 2026-12-06 as Skyline-daily 26.1.1.340 and
the first .NET 10 release, Skyline-daily 26.1.2.343, shipped 2026-12-09 from `master`: built,
uploaded, tagged, announced on skyline.ms and by email, manifest up, and the live update
confirmed on two computers.

Left unchecked above and not confirmed done when this was closed:
- The Docker publish of 26.1.2.343, blocked on 2026-12-09 by the `2>&1` in the publish step
- Rewriting the daily section of `ai/docs/release-guide.md` and `/pw-release` for master
- The Skyline 26.1 bridge backport and the Skyline 27.1 items under "Skyline 26.1 bridge and
  Skyline 27.1"
- The proposal to Matt for Skyline releases through TeamCity

### 2027-01-01 - Skyline-daily 26.1.2.365, the first release made by TeamCity, and the bridge copy

Released from `f53cce249c` with "Skyline - Build installers" (build 4332115) and "Skyline -
Release" (build 4332132), run from a session on SKYLINE-DEV6, which cannot build a release.
Published to `https://skyline.ms/_webdav/home/software/Skyline/daily/installers/%40files/`
and tagged `Skyline-daily-26.1.2.365` by the Release config. The install page `default` in
`/home/software/Skyline/daily` (version 42) now reads the manifest.

Bridge for the copies that read `Skyline-daily-net10` (26.1.2.342/.343 and ClickOnce
26.1.1.340): the two Setup programs copied to
`T:\www\site\skyline.ms\html\software\Skyline-daily-net10\` (SHA-256 equal to the build's on
disk and over the web), then `Skyline-daily.json` there set to 26.1.2.365. The developer
confirmed the update from .343 and a fresh install with Check for Updates. The daily section
of `ai/docs/release-guide.md` and `/pw-release` were rewritten for this process.

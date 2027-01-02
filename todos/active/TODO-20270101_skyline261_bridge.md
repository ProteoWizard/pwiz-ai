# TODO-20270101_skyline261_bridge.md

## Branch Information
- **Branch**: `Skyline/work/20270101_skyline261_bridge`
- **Base**: `Skyline/skyline_26_1`
- **Created**: 2027-01-01
- **Status**: In Progress
- **GitHub Issue**: (none)
- **Module**: `skyline`
- **PR**: [#5222](https://github.com/ProteoWizard/pwiz/pull/5222)
- **Checkout**: C:\proj\skyline_26_1

## Objective

The last Skyline 26.1 (.NET Framework 4.7.2, ClickOnce) patch: a bridge that hands Skyline users
to the Skyline 27.1 .NET 10 Inno Setup installer once 27.1 is released, as Skyline-daily
26.1.1.340 did for Skyline-daily. Ships early so users have time to take it before 27.1.

## Design

- Backport of #4773 (`4d2c8c5493`, the handoff) and #5110 (`380b738fbe`, the installer signature
  check) from `Skyline/skyline_26_1_1`; #5097 does not apply (26.1 had no `InstallUrl` setting).
- `InstallUrl` = `https://skyline.ms/_webdav/home/software/Skyline/installers/%40files/`,
  `ProductName` = `Skyline`, in `app.config`, `Settings.settings`, `Settings.Designer.cs`.
  The bridge reads `Skyline.json` there; a 404 leaves the ClickOnce update as before.
- The LabKey container `/home/software/Skyline/installers` (and `@files/test/`) was created by
  Brendan on 2027-01-01: guests read, TeamCity deployment account Editor, Agents Edit Without
  Delete. Its `default` wiki page points visitors to the Skyline home page.
- No master code names the folder yet: `InstallUrl`/`ProductName` move to it on
  `Skyline/skyline_27_1` when that branch becomes the release.

## Tasks

- [x] Cherry-pick #4773 and #5110 (conflicts: settings 26.1 lacks, `TestDeployment` IDisposable,
      CodeInspection PInvoke counts `User32` 33 + `Wintrust` 1). csproj files restored to their
      stored CRLF, one added line each
- [x] Build; Upgrade*FunctionalTest, AuthenticodeSignatureTest, CodeInspection (en); the
      localized-resources tests and UpgradeToInstaller/UpgradeErrors in ja and zh
- [x] ja / zh-CHS for the two new strings (`UpgradeManager_InstallInnoVersion_*`), edited into
      the satellite RESX directly (`c309379df3`): dead-end edits for this release only; 27.1 gets
      the full ResourcesOrganizer process on `Skyline/skyline_27_1` (Brendan's call)
- [x] `/code-review medium`: 4 findings, 3 fixed, all in code already shipped in 26.1.1.340
      - `8ae801c348` (cherry-pick to master, where the file is
        `Shared/CommonUtil/SystemUtil/AuthenticodeSignature.cs`): a signed Skyline whose own
        signature does not verify refuses every installer instead of accepting any
      - `0767733009` (26.1 only): closes Skyline before the installer runs, as master's
        `CloseAndRunInstaller` does (Brendan hit Skyline left open, then a missing-DLL error
        once the new Skyline uninstalled it); offers the installer only on 64-bit Windows 10+
      - Dropped: publisher matched by CN only (deliberate, the certificate renews yearly)
- [x] PR to `Skyline/skyline_26_1`: #5222 (opened 2027-01-01)
- [ ] Master PR: cherry-pick `8ae801c348`; and, before running an uninstall command
      (`SettingsImporter.FinishImport`), close running copies of that installation (their own
      save prompt), with Retry/Skip if one stays open
- [ ] Signing across the certificate renewal (checked 2027-01-01): the check compares CN only;
      26.1.0.266 ClickOnce and 26.1.2.365 Setup programs share cert `586806A1` (CN
      `University of Washington`, DigiCert G4 CA1), all timestamped, EKU Code Signing only, no
      lifetime-signing flag, so old-key copies keep verifying after 2027-02-28. The bridge must
      be signed with the current key before 2027-02-28
- [ ] End-to-end test: signed ClickOnce 26.1 test build hands off to a `Skyline`-named Inno
      installer from a test folder
      - Inno side: draft PR #5223 (`Skyline/work/20270101_skyline271_channel_test`, `b866c3d5c0`,
        off master `f53cce249c`, not to merge): `Skyline.exe`, ProductName `Skyline`, InstallUrl
        the new container, version 27.1.0.DDD. Brendan runs "Skyline - Build installers"
        (Release candidate), then "Skyline - Release" (Test release) with `release.publish.to`
        overridden to `https://skyline.ms/_webdav/home/software/Skyline/installers/@files/`
        (the config still names the old `Skyline/@files/installers/`: change it for 27.1)
      - ClickOnce side (Brendan, VS): local-only `InstallUrl` = `.../Skyline/installers/%40files/test/`,
        published to `T:\www\site\skyline.ms\html\software\Skyline-test-64_26_1`, then reverted
      - Sandbox: plain ClickOnce before the manifest; with an unsaved document, cancel the save
        prompt (no installer runs); then No (closes, installs, new Skyline imports and uninstalls)
      - Afterwards: close #5223 and delete its branch
      - 2027-01-01: build 4332332 never started: its Core Linux x86_64 dependency (4332331)
        failed TestDocumentFormatCurrent and TestMostRecentReleaseFormatIsSupportedForSharing for
        a 27.1.0 version. Brendan chose a true 27.1 over a 27.0.9 stand-in: `7e4ad81f07` adds
        `DocumentFormat.VERSION_27_1` (CURRENT), `SkylineVersion.V27_1`, `Skyline_27.1.xsd` (copy of
        `Skyline_Current.xsd`) and the 2008-2027 copyright, as release-guide Phase 1 describes
      - For `Skyline/skyline_27_1`: a checkout that built Skyline-daily keeps stale
        `Skyline-daily.dll` copies in project outputs (Test, TestData, SkylineTester bin folders),
        which staging copies into `bin\staging\<Config>`, and `InvokeSkyline` prefers
        `Skyline-daily.dll` over `Skyline.dll`; a stale `TestPerf.dll` (not built by the Solution
        target) also breaks test listing. Clean-build a checkout after switching the channel
- [ ] Patch release 26.1.0.DDD ("Skyline (patch)" in release-guide.md)

## Progress

### 2027-01-01
- Chose the container layout over `Skyline/@files/installers/` and the `Skyline-release_27_1`
  web folder (least privilege for the TeamCity key, same layout and script as daily/Osprey)
- Checked the container anonymously: page text and link, `@files/` 200, `test/` 200,
  `Skyline.json` 404
- Branch created with the two cherry-picks (`0391657a9b`, `0a94df4acc`)
- ja / zh-CHS strings (`c309379df3`); review fixes (`8ae801c348`, `0767733009`). Tests pass in
  en-US and fr-FR (all Upgrade* and AuthenticodeSignature tests), ja and zh
  (UpgradeToInstaller, UpgradeErrors, localized resources), CodeInspection
- Found: Help > Check for Updates saves a dirty document first; a canceled Save As is ignored,
  so the check goes on with unsaved changes (another way into the left-open bug)

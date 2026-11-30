# Automatic code signing of pwiz, Skyline and Osprey releases

## Branch Information
- **Branch**: `Skyline/work/20261119_monthly_release_signing` (worktree `C:\dev\pwiz-signing`) - Phase 1
- **Base**: `master`
- **Created**: 2026-11-19
- **Status**: In progress - Phase 1 signs end to end on TCA1 (build 4286214); PR not merged yet
- **PR**: [#5063](https://github.com/ProteoWizard/pwiz/pull/5063) (Phase 1); later phases get their own PRs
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
- **Signing parameters live once**: `sign.key.alias` / `sign.cert.file` move to the ProteoWizard
  project parameters (Phase 2), so a certificate renewal is one change.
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
- [x] `scripts/installer/build.ps1`: -SignKeyAlias/-SignCertFile (signs MSConvertGUI-sharp, msconvert,
      seems-sharp, msdiff in staging; Setup.iss SignTool signs uninstaller + Setup.exe), -Variants,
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
- [ ] Merge #5063

## Phase 2 - pwiz monthly releases signed (scheduled)

- [ ] Move `sign.key.alias` / `sign.cert.file` to the ProteoWizard project parameters
- [ ] Publish job on TCA1: after choosing and pinning the bt83 build, rebuild its commit with all
      three variants signed (Bundled, NoNetRuntime, WithVendorSdks: about 10 signatures), and publish
      them as the publish build's artifacts; pin the publish build too
- [ ] Release metadata points at the signed installers: `bt83-archive.json` gains where they live
      (build config + build id), and ProteoWizard/web's download page builds the S3 URL from it instead
      of assuming `ProteoWizard/bt83/<buildId>` (web PR). Artifacts are at
      `mc-tca-01.s3.us-west-2.amazonaws.com/ProteoWizard/<buildTypeId>/<buildId>/<artifact path>`.
- [ ] "Release the latest build now" (daily releases) signs the same way
- [ ] Decide what the z-testing dry run becomes after Phase 2: keep it as the signing smoke test, or
      give the slot back
- [ ] Releases from before signing (the seeds, October/November) stay unsigned in the archive; note
      it on the download page or leave it

## Phase 3 - Osprey signed releases (on click)

- [ ] `pwiz_tools/Osprey/package.ps1 -Sign`: replace the generic `signtool /a` + OSPREYDEV_SIGN_PFX
      path (wrong for KeyLocker) with Sign-WithKeyLocker, for Osprey.exe and as Inno's sign tool
- [ ] TeamCity config "Osprey - signed release" on TCA1, manual trigger: builds a chosen commit
      (default: master head), `package.ps1 -Setup -Sign`, publishes the zip + Setup.exe, pins and tags
      the build (about 3 signatures: Osprey.exe, uninstaller, Setup.exe)
- [ ] Decide where an Osprey release is published (pinned TeamCity artifacts, GitHub Release per the
      backlog, the Carafe handoff)
- [ ] Linux zip: Authenticode does not apply; leave unsigned (or a later GPG/sigstore signature)

## Phase 4 - Skyline signed releases (on click)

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
- [ ] Certificate renewal before 2027-02-28: renew, update the project parameters and the .crt on TCA1,
      run the dry run

## Open questions

- **Credential**: TCA1 signs unattended with Matt's DigiCert ONE user. A DigiCert ONE service user
  granted the same keypair would make CI signing revocable on its own. Worth it?
- **Single signing agent**: if TCA1 is down, nothing can be signed. Acceptable, or enroll a second
  agent?
- **Signature budget** (1000/year allocation, shared): pwiz about 10/month plus daily releases and
  dry runs (6 each); Osprey about 3 per release; Skyline depends on Phase 4 (ClickOnce today uses about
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
  msconvert.exe, MSConvertGUI-sharp.exe, seems-sharp.exe, msdiff.exe and unins000.exe are Valid,
  signed by University of Washington and timestamped; 7za.exe NotSigned as intended. msconvert runs;
  the silent uninstall removed the folder and the uninstall entry.

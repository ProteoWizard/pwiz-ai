# Release Guide

Guide to Skyline release management, including version numbering, release types, workflows, and automation.

## Wiki Page Locations

Release documentation wiki pages are in two locations on skyline.ms:

| Container | Access | Pages |
|-----------|--------|-------|
| `/home/software/Skyline` | Public | Install pages, tutorials, Release Notes |
| `/home/software/Skyline/daily` | Semi-public (signup required) | Skyline-daily release announcements |
| `/home/software/Skyline/releases` | Public | Major release announcement archive |
| `/home/development` | Authenticated | `release-prep`, `DeployToDockerHub`, dev tools |

See `ai/docs/mcp/wiki.md` for full wiki container documentation.

## Release Types

Skyline has four distinct release types, each with a different workflow:

| Release Type | Version Format | Branch | Purpose |
|--------------|----------------|--------|---------|
| **Skyline-daily (beta)** | `YY.N.1.DDD` | `master` | Ongoing development builds |
| **Skyline-daily (FEATURE COMPLETE)** | `YY.N.9.DDD` | `Skyline/skyline_YY_N` | Pre-release stabilization |
| **Skyline (release)** | `YY.N.0.DDD` | `Skyline/skyline_YY_N` | Official stable release |
| **Skyline (patch)** | `YY.N.0.DDD` | `Skyline/skyline_YY_N` | Bug fixes to stable release |

## Version Numbering

### Format: `YY.N.B.DDD`

| Component | Name | Values | Description |
|-----------|------|--------|-------------|
| `YY` | Year | 24, 25, 26... | Year of release (also base year for day calculation) |
| `N` | Ordinal | 0, 1, 2... | Release number within year (0 = first/unreleased, 1 = first official) |
| `B` | Branch | 0, 1, 2, 9 | Build type: 0=release, 1=daily (.NET 4.7.2 line on `Skyline/skyline_26_1_1`), 2=daily (.NET 10 master, from 26.1.2), 9=feature complete |
| `DDD` | Day | 001-365 | Zero-padded day of year from git commit date |

### Jamfile.jam Constants

```jam
constant SKYLINE_YEAR : 26 ;      # YY component, also base year for day calculation
constant SKYLINE_ORDINAL : 1 ;    # N component
constant SKYLINE_BRANCH : 1 ;     # B component: 0=release, 1=daily, 9=feature complete
```

### Day-of-Year Calculation (Reproducible Builds)

**Key change (2026-01-04)**: Day-of-year is now calculated from the **git commit date**, not the build machine date. This enables reproducible builds from any release tag.

```jam
# Uses git commit date (not JAMDATE) for reproducible versioning
local git_date = [ SHELL "git log -1 --format=%cs HEAD" ] ;
```

**Day calculation formula**:
```
DDD = (year_2digit - SKYLINE_YEAR) * 365 + day_of_year(commit_date)
```

This means:
- Rebuilding from a release tag produces the same version number
- Cherry-pick commits `2b169349f3` + `cee2c514d0` to any old release tag for reproducible builds
- Zero-padding (`004` not `4`) ensures chronological sorting in file listings

### Version Examples

| Version | Meaning |
|---------|---------|
| `26.1.1.004` | 2026, release 1, daily build, day 4 (Jan 4) |
| `26.0.9.004` | 2026, release 0, feature complete, day 4 |
| `26.1.0.045` | 2026, release 1, official release, day 45 (Feb 14) |
| `25.1.1.369` | 2025, release 1, daily, day 369 (crosses into 2026 = 365 + day 4) |

## Version-Format-Schema Dependency

**CRITICAL**: Version numbers, document format, and schema files must stay synchronized.

### The Constraint

When Skyline version changes to a new `YY.N` (e.g., 25.1 → 26.1), three things must be updated together:

1. **`DocumentFormat.CURRENT`** in `Model/Serialization/DocumentFormat.cs`
2. **XSD schema file** `TestUtil/Schemas/Skyline_YY.N.xsd`
3. **`SkylineVersion.SupportedForSharing()`** must include the new version

### Why This Matters

Two automated tests enforce this constraint on daily builds (Build=1) and release builds (Build=0):

```csharp
// TestDocumentFormatCurrent - enforces version/format match
if (Install.Build > 1) return; // Skip for FEATURE COMPLETE (Build=9)
Assert.AreEqual(expectedVersion, DocumentFormat.CURRENT.AsDouble(), 0.099);

// TestMostRecentReleaseFormatIsSupportedForSharing
if (Install.Build > 1) return; // Skip for FEATURE COMPLETE (Build=9)
Assert.Fail("SupportedForSharing needs to include {0}.{1}", MajorVersion, MinorVersion);
```

These tests **skip** for FEATURE COMPLETE builds (Build=9) but **run** for daily builds (Build=1).

### Implication for Release Workflow

- **FEATURE COMPLETE (26.0.9)**: Tests skip, so no format/schema changes needed yet
- **Master during FEATURE COMPLETE**: Cannot update to 26.x because tests would run and fail
- **MAJOR release (26.1.0)**: Must update format, schema, and SupportedForSharing together
- **After MAJOR**: Master can update to 26.1.1, tests will pass

### Files to Update for MAJOR Release

These updates happen in two phases. See the "Skyline (release)" workflow for the full sequence.

**Phase 1 — Cherry-pick to both branches** (format/schema/sharing):

| File | Change |
|------|--------|
| `Model/Serialization/DocumentFormat.cs` | Add format constant for 26.1, update `CURRENT` |
| `TestUtil/Schemas/Skyline_26.1.xsd` | Copy from latest schema (e.g., `Skyline_25.11.xsd`) |
| `Model/SkylineVersion.cs` | Add `V26_1` to `SupportedForSharing()` list |
| `Alerts/AboutDlg.resx` | Update copyright year (e.g., "2008-2025" → "2008-2026") |
| `Alerts/AboutDlg.ja.resx` | Update copyright year (Japanese) |
| `Alerts/AboutDlg.zh-CHS.resx` | Update copyright year (Chinese) |
| All `.resx` files | Find-replace "Skyline-daily" → "Skyline" (saves localization work) |
| `Jamfile.jam` (master cherry-pick only) | Bump `SKYLINE_YEAR` to match new release (e.g., 25→26) |

**Phase 2 — Release branch only** (NOT cherry-picked to master):

| File | Change |
|------|--------|
| `Jamfile.jam` | Set `SKYLINE_ORDINAL : 1`, `SKYLINE_BRANCH : 0` |
| `Skyline.csproj` | Product name "Skyline-daily" → "Skyline", update `ApplicationVersion` |
| `Executables/Installer/FileList64-template.txt` | "Skyline-daily" → "Skyline" |
| Other project files | Find-in-Files `*.*` for remaining "Skyline-daily" (skip items marked keep) |
| `Skyline.ico` | Overwrite with `Skyline_Release.ico` (release icon) |
| `Resources/Skyline.bmp` | Overwrite with `Resources/Skyline_Release.bmp` (About box image) |

## Release Folder Setup

Each major release uses a dedicated folder (e.g., `skyline_26_1` in your project root). This keeps release work separate from ongoing master development and maintains isolated build configurations.

**Folder naming convention**: `skyline_YY_N` (e.g., `skyline_26_1`, `skyline_25_1`) as a sibling to `pwiz/` and `ai/`

### Why Separate Folders?

- **Master stays development-ready**: Your `pwiz` checkout remains on master for ongoing work
- **Isolated build artifacts**: Each release has its own intermediate files
- **Preserved configuration**: Signing files, publish settings persist per-release
- **Historical reference**: Keep 1-2 previous release folders for debugging old versions

### Setup Steps for New Release Folder

**1. Clone the release branch:**
```bash
cd <your project root>
git clone --branch Skyline/skyline_YY_N https://github.com/ProteoWizard/pwiz.git skyline_YY_N
```

**2. Create build batch files** (required - contains vendor license agreement):
```bash
# b.bat - base build command
echo 'pwiz_tools\build-apps.bat 64 --i-agree-to-the-vendor-licenses toolset=msvc-14.3 %*' > b.bat

# bs.bat - build Skyline only
echo 'b.bat pwiz_tools\Skyline//Skyline.exe' > bs.bat

# bso.bat - official release build (Skyline + Installer + version check)
cat > bso.bat << 'EOF'
call b.bat pwiz_tools\Skyline//Skyline.exe --official
call b.bat pwiz_tools/Skyline/Executables/Installer//setup.exe --official
pwiz_tools\Skyline\bin\x64\Release\SkylineCmd --version
EOF
```

Note: These files cannot be in the repo because `--i-agree-to-the-vendor-licenses` is a legal acknowledgment each developer must make.

**3. Copy signing files** from previous release folder:
```bash
cp ../skyline_25_1/pwiz_tools/Skyline/SignAfterPublishKey.bat \
   ../skyline_25_1/pwiz_tools/Skyline/SignSimple.bat \
   "../skyline_25_1/pwiz_tools/Skyline/University of Washington (MacCoss Lab).crt" \
   pwiz_tools/Skyline/
```

**4. Copy and edit publish settings** (`.csproj.user`):
```bash
cp ../skyline_25_1/pwiz_tools/Skyline/Skyline.csproj.user pwiz_tools/Skyline/
```

Then edit `PublishUrlHistory` to update the ZIP path version:
- Change: `Skyline-daily-64_25_1_1_xxx` → `Skyline-daily-64_26_0_9_004`
- The ClickOnce path (T: drive) stays the same

Note: The third position matches the version branch type (1=daily, 9=feature complete, 0=release).

This is faster than navigating the VS Publish UI to create the folder.

**5. First build** to populate intermediate files:
```bash
clean.bat && bso.bat
```

### Transitioning from Previous Release

When starting FEATURE COMPLETE, set up the new release folder **before** making version changes:

1. Create `skyline_YY_N` in your project root as described above
2. Do all release work from the new folder
3. Keep `pwiz` on master for development

This way, your `pwiz` checkout is always ready for the next daily release after the major release.

## Release Workflows

### Skyline-daily (beta)

**Branch: `master` (.NET 10). Built, signed, published and tagged by TeamCity, from
Skyline-daily 26.1.2.365 (2027-01-01) on.** A release is two clicks by the developer:
"Skyline - Build installers", then "Skyline - Release". No release machine and no `daily`
clone are needed: the session that runs the release can be on any machine that reaches
TeamCity, GitHub and skyline.ms. The history is in
`TODO-20261201_net10_first_daily_release.md` (the first .NET 10 release, built on a
developer machine) and `TODO-20261220_release_manifest_and_cli_updates.md` (the TeamCity release
and the release manifest).

**Version**: `26.1.2.DDD`, computed by `pwiz_tools/Skyline/SkylineVersion.targets` from the
HEAD commit date. There is **no version bump commit** on master: the release is the commit
TeamCity builds, and DDD is that commit's day of year, counted on from 2026 (a commit of
2027-01-01 is 366). Two commits of the same day share a version; the release manifest tells
them apart by commit, and the second one published carries its short hash in its file names
and tag.

**Where a release lives** (do not change one side without the other: every installed copy
has its folder compiled in as the `InstallUrl` application setting):

| Item | Value |
|---|---|
| Download folder | `https://skyline.ms/_webdav/home/software/Skyline/daily/installers/%40files/`, anonymous read; its `test/` subfolder takes test releases |
| Installer | `Skyline-daily-Setup-<version>.exe` (carries the .NET runtime) |
| Other files | `Skyline-daily-NoNetRuntime-Setup-<version>.exe`, `Skyline-daily-<version>.zip`, `Skyline-daily-NoNetRuntime-<version>.zip`, and the Linux SkylineCmd zip |
| Release manifest | `Skyline-daily.json`: the current version and commit, and every release still in the folder with each file's kind, size and SHA-256 |
| Install page | wiki page `default` in `/home/software/Skyline/daily`. It reads the manifest, so a release needs **no edit** to it |
| Archive | the artifacts of the "Skyline - Release" build, kept for good |
| Old folder | `https://skyline.ms/software/Skyline-daily-net10/` = `\\skyline\data\www\site\skyline.ms\html\software\Skyline-daily-net10\`. See "The bridge" |

**The Release click is the switch.** "Skyline - Release" uploads the files and then replaces
`Skyline-daily.json`, and from that moment installed copies, the install page and
`SkylineDailyCmd --update` all see the new version. So everything that used to happen between
upload and manifest now happens **between the two clicks**, on the build's artifacts or on a
test release. A bad release is taken back with `Publish-InstallerRelease.ps1 -Mode Withdraw`,
which puts the manifest back on the newest release still listed; nothing published is ever
renamed or replaced.

**What each party does.** TeamCity holds the signing key (only MacCoss TeamCity Agent 1 has
the KeyLocker tools), the skyline.ms upload key and the GitHub token that pushes the tag; no
session and no developer machine has them. The developer clicks the two configs. Claude
chooses the commit with the developer, drafts the notes, checks the build before the release
and the published files after it, makes the bridge copy, posts the announcement and prepares
the email, each on the developer's word.

**Workflow** (26.1.2.365, 2027-01-01):

1. **Choose the commit.** "Skyline - Build installers" builds the head of master at the
   moment of the click, so look first at what that is and whether it is green:
   `search_builds_by_revision(<full sha>)` lists every TeamCity build of the commit. All the
   commit-triggered configs should be SUCCESS; the nightly perf and tutorial run, when the
   commit has one, is worth waiting for. Look at what merged since the last release.
2. **Release notes**: commits since the last `Skyline-daily-*` tag
   (`git describe --tags --abbrev=0 --match 'Skyline-daily-*' origin/master`). See "Generating
   Skyline-daily Release Notes". Master carries Osprey and ProteoWizard commits too
   (`osprey:`, `pwiz:` prefixes): Osprey's own changes are not Skyline-daily news, and a
   `pwiz:` commit is only when a Skyline user would see it. A feature an official build hides
   (`Install.ShowUnreleasedFeatures`, as Osprey search is until it is released) is not news
   either. AI Connector features already announced through the Tool Store are not repeated.
3. **Build** (the developer): "Skyline - Build installers" on master with **Release
   candidate** and **Sign** checked. About 7 minutes on Agent 1. Without "Release candidate"
   the build is a test build (`Skyline-daily-test`, its own install folder and the `test/`
   update folder), which can only ever be a test release.
4. **Check the build** before anyone clicks Release. Download the artifacts zip (about
   500 MB; ask first) into a new empty folder under the test data area. The session can fetch
   it itself from `<TeamCity>/app/rest/builds/id:<build id>/artifacts/archived` with the token
   the TeamCity MCP is configured with, read from its file and never printed, so the
   developer need not be at the machine. Then read `release-info.json`:
   - `product` is `Skyline-daily`, `version` is the expected one, and `commit` is the commit
     from step 1 (master may have moved between the look and the click);
   - `installUrl` is the download folder above and does not end in `/test`;
   - every file is listed with a SHA-256 that matches the file, and a `Valid` University of
     Washington signature on both Setup programs (`Get-AuthenticodeSignature`);
   - the five files are there: two Setup programs, two Windows zips, the Linux zip.
   The developer can install from these files now (Windows Sandbox is a clean machine with no
   .NET runtime). To try the update itself, make a test release first: "Skyline - Release"
   with **Test release** checked publishes any build to `test/`, and the
   `install-daily-test` page in `/home/software/Skyline-dev-private` offers it.
5. **Release** (the developer): "Skyline - Release" with the build id of step 4 (the number in
   the build page's address, not the build number). It checks the files against
   `release-info.json` and their signatures again, uploads them, replaces the manifest, tags
   the commit `Skyline-daily-<version>` on GitHub and keeps the files as its own artifacts.
   It refuses a build that is unsigned, personal, or not from master or a release branch.
   Both configs run only on Agent 1. When Agent 1 is in the middle of a test run the click
   waits in the queue, for 45 minutes on 2027-01-01: "the release is complete" is only true
   once the build says `Released Skyline-daily-<version>`, so read its state before step 6.
6. **Check the release**: `list_files` on `/home/software/Skyline/daily/installers` shows the
   five files and the manifest; fetch `Skyline-daily.json` anonymously and confirm `version`
   and `commit`; compare each file's size and SHA-256 in the manifest with `release-info.json`;
   `git ls-remote --tags origin Skyline-daily-<version>` names the released commit. Then look
   at the install page: it should offer the new version and list the earlier ones under
   Archive. The Skyline-daily folder needs a sign-in, so an anonymous fetch of the page gets
   the login page; the developer looks at it, or use a signed-in browser. The download folder
   itself is anonymous.
7. **The bridge** (while it is needed, see below): copy the two Setup programs to the old
   folder, then write its one-line manifest. Each write to that folder is published to users,
   so each needs the developer's word.
8. **AI Connector**: if `SkylineAiConnector.zip` on master is newer than the Tool Store's,
   publish it (see "AI Connector ZIP and the Tool Store").
9. **Announce on skyline.ms**: `post_announcement` to `/home/software/Skyline/daily`. This no
   longer sends email; it adds the entry to the release notes list. Generate the MailChimp
   HTML from the same notes file now (see "Step 4: MailChimp email") so it is ready.
10. **Docker**: run **Publish Docker image (Skyline-daily)**, the master config.
    (**Skyline-release-daily** was for the 4.7.2 line.) It publishes the **last successful**
    master container build, which is the released commit only if master has not moved and
    that build was green; check its revision first and tell the developer when it differs.
    The version checks can be run before the publish on the container build's own artifact:
    download `pwiz-skyline-i-agree-to-the-vendor-licenses.tbz2` from the build, `docker load`
    it (Docker Desktop in Linux mode) and run `wine SkylineCmd --version` and
    `wine msconvert --help` (msconvert has no `--version`; its release line ends the help).
11. **MailChimp, last**: the developer sends it once the release and the bridge are both up,
    so nobody reads "restart to update" before the update is offered. Confirm receipt at the
    test address.

**The bridge from `Skyline-daily-net10`.** Two groups of installed copies still read the old
folder: Skyline-daily 26.1.2.342 and .343, built on a developer machine before TeamCity made
releases, and ClickOnce Skyline-daily 26.1.1.340, which hands its users to the .NET 10
installer there. Both read only `version` from `Skyline-daily.json` in that folder, download
`Skyline-daily-Setup-<version>.exe` (or the `NoNetRuntime` one) from the same folder, and run
it once its signature is the University of Washington's. What they install has the new
folder compiled in, so each copy crosses once and never reads the old folder again.

The old folder is a web server directory on `\\skyline\data`, which a TeamCity agent cannot
reach without a domain account of its own; it was set up for a developer machine that maps
the share with the developer's own rights (`T:` on SKYLINE-DEV6, BRENDANX-UW25 and
BRENDANX-UW6). So the bridge is a copy by hand, after step 6:

1. Copy `Skyline-daily-Setup-<version>.exe` and `Skyline-daily-NoNetRuntime-Setup-<version>.exe`
   from the checked artifacts to the old folder. Compare SHA-256 with `release-info.json`, and
   fetch each anonymously (`curl -sI`, expect 200 and the right `Content-Length`).
2. Write `Skyline-daily.json` there as `{ "version": "<version>" }`, then fetch it
   anonymously. This is the moment those copies are offered the release.

The zips are not copied: nothing reads them from there, and the install page links to the
new folder. The copy need not be repeated for every release (a copy that crosses to any
TeamCity release gets the rest from the new folder), but a release left there for long is
an extra update for everyone who crosses late, so repeat it while the download counts show
copies still crossing. Retire the folder when they stop.

**Fixing a release candidate.** When a candidate fails, the fix is a pull request like any
other: it merges to master, and the next candidate is built from the new head. A test build
of the pull request's branch ("Skyline - Build installers" on `pull/<N>`, without "Release
candidate") lets the developer try the fix installed before it merges.

**A release by hand** is still possible on a provisioned machine (BRENDANX-UW25:
`ai/scripts/Skyline/Build-SkylineRelease.ps1` in a `daily` clone, with the KeyLocker tools),
and 26.1.2.342 and .343 were made that way. It is the fallback for a TeamCity outage, not
the process, and what it builds would have to be published by hand as well.

### Skyline-daily (FEATURE COMPLETE)

Pre-release stabilization period before official release.

**Key concepts:**
- **Release branch** (`Skyline/skyline_YY_N`): All FEATURE COMPLETE releases come from here
- **Master is release-frozen**: No Skyline-daily releases from master during this period
- **Master is development-open**: PRs merge freely, new features accumulate for next cycle
- **Version stays at 25.x on master**: Cannot update to 26.x until MAJOR release (see "Version-Format-Schema Dependency" below)

**Strategic goal**: By major release day, master has exciting new work. Release 26.1.0 (major) and 26.1.1 (daily) on the same day so Skyline-daily users see 26.1.1 as an upgrade with new features and stay on the daily track, rather than switching to nearly-identical 26.1.0.

**Pre-branch preparation**: FEATURE COMPLETE also means **UI Freeze**. In the days before creating the release branch:

- **Finalize tutorial screenshots**: Run automated screenshot capture and verify all screenshots look presentable with the final UI. This is a critical reality check before branching.
- **Finalize localized .resx files**: Run `FinalizeResxFiles` target to update .ja and .zh-CHS .resx files, adding comments for strings added since last release:
  ```cmd
  quickbuild pwiz_tools/Skyline/Executables/DevTools/ResourcesOrganizer//FinalizeResxFiles
  ```
  This uses `Translation/LastReleaseResources.db` as the baseline. Commit the updated .resx files to master before branching.
- **Hold back non-release PRs**: Developers should hold back PRs not triaged for this release (prevents exclusion work after branch creation)
- **Set up release folder**: See "Release Folder Setup" section above

**Workflow**:

1. **Create release branch** from master: `Skyline/skyline_YY_N`

   Then pin the Osprey package on the branch (step 6 of the release workflow's Phase 1 below):
   FEATURE COMPLETE builds install the pinned package, where master dailies follow the last
   successful Osprey build.

2. **Copy tutorials for the new version** (can do immediately after branch creation):
   ```cmd
   xcopy /E /I <release folder>\pwiz_tools\Skyline\Documentation\Tutorials T:\www\site\skyline.ms\html\tutorials\26-0-9
   ```

   This copies the tutorial HTML to a versioned directory on the web server (same T: drive used for ClickOnce publishing).
   The `tutorial.js` update to show the `[html 26.0.9]` link happens later (step 15).

3. **Generate translation CSV files** and send to translators (time-sensitive):
   ```cmd
   cd <release folder>
   b.bat pwiz_tools/Skyline/Executables/DevTools/ResourcesOrganizer//GenerateLocalizationCsvFiles
   ```

   This creates `localization.ja.csv` and `localization.zh-CHS.csv` in `pwiz_tools\Skyline\Translation\Scratch\` containing strings needing translation. The CSV files include:
   - **Name**: Resource key (empty for consolidated entries shared across files)
   - **English**: The English text to translate
   - **Translation**: Empty column for translators to fill in
   - **Issue**: Any localization issues (e.g., "English text changed", "Inconsistent translation")
   - **FileCount/File**: Source .resx file(s) for context

   Send these to Japanese and Chinese translators immediately - translation time often determines release schedule.

   **When translations come back**, import them on the release branch:
   ```cmd
   cd <release folder>
   # Place translated CSVs in pwiz_tools\Skyline\Translation\Scratch\
   # (keeping same filenames: localization.ja.csv, localization.zh-CHS.csv)
   b.bat pwiz_tools/Skyline/Executables/DevTools/ResourcesOrganizer//ImportLocalizationCsvFiles
   ```

   This imports translations into the .resx files and extracts the updated files. Verify the import succeeded by checking:
   - Build log shows "changed X/Y matching records in resx files"
   - Build ends with "SUCCESS"

   Commit the updated .resx files to the release branch, then merge to master (translations are one of the things that flow from release branch back to master, unlike release-only changes like renaming Skyline-daily to Skyline).

   See `pwiz_tools/Skyline/Executables/DevTools/ResourcesOrganizer/README.md` for detailed ResourcesOrganizer documentation.

4. **Update cherry-pick workflow** in `.github/workflows/cherrypick-pr-to-release.yml`:
   - Change `pr_branch: 'Skyline/skyline_YY_N'` to the new branch name
   - Commit to master so the "Cherry pick to release" label works for the new branch

5. **Immediately notify dev team** (don't wait until end of release):

   > I have made and pushed the Skyline/skyline_YY_N release branch. Everyone needs to
   > consider whether a merge to master needs to be cherry-picked to the release branch
   > starting now. Use the "Cherry pick to release" label on PRs to automate this.
   > Also, master is now open for YY.N+1 development.
   >
   > Congratulations on reaching feature complete!

   This is time-sensitive: developers merging to master need to know immediately so they
   can use the cherry-pick label. Delayed notification causes manual cherry-pick work.

6. **Update TeamCity** to point to new release branch (do this immediately so commits trigger builds):
   - Go to: [ProteoWizard Project Parameters](https://teamcity.labkey.org/admin/editProject.html?projectId=ProteoWizard&tab=projectParams)
   - Update the release branch parameter to the new branch name (e.g., `skyline_26_1`)
   - This single parameter controls all release branch build configurations including Docker

   **Verify** all build configurations have transitioned to the new branch:
   - Core Windows x86_64 (Skyline release branch)
   - Skyline Release Branch x86_64
   - Skyline Release Branch Code Inspection
   - Skyline Release Perf and Tutorial tests
   - Skyline release TestConnected tests
   - ProteoWizard and Skyline (release branch) Docker container (Wine x86_64) - **Docker image build**

   Note: These configs appear in 3 separate alphabetical sections (Core..., ProteoWizard..., Skyline...)
   so they don't cluster together when scrolling through TeamCity.

   Check that each configuration shows a queued or running build for the new branch.

7. **Calculate the version** for today's commit date:
   ```
   DDD = (year - SKYLINE_YEAR) * 365 + day_of_year
   Example: Jan 4, 2026 with SKYLINE_YEAR=26 → DDD = (26-26)*365 + 4 = 004
   ```

8. **Set version on release branch** in both files (single commit):

   **Jamfile.jam**:
   ```jam
   constant SKYLINE_YEAR : 26 ;
   constant SKYLINE_ORDINAL : 0 ;   # Not yet released
   constant SKYLINE_BRANCH : 9 ;    # Feature complete
   ```

   **Skyline.csproj**:
   ```xml
   <ApplicationRevision>004</ApplicationRevision>
   <ApplicationVersion>26.0.9.004</ApplicationVersion>
   ```

   Note: `ApplicationRevision` is zero-padded to **3 digits** to match the DDD
   portion of `ApplicationVersion` (e.g., Jan 1 → `001`, Apr 7 → `097`). This
   is the convention in the file's commit history — follow it.

   **WARNING**: Never commit `<SignManifests>true</SignManifests>`. This requires
   special certificate configuration and would break builds on other machines.
   Always revert this line before committing.

9. **DO NOT update master version yet**:

   Master stays at its current version (e.g., 25.1.1) during FEATURE COMPLETE.
   The version cannot be updated to 26.x until the MAJOR release because:
   - `DocumentFormat.CURRENT` must match the version (see "Version-Format-Schema Dependency")
   - Format updates require creating a new XSD schema file
   - Tests enforce this constraint and will fail if version/format mismatch

   Master version is updated during the MAJOR release workflow, not here.

10. **Build and test** from release branch (`clean.bat` + `bso.bat`)

   **IMPORTANT**: Verify you are building a **Release** build, not Debug. Developers often
   work with Debug builds. Double-check this before running tests - you want tests running
   against the Release build that will be published.

   **Troubleshooting**: If build fails with file lock errors on DLLs, check for leftover
   Docker Desktop containers from testing. Stop any remaining containers manually before
   rebuilding. (Most containers exit automatically, but occasionally some hold file locks.)

11. **Tag release commit**: `Skyline-daily-26.0.9.004`

12. **Publish installers** (5 steps):

   a. **ClickOnce to website** (Visual Studio Project Properties):

      **Publish tab**:
      - Publishing Folder Location: `T:\www\site\skyline.ms\html\software\Skyline-daily13-64\`
        (T: is mapped to the skyline.ms server through an internal Samba share)
      - Installation Folder URL: `https://skyline.gs.washington.edu/software/Skyline-daily13-64/`
      - Install Mode: "The application is available offline as well (launchable from Start menu)"
      - Publish Version: Set to match build (e.g., 26.0.9.004)
      - "Automatically increment revision with each publish" - **unchecked**

      **Updates button** (Application Updates dialog):
      - "The application should check for updates" - **unchecked**
      - Update location: `https://skyline.gs.washington.edu/software/Skyline-daily13-64/`

      **Signing tab**:
      - "Sign the ClickOnce manifests" - **checked**
      - Certificate: University of Washington (DigiCert, expires 2/28/2027)
      - "Sign the assembly" - **unchecked**

      **CRITICAL — Manifest signing verification**: The "Sign the ClickOnce manifests"
      checkbox in VS corresponds to `<SignManifests>true</SignManifests>` in `Skyline.csproj`.
      Publishing without signing produces unsigned installers that Windows will warn about.

      **Claude can verify before publishing**: Check that signing is enabled:
      ```bash
      grep SignManifests pwiz_tools/Skyline/Skyline.csproj
      # Must show: <SignManifests>true</SignManifests>
      ```

      If it shows `false`, remind the developer to enable it in VS (Signing tab) before
      publishing. After all publishing is complete, the developer must revert it to `false`
      before committing — `SignManifests` requires a certificate that only exists on the
      release machine and would break builds elsewhere.

      Click **Publish Now**

   b. **ZIP to nexus server** (disk publish for disconnected install):

      The ZIP publish also uses manifest signing — the same `SignManifests` setting applies.
      **Do not turn off signing between ClickOnce and ZIP publishes.**

      Change VS Publish settings for disk (no URLs):
      - Publishing Folder Location: `M:\home\brendanx\tools\Skyline-daily\Skyline-daily-64_26_0_9_004\`
        (M: is mapped to the nexus server through an internal Samba share)
      - Installation Folder URL: **empty**
      - Updates > Update location: **empty**

      Click **Publish Now**, then create the ZIP:
      ```powershell
      # From M:\home\brendanx\tools\Skyline-daily\
      Compress-Archive -Path 'Skyline-daily-64_26_0_9_004' -DestinationPath 'Skyline-daily-64_26_0_9_004.zip'
      ```

      **IMPORTANT**: The ZIP must contain the folder as the root entry (not just contents).
      Verify by extracting - should create `Skyline-daily-64_26_0_9_004/` containing `setup.exe`.

   c. **MSI preparation**:
      - Copy `bin\x64\Skyline-daily-26.0.9.004-x86_64.msi` to `M:\home\brendanx\tools\Skyline-daily\`
      - Rename to `Skyline-Daily-Installer-64_26_0_9_004.msi` (historical naming convention)

   d. **Upload to FileContent** (automated via MCP):
      ```python
      # Upload ZIP
      upload_file(
          local_file_path="M:/home/brendanx/tools/Skyline-daily/Skyline-daily-64_26_0_9_004.zip",
          container_path="/home/software/Skyline/daily"
      )

      # Upload MSI
      upload_file(
          local_file_path="M:/home/brendanx/tools/Skyline-daily/Skyline-Daily-Installer-64_26_0_9_004.msi",
          container_path="/home/software/Skyline/daily"
      )
      ```

      Verify uploads with `list_files(container_path="/home/software/Skyline/daily")`.

   e. **Update wiki download pages** (automated via MCP):

      Fetch current pages, update the download URL version, then update:
      ```python
      # Get current page content
      get_wiki_page("install-disconnected-64", container_path="/home/software/Skyline/daily")
      get_wiki_page("install-administrator-64", container_path="/home/software/Skyline/daily")

      # Update pages with new version (change _004 to _021 etc. in download URLs)
      update_wiki_page("install-disconnected-64", container_path="/home/software/Skyline/daily", body_file="ai/.tmp/wiki-page-updated.html")
      update_wiki_page("install-administrator-64", container_path="/home/software/Skyline/daily", body_file="ai/.tmp/wiki-page-updated.html")
      ```

   f. **VERIFY downloads before proceeding**:

      **This step is critical** - verify the uploads and wiki updates worked correctly:

      1. Open both wiki pages in a web browser:
         - https://skyline.ms/home/software/Skyline/daily/wiki-page.view?name=install-disconnected-64
         - https://skyline.ms/home/software/Skyline/daily/wiki-page.view?name=install-administrator-64

      2. Click "I Agree" and then "Download" on each page

      3. Verify both files download successfully and are the correct size

      Only proceed to Docker deployment after confirming downloads work.

   g. **Turn off manifest signing** after all publishing is complete:

      Uncheck "Sign the ClickOnce manifests" in VS (Signing tab) so that
      `<SignManifests>false</SignManifests>` is restored in `Skyline.csproj`.
      **Claude should remind the developer** and verify:
      ```bash
      grep SignManifests pwiz_tools/Skyline/Skyline.csproj
      # Must show: <SignManifests>false</SignManifests>
      ```
      This setting must never be committed as `true` — it requires a certificate
      that only exists on the release machine and will break all other builds.

13. **Publish Docker image** to DockerHub (see `/home/development/DeployToDockerHub` wiki):

   Three separate TeamCity configs for three release types:

   | Release Type | Deploy Config | Dependency (Docker container build) |
   |---|---|---|
   | **Skyline-daily (master)** | [Publish Docker image (Skyline-daily)](https://teamcity.labkey.org/buildConfiguration/ProteoWizard_ProteoWizardPublishDockerForSkylineDaily) | [Docker container (Wine x86_64)](https://teamcity.labkey.org/viewType.html?buildTypeId=ProteoWizardAndSkylineDockerContainerWineX8664) — master branch |
   | **FEATURE COMPLETE (RC)**, and **Skyline-daily from `Skyline/skyline_26_1_1`** (run on that branch) | [Publish Docker image (Skyline-release-daily)](https://teamcity.labkey.org/buildConfiguration/ProteoWizard_ProteoWizardPublishDockerImageSkylineReleaseDaily) | [Docker container (release branch)](https://teamcity.labkey.org/viewType.html?buildTypeId=ProteoWizard_ProteoWizardAndSkylineReleaseBranchDockerContainerWineX8664) |
   | **Major/Patch release** | [Publish Docker image (Skyline Release Branch)](https://teamcity.labkey.org/viewType.html?buildTypeId=ProteoWizard_ProteoWizardPublishDockerAndSingularityImagesSkylineReleaseBranch) | Same release branch Docker container |

   **Before clicking Deploy**: Verify the dependency Docker container build succeeded with
   the correct commit. The Deploy button publishes from the last successful container build,
   not from a new build.

   **Claude can verify** using the TeamCity MCP (see [mcp/team-city.md](mcp/team-city.md)):
   ```
   # Master branch (Skyline-daily)
   search_builds(build_type_id="ProteoWizardAndSkylineDockerContainerWineX8664", count=3)

   # Release branch (FEATURE COMPLETE, major, patch)
   search_builds(build_type_id="ProteoWizard_ProteoWizardAndSkylineReleaseBranchDockerContainerWineX8664", count=3)
   ```

   - Verify at [DockerHub Tags](https://hub.docker.com/r/proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses/tags) after deployment

   **Verify via API** (Claude can do this automatically):
   ```bash
   curl -s "https://hub.docker.com/v2/repositories/proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses/tags?page_size=5"
   ```
   Look for tag matching `skyline_daily_26.0.9.021-722d843` with recent `last_updated` timestamp.

   **Optional: Test Docker image locally** (requires Docker Desktop in Linux container mode):
   ```bash
   # Pull the new image
   docker pull proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses:skyline_daily_26.0.9.004-7b2495b

   # Verify SkylineCmd works (use MSYS_NO_PATHCONV on Windows Git Bash)
   MSYS_NO_PATHCONV=1 docker run --rm --entrypoint /bin/bash \
     proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses:skyline_daily_26.0.9.004-7b2495b \
     -c "WINEPREFIX=/wineprefix64 wine /wineprefix64/drive_c/pwiz/skyline/SkylineCmd.exe --version"

   # Expected output:
   # Skyline-daily (64-bit : automated build) 26.0.9.004 (7b2495b)
   #     ProteoWizard MSData 3.0.26004
   ```

   Notes:
   - Docker Desktop must be in **Linux container mode** (right-click tray icon to switch)
   - The `MSYS_NO_PATHCONV=1` prefix prevents Git Bash from mangling Linux paths
   - Replace the tag with your actual release version

14. **Post release notes**:

   Two destinations — skyline.ms announcement (automated) and MailChimp email (manual):

   **a. Post to skyline.ms** (automated via MCP):

   After the developer approves the draft release notes (see "Writing Release Notes" below),
   post directly using `post_announcement`:

   ```python
   # Skyline-daily and FEATURE COMPLETE — post to /daily container
   post_announcement(
       title="Skyline-daily 26.0.9.021",
       body_file="ai/.tmp/release-notes-26.0.9.021.md",
       container_path="/home/software/Skyline/daily",
   )
   ```

   Note: Major releases use a different container — see the "Skyline (release)" workflow.

   This posts through LabKey's announcement controller, which sends email notifications
   to subscribers of the container. The body should use Markdown format matching the
   release notes templates below.

   **b. Email via MailChimp** (manual — not yet automated):

   **Email list scope** (both are open signup, opt-in):
   - Major releases → entire active Skyline list (~23,500 users)
   - Skyline-daily releases → beta signup list only (~5,000 users)

   See `/home/development/User Signups` for signup analytics dashboard.

   **MailChimp workflow**:
   - Copy previous release email as template (preserves formatting and font sizes)
   - Replace version numbers in subject and body
   - Replace bullet list with new release notes
   - **Gotcha**: When copying from previous email, carefully remove ALL old content.
     Keeping one bullet to preserve font size can leave stale features at the end.
   - **Send test email to Claude** for review before sending to list. Claude can
     access the test email via Gmail MCP and verify: correct version numbers,
     no leftover content from previous releases, proper attributions, etc.
   - Query previous releases with `query_support_threads(container_path="/home/software/Skyline/daily")`
     to check if features were already announced

15. **Update tutorial.js to show version link** (after first release is published):

   Edit `pwiz_tools/Skyline/Documentation/tutorial.js` on the release branch:
   ```javascript
   var altVersion = '26-0-9';  // Update to match the release version
   ```

   This makes tutorial wiki pages show an `[html 26.0.9]` link to the versioned tutorials
   copied in step 2. Commit and push to the release branch.

16. Continue stabilization on release branch, daily development on master

**Why version calculation works**: Since versioning is now based on git commit date (not build time), we can calculate the exact version before committing. The tagged commit accurately represents the build.

### Skyline (release)

Official stable release. This transforms the FEATURE COMPLETE release branch into the
official Skyline product (not Skyline-daily). The product name, icon, and install paths
all change. The release goes to the full Skyline user base (~23,500 users).

See also the `release-prep` wiki page in `/home/development` on skyline.ms.

**Key concepts:**
- **Release branch continues**: No new branch — work on the existing `Skyline/skyline_YY_N`
- **Two commit phases**: Some changes cherry-pick to master, others stay release-only
- **Same-day daily release**: After the major release, update master and release 26.1.1 so
  Skyline-daily users see new features accumulated during FEATURE COMPLETE
- **Release branch becomes patch-only**: After the major release, the bar for cherry-picks
  to the release branch goes up — only bug fixes for patch releases

**Workflow**:

#### Phase 1: Pre-release code changes (cherry-pick to both branches)

These changes are needed on **both** the release branch and master. Commit to the release
branch via PR, then cherry-pick to master.

1. **Update DocumentFormat, SkylineVersion, and XSD schema**:

   - `Model/Serialization/DocumentFormat.cs`: Add a new format constant for 26.1, update `CURRENT`
   - `Model/SkylineVersion.cs`: Add `V26_1` to `SupportedForSharing()` list
   - `TestUtil/Schemas/`: Copy the latest schema (e.g., `Skyline_25.11.xsd`) to `Skyline_26.1.xsd`

   See "Version-Format-Schema Dependency" above for why these must stay synchronized.

2. **Update copyright year** in the About box:

   - `Alerts/AboutDlg.resx`: Update "Copyright (c) 2008-20XX" to current year
   - `Alerts/AboutDlg.ja.resx`: Same update for Japanese localization
   - `Alerts/AboutDlg.zh-CHS.resx`: Same update for Chinese localization

3. **Replace "Skyline-daily" assembly references in all RESX files** with "Skyline":

   ```bash
   pwsh -File 'ai/scripts/Skyline/Replace-SkylineDailyResx.ps1' -SkylineDir 'pwiz_tools/Skyline'
   ```

   This replaces `Skyline-daily, Version=XX.X.X.XXX,` with `Skyline, Version=1.0.0.0,`
   in all `.resx` files (excluding `Executables/AutoQC` and `Executables/SharedBatch` which
   have intentional user-facing "Skyline-daily" references). Use `-DryRun` to preview.
   This prevents sending "Skyline-daily" strings to translators. Cherry-picking to master
   means both branches have clean strings.

4. **Commit to release branch via PR**, then cherry-pick to master.

5. **Bump `SKYLINE_YEAR` on the master cherry-pick branch** in Jamfile.jam:

   When Phase 1 sets `DocumentFormat.CURRENT` to the new release version (e.g., 26.1),
   master's Jamfile must also advance so `TestDocumentFormatCurrent` passes. This test
   asserts that `DocumentFormat.CURRENT` matches the Skyline version derived from the
   Jamfile. On master, change only `SKYLINE_YEAR` — leave `ORDINAL` and `BRANCH` as-is:
   ```jam
   constant SKYLINE_YEAR : 26 ;      # Was 25 — advance to match DocumentFormat 26.1
   constant SKYLINE_ORDINAL : 1 ;    # Keep existing value
   constant SKYLINE_BRANCH : 1 ;     # Keep as daily
   ```
   This produces version 26.1.1.DDD on master, which is within 0.1 of DocumentFormat 26.1.

   > **Note**: This effectively moves the Phase 8 Jamfile update forward. Phase 8 no longer
   > needs a separate Jamfile change — it just confirms the daily release is working.

6. **Pin the Osprey package** (release branch; do this when the release branch is cut, so the
   FEATURE COMPLETE dailies install it too):

   Skyline downloads Osprey into its Tools folder the first time a user opens Osprey Search or
   builds a library with the AlphaPeptDeep source: the zip file without a .NET runtime
   (`Osprey-NoNetRuntime-<version>-win-x64.zip`) of an Osprey release on skyline.ms, found in the
   release folder's `Osprey.json`, checked against the SHA-256 listed there, and run on the .NET
   runtime Skyline has (`OspreyPackage`). Which release depends on the build
   (`OspreyHelpers.UsesPinnedPackage`): a release (Build 0) and the FEATURE COMPLETE dailies
   (Build 9) install the pinned version; master dailies and developer builds take the newest
   release, and offer a newer one once in a session, so nothing is updated by hand during
   development. An Osprey a user registered under Settings > Search Tools is left alone.

   - Choose the Osprey release to ship: one published by the "Osprey Release" TeamCity config
     from the branch commit, with its tests and the Osprey Perf/Regression gate green.
   - Set `OSPREY_VERSION` in `pwiz_tools/Skyline/SkylineCore/Model/Lib/OspreyHelpers.cs` to that
     release's version. The release must stay listed in `Osprey.json`: a release withdrawn from
     the folder can no longer be downloaded by the Skyline release that pins it.
   - Commit on the release branch; cherry-pick to master like the rest of Phase 1, so master
     carries the last shipped pin even though its own builds do not use it.

   To try Skyline against a test release, set `OSPREY_INSTALL_URL` to the Osprey `test` folder
   before starting Skyline; Osprey's own update check follows the same variable.

#### Phase 2: Release-only changes (release branch only — NOT cherry-picked to master)

These changes transform the product from Skyline-daily to Skyline. They stay on the
release branch permanently — master continues as Skyline-daily.

6. **Set version on release branch** in Jamfile.jam:
   ```jam
   constant SKYLINE_YEAR : 26 ;
   constant SKYLINE_ORDINAL : 1 ;   # First official release
   constant SKYLINE_BRANCH : 0 ;    # Release
   ```

7. **Product rename — Find-in-Files "Skyline-daily" → "Skyline"** across the project tree:

   Key files to check:
   - `Skyline.csproj` — product name, assembly name
   - `Executables/Installer/FileList64-template.txt`
   - Any other occurrences found by searching `*.*` (use Notepad++ for thorough sweep)
   - **Skip** items intentionally marked as "keep" (references to the daily product concept)

8. **Swap the application icon and About box image**:
   - Copy `Skyline_Release.ico` over `Skyline.ico` (taskbar/window icon)
   - Copy `Resources/Skyline_Release.bmp` over `Resources/Skyline.bmp` (Help > About image)

   Both `Skyline.ico` and `Resources/Skyline.bmp` are normally identical to their
   `_Daily` variants (red "daily" banner and white arrow on red background). For
   release, they get replaced with the `_Release` variants (clean skyline image).

9. **Update version in Skyline.csproj**:
   ```xml
   <ApplicationRevision>DDD</ApplicationRevision>
   <ApplicationVersion>26.1.0.DDD</ApplicationVersion>
   ```

   Calculate DDD from the planned commit date:
   ```
   DDD = (year_2digit - SKYLINE_YEAR) * 365 + day_of_year
   ```

   **WARNING**: Never commit `<SignManifests>true</SignManifests>`. Always revert this line.

10. **Update publish settings** in `Skyline.csproj.user`:
   - ClickOnce path: `T:\www\site\skyline.ms\html\software\Skyline-release-64_26_1\`
   - Installation URL: `https://skyline.gs.washington.edu/software/Skyline-release-64_26_1/`

#### Phase 3: Build, test, verify

11. **Build**: `clean.bat && bso.bat` from the release folder (e.g., `skyline_26_1`)

    **IMPORTANT**: Verify this is a **Release** build, not Debug.

    Verify version: `pwiz_tools\Skyline\bin\x64\Release\SkylineCmd --version`
    should show `Skyline (64-bit) 26.1.0.DDD` (note: "Skyline" not "Skyline-daily").

12. **Test installation with upgrade from previous version**:
    - Install the previous release (e.g., Skyline 25.1)
    - Upgrade to the new 26.1 build
    - Verify the upgrade completes successfully
    - **Test Koina connection** — make sure it connects after upgrade

13. **Commit** all release-only changes to the release branch via PR.
    **DO NOT cherry-pick to master.** These changes (product rename, icon, version) are
    release-branch-specific.

14. **Tag the release**:
    ```bash
    git tag Skyline-26.1.0.DDD
    git push origin Skyline-26.1.0.DDD
    ```
    Note: Official releases use `Skyline-` prefix (no "daily").

#### Phase 4: Publish installers

Major release installers use **different paths** than Skyline-daily:
- ClickOnce goes to `Skyline-release-64_YY_N` (not `Skyline-daily13-64`)
- ZIP/MSI go to `M:\home\brendanx\tools\Skyline\` (not `Skyline-daily\`)
- Uploads go to `/home/software/Skyline` container (not `/home/software/Skyline/daily`)
- File names use `Skyline-64_` prefix (not `Skyline-daily-64_`)

15. **ClickOnce to website** (Visual Studio Project Properties):

    **Publish tab**:
    - Publishing Folder Location: `T:\www\site\skyline.ms\html\software\Skyline-release-64_26_1\`
      (this directory must be created — it's a new folder for each major version)
    - Installation Folder URL: `https://skyline.gs.washington.edu/software/Skyline-release-64_26_1/`
    - Install Mode: "The application is available offline as well (launchable from Start menu)"
    - Publish Version: Set to match build (e.g., 26.1.0.DDD)
    - "Automatically increment revision with each publish" — **unchecked**

    **Updates button** (Application Updates dialog):
    - "The application should check for updates" — **unchecked**
    - Update location: `https://skyline.gs.washington.edu/software/Skyline-release-64_26_1/`

    **Signing tab**:
    - "Sign the ClickOnce manifests" — **checked**
    - Certificate: University of Washington (DigiCert, expires 2/28/2027)
    - "Sign the assembly" — **unchecked**

    Click **Publish Now**

16. **ZIP to nexus server** (disk publish for disconnected install):

    Change VS Publish settings for disk (no URLs):
    - Publishing Folder Location: `M:\home\brendanx\tools\Skyline\Skyline-64_26_1_0_DDD\`
    - Installation Folder URL: **empty**
    - Updates > Update location: **empty**

    Click **Publish Now**, then create the ZIP:
    ```powershell
    # From M:\home\brendanx\tools\Skyline\
    Compress-Archive -Path 'Skyline-64_26_1_0_DDD' -DestinationPath 'Skyline-64_26_1_0_DDD.zip'
    ```

    **IMPORTANT**: The ZIP must contain the folder as the root entry (not just contents).

17. **MSI preparation**:
    - Copy `bin\x64\Skyline-26.1.0.DDD-x86_64.msi` to `M:\home\brendanx\tools\Skyline\`
    - Rename to `Skyline-Installer-64_26_1_0_DDD.msi`

18. **Upload to FileContent** (automated via MCP):
    ```python
    # Upload ZIP — note: /home/software/Skyline (not /daily)
    upload_file(
        local_file_path="M:/home/brendanx/tools/Skyline/Skyline-64_26_1_0_DDD.zip",
        container_path="/home/software/Skyline",
        subfolder="installers"
    )

    # Upload MSI
    upload_file(
        local_file_path="M:/home/brendanx/tools/Skyline/Skyline-Installer-64_26_1_0_DDD.msi",
        container_path="/home/software/Skyline",
        subfolder="installers"
    )
    ```

    Verify uploads with `list_files(container_path="/home/software/Skyline", subfolder="installers")`.

19. **Update wiki download pages** in `/home/software/Skyline` (automated via MCP):

    Two pages need updating:
    ```python
    # ZIP download page
    get_wiki_page("install-64-disconnected", container_path="/home/software/Skyline")
    # Update: title to "Skyline 26.1", download URL to new ZIP, add 25.1 to archive list
    update_wiki_page("install-64-disconnected", container_path="/home/software/Skyline", body_file="ai/.tmp/wiki-page-updated.html")

    # MSI download page
    get_wiki_page("install-administator-64", container_path="/home/software/Skyline")
    # Update: title to "Skyline 26.1", download URL to new MSI
    update_wiki_page("install-administator-64", container_path="/home/software/Skyline", body_file="ai/.tmp/wiki-page-updated.html")
    ```

20. **VERIFY downloads** before proceeding:

    1. Open both wiki pages in a browser
    2. Click "I Agree" and then "Download"
    3. Verify both files download successfully and are the correct size

#### Phase 5: Docker

21. **Deploy Docker image** via TeamCity:
    - Use [Skyline Release Branch publish](https://teamcity.labkey.org/viewType.html?buildTypeId=ProteoWizard_ProteoWizardPublishDockerAndSingularityImagesSkylineReleaseBranch) (not the daily one)
    - First verify the release branch Docker container build succeeded (in TeamCity UI or via MCP):
      ```
      search_builds(build_type_id="ProteoWizard_ProteoWizardAndSkylineReleaseBranchDockerContainerWineX8664", count=3)
      ```
    - Verify at [DockerHub Tags](https://hub.docker.com/r/proteowizard/pwiz-skyline-i-agree-to-the-vendor-licenses/tags)

#### Phase 6: Website and wiki updates

22. **Create new install page** `SkylineInstall_64_26-1`:
    - Copy content from the previous version's page (`SkylineInstall_64_25-1`)
    - Update all version references (25.1 → 26.1)
    - Update the ClickOnce install URL to the new `Skyline-release-64_26_1` path

    **GOTCHA — Infinite refresh loop**: The install page contains JavaScript that
    redirects to itself (e.g., `SkylineInstall_64_26-1&submit=false`). If you rename
    the page but don't update the JavaScript self-references, the page enters an
    infinite refresh loop. Search for ALL occurrences of the old version in the page
    body — there are typically 5 references: 3 `SkylineInstall_64_` links and
    2 `Skyline-release-64_` ClickOnce paths.

23. **Update the `default` (homepage) wiki page** in `/home/software/Skyline`:
    - Change install button link from `SkylineInstall_64_25-1` to `SkylineInstall_64_26-1`
    - Change button text (e.g., "Skyline 25.1 - 64 bit" → "Skyline 26.1")

24. **Update short URL redirects**:
    - `skyline64.url` must redirect to the new install page (`SkylineInstall_64_26-1`)
    - Check for any other short URLs containing old version numbers

25. **Tutorial versioning**:
    - Copy tutorials to release directory on the web server:
      ```cmd
      xcopy /E /I <release folder>\pwiz_tools\Skyline\Documentation\Tutorials T:\www\site\skyline.ms\html\tutorials\26-1
      ```
    - Update `pwiz_tools/Skyline/Documentation/tutorial.js` on the release branch:
      ```javascript
      var tutorialVersion = '26-1';         // New stable release
      var tutorialAltVersion = '';           // Clear pre-release (no more 26-0-9)
      ```

26. **Update Release Notes wiki page** (`Release Notes` in `/home/software/Skyline`):
    - Add "Skyline v26.1" section at the top with the full feature list

#### Phase 7: Announcements (before first post-release daily)

The release email goes out **before** updating master for the first post-release
Skyline-daily. This ensures the major release announcement is the first thing users see.

27. **Generate major release notes** — see "Generating Major Release Notes" below.
    This aggregates all Skyline-daily announcements since the last major release,
    removes attribution and cycle-internal fixes, and reorganizes by importance.

28. **Post to skyline.ms** (automated via MCP):
    ```python
    # Major releases go to /releases container (NOT /daily)
    post_announcement(
        title="Skyline 26.1 Release",
        body_file="ai/.tmp/release-notes-26.1.0.057.md",
        container_path="/home/software/Skyline/releases",
    )
    ```

29. **Update Release Notes wiki page** (`Release Notes` in `/home/software/Skyline`):
    Add a "Skyline v26.1 Released on MM/DD/YYYY" section at the top.

30. **MailChimp email** to the full Skyline list (~23,500 users):
    - Major releases go to the **entire** Skyline list (not just the beta list)
    - Copy previous major release email as template
    - See MailChimp workflow in the Release Notes section below
    - See "Release Notes Templates" for the major release template

#### Phase 8: Master branch update and first Skyline-daily

31. **Verify master Jamfile is already at 26.1.1**: The Phase 1 cherry-pick to master
    included bumping `SKYLINE_YEAR` (see Phase 1 step 5), so master should already be
    producing version 26.1.1.DDD. Confirm with `gh pr checks` that the cherry-pick PR
    passed all CI checks.

32. **First Skyline-daily 26.1.1.DDD** releases from master via the normal nightly build
    process. This should happen on the same day as the major release so Skyline-daily users
    see 26.1.1 as an upgrade containing new features accumulated during FEATURE COMPLETE,
    rather than switching to the nearly-identical 26.1.0.

    After this point:
    - **Master** continues as the Skyline-daily development branch (26.1.1.DDD)
    - **Release branch** is used only for patch releases (26.1.0.DDD with new day numbers)
    - The bar for cherry-picks to the release branch goes up — critical bug fixes only

### Skyline (patch)

Bug fixes to an existing stable release. Patches are published from the same release
branch using the same install paths as the major release.

**Key concepts:**
- **Same branch, same paths**: Patches use the existing `Skyline/skyline_YY_N` branch and
  publish to the same ClickOnce/ZIP/MSI locations as the major release
- **Higher bar**: Only critical bug fixes that affect released users — not new features
- **Cherry-pick from master**: Fixes are typically developed on master first, then
  cherry-picked to the release branch
- **Version stays at BRANCH=0**: Same `SKYLINE_ORDINAL` and `SKYLINE_BRANCH` as the
  major release — only the day number (DDD) changes

**Workflow**:

1. **Cherry-pick or commit fixes** to the release branch
2. **Calculate new version**: Same formula, new day number (e.g., `26.1.0.090`)
3. **Update version** in `Skyline.csproj`:
   ```xml
   <ApplicationRevision>DDD</ApplicationRevision>
   <ApplicationVersion>26.1.0.DDD</ApplicationVersion>
   ```
4. **Build and test**: `clean.bat && bso.bat`
   - Test upgrade from the previous patch (or initial release if first patch)
   - Test Koina connection
5. **Commit and tag**: `Skyline-26.1.0.DDD` (new day number)
6. **Publish installers**: Same paths as the major release (steps 15-20 above)
   - ClickOnce to `T:\...\Skyline-release-64_26_1\` (same folder, overwrites)
   - ZIP/MSI to `M:\...\Skyline\` with new version number
   - Upload to `/home/software/Skyline` container
   - Update `install-64-disconnected` and `install-administator-64` wiki pages
7. **Deploy Docker image** via TeamCity (same config as major release — see Phase 5 above)
8. **Post release notes**: Smaller announcement — typically just the bug fixes
   - Post to `/home/software/Skyline/daily` (and optionally `/releases`)
   - Update the Release Notes wiki page
   - MailChimp email to full Skyline list for significant patches

## Publish Paths Reference

Skyline-daily and Skyline (release) use **different** publish paths, naming conventions,
and skyline.ms containers. This table is the quick reference for which paths to use.

### Inno Setup installers (master, .NET 10)

| Release Type | Download folder (WebDAV on skyline.ms, anonymous read) | Manifest |
|--------------|-------------------|----------|
| Skyline-daily | `https://skyline.ms/_webdav/home/software/Skyline/daily/installers/%40files/` | `Skyline-daily.json` |
| Skyline (release, from 27.1) | `https://skyline.ms/_webdav/home/software/Skyline/installers/%40files/` | `Skyline.json` |
| Osprey | `https://skyline.ms/_webdav/home/software/Osprey/installers/%40files/` | `Osprey.json` |

Each folder is the `InstallUrl` compiled into every installed copy, each has a `test/`
subfolder for test releases, and "Skyline - Release" and "Osprey - Release" on TeamCity are
what write to them. See "Skyline-daily (beta)". The old Skyline-daily folder
`https://skyline.ms/software/Skyline-daily-net10/`
(`\\skyline\data\www\site\skyline.ms\html\software\Skyline-daily-net10\`) is kept current
by hand for the copies that still read it ("The bridge"). The ClickOnce, ZIP and MSI paths
below are for the .NET Framework 4.7.2 lines: Skyline 26.1 patches, and Skyline-daily up to
26.1.1.340.

The Skyline (release) folder is the container `/home/software/Skyline/installers` (created
2027-01-01; guests read, the TeamCity deployment account is Editor, Agents have Edit Without
Delete), laid out like the daily and Osprey ones. Its first reader is the ClickOnce bridge in
the last Skyline 26.1 patch, which checks it for `Skyline.json` and finds nothing until 27.1 is
released there. No master code names it yet: `InstallUrl` and `ProductName` move to it on the
`Skyline/skyline_27_1` branch, when that branch becomes the next release, so that branch's
"Skyline - Release" publishes there. The older ZIP/MSI downloads stay in
`/home/software/Skyline/@files/installers/`.

### ClickOnce (T: drive → skyline.gs.washington.edu)

| Release Type | Folder on T: drive | Installation URL |
|--------------|-------------------|------------------|
| Skyline-daily | `Skyline-daily13-64\` | `https://skyline.gs.washington.edu/software/Skyline-daily13-64/` |
| Skyline (release) | `Skyline-release-64_26_1\` | `https://skyline.gs.washington.edu/software/Skyline-release-64_26_1/` |

Note: Skyline-daily uses a fixed folder name (`Skyline-daily13-64`), while major releases
get a new folder per version (`Skyline-release-64_YY_N`).

### ZIP/MSI (M: drive → nexus server → skyline.ms upload)

| Release Type | Local folder (M:) | Upload container | File prefix |
|--------------|-------------------|-----------------|-------------|
| Skyline-daily | `Skyline-daily\` | `/home/software/Skyline/daily` | `Skyline-daily-64_` / `Skyline-Daily-Installer-64_` |
| Skyline (release) | `Skyline\` | `/home/software/Skyline` (subfolder `installers/`) | `Skyline-64_` / `Skyline-Installer-64_` |

### Wiki download pages

| Release Type | Container | ZIP page | MSI page |
|--------------|-----------|----------|----------|
| Skyline-daily | `/home/software/Skyline/daily` | `install-disconnected-64` | `install-administrator-64` |
| Skyline (release) | `/home/software/Skyline` | `install-64-disconnected` | `install-administator-64` |

Note: The page names differ slightly between daily and release (different word order,
different spelling of "administrator").

## Build Commands

### Pre-Build: Sync Submodules

**Always sync submodules before building a release.** The release folder may have stale
submodule checkouts if commits updated submodule references since the last build.

```bash
git submodule update --init --recursive
```

Without this, you risk building against old versions of Hardklor, BullseyeSharp, or other
submodules — the build will succeed but ship incorrect code.

### AI Connector ZIP and the Tool Store

`SkylineAiConnector.zip` is a **committed artifact**, and publishing it to the Skyline
Tool Store is a **separate act from committing it**. Both belong to the release: skip the
commit and master ships stale; skip the publish and Tool Store users stay on old code
while master looks correct.

```
pwiz_tools/Skyline/Executables/Tools/SkylineMcp/SkylineAiConnector/SkylineAiConnector.zip
```

**Which branch you are on decides how the ZIP gets its version.**
- **master (.NET 10, the 26.1.2 line)** stamps it automatically: `SkylineVersion.targets`
  computes `26.1.2.DDD` from the HEAD commit date, and there is no `Properties/AssemblyInfo.cs`.
  A leftover one from an old jam build breaks the build with duplicate-attribute errors
  (CS0579); delete it. Skip the stamping steps below.
- **`Skyline/skyline_26_1_1` (.NET Framework 4.7.2 line)** still uses the jam-generated
  `AssemblyInfo.cs` files, and everything below applies. Its connector exe is net472 and its
  MCP server net8, so its ZIP needs only the .NET 8 Desktop Runtime; master's ZIP needs .NET
  10 for both. Do not publish a master-built ZIP while Skyline-daily users are on the 4.7.2
  line - it adds a runtime requirement they do not have.

**Rebuild it AFTER the version-bump commit, and stamp `AssemblyInfo.cs` first.** The
ZIP's advertised version is stamped by `PackageToolZip` (`AfterTargets="Build"` in
`SkylineAiConnector.csproj`) from `SkylineAiConnector/Properties/AssemblyInfo.cs` — a
`.gitignore`d file that **only the jam build generates** (`Jamfile.jam`,
`generate-skyline-AssemblyInfo.cs "SkylineAiConnector"`), carrying the version and commit
hash of the checkout at the time of that jam build. Visual Studio does not regenerate it.
So a VS rebuild right after the bump commit compiles fresh binaries but stamps whatever
the LAST jam build left there — at the 2026-09-21 release that was July's
`26.1.1.209-61fa751304`, and the "rebuilt" ZIP advertised `26.1.1.209`.

The ordering problem is that the jam build wants to come LAST: the Skyline binaries and
the Docker image both carry the git hash of the commit they were built from, so the
release commit that is tagged and built must already contain the connector ZIP and its
test pin. The ZIP therefore necessarily carries the hash of the bump commit (its
parent), and something other than the full release build has to stamp `AssemblyInfo.cs`
before the connector is rebuilt. Two ways:

- **Edit the three version lines by hand** to what jam would write for the bump commit:
  `AssemblyVersion` and `AssemblyFileVersion` = `YY.N.B.DDD`,
  `AssemblyInformationalVersion` = `YY.N.B.DDD-<10-char hash>`
  (`git rev-parse --short=10 HEAD`). Touch nothing else in the file — it is ISO-8859 with
  CRLF line endings, so use a byte-preserving edit, not `sed -i` in Git Bash.
  **There are TWO of these files and stamping one is not enough** (`Jamfile.jam` generates
  both, lines 106-107): `SkylineAiConnector/Properties/AssemblyInfo.cs` stamps the ZIP's
  `info.properties`, and `SkylineMcpServer/Properties/AssemblyInfo.cs` stamps the bundled
  `mcp-server/SkylineMcpServer.exe`. `TestSkylineMcp` pins both — `TestToolInstallation`
  checks the manifest and `TestMcpServerEndToEnd` checks the EXE's `FileVersion` — so a
  half-stamped rebuild produces a ZIP whose manifest reads right and whose binary does
  not, and the test fails on the EXE. That cost two rebuild cycles on 2026-09-21.
- **Or run a quick jam build** at the bump commit (`quickbuild.bat -j12 --abbreviate-paths
  pwiz_tools\Skyline//Skyline.exe --official`) before the connector rebuild, and accept
  that the full `clean.bat` + `bso.bat` still runs afterwards at the release commit.

Either way, **verify `Version =` in `tool-inf/info.properties` inside the ZIP before
committing** (`unzip -p SkylineAiConnector.zip tool-inf/info.properties`) — the file
timestamps inside the ZIP say only that it was rebuilt, not what it was stamped with.

**The connector version does not have to equal the Skyline release version.** If the ZIP
commit slips past midnight, its DDD is a day behind the release built the next day —
26.1.1.264 shipped inside the 26.1.1.265 release on 2026-09-22, which is fine: the
connector carries the same code. What must agree is the chain the test and the store
check: ZIP `info.properties` == bundled `SkylineMcpServer.exe` `FileVersion` ==
`EXPECTED_ZIP_VERSION` == the version the Tool Store lists. Do not restamp a committed,
tested ZIP just to make its number match the release.

**Rebuild with the wrapper**, which builds the connector project (not `Skyline.sln`, which
does not include it), restores the MCP server for its nested build, and prints the version
stamped into the ZIP:

```bash
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1' -Target AiConnector -Configuration Release -SourceRoot <checkout> -Summary
```

It works on both the 4.7.2 line (MSBuild) and master (dotnet).

**Update the test pin in the same commit.** `TestSkylineMcp` asserts the ZIP's version
against `EXPECTED_ZIP_VERSION` in `pwiz_tools/Skyline/TestFunctional/SkylineMcpTest.cs`
and fails otherwise — the assertion message gives the value to use. It also diffs the
`[McpServerTool]` names in source against the ZIP's advertised list, so a forgotten
rebuild after adding or renaming a tool fails. Nothing catches a stale
`ChatAppRegistry.cs` / `MainForm.cs`, so rebuild deliberately after touching those.

**Connector steps at each release:**

1. Commit the version bump
2. Stamp `SkylineAiConnector/Properties/AssemblyInfo.cs` for that commit (see above)
3. Rebuild the ZIP with `Build-Skyline.ps1 -Target AiConnector`; check the version it prints
4. Update `EXPECTED_ZIP_VERSION` to the new version
5. Commit the ZIP and the pin together — this is the commit to build and tag
6. Run the full release build (`clean.bat` + `bso.bat`) and tag
7. **Publish the ZIP to the Tool Store**
8. Confirm the store's listed version matches
   `tool-inf/info.properties` in the committed ZIP

> **Why step 7 and step 8 are called out (found 2026-09-20).** At the 2026-07-28 daily
> release the connector was rebuilt as `26.1.1.209` and published to the Tool Store, but
> never committed. Master self-healed a month later when PR #4452 rebuilt and committed
> `26.1.1.232` — nothing was lost from the repository, but that newer build was never
> published. So the Tool Store served July code, without the graph click/zoom and keyboard
> verbs, for a month while master carried the newer ZIP. Neither half of the mismatch is
> visible from the other: comparing the two versions at release time is what catches it.

### Full Release Build

```bash
# Clean build environment
pwiz_tools\Skyline\clean.bat

# Build 64-bit Skyline with all installers
pwiz_tools\Skyline\bso64.bat
```

### Quick Test Build

```bash
# Quick build to verify version
quickbuild.bat -j12 --abbreviate-paths pwiz_tools\Skyline//Skyline.exe --official
```

## Git Tags

### Tag Format

| Release Type | Tag Format | Example |
|--------------|------------|---------|
| Daily (beta) | `Skyline-daily-YY.N.1.DDD` (4.7.2 line) / `Skyline-daily-YY.N.2.DDD` (.NET 10 master) | `Skyline-daily-26.1.2.280` |
| Feature Complete | `Skyline-daily-YY.N.9.DDD` | `Skyline-daily-26.0.9.004` |
| Official Release | `Skyline-YY.N.0.DDD` | `Skyline-26.1.0.045` |

### Creating Tags

A Skyline-daily release from master is tagged by "Skyline - Release" on TeamCity as part of
the release; do not tag it by hand. The 4.7.2 lines are still tagged by hand:

```bash
# Create tag
git tag Skyline-daily-26.0.9.004

# Push tag
git push origin Skyline-daily-26.0.9.004
```

### Finding Tags

```bash
git fetch --tags origin
git tag -l "Skyline-daily-26*"
git show Skyline-daily-26.0.9.004 --no-patch
```

## Release Notes

### Locations

| Type | Location |
|------|----------|
| Major release | skyline.ms wiki: `/home/software/Skyline` → `Release%20Notes` |
| Skyline-daily | skyline.ms announcements: `/home/software/Skyline/daily` |

### Generating Skyline-daily Release Notes

**Step 1: Find commits since last release**

```bash
# Find last Skyline-daily tag
git fetch --tags origin
git tag -l "Skyline-daily-*" --sort=-version:refname | head -1

# Get commits since that tag
git log Skyline-daily-25.1.1.271..HEAD --oneline
```

**Step 2: Convert to user-facing summaries**

Transform developer commit messages into brief (single line) past tense summaries from a **user perspective**.

Every bullet leads with the verb for what the team did, the same set as commit titles
(see "Tense" in `version-control-guide.md`): **Fixed, Added, Improved, Changed, Updated**. The
implied subject is "we, the Skyline development team". "New!" is emphasis placed before the
verb, never a replacement for it. Never write a noun phrase with no verb ("Support for X" is
"Added support for X"; "New! Peptide Search with Tide" is "New! Added peptide search with Tide").
Earlier hand-converted notes on the wiki page often break this, so do not copy their wording.

**Include:**
- Added features ("Added support for X")
- Updated functionality ("Updated method export for Thermo instruments")
- Fixed bugs ("Fixed unexpected error when importing large files")
- Performance improvements (visible to users)

**Exclude:**
- Refactoring (internal code changes)
- Test changes
- Infrastructure/build improvements
- Anything invisible to users
- **Internal-only errors** — fixes to errors that only surface in nightly tests or
  developer tooling (e.g., TestRunner connectivity, parallel test harness limits)
  are not user-visible and do not belong in release notes.

**Terminology — no "crash" or exception class names**

User-facing release notes and announcements must **never** say "crash" or name an
exception class (e.g., `IndexOutOfRangeException`, "unhandled exception"). Always
use **"unexpected error"** instead.

- ❌ "Fixed crash when importing transition list with short rows"
- ❌ "Fixed IndexOutOfRangeException in peak imputation"
- ❌ "Fixed unhandled exception exporting report to locked file"
- ✅ "Fixed unexpected error importing transition list with short rows"
- ✅ "Fixed unexpected error in peak imputation when encountering invalid values"
- ✅ "Fixed unexpected error exporting a report to a locked file"

Users don't know what exceptions are, and Skyline rarely truly crashes in the
sense of the app going away and losing work. When something goes wrong users
usually just see a large stack-trace form that asks them to post it for
evaluation. Calling it a "crash" overstates the severity and misleads users
about what happened. This convention also applies to UI error messages.

**Step 3: Format each item**

- **Past tense, subjectless sentences** ending with period
- **Categories**: "Added...", "Updated...", "Fixed..."
- **New features**: Prefix with `**New!**` - use sparingly for major user-facing features only
- **Developer attribution**: `(thanks to Nick)` - not needed for Brendan (he sends the email)
- **Requester/reporter attribution**: `(requested by Philip)`, `(reported by Lillian)`
- **First names only** for all attributions
- **Look in commit body** for requester/reporter info (not in title) — authors are
  expected to add a `Reported by <First>.` / `Requested by <First>.` line at commit
  time (see `ai/docs/version-control-guide.md`, "Crediting Reporters and
  Requesters"); the PR description carries the same line. If it is missing, check
  the linked GitHub issue and support thread for the original reporter.
- **Link to tutorials/webinars** when a feature has associated documentation (e.g., `https://skyline.ms/webinar27.url`)
- **Cherry-picked commits**: Look up the original PR to find the author:
  ```bash
  # Cherry-pick PR title shows original PR number
  gh pr view 3841 --repo ProteoWizard/pwiz --json author,title
  # If it's "Automatic cherry pick of #XXXX", look up the original:
  gh pr view XXXX --repo ProteoWizard/pwiz --json author,title
  ```

### GitHub ID to Name Mapping

| GitHub ID | First Name |
|-----------|------------|
| brendanx67, Brendan MacLean | Brendan (omit - sends email) |
| nickshulman | Nick |
| Brian Pratt | Brian |
| Matt Chambers | Matt |
| Rita Chupalov | Rita |
| vagisha | Vagisha |
| Eddie O'Neil | Eddie |
| eduardo-proteinms | Eduardo |
| danjasuw | Dan |

**Examples:**
```
- **New!** Peak boundary imputation for DIA (https://skyline.ms/webinar27.url). (thanks to Nick)
- Added support for NCE optimization for Thermo instruments. (requested by Philip)
- Fixed MS Fragger download. (thanks to Matt)
- Fixed case where library m/z tolerance got multiplied improperly.
```

### Generating Major Release Notes

Major release notes are **not** built from git commits. They are aggregated from all
Skyline-daily release announcements posted during the development cycle.

**Step 1: Collect all Skyline-daily announcements since the last major release**

```python
# List all announcements since the last major release
query_support_threads(container_path="/home/software/Skyline/daily", days=365)

# Read each announcement to extract bullet points
get_support_thread(thread_id=..., container_path="/home/software/Skyline/daily")
```

Gather every bullet point from every Skyline-daily and FEATURE COMPLETE release
announcement since the previous major release (e.g., since Skyline 25.1).

**Step 2: Remove items that don't belong in a major release announcement**

1. **Remove all attribution** — no "(thanks to Nick)", "(reported by Philip)", etc.
   The major release represents the whole team's work, not individual contributions.

2. **Remove cycle-internal fixes** — fixes to new features being developed during
   this cycle, or regressions introduced and fixed within the same cycle. These were
   never in a released product, so users don't need to know about them.

3. **Remove fixes already mentioned in patch releases** — check the `Release Notes`
   wiki page in `/home/software/Skyline` for any patch release entries (e.g.,
   "Skyline v25.1 Updated on 8/25/2025"). Those fixes were already communicated to
   users and don't need repeating.

**Step 3: Sort and organize**

The order is different from Skyline-daily notes (which are roughly chronological):

1. **`**New!**` items first** (2-5 items) — the most important new features that
   headline the release. These should be the items most likely to excite users.
2. **Other additions and improvements** — sorted by functional area (not chronologically).
   Group related items together (e.g., all DIA improvements, all small molecule changes).
3. **Fixes last** — bug fixes that survived from the previous major release.

**Step 4: Review against the Release Notes wiki page**

Check the existing `Release Notes` page to match the style and depth of previous
major releases. The 25.1 entry is a good reference for scope and formatting.

### Release Notes Templates

These are the **markdown** bodies for the skyline.ms announcement (Step 2 under "Writing
and Posting Release Notes"). The **MailChimp email** uses the same content in a specific
HTML wrapping — see **Step 4: MailChimp email** below for the required HTML structure.
Generate both; they are separate deliverables.

**FEATURE COMPLETE:**
```
Dear Skyline-daily Users,

I have just released Skyline-daily 26.0.9.DDD, our FEATURE COMPLETE release for
our next major release Skyline 26.1. This release also contains the following
improvements over the last release:

- [bullet points]

Skyline-daily should ask to update automatically when you next restart or use
Help > Check for Updates.

Thanks for using Skyline-daily and reporting the issues you find as we make
Skyline even better.

--Brendan
```

**Regular Skyline-daily:**
```
Dear Skyline-daily Users,

I have just released Skyline-daily 26.1.1.DDD. This release contains the
following improvements over the last release:

- [bullet points]

Skyline-daily should ask to update automatically when you next restart or use
Help > Check for Updates.

Thanks for using Skyline-daily and reporting the issues you find as we make
Skyline even better.

--Brendan
```

**Major release:**
```
Dear Skyline Users,

I am pleased to announce Skyline 26.1, the latest release of our free and open
source Windows application for building targeted mass spectrometry methods and
processing the resulting quantitative data.

This release contains the following improvements over Skyline 25.1:

- [comprehensive bullet points covering all features since last major release]

Skyline should ask to update automatically when you next restart or use
Help > Check for Updates. You can also download it from our website at
https://skyline.ms

Thanks for using Skyline!

--Brendan
```

**Patch release:**
```
Dear Skyline Users,

I have just released a patch to Skyline 26.1 with the following fixes:

- [bullet points]

Skyline should ask to update automatically when you next restart or use
Help > Check for Updates.

--Brendan
```

**First post-release daily:**
```
Dear Skyline-daily Users,

I have just released Skyline-daily 26.1.1.DDD, our first since the Skyline 26.1
release. This release contains the following improvements over Skyline 26.1:

- [bullet points]

...
```

### Writing and Posting Release Notes

The workflow is the same for all release types: draft to a temp file, get developer
approval, then post to the appropriate destinations.

**Step 1: Draft to temp file** for developer review:

```python
# Skyline-daily / FEATURE COMPLETE
Write("ai/.tmp/release-notes-26.0.9.021.md", content)

# Major release
Write("ai/.tmp/release-notes-26.1.0.055.md", content)
```

The developer can then:
1. Open the file in a text editor
2. Make edits (reorder items, adjust wording)
3. Save and tell Claude to read it back

**Step 2: Post announcement to skyline.ms** after developer approval:

These are separate channels — Skyline-daily and major releases do **not** cross-post.

```python
# Skyline-daily and FEATURE COMPLETE — daily container
post_announcement(
    title="Skyline-daily 26.0.9.021",
    body_file="ai/.tmp/release-notes-26.0.9.021.md",
    container_path="/home/software/Skyline/daily",
)

# Major release and patches — releases container
post_announcement(
    title="Skyline 26.1 Release",
    body_file="ai/.tmp/release-notes-26.1.0.057.md",
    container_path="/home/software/Skyline/releases",
)
```

**Step 3: Update the Release Notes wiki page** (major releases and patches only):

```python
# Fetch current page
get_wiki_page("Release Notes", container_path="/home/software/Skyline")

# Add new section at the top with the release date:
#   <h2><a name="skyline_26_1"></a>Skyline v26.1 Released on MM/DD/YYYY</h2>
#   <ul>
#   <li>...</li>
#   </ul>
# Then update the page
update_wiki_page("Release Notes", container_path="/home/software/Skyline", body_file="ai/.tmp/wiki-page-updated.html")
```

The heading format follows previous entries (e.g., "Skyline v25.1 Released on 5/22/2025").
Patch updates use "Skyline v25.1 Updated on 8/25/2025" with the patch items appended
above the original release items.

**Step 4: MailChimp email** — Claude generates the HTML, developer pastes it into MailChimp.

The MailChimp API does not support content injection into campaigns created with the
new email editor (only the deprecated "Classic" builder supports `mc:edit` sections).
Instead, Claude generates a paste-ready HTML file that the developer copies into the
MailChimp designer's code view.

**Generate the HTML file:**

Using the same release notes content from Step 1, generate a paste-ready HTML file.
**Follow the exact structure below — do not improvise the markup or eyeball a previous
email.** The MailChimp editor is picky about the wrapping: every run of text
(greeting, each paragraph, each list item, and the sign-off) is wrapped in
`<span style="font-size: 13px">…</span>` inside a `<p>`; list items nest as
`<li><p><span>…</span></p></li>`; and a blank `<p></p>` goes between every two
paragraphs. **The MailChimp text block has no paragraph spacing**, so two `<p>` in a row
render as consecutive lines of one block: the empty paragraph is the only gap. It goes
after the greeting, between opening paragraphs, and after the list; not between the
"This release contains..." line and the list.

Generate it with the script, which applies all of the rules below (bold lead-ins,
markdown links and a nested sub-point included):

```bash
python ai/scripts/Skyline/release-notes-to-email-html.py <notes>.md <notes>-email.html.txt
```

**Two list-item forms** — the `New!` marker is the piece most often gotten wrong:

- **`New!` item** — the marker is its **own** `<strong><span>`, and the description
  continues in a **separate** `<span>` (keep the leading space before the description).
  Do **not** collapse this into `<span><b>New!</b> …</span>` — that is not what the
  established emails use:
  ```html
  <li>
    <p><strong><span style="font-size: 13px">New!</span></strong><span style="font-size: 13px"> Description of the new feature. (thanks to Nick)</span></p>
  </li>
  ```
- **Regular item** — a single `<span>` holding the whole line:
  ```html
  <li>
    <p><span style="font-size: 13px">Description of change. (reported by Philip, thanks to Brian)</span></p>
  </li>
  ```

The HTML file should follow this exact structure:

```html
<p><span style="font-size: 13px">Dear Skyline-daily Users,</span></p>
<p></p>
<p><span style="font-size: 13px">I have just released Skyline-daily 26.1.1.082. This release contains the following improvements over the last release:</span></p>
<ul>
  <li>
    <p><strong><span style="font-size: 13px">New!</span></strong><span style="font-size: 13px"> Added a new feature that does something useful. (thanks to Nick)</span></p>
  </li>
  <li>
    <p><span style="font-size: 13px">Fixed an unexpected error opening some dialog. (reported by Philip, thanks to Brian)</span></p>
  </li>
</ul>
<p></p>
<p><span style="font-size: 13px">Skyline-daily should ask to update automatically when you next restart or use Help &gt; Check for Updates.</span></p>
<p></p>
<p><span style="font-size: 13px">Thanks for using Skyline-daily and reporting the issues you find as we make Skyline even better.</span></p>
<p></p>
<p><span style="font-size: 13px">--Brendan</span></p>
```

Rules that keep it matching the established style:
- Wrap **every** text run in `<span style="font-size: 13px">`, including the greeting
  and the `--Brendan` sign-off — no bare text inside `<p>` or `<li>`.
- Use `<strong>` (not `<b>`), around the `New!` marker's own span or a bold lead-in's.
- A blank `<p></p>` between every two paragraphs (see above); none before the list.
- Keep the list **flat**; only nest a `<ul>` under an item when a bullet has a genuine
  sub-point (rare — most releases have none).
- Escape `>` as `&gt;` (as in "Help &gt; Check for Updates").
- The greeting, closing update line, and sign-off text match the markdown templates
  above (including "…as we make Skyline even better.").
- Verify against the previous release email if unsure — fetch it with
  `get_support_thread` on the `/home/software/Skyline/daily` container, but the
  structure above is authoritative.

**Developer workflow in MailChimp:**

1. Go to **Campaigns > Email templates** and click **"Blank Release" > "Create email"**
2. Set the subject line and preview text (e.g. "Skyline-daily 26.1.1.082")
3. Set the audience to the **"Skyline Daily Release"** segment (~5,190 members)
4. In the designer, click **"body-content"** text block
5. On the left panel under **"Text"**, click **"Code"**
6. Replace `<p>body-content</p>` with the generated HTML
7. Review in the visual editor
8. **Send test email to Claude** (`claude.c.skyline@gmail.com`) for review before
   sending to the full segment. Claude can read the test email via Gmail MCP and
   verify: correct version numbers, no leftover content, proper attributions,
   subject line matches body content
9. Send to the full segment
10. **Confirm receipt** — after sending, Claude searches the `claude.c.skyline@gmail.com`
    inbox via Gmail MCP for the announcement (e.g., `subject:(Skyline-daily 26.1.1.159)`)
    and confirms it landed. Brendan also receives every announcement and can confirm.
    Don't rely on memory — the send step is easy to forget, and a silent failure
    (unsubscribed address, wrong segment) looks identical to "not sent yet."

> **Prerequisite**: `claude.c.skyline@gmail.com` must be subscribed to the **Skyline
> Daily Release** segment, otherwise neither the test email (step 8) nor the final
> announcement (step 10) will arrive, and Claude cannot confirm receipt. If a test or
> final email never shows up in the inbox, check the segment membership first.

### Release Finalization Gate

**A release is NOT final until the MailChimp announcement has been sent AND its
receipt confirmed.** All of the prior steps (build, tag, publish installers, upload,
wiki updates, skyline.ms announcement, Docker) can be complete and the release is
still unfinished if the MailChimp email never went out. The MailChimp send is a
manual developer step (Claude generates the HTML but cannot send), so it is the
single most common step to forget.

When finalizing any release, Claude must:

1. **Explicitly remind the developer to send the MailChimp email** — do not assume it
   was sent just because the HTML was generated and the test email was reviewed.
2. **Confirm receipt** by searching `claude.c.skyline@gmail.com` for the announcement
   (see step 10 above). Only after the email is confirmed in the inbox should the
   release be reported as complete.

Treat "MailChimp sent + received" as the last checklist item for every release type
(daily, complete, rc, major, patch).

### Querying Past Release Notes

```python
# List recent releases
query_support_threads(container_path="/home/software/Skyline/daily", days=365)

# Get specific release notes
get_support_thread(thread_id=69437, container_path="/home/software/Skyline/daily")
```

## Wiki Documentation

### Developer wiki (`/home/development`)

| Page | Purpose |
|------|---------|
| `release-prep` | Major release checklist (canonical source for release steps) |
| `installers` | General installer overview |
| `ClickOnce-installers` | ClickOnce deployment |
| `WIX-installers` | WiX-based MSI installers |
| `DeployToDockerHub` | Docker image deployment instructions |
| `test-upgrade` | Upgrade testing procedures |
| `renew-code-sign` | Certificate renewal |

### Public Skyline wiki (`/home/software/Skyline`)

These pages need updating for each major release and patch:

| Page | Purpose | Update for Major Release |
|------|---------|--------------------------|
| `SkylineInstall_64_YY-N` | Main install page (ClickOnce) | Create new page for each major version |
| `default` | Homepage with install button | Update button link and text |
| `install-64-disconnected` | ZIP download page | Update download URL, add old version to archive |
| `install-administator-64` | MSI download page | Update download URL |
| `Release Notes` | Cumulative release notes | Add new version section at top |

**Short URL redirects** that reference version numbers:
- `skyline64.url` → Points to current `SkylineInstall_64_YY-N` page

### Skyline-daily wiki (`/home/software/Skyline/daily`)

| Page | Purpose |
|------|---------|
| `install-disconnected-64` | Skyline-daily ZIP download |
| `install-administrator-64` | Skyline-daily MSI download |

## Tutorial Versioning System

Tutorial cover images on wiki pages are versioned to match Skyline releases. A centralized JavaScript system manages version numbers so they only need to be updated in one place.

### How It Works

Wiki pages use **placeholder version numbers** in image URLs that get rewritten by JavaScript:

| Placeholder | Rewrites To | Purpose |
|-------------|-------------|---------|
| `/tutorials/0-0/` | `/tutorials/25-1/` | Current stable release |
| `/tutorials/0-9/` | `/tutorials/26-0-9/` | Pre-release only (new tutorials) |

The `0-0` and `0-9` placeholders are obviously invalid versions, making it clear to anyone reading the HTML source that they will be rewritten.

### Configuration File

**Location**: `pwiz_tools/Skyline/Documentation/tutorial.js` (served as `/tutorials/tutorial.js`)

```javascript
var tutorialVersion = '25-1';       // Current stable release
var tutorialAltVersion = '26-0-9';  // Pre-release version (empty string if none)
```

The `rewriteTutorialUrls()` function transforms placeholder URLs to actual version paths when pages load.

### Wiki Pages Using This System

| Page | Language | Placeholders |
|------|----------|--------------|
| `tutorials` | English | 0-0, 0-9 |
| `tutorials_ja` | Japanese | 0-0 |
| `tutorials_zh` | Chinese | 0-0 |
| `default` | English (homepage slideshow) | 0-0, 0-9 |

Each page includes the script and calls `rewriteTutorialUrls()` at the end:
```html
<script src="/tutorials/tutorial.js"></script>
<script>rewriteTutorialUrls();</script>
```

### Release Updates

**FEATURE COMPLETE** (step 15 in workflow):
1. Copy tutorials to versioned directory (e.g., `/tutorials/26-0-9/`)
2. Update `tutorialAltVersion` in tutorial.js to show `[html 26.0.9]` link

**MAJOR release**:
1. Copy tutorials to release directory (e.g., `/tutorials/26-1/`)
2. Update `tutorialVersion` to the new release (e.g., `'26-1'`)
3. Clear `tutorialAltVersion` to empty string (no pre-release)

### Adding New Tutorials

For tutorials that only exist in pre-release (not yet in stable):
1. Use `0-9` placeholder in the image URL
2. Call `renderPagePreRelease()` instead of `renderPageRelease()` in the tutorial wiki page

When the tutorial is included in a stable release, change the placeholder to `0-0` and the render function to `renderPageRelease()`.

### Version Override Parameter

Tutorial wiki pages support `ver=` and `show=html` URL parameters:
```
https://skyline.ms/home/software/Skyline/wiki-page.view?name=tutorial_method_edit&show=html&ver=24-1
```

- `show=html` - Jump directly to tutorial content (with TOC and screenshots) instead of summary page
- `ver=24-1` - Override the default version to show tutorials from a specific release folder

Note: The short `.url` redirects (e.g., `/tutorial_method_edit.url`) don't preserve query parameters, so the full wiki URL is required for version-specific links.

### Future: Version-Locked Tutorial Links in Skyline

**Current state**: Tutorial links in `Skyline\Controls\Startup\TutorialLinkResources.resx` point to generic short URLs (e.g., `/tutorial_method_edit.url`), which always show the latest tutorial version.

**Potential enhancement**: Major releases could use full wiki URLs with version parameters:
```
/home/software/Skyline/wiki-page.view?name=tutorial_method_edit&show=html&ver=25-1
```

This would ensure users on Skyline 25.1 always see tutorials matching their UI, even after newer tutorials are published. The `ver=` parameter already works - only the .resx URLs would need updating per release.

## `/pw-release` Command

Guided slash command that walks through release workflows step-by-step.

**Usage**: `/pw-release <type> [folder]`

| Type | Purpose | Documentation Status |
|------|---------|---------------------|
| `daily` | Skyline-daily release from master | **Fully documented** |
| `complete` | FEATURE COMPLETE release - create branch, publish, announce | **Fully documented** |
| `rc` | Release candidate (repeat of complete workflow on existing branch) | **Fully documented** |
| `major` | Official stable release (e.g., 26.1.0) | **Fully documented** |
| `patch` | Bug fix to existing release | **Fully documented** |

**Active release folders** (in project root):
- `skyline_26_1` — Skyline patches (current stable release, .NET Framework 4.7.2, on
  BRENDANX-UW6)

A Skyline-daily release needs no folder: TeamCity builds it from master.

## Related Documentation

- **ai/docs/version-control-guide.md** - Git conventions
- **ai/docs/build-and-test-guide.md** - Building and testing
- **Jamroot.jam** - ProteoWizard version (MAKE_BUILD_TIMESTAMP)
- **pwiz_tools/Skyline/Jamfile.jam** - Skyline version constants

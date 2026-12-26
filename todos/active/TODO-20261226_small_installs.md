# Small installs of Skyline and Osprey, and Skyline installing Osprey from the skyline.ms release

## Branch Information
- **Branch**: `Skyline/work/20261226_small_installs` (in `C:\proj\pwiz`)
- **Base**: `master` (`c937bdef0c`, the merge of #5186)
- **Created**: 2026-12-26
- **Status**: In Progress
- **GitHub Issue**: [#5192](https://github.com/ProteoWizard/pwiz/issues/5192) and
  [#5193](https://github.com/ProteoWizard/pwiz/issues/5193), together on one branch (developer's decision)
- **Module**: `skyline` (the label on both issues; much of the packaging work is under `pwiz_tools/Osprey`)
- **PR**: (pending)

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

## Order of work

1. Measure (#5192 first item): numbers before targets.
2. The runtime-less Osprey `win-x64` zip and installer (shared by both issues).
3. #5193: Skyline takes that zip from `Osprey.json`, verifies it, runs it on its own runtime.
4. #5192: on-demand parts, largest first (Torch, then vendor readers), then the rest.

Per the PR granularity rule, keep building on this branch until something is visible to test: the first such
point is step 3 (Skyline installs a runtime-less Osprey from a test release).

## Tasks

### Measurement
- [ ] Per product, what the published packages contain by compressed size (Osprey installer, win-x64 zip,
      linux-x64 zip; Skyline installer and zip, standard and NoNetRuntime)

### Runtime-less Osprey (both issues)
- [ ] `pwiz_tools/Osprey/package.ps1`: a framework-dependent `win-x64` zip (`Osprey-NoNetRuntime-<version>.zip`)
      and installer (`Osprey-NoNetRuntime-Setup-<version>.exe`) beside the self-contained files
- [ ] Listed in `Osprey.json` with `"runtime": "none"` (the manifest and release script already describe this)
- [ ] TeamCity "Osprey Build installers" publishes them as artifacts
- [ ] `--update` of a small install stays small; install page offers the small Osprey files

### #5193 Skyline installs Osprey
- [ ] Download: read `Osprey.json` from skyline.ms with `PublishedVersionChecker`, take the runtime-less zip,
      verify its SHA-256; a Skyline release pins an Osprey version rather than a TeamCity build id
- [ ] A way to follow test releases (the `test` subfolder), equivalent to `OSPREY_INSTALL_URL`
- [ ] Run: `ToolDotNetRuntimes.PrepareToStart` in `OspreyHelpers.RunOsprey`
- [ ] Update policy: when Skyline replaces the copy in its Tools folder; whether an installed Osprey is used
      in place of a private copy (DECISION NEEDED from the developer)
- [ ] Download size stated from the manifest, not a constant
- [ ] Tests: `OspreySearchTest` and `OspreyPackageTestUtil` follow the new source; a test detects when it has
      nothing to test
- [ ] Rewrite the "Pin the Osprey package" step of `ai/docs/release-guide.md`

### #5192 On-demand parts
- [ ] Osprey: Torch downloaded the first time a library is predicted or tuned (pattern: `install-cuda-runtime`)
- [ ] Both: vendor readers downloaded per vendor on first use. Read what the latest ProteoWizard does (Matt)
      and reuse it rather than building a second mechanism
- [ ] Decide what else is optional (Osprey prediction models; Skyline candidates from the measurement)
- [ ] Full installers and ZIPs stay complete and need no network
- [ ] No network: a clear message naming what is needed and where to get it, and a way to fetch everything
      ahead of time for a computer that will be offline

### Questions to settle (from #5192)
- [ ] Where on-demand parts are downloaded from, how versioned and verified (manifest has size and SHA-256)
- [ ] Where they are stored: per-user install, all-users install (no write access without elevation), ZIP copy
- [ ] Licensing of vendor reader redistribution by separate download, per vendor
- [ ] One small tier, or keep the no-.NET-only form as a middle tier

### Carried from #5186
- [ ] `pwiz_tools/Osprey/docs/20-command-line.md` line 361 still says a version-specific installation is
      updated beside the older one; `--update` now refuses and gives the installer address
- [ ] Osprey install page on skyline.ms says Osprey does not update itself
- [ ] `ai/docs/release-guide.md` (about line 230): "release at most once from a given day's commits"

## Progress Log

### 2026-12-26 - Session Start

Branch created from master at `c937bdef0c`. Nothing written yet.

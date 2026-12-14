# One shared way to measure the file behind a symbolic link

## Branch Information
- **Branch**: `Skyline/work/20261213_link_target_file_info` (worktree `C:\proj\pwiz-link` on SKYLINE-DEV6)
- **Base**: `master` (1e1b3ff4ac, the #5142 squash)
- **Created**: 2026-12-13
- **Status**: Completed
- **PR**: [#5151](https://github.com/ProteoWizard/pwiz/pull/5151) (merged 2026-12-14)
- **Module**: `osprey`
- **Follows**: #5142 and #5148 (Michael Riffle, merged 2026-12-13), which fixed symlink-staged inputs
  in the Osprey search and in CarafeSharp prediction, each with its own link-following code.

## Goal

Workflow managers such as Nextflow stage every input into a task directory as a symbolic link. A
`FileInfo` made from a path measures the link itself: length 0 on Windows, the length of the stored
target path on Unix, and the time the link was made. Anything that sizes a file or decides whether it
changed from that metadata is then wrong for a staged input.

After #5142 and #5148 there were three separate implementations of "measure the target" and five
production sites that still measured the link. This branch replaces them with one helper in
`pwiz_tools/Shared/CommonUtil` and enforces it with a code inspection test.

Decision (Brendan, 2026-12-13): the helper lives in CommonUtil (`PathEx`), not in Osprey, because the
same need is expected in Skyline for SkylineCmd under Nextflow. Skyline call sites are NOT converted
here; that is a later piece of work.

## Design

- `PathEx.GetTargetFileInfo(path)` returns the `FileInfo` of the file that opening the path would read,
  following a chain of links to its end, or null when there is no such file. It never throws for a path
  it cannot measure: null, empty or malformed path, missing file, directory, dangling link, link loop,
  unreachable target all return null. A reparse point that is not a link (cloud placeholder,
  deduplicated file) returns its own metadata, which already describes its content.
- `PathEx.GetTargetFileLength(path)` is the same, as a length, 0 when there is no such file.
- The name on the returned `FileInfo` is the target's. Callers that key on the staged name take it from
  the path they were given (`Path.GetFileName`), as #5142 and #5148 already did.
- `CommonUtil.csproj` targets `net10.0` only, so `FileSystemInfo.ResolveLinkTarget` is available.

### Sites

| Site | Before | Purpose |
|---|---|---|
| `SearchIdentity.FileIdentityHash` | `SearchIdentity.TargetFileInfo` (#5142), removed | library / file identity |
| `LibraryLoader.AppendFileIdentity` | same | library cache key |
| `SpectraCache.TryComputeSourceFingerprint` | same | spectra cache staleness |
| `Pass2FdrSidecar.LoadExperimentRecordsCached` | same | in-process cache key |
| `CarafeValidity.Identity` | inline `ResolveLinkTarget` (#5148) | prediction validity key |
| `FileParallelism.SafeFileLength` | private `TargetLength` (opened a handle), removed | memory budget |
| `PerFileScoringTask` input bytes | `new FileInfo` on the link | parse-rate log line |
| `ScoringTaskShared.EnsureSpectraCache` | `new FileInfo` on the link | cache size log line |
| `SpectraCacheTask.Run` | `new FileInfo` on the link | cache size log line |
| `DemuxCache` larger-cache choice | `new FileInfo` on the link | picks plain vs demux cache |
| `DecoyPairPlanner.ReadManifest` (CarafeSharp) | `new FileInfo` on the link | empty-manifest check |

Not converted, on purpose: anything that opens the file (a stream already follows the link, which is how
#5142 fixed the sidecar length checks), and anything that writes, deletes or renames (those must act on
the path given, never on the target of someone else's staged input).

### Enforcement

`CodeInspectionTest.TestFileMetadataReadThroughPathEx` scans Osprey and CarafeSharp production code and
rejects `new FileInfo(` and `File.Get{LastWrite,Creation,LastAccess}Time[Utc](`. Exemption tag for a site
that must describe the link itself: `// FileInfo OK: <why>`. No site needs it today.

## Behavior changes

- Identity sites: none for ordinary files or for working links. A link loop or unreachable target now
  reads as "missing" instead of throwing (finding from `/code-review medium 5142`).
- Budget and log sites: a staged input or cache now reports its real size. `DemuxCache` could
  previously pick the wrong cache when both were links.
- `DecoyPairPlanner.ReadManifest`: a missing manifest used to throw `FileNotFoundException` from
  `FileInfo.Length`; it now falls through to `PairingManifest.Read`, which reports the missing file.

## Gates

- [x] Osprey unit tests: 672/672 (`ai\.tmp\sessions\20261210-stubdisk\link-test1.log`), including the
  new `TestTargetFileInfo` and `TestFileMetadataReadThroughPathEx`.
- [x] Osprey inspection: 232 = this machine's master baseline
  (`ai\.tmp\sessions\20261210-stubdisk\link-build1.log`).
- [x] CarafeSharp CPU tests: 113/113 (`ai\.tmp\sessions\20261210-stubdisk\link-carafe1.log`).
- [x] `/code-review medium` on the branch before the PR: two findings, both that an unresolvable link now
  reads as "missing" instead of throwing (spectra cache fingerprint, validity keys). Dropped as intended:
  it matches the existing missing-source behavior and the run still fails when it opens the file. One
  comment added in `SpectraCache.TryComputeSourceFingerprint`.
- [x] Osprey Linux .NET on TeamCity: passed. Also run locally in WSL on SKYLINE-DEV6 (`bash ./tcbuild.sh`, 672 Osprey + 113 CarafeSharp tests passed). This is the gate that exercises the link cases:
  SKYLINE-DEV6 refuses `File.CreateSymbolicLink` (no Developer Mode / elevation), so
  `TestTargetFileInfo` stops after its ordinary-file cases there, and Michael's symlink tests return
  early on Windows.
- [x] `regression.ps1 -Dataset Stellar`: PASSED vs golden (`ai\.tmp\sessions\20261210-stubdisk\link-regress-stellar.log`).
  `-Dataset All` not run: no result path is touched.

## Later

- Skyline / SkylineCmd call sites that size or fingerprint input files (for Nextflow use).
- `TestTargetFileInfo` lives in `Osprey.Test` because that is where a net10.0 test project already
  references CommonUtil; move it if CommonUtil gets its own.

## Progress Log

### 2026-12-13 - Implemented

Helper added to `PathEx`; eleven call sites converted; the two earlier helpers
(`SearchIdentity.TargetFileInfo`, `FileParallelism.TargetLength`) removed; unit test and inspection test
added.

### 2026-12-14 - Merged

PR #5151 merged as commit 2e9fd50b81. Shipped `PathEx.GetTargetFileInfo` / `GetTargetFileLength` in
CommonUtil, the conversion of every Osprey and CarafeSharp site that measured a link, and
`TestFileMetadataReadThroughPathEx`. All PR checks passed, including Osprey Linux .NET (where the link
cases run) and one Perf/Regression run (TeamCity build 4308248). Deferred, as listed under Later: the
Skyline / SkylineCmd call sites.

# TODO-20261221_shared_settings_owner.md

## Branch Information
- **Branch**: `Skyline/work/20261221_shared_settings_owner`
- **Base**: `master`
- **Created**: 2026-12-21
- **Status**: In Progress
- **Module**: `skyline`
- **PR**: [#5175](https://github.com/ProteoWizard/pwiz/pull/5175)

## Why

Parallel test runs (TestRunner `parallelmode=server`) failed at random at 8 or more workers:
TestImportSettings in every 8- and 12-worker run, plus TestInsertMod, TestInvalidPeptidesInLibrary
and TestStartPageOpenDocOverrideTrue. The Docker workers and the host worker all kept their settings
in the one `user.config` beside the staged build, and overwrote each other's.

`PortableSettingsProvider.IsOwnedByCurrentUser` counted membership in the folder's owning group as
ownership. A build made by a process with a full administrator token - an elevated prompt, the built-in
Administrator account, a build agent - is owned by `BUILTIN\Administrators`, and every Docker worker's
user is an administrator inside its container, so every worker decided it owned the build folder.

With that fixed, the parallel runs this exists for: the per-commit suite and the perf/tutorial suite
on the MacCoss TeamCity agents (TCA1, TCA26-1, TCA26-2). The AWS agents stay sequential; Docker has
never been dependable there.

## Changes

### Shared settings ownership
- `UninstallRegistry` (new, SkylineCore): the Programs and Features Uninstall registry reading moved
  out of `RegisteredInstallations` so SkylineCore can use it; adds `IsMachineInstallationFolder`.
- `PortableSettingsProvider.IsOwner`: the owner is the user, or a group the user is an enabled member
  of only when the folder is a registered installation for everyone (HKLM Uninstall entry), wherever
  the administrator chose to install it. A build folder owned by Administrators no longer counts.
- Tests: `TestGroupOwnsOnlyMachineInstallations` checks the rule through `IsOwner` with Everyone as
  the owning group, so it needs no elevation; `TestOwnerKeepsSettingsBesideExecutable` sets the owner
  only when it differs, since an unelevated user may not rewrite it.

### Parallel tests on the MacCoss agents
- `tcbuild.bat` passes `--parallel` and `tc-perftests.bat` sets parallel mode when `USERNAME` is
  `maccoss-teamcity`. The per-commit suite takes its worker count from the TeamCity parameter
  `env.PARALLEL_WORKER_COUNT` (8) unless `SKYLINE_TEST_WORKERS` is set. The perf/tutorial suite
  ignores that parameter and defaults to 4 workers (3 Docker containers), because its tests need
  far more memory per worker (see Perf worker count below).
- TestRunner reads the AlwaysUpCLT password from the `ALWAYS_UP_PASSWORD` environment variable
  (a TeamCity parameter) after the command line, and asks on the console only when interactive.
  Under TeamCity with none it stops with an error. The password is masked in the extraction error.
- When TestRunner stops before running tests (no firewall rule, no Docker, no password), it emits a
  TeamCity `buildProblem` so the build shows red with the reason, not just a log line.
- Fewer Docker workers when free memory is short: as many as fit at 2 GB each, with a TeamCity
  warning, instead of stopping (stops only if none fit).
- `SKYLINE_DOCKER_ISOLATION` (process or hyperv) sets the containers' `--isolation`; unset keeps
  Docker's default (hyperv on Windows 11, process on Windows Server 2022, i.e. TCA1).
- `HttpClientWithProgress.IsNetworkReallyAvailable` no longer skips an adapter described as a
  "Container Adapter": in a process-isolated container (TCA1) that is the only adapter, and 9
  network tests failed with "No network connection detected".

### Code inspection alongside the tests (bt209)
- `tcinspect.ps1` gains `-PreBuildOnly`, `-InspectOnly`, `-StartInBackground` and
  `-WaitForBackground`. bt209's inspection step now only prebuilds; `build.bat
  --background-inspection` starts InspectCode in the background once the build is done and collects
  its result after the tests (or on error), stopping it after 1 hour.
- `CodeInspectionTest` skips files under `bin\` and `obj\`, which the background InspectCode build
  rewrites while the test reads the tree.
- `WorkerFirewall` (new, TestRunner): before listening, checks for an inbound allow rule for this
  `TestRunner.exe`. Adds one when it may; under TeamCity or non-interactive, stops with the `netsh`
  command when it may not; for an interactive user only notes it, since Windows prompts. A block rule
  for the current profile is an error. If the firewall cannot be read, warns and goes on.
- A worker lost mid-test (missed heartbeats) no longer fails the test: it is requeued, and fails only
  when 3 workers are lost running it. The lost container is killed before its claims are released.

### Perf tests moved off the host worker
- `ExclusiveTestDataAttribute` names downloaded test data a test uses in place (its persistent files
  in the shared downloads folder). TestRunner adds the names to the claims it already uses for tools
  directories, so two tests naming the same data never run at once, on the host or on a worker.
- Moved to Docker workers: TestDiaTtofDiaUmpireTutorial, MeasuredDriftValuesPerfTest,
  AgilentSpectrumMillRampedIMSImportTest, BrukerPasefMascotImportTest.
- Claims: `IMSFiltering` (the two drift-time tests), `DIA-TTOF` and `DIA-QE` (every DIA-Umpire,
  DiaSwath and command-line DIA test using those zips), and the Agilent and Bruker tests' own data.
- Kept on the host:
  - TestEncyclopeDiaSearchTutorialDraft: Java cannot load its `freetype.dll` in the worker
    containers (new reason `DOCKER_JAVA_FREETYPE`).
  - TestDriftTimePredictorTutorial: a vendor reader reads its data differently in a container
    ("scan ID 862.862 not found"; new reason `DOCKER_VENDOR_READ`). Keeps its `IMSFiltering` claim.
  - TestHugeAssociateProteins: `RESOURCE_INTENSIVE` again. It ran out of memory in containers of
    4.3 and 7.7 GB. The dialog keeps the `OutOfMemoryException` as its error with no results, which
    the test read as a NullReferenceException; it now fails with the dialog's error instead.
- TestAcquisitionComparisonTutorial waits 3x as long (18 min in a parallel run) for its library
  build. It is the host's first test, and while the containers start their tests on the same disk the
  build ran past the old 6-minute wait on TCA1 and TCA26-1 (75-95 s for the whole test sequentially).

### Perf worker count
DiaUmpire's MSFragger asks Java for an 8 GB heap (`-Xmx8192M`). Each container gets an even share of
the memory free at launch, less 6 GB kept for the host.
- 8 workers (7 containers, about 4.4 GB each): DiaUmpire failed, "paging file is too small".
- 5 workers (about 7.7 GB): DiaUmpire passed; 45.6 min on TCA26-2.
- 4 workers (about 9.4-13.6 GB): DiaUmpire passed; 46.2 min on TCA26-2. Chosen, since 5 saved under
  a minute and 4 leaves DiaUmpire more headroom.

## Testing done
- Settings unit tests and TestImportSettings pass unelevated.
- The 6 perf tests first moved passed together on 4 local Docker workers (17 min); 2 went back to
  the host after agent runs. Each runs 2-3x slower on a 2-CPU worker than on the host, but they no
  longer queue behind the host.
- A worker container killed mid-test: the test was requeued (worker 1 of 3) and passed on the host;
  nothing counted as a failure.
- Simulated CI (`TEAMCITY_VERSION` set) with no firewall rule stops before listening with the
  `netsh` command; with the rule present the parallel run proceeds.
- Not tested: an elevated run adding the rule itself; a positive `IsMachineInstallationFolder` on a
  real install for everyone (only through an arbitrary HKLM entry).
- bt209 (per-commit) parallel on d8ca408cba, all green: TCA1 31.2 min, TCA26-1 23.7, TCA26-2 21.0.
  Sequential: TCA1 63-70, TCA26-1 58-59, TCA26-2 55-61, AWS 73-90.
- Perf/tutorial on ab4f6f75c9 with 4 workers, all 118 tests green in every run: 4 runs on TCA1
  (65-66 min, sequential about 95) and 4 on TCA26-1 (47-48 min, sequential about 79); on
  e99ba0306f, TCA26-2 44.7 min (sequential about 81). TestAcquisitionComparisonTutorial took
  386-641 s on TCA1, about 230 s on TCA26-1.

## Deployment notes
- Each MacCoss agent needs, per checkout folder TeamCity builds in, an inbound allow rule for
  `pwiz_tools\Skyline\bin\staging\Release\TestRunner.exe`. If the agent's scheduled task does not run
  with highest privileges, the first parallel build fails with the `netsh` command to run once.
- Whether the agents' builds are owned by Administrators depends on the scheduled task's
  "Run with highest privileges"; either way the ownership fix covers it.
- `ALWAYS_UP_PASSWORD` is a TeamCity parameter. The configs use versioned settings with
  `PREFER_VCS`, so a branch sees a parameter added in the UI only after master is merged into it.
- All three MacCoss agents have the firewall rule; TCA26-2's free disk was fixed by removing Dell's
  client delivery service.

## Remaining
- On TCA26-2 one Docker container launch hung until teardown (`Process.Start` with
  `UseShellExecute=true` never returned), so the run had one worker fewer. Left for later.
- Process vs hyperv isolation on TCA26-1: being measured separately with `SKYLINE_DOCKER_ISOLATION`.
- TestAcquisitionComparisonTutorial on TCA1 has the least margin (up to 641 s of 18 min). If it
  times out again: 3 workers on TCA1, or find which container test loads the disk at the start.
- Agent handoff measurements (8 workers): unfixed runs failed at 8, 12 and 16 workers; the fixed run
  passed all 472 TestFunctional tests. Perf run before the moves: 55.6 min parallel vs 77.1 min
  sequential, held up by 52 min of host-only tests.

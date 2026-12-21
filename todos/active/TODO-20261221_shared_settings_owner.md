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
  `maccoss-teamcity`. Worker count comes from the TeamCity parameter `env.PARALLEL_WORKER_COUNT` (8)
  unless `SKYLINE_TEST_WORKERS` is set.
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
  TestDriftTimePredictorTutorial, TestHugeAssociateProteins, AgilentSpectrumMillRampedIMSImportTest,
  BrukerPasefMascotImportTest.
- Claims: `IMSFiltering` (the two drift-time tests), `DIA-TTOF` and `DIA-QE` (every DIA-Umpire,
  DiaSwath and command-line DIA test using those zips), and the Agilent and Bruker tests' own data.
- TestEncyclopeDiaSearchTutorialDraft stays on the host: Java cannot load its `freetype.dll` in the
  worker containers (new reason `DOCKER_JAVA_FREETYPE`).

## Testing done
- Settings unit tests and TestImportSettings pass unelevated.
- The 6 moved perf tests pass together on 4 Docker workers (17 min). Each runs 2-3x slower on a
  2-CPU worker than on the host, but they no longer queue behind the host.
- A worker container killed mid-test: the test was requeued (worker 1 of 3) and passed on the host;
  nothing counted as a failure.
- Simulated CI (`TEAMCITY_VERSION` set) with no firewall rule stops before listening with the
  `netsh` command; with the rule present the parallel run proceeds.
- Not tested: an elevated run adding the rule itself; a positive `IsMachineInstallationFolder` on a
  real install for everyone (only through an arbitrary HKLM entry).

## Deployment notes
- Each MacCoss agent needs, per checkout folder TeamCity builds in, an inbound allow rule for
  `pwiz_tools\Skyline\bin\staging\Release\TestRunner.exe`. If the agent's scheduled task does not run
  with highest privileges, the first parallel build fails with the `netsh` command to run once.
- Whether the agents' builds are owned by Administrators depends on the scheduled task's
  "Run with highest privileges"; either way the ownership fix covers it.

## Remaining
- Watch the first parallel bt209 and perf/tutorial builds on each MacCoss agent.
- Agent handoff measurements (8 workers): unfixed runs failed at 8, 12 and 16 workers; the fixed run
  passed all 472 TestFunctional tests. Perf run before the moves: 55.6 min parallel vs 77.1 min
  sequential, held up by 52 min of host-only tests.

# Leak checks under quieter runtime settings, and the shipping GC for everything else

## Branch Information
- **Branch**: `Skyline/work/20261203_leakcheck_runtime_settings`
- **Base**: `master`
- **Created**: 2026-12-03
- **Status**: In Progress - Nick testing on another machine
- **Module**: `skyline`
- **PR**: (pending)
- **Not on the branch**: Nick's October WarmupCounters / JitMethodListener work from the #4835
  discussion is in a local `git stash` in his checkout of this branch - do not drop it

## Objective

From the #4835 discussion and PR #5103 (AgilentMseChromatogramTest leak check expansion):

- Ordinary test runs should use the **server GC**, as shipping Skyline does (Skyline.csproj and
  SkylineCmd.csproj set `ServerGarbageCollection`; TestRunner did not, so every run used the
  workstation GC).
- **Leak checking** runs should use the settings that give the quietest memory numbers: the
  workstation GC, and `DOTNET_TieredPGO=0` so the JIT's instrumented tier stops allocating native
  memory sooner. #5103 showed the AgilentMse heap climbing for 15-25 iterations while tiered JIT
  recompiled the mzML reader, flat with `DOTNET_TieredCompilation=0`.
- With quieter numbers, a leak check can decide in fewer iterations.

## What the branch does

- `TestRunner.csproj`: `<ServerGarbageCollection>true</ServerGarbageCollection>`.
- SkylineTester `CommandShell`: a `set NAME=VALUE` command that applies to the next process only,
  like `cd`. `Main.AddTestRunner` takes an optional environment list and queues `set` lines before
  each TestRunner command. `TabNightly.GetRunTypeEnvironment` gives the **Leak checking** run type
  `DOTNET_gcServer=0` and `DOTNET_TieredPGO=0`; Standard, Perf and Standard with leak checking keep
  TestRunner's own settings.
- TestRunner: when it sees the workstation GC and `DOTNET_TieredPGO=0`, the default leak check stops
  at **18** iterations instead of 24. `ExpandedLeakCheck` overrides stay multiples of the standard 24.
  Header lines `# JIT: TieredCompilation=..., TieredPGO=...` and `# Leak checks run up to N times`.
- TestRunner `leaksamples=<csv>` (and `Run-Tests.ps1 -LeakSamples`): every leak check runs its full
  iteration count and writes each sample in bytes. For choosing thresholds offline.

Decided with Nick: only SkylineTester sets the variables for now. `build.bat` and the two TeamCity
configs run a pass-1 subset (`TestPass1Subset`, where the #4835 flake was) and now get the server GC
there, which is noisier than the workstation GC they had before.

Verified: `DOTNET_gcServer=0` overrides the runtimeconfig (`# GC: server=False` with it,
`server=True` without); the limit is 18 in the quiet mode and 24 otherwise.

## Measurements (2026-12-03, Release)

The 40 tests with the highest average pass-1 iterations over 30 nights of Nightly x64 Leak Detection
(19-24 of 24), plus AgilentMseChromatogramTestAsSmallMoleculeMasses and TestTicChromatogram. Three
rounds alternating server / workstation+PGO0, every check run to 24 with `leaksamples`. Data,
logs and README in `leakcheck-runtime` under the test data root of Nick's machine; scripts in `ai/.tmp/sessions/20261203-bc1a3390`.

| per test run (126 each) | server | workstation + TieredPGO=0 |
|---|---|---|
| iterations today's check needs: median / p90 / max | 9 / 18 / 25 | 9 / 14 / 22 |
| would report a leak at 24 | 1 | 0 |
| would report a leak at 18 | 10 | 1 (LibraryMultipleTest, 22) |
| would report a leak at 16 | 17 | 7 |
| settled heap noise, last window, p90 | 783 KB | 174 KB |
| settled private bytes noise, last window, p90 | 713 KB | 165 KB |

- AgilentMseChromatogramTestAsNegativeSmallMolecules: 21 / 21 / 25 iterations under the server GC,
  8 in all three rounds under the workstation settings.
- Thresholds: managed gated maximum is <= 0 in both modes (8 KB is far above it); private bytes
  worst 22 KB under the workstation settings against 150; heap worst 11 KB against 20, so little
  room there. At half of every threshold the workstation runs report ConsoleAddAnnotationsFromArgumentsTest
  (11-15 KB/run heap in two of three rounds) and LibraryMultipleTest.
- Caveats: in isolation these tests settle at a median of 9 in both modes, not the 19-24 they take
  in the nightly, so their slowness there depends on what runs before them. Today's leak setting
  (workstation GC, default PGO) was not run, so the GC and PGO contributions are not separated.

## Tasks

- [x] Server GC for TestRunner; SkylineTester Leak checking run sets the quiet settings
- [x] TestRunner shortens the leak check to 18 under the quiet settings
- [x] `leaksamples=` / `-LeakSamples`
- [ ] Nick: test on another machine
- [x] LibraryMultipleTest: not a leak (see Progress Log)
- [ ] Decide whether thresholds tighten (managed and private bytes have room; heap little)
- [ ] Consider the quiet settings for the build.bat / TeamCity pass-1 subsets
- [ ] Optional: a third mode (workstation GC, default PGO) to separate the two effects
- [ ] Relation to #5103 (expanded AgilentMse leak checks) once it merges

## Progress Log

### 2026-12-03 - Session Start

Branch created from origin/master in `sky_leakchecking`; built, measured, and pushed for testing.

**LibraryMultipleTest is not a leak.** With a temporary (uncommitted) override, ran 144 and then 480
leak-check iterations in each mode (`leakcheck-runtime\librarymultiple-*.csv`):

- Workstation + TieredPGO=0: native heap climbs from 7 MB to 12 MB over the first ~60 runs, falls back to
  6.7 MB by run 120 and stays flat at 6,732 KB through run 440.
- Server GC: heap climbs from 16 MB to 27 MB over ~160 runs, drops to 16 MB at ~200, then flat for 280 runs.
- Managed: 2.41 to 2.47 MB in steps, flat from run 241. Handles bounded (403-412, 505-509).

The heap grows and is later released, so the leak check fails if it ends during the growth phase
(the nightly's 19-24 iterations). Whether to add an `ExpandedLeakCheck` for it should wait for the
quiet-mode nightlies; it needed more than 18 in only one of three rounds.

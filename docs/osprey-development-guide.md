# Osprey Development Guide

> **Launching anything that runs more than a few minutes?** Read
> [long-running-jobs-guide.md](long-running-jobs-guide.md) first. Osprey runs and
> `regression.ps1` are long enough to be killed by the harness mid-run, and the
> obvious way to capture their output puts a blank console window on the developer's
> desktop for the life of the job.

> **Conventions -- read this first.** This guide's deep-dives (parity doctrine,
> bisection, HPC flags, determinism) are shared by both implementations, but **which
> coding-convention set applies depends on which tree you touch** -- and that changed
> once the C# port became the path forward (it is no longer "maccoss/osprey is the
> master project"):
> - **C# Osprey (`pwiz_tools/Osprey`)** follows the Skyline rules in the `ai/*.md`
>   files IN FULL: `ai/CRITICAL-RULES.md` (no async/await, resource strings, CRLF,
>   `_camelCase`, helpers-after-callers), `ai/STYLEGUIDE.md` (control flow -- incl. **no
>   single-line `if`** -- using-directive order, file headers), `ai/TESTING.md`, and
>   `ai/WORKFLOW.md` (branch/commit/PR format). They are not optional just because this
>   file's deep-dives are Rust-heavy; the `/osprey-development` skill points at them.
> - **Rust osprey (`C:\proj\osprey`)** follows upstream conventions (LF endings,
>   `cargo fmt` / `clippy -D warnings`, upstream commit prose); the `ai/*.md` Skyline
>   rules do NOT apply there.

**Osprey is .NET 10 (net10.0) only, and stays that way.** Unlike Skyline and ProteoWizard,
Osprey has no reason to ship as .NET Framework 4.7.2 or .NET 8.0, so net472 and net8.0 are
not coming back. Scripts and docs name `Release\net10.0`; a `net8.0` or `net472` folder under
a checkout's `bin/` or `obj/` is a stale build to delete, never a fallback. (The port branch
that brought this in was named `..._net8_port` for history; it targeted .NET 10.)

**Status.** C# Osprey (`pwiz_tools/Osprey`) is the official Osprey: it ships with
Skyline the way SkylineBatch and AutoQC do, and is versioned on the Skyline scheme
(`YEAR.ORDINAL.BRANCH.DOY` from the Jamfile constants), not the old Rust release
number. The Rust implementation (`maccoss/osprey`) is not released; it is the
**parity mirror** for the standing C#<->Rust byte-identity gate (see "The parity
gate is a STANDING requirement" below), so substantive C# changes still ship a
companion Rust PR, but C# is the source of truth and its committed golden
regression (`regression.ps1`) is the primary correctness gate. Do not treat Rust
drift as a blocker for C# work that the goldens and the oracle already cover.

Development conventions for work on the `maccoss/osprey` Rust
project. Referenced by `TODO-OR-*.md` files, which may have workflow
rules that differ from the Skyline-mainline conventions documented
in `ai/WORKFLOW.md`.

> **Docs are classified by SUBJECT, not by reader.** *What the code does* - architecture,
> the file contract, the algorithms, the CLI - lives with the code in
> `pwiz_tools/Osprey/docs`. *How we work on it* - gates, datasets, machine paths, env
> vars, run layout, measured costs - lives here. Where this guide states a rule that
> `docs/` owns, it links rather than restates, so the two cannot drift. Code-side start
> points: **`docs/00-pipeline-architecture.md`** (architecture + file contract; read
> before changing what any task reads, writes, or keeps) and **`docs/README.md`** (the
> ordered algorithm index).

## File header attribution (C# Osprey)

The `Original author:` line names **the developer who created the file with
Claude** -- i.e. the author of the PR that adds it -- NOT a fixed person.
`ai/STYLEGUIDE.md` already spells this out (`[Author Name]`); the osprey-only
trap is that **every existing Osprey C# file was authored by Brendan (he wrote
the port), so seeding a new file's header by copying a sibling carries
`Brendan MacLean` forward verbatim** -- wrong whenever someone else is the
author. Skyline never hits this because its files have many authors. When you
add a file, set `Original author:` to the real author, not whatever the
neighboring file says.

For example, files added by a Mike MacCoss PR use:

```csharp
/*
 * Original author: Michael MacCoss <maccoss .at. uw.edu>,
 *                  MacCoss Lab, Department of Genome Sciences, UW
 * AI assistance: Claude Code (Claude <Model>) <noreply .at. anthropic.com>
 *
 * Based on osprey (https://github.com/MacCossLab/osprey)
 *   by Michael J. MacCoss, MacCoss Lab, Department of Genome Sciences, UW
 *
 * Copyright <Year> University of Washington - Seattle, WA
 * ...
 */
```

The rest of the `ai/STYLEGUIDE.md` header applies in full -- only the
`Original author:` identity varies by who wrote the file. Existing files keep
their original author (Brendan's port files stay Brendan); do not rewrite
history. Keep the `Based on osprey ... by Michael J. MacCoss` line on every
Osprey file regardless of author -- that credits the tool's origin, separately
from who authored this particular file.

## Workspace structure

`maccoss/osprey` is a Cargo workspace with 7 crates:

| Crate | Role | Notable source |
|---|---|---|
| `osprey-core` | Data types, configs, enums | `src/types.rs`, `src/config.rs` |
| `osprey-io` | mzML reader, library loaders, blib writer | `src/mzml/parser.rs`, `src/library/` |
| `osprey-scoring` | XCorr, cosine, batch scoring | `src/lib.rs` (SpectralScorer), `src/batch.rs` |
| `osprey-chromatography` | RT calibration, peak detection | `src/calibration/`, `src/cwt.rs` |
| `osprey-ml` | Machine learning (SVM, matrix, q-value) | `src/svm.rs`, `src/matrix.rs` |
| `osprey-fdr` | Percolator, protein FDR | `src/percolator.rs` |
| `osprey` (binary) | Main entry + pipeline orchestration | `src/pipeline.rs`, `src/main.rs` |

Workspace manifest: `Cargo.toml` at the repo root lists all seven
as workspace members.

## Osprey project layering

**Osprey stays a standalone, out-of-process EXE.** Skyline runs it as a separate
process, never embeds it in-process, and that is a settled non-goal - so the
heavyweight concrete pipeline tasks living below the exe is a layering choice, not
a debt to pay down for embeddability. Future code sharing with Skyline goes
through `pwiz_tools\Shared` (where the `Common*` projects, `ProteoWizardWrapper`
and `BiblioSpec` already live), as its own PR driven by a real sharing need; land
genuinely shared, stateless code in an Osprey project first.

The C# port at `pwiz_tools/Osprey/` started from the Rust crate split and has
grown to these `.csproj`s (`ls pwiz_tools/Osprey/*/*.csproj` is the check):

| Project | Role |
|---|---|
| `Osprey.Core` | Data types, configs, enums, env-var wrapper (`OspreyEnvironment`), the output seam. Atomic writes go through CommonUtil's `SimpleFileSaver`. **Bottom of the dependency graph -- everything else depends on Core.** |
| `Osprey.IO` | Library loaders, parquet readers/writers, sidecars, blib writer |
| `Osprey.ML` | Machine learning (SVM, PEP, matrix) |
| `Osprey.Chromatography` | RT calibration (`RTCalibrator`), peak detection |
| `Osprey.Scoring` | XCorr, cosine, batch scoring |
| `Osprey.FDR` | Percolator, protein FDR, reconciliation |
| `Osprey.Diagnostics` | `OSPREY_DIAGNOSTICS`-only diagnostics seam (`IOspreyDiagnostics`, `OspreyDiagnosticsLog`); references Chromatography, Scoring and FDR |
| `Osprey.Tasks` | The pipeline tasks (`PerFileScoringTask`, `FirstPassFdrTask`, `PerFileRescoreTask`, `SecondPassFdrTask`), `PipelineContext`, blib / report / FDRBench output writers |
| `Osprey` (main) | CLI (`Program`), run planning, `OspreyFileDiagnostics` dumps |
| `Osprey.Test` | Unit tests |

### Sharing rule: push down to Core

When a class defined in one component is needed by another, **push it
down into `Osprey.Core`**. Don't reference across siblings (cycles
are impossible on Core's level; everywhere else, cross-references either
fail to compile or invite hidden coupling), and don't duplicate the
logic (DRY -- see `ai/CRITICAL-RULES.md`).

The default move when a new cross-component need surfaces is "move the
existing class down to Core" (one file move + namespace change + caller
using-statement updates), not "create a new project". Reserve a new
project (e.g. a hypothetical `Osprey.Util`) for when multiple
shared utilities accumulate enough to justify the project boilerplate.

### No direct env-var reads in business code

Production code MUST NOT call `System.Environment.GetEnvironmentVariable`
inline. Env-var-derived settings live in dedicated wrapper classes:

- `OspreyEnvironment` (in `Osprey.Core`) for production / throttling
  / algorithm-variant flags read by the pipeline.
- `OspreyDiagnostics` (in `Osprey` main) for cross-impl bisection
  dump flags.

Both expose env vars as `static readonly` fields read once at process
start, so call sites stay clean and the env-var contract is documented
in one place. The same Rust convention applies in `osprey-core`'s
`diagnostics` module (`is_dump_enabled`, `exit_if_only`).

When a new env var is needed in a project that the wrapper class doesn't
yet live in, push the wrapper down to Core first (see "Sharing rule"
above), then add the new field.

### Adding a command-line argument: it is a Skyline setting too

Every argument is declared once, in `pwiz_tools/Osprey/Osprey/OspreyCommandArgs.cs`, and
`Osprey --help properties` exports the ones that are settings of a run as JSON, which Skyline's
Additional Settings grid (the Osprey Search wizard and Build Library's Carafe source) reads from
the installed Osprey - so an argument added here appears in Skyline with no Skyline change. A new
declaration therefore says which it is, and `TestPropertiesExport` fails until it does:

- A setting of a run: give it `Scope = OspreyPropertyScope.search` (or `library`, `digest`,
  `tuning`: when it applies), a `PropertyType` for a number, integer or path (a flag and a listed
  value are inferred), a `DefaultValue` when Osprey names one, `MinValue`/`MaxValue` for a range,
  and its label in `OspreyCommandArgUsage.resx` under the usage key plus `_property`
  (`_run_fdr_property`), with the usage text as its tooltip.
- An input, an output, a command or an internal switch: no `Scope`, and its name added to the
  not-a-property list in `TestPropertiesExport`.

The CarafeSharp declarations Osprey hosts get theirs from `CarafeCommandLine.DeclareProperties()`
and `CarafeCommandArgUsage.resx` (`_nce_property`). What Skyline's own pages bind is listed in
`OspreyHelpers.FormBoundArguments` and stays out of the grid.

### User-visible output: one CommandStatusWriter, never raw Console.*

All user-visible output goes through **one `CommandStatusWriter`**
(`pwiz.Common.SystemUtil`, PortableUtil), held by the exe as `Program._out`, so
`--timestamp` / `--memstamp` prefixing and `--log-file` redirection apply to
every line uniformly - that uniform stamping is what `perfviz` and the memory-band
analysis read. Below the exe, code writes through the shared seam
`CommandOutput.Out` (`pwiz.Common.SystemUtil`), which `Program` points at `_out`;
Osprey's `--perf-stats` and `--verbose` gates stay on `OspreyOutput`. Only
`--version` / `--help` write to stdout; everything else is stderr-by-default
through the seam. Do not call `Console.Write*` / `Console.Error` directly
anywhere, and do not add a second writer.

`Osprey.Diagnostics` is **`OSPREY_DIAGNOSTICS`-only debug code and must not sit on the mainline
output path**: routing a mainline `[TIMING]` / `[COUNT]` line through
`OspreyDiagnosticsLog` conflates mainline with debug (and would need a
`FDR -> Diagnostics` reference, a cycle, since Diagnostics already references
FDR). The contract is "`OSPREY_DIAGNOSTICS` turns it on, otherwise silent": a task may call the
diagnostics seam to emit a diagnostic dump, but no mainline line is produced by it.
A new long-running loop reports through the shared `ProgressReporter`
(`pwiz.Common.SystemUtil`, moved from Osprey.Core); Skyline's `ProgressStatus` /
`IProgressMonitor` route is not pursued for the command-line tools (Brendan, 2026-10-14).

### Reusing Skyline infrastructure: share it in CommonUtil, or write a thin Osprey version?

This keeps coming up (ProgressReporter, SimpleFileSaver, ProducerConsumerWorker). The rule the decisions so far
follow:

- **Reuse it from `pwiz_tools/Shared/CommonUtil`** when the class is generic and depends only on `System` (and
  CommonUtil itself). `Osprey.Core` and `Osprey` already reference `CommonUtil.csproj`, and every Osprey project sits
  above Core.
- **Move it into CommonUtil** when it is generic but still lives in Skyline or Osprey (ProgressReporter moved from
  Osprey.Core into `pwiz.Common.SystemUtil`). Do not copy it.
- **Write an Osprey-specific version** only when the Skyline class carries contracts a command-line tool should not
  take on: GUI or document-model types, Skyline's `ProgressStatus` / `IProgressMonitor`. `SimpleFileSaver`, not
  Skyline's `FileSaver`, is that case for atomic writes.
- **Missing behaviour goes into the shared class or beside it**, not into a fork. For example,
  `ProducerConsumerWorker` (`CommonUtil/SystemUtil`) hands items over in completion order; a writer that must keep
  window order (byte-identical output) adds a reorder buffer on top of a one-consumer `QueueWorker`. If that is
  generic, it belongs next to the worker in CommonUtil.

### Atomic file writes: SimpleFileSaver (never a cross-volume temp + move)

Every DURABLE artifact -- anything a later step, a resume, or the user reads
back (`calibration.json`, `reconciliation.json`, `.fdr_scores.bin`,
`.osprey.task`, `.spectra.bin`, the derived `<lib>.blib`, `.scores.parquet`, `.blib`, the
`--fdrbench` input) -- is written through `SimpleFileSaver` (in `pwiz_tools/Shared/CommonUtil`),
never straight to its final path:

```csharp
using (var saver = new SimpleFileSaver(finalPath))
{
    using (var stream = new FileStream(saver.SafeName, FileMode.Create, FileAccess.Write))
    using (var w = new BinaryWriter(stream))   // or StreamWriter / File.WriteAllText(saver.SafeName, ...)
    {
        // ... write to saver.SafeName ...
    }
    saver.Commit();   // after the inner writer closes (flushed), inside the saver using
}
```

`SimpleFileSaver.SafeName` is a **same-directory sibling** temp; `Commit()` is a
same-volume rename (a metadata-only op) -- atomic, and it CANNOT truncate.

*Why* every artifact must commit this way -- presence proving completeness is
what lets every reader in the pipeline skip a completeness check -- is principle
P8 in `pwiz_tools/Osprey/docs/00-pipeline-architecture.md`. What follows here is
the coding rule.

**Never write to a separate temp directory (e.g. `Path.GetTempPath()`) and
then `File.Move`/`File.Copy` to the final path.** That crosses volumes, so
`File.Move` degrades to a byte copy that can silently land a *truncated* file
on CIFS/NFS/NAS -- the failure mode Rust guards with `copy_and_verify`. The
same-directory rename sidesteps it entirely, so no post-move size/hash
verification is needed on the C# side (`copy_and_verify` need not be ported).
The parquet writer once did exactly this anti-pattern (temp in the system temp
dir + `File.Move`, mislabelled "safe NAS writes"); it now uses `SimpleFileSaver`.

**Exempt:** `OSPREY_DIAGNOSTICS` dumps (`OspreyFileDiagnostics` etc.), the streaming
CLI log, and test fixtures -- transient or append-streaming files that are not
durable pipeline artifacts.

## Repositories

| Path | Remote | Purpose |
|---|---|---|
| `C:\proj\pwiz\pwiz_tools\Osprey` | `ProteoWizard/pwiz` | **The official C# Osprey.** Source of truth; ships with Skyline. Branches and PRs follow the pwiz workflow (see "Commit and PR conventions" for the current base branch). |
| `C:\proj\osprey` | `maccoss/osprey` (SSH) | **Parity mirror.** The unreleased Rust implementation, kept for the standing C#<->Rust byte-identity gate; companion Rust PRs branch here. Also the upstream baseline for `Bench-Scoring.ps1` when checked out to `main`. Brendan has push access. |
| `C:\proj\osprey-fork` | `brendanx67/osprey` | **Retired fork.** Preserved as archive; do not extend. Several session's scripts still reference it for legacy but new work ignores it. |

(Rename from `osprey-mm`/`osprey` to `osprey`/`osprey-fork` completed
2026-04-21. Any remaining scripts or docs that mention `osprey-mm`
should be updated to `osprey` when touched.)

Companion Rust PRs go to branches on `maccoss/osprey` directly, never to
the fork. Push directly; create PR with
`gh pr create --repo maccoss/osprey`.

**Bench-Scoring discipline**: `C:\proj\osprey` is shared between
active branch work and `Bench-Scoring.ps1`'s upstream-baseline role.
Before running a benchmark, check out `main` (`git checkout main`)
so the baseline measurement isn't polluted by in-progress changes.

## Build and test commands

**Use the wrapper scripts under `ai/scripts/Osprey/`**, not raw
`cargo` commands. Wrappers enforce a consistent build environment
across developer machines (independent of which Visual Studio version
happens to be installed), and also serve as the single place to thread
new knobs like `-OspreyRoot` through every caller.

The wrappers set:

- `CMAKE_GENERATOR = "Ninja"` -- avoids the `cmake` crate's
  auto-detected "Visual Studio NN YYYY" generator string, which will
  not match the `cmake.exe` on PATH once a developer installs a newer
  VS than the bundled `cmake.exe` knows about.
- `VCPKG_ROOT = "$env:USERPROFILE\vcpkg"` -- required by
  `openblas-src` and friends to locate prebuilt BLAS.

**One-time setup: Ninja must be on PATH.** Visual Studio installs
bundle a Ninja binary. Add the VS 2022 Community copy to the User
PATH once, then restart your shell:

```powershell
[Environment]::SetEnvironmentVariable(
    "Path",
    "$([Environment]::GetEnvironmentVariable('Path','User'));C:\Program Files\Microsoft Visual Studio\2022\Community\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja",
    "User"
)
```

Prefer the VS 2022 path over VS 2026 preview -- the 2026 folder may
be renamed as the preview evolves. If VS is installed under a
non-Community edition (Professional, Enterprise), substitute the
edition name.

Raw `cargo build`/`test`/`clippy` works only if the developer happens
to have both of these set (e.g. in a shell profile) *and* the machine's
installed `cmake.exe` understands the `cmake` crate's picked generator.
That's fragile across machines; the wrapper is authoritative.

**Primary wrapper**:

```bash
# Build release (default is C:\proj\osprey = maccoss/osprey primary)
pwsh -File ./ai/scripts/Osprey/Build-OspreyRust.ps1

# Build a different tree (rare; e.g. the retired fork at C:\proj\osprey-fork)
pwsh -File ./ai/scripts/Osprey/Build-OspreyRust.ps1 -OspreyRoot C:/proj/osprey-fork

# With format + lint + tests (mirrors what CI runs -- use before every push)
pwsh -File ./ai/scripts/Osprey/Build-OspreyRust.ps1 -Fmt -Clippy -RunTests
```

**CI parity check**: the `maccoss/osprey` GitHub Actions workflow
runs `cargo fmt --check`, `cargo clippy --all-targets --all-features
-- -D warnings`, and `cargo test` on Linux/macOS/Windows. Running
the wrapper with `-Fmt -Clippy -RunTests` exercises the same gates
locally. A few lints are CI-only flavored (e.g.
`clippy::items-after-test-module` — test modules must be the last
item in the file, not sandwiched between pub items); check CI on the
first push of every new branch to catch these early.

**Raw cargo reference** (for understanding what the wrappers run):

```bash
cargo build --workspace --release
cargo test --workspace                         # includes inline #[cfg(test)]
cargo clippy --workspace -- -D warnings        # Rust equivalent of ReSharper
cargo fmt --all -- --check
cargo test -p osprey-scoring                   # single crate
```

Targets **Rust 1.75+** (see workspace `rust-version`). Check
`rustup show` if you get toolchain-related compile errors.

**Prerequisites on a fresh Windows machine.** None of the commands above work
until the toolchain AND its native dependencies are installed - and both
failures are easy to misread:

| Symptom | Missing |
|---|---|
| `Build-OspreyRust.ps1: The term 'cargo' is not recognized` | rustup / the Rust toolchain |
| build script panic: `vcpkg failed to find OpenBLAS package ... VcpkgNotFound` | vcpkg + `openblas` / `openssl` packages |
| the built `osprey.exe` exits `-1073741515` (`0xC0000135`) with no message | `C:\vcpkg\installed\x64-windows\bin` (holding `openblas.dll`) not on `PATH` at RUN time |

The second one is the trap: the toolchain installs cleanly and `rustc --version`
answers, so the machine looks ready, but `maccoss/osprey` links native OpenBLAS
through the `openblas-src` crate and cannot build without it. CI hides this -
the GitHub runners ship vcpkg preinstalled, so `.github/workflows/ci.yml` only
has to run `vcpkg install openblas:x64-windows openssl:x64-windows`.

**The third is the same dependency one step later, and it is easy to miss because
`VCPKG_ROOT` fixes the BUILD and nothing else.** `0xC0000135` is
`STATUS_DLL_NOT_FOUND`, but it surfaces as a bare numeric exit code from whatever
wrapper launched the binary - `Compare-EndToEnd-Crossimpl.ps1` reports only
`Tool exited -1073741515` - so it reads like a crash inside the run rather than a
missing prerequisite. Prepend the vcpkg bin directory whenever you RUN the Rust
binary, not just when you build it. The scripts under `ai/scripts/Osprey` now
do this themselves (`Add-VcpkgRuntimeToPath`, called from `Get-OspreyRustExe`
in `Dataset-Config.ps1`, since 2026-10-11); a hand-run exe still needs:

```powershell
$env:PATH = "C:\vcpkg\installed\x64-windows\bin;$env:USERPROFILE\.cargo\bin;$env:PATH"
$env:VCPKG_ROOT = 'C:\vcpkg'
```

Cost three attempts to diagnose on 2026-08-10 while running the cross-impl sidecar
parity harness.

Full setup (winget for rustup, then vcpkg) is in
**ai/docs/new-machine-setup.md**, Phase 7 - "Rust toolchain + LSP for
maccoss/osprey work". Note that `%USERPROFILE%\.cargo\bin` and `VCPKG_ROOT`
land in the USER environment, so a Claude Code session that was already running
when they were installed will keep reporting `cargo` as not found until it is
restarted.

**If the wrappers don't cover your task** (e.g. full-workspace
test + clippy for a baseline sanity check, or running the binary from
a non-default tree): extend the existing script. See "Running against
a non-fork tree" below for script-by-script parameterization status.

### Running against a non-default tree

Under the post-2026-04-21 layout, `C:\proj\osprey` is the single
primary tree (what was previously `osprey-mm`). Scripts have
residual parameterization from the dual-tree era:

| Script | Accepts alternate tree? | Notes |
|---|---|---|
| `Build-OspreyRust.ps1` | `-OspreyRoot` param, default `C:\proj\osprey` | Works on any tree |
| `Bench-Scoring.ps1` | Hardcoded two-tree comparison (historical) | May need updating once the legacy fork references are swept out |
| `Run-Osprey.ps1` | Check before invoking on a non-default tree | Older script; may still hardcode a path. **Runs in place**: the exe writes its per-file outputs (`.scores.parquet`, `.spectra.bin`, `.calibration.json`, `.osprey.task`) next to each input mzML, so never point `-TestBaseDir` at a read-only source such as the Perftests fixture - copy the mzML + library into a scratch base (`D:\test\osprey-runs\<dataset>`, the `OSPREYDEV_TEST_BASE_DIR` default) first. `regression.ps1` copies for you; this script does not. |
| `Test-Features.ps1` | `-CsharpRoot` param with auto-detect across `pwiz-work1` / `pwiz` / `pwiz-work2` | The Rust side always uses `C:\proj\osprey` |

When extending these scripts, the canonical Rust root is
`C:\proj\osprey`. Do not reintroduce the `osprey-mm` name.

## Long runs lock Osprey.exe - snapshot the binary first

**Windows locks a running executable.** A long Osprey run holds
`Osprey\bin\x64\Release\net10.0\Osprey.exe` open for its whole duration, so MSBuild cannot
relink and **every build fails until the run ends**. On an overnight regression or a
multi-hour large-file run that blocks all code work - you cannot respond to review
feedback, cannot try a fix, cannot even build to check a compile error. Sessions have
promised to "address Copilot comments while the test runs" and then discovered they could
not build.

**Copy the binaries somewhere off the build tree and run the long job from the copy.**

```powershell
$src  = 'C:\proj\pwiz\pwiz_tools\Osprey\Osprey\bin\x64\Release\net10.0'
$snap = 'D:\test\osprey-runs\_bin\master-snapshot'
New-Item -ItemType Directory -Path $snap -Force | Out-Null
Copy-Item "$src\*" $snap -Recurse -Force
```

That output directory is self-contained (~27 MB, about a second). Point the long job at it:

```powershell
# Both harnesses take -Exe (or -SourceRoot for a whole checkout)
.\Run-SeaAd.ps1            -Exe "$snap\Osprey.exe" ...
.\Measure-Stage6Rescore.ps1 -Exe "$snap\Osprey.exe" ...
```

The build tree is then free the entire time.

**The snapshot is also a pinned baseline.** After three more commits you still know exactly
which binary produced the numbers in that run - which is what makes a before/after A/B
meaningful. This is the same reasoning as the pinned `pwiz-perfbase` worktree
`Test-PerfGate.ps1` uses, one level down: worktree for a perf A/B, binary copy for "do not
block my build".

**Three traps that cost real runs:**

1. **Do not rebuild while a GATE is running, even if the build succeeds.** If the long job
   runs from the snapshot, your build will succeed - but `regression.ps1` launches
   `Osprey.exe` from the BUILD TREE once per phase, so rebuilding mid-run silently mixes
   two binaries across phases and the parity result is meaningless. Either wait, or run the
   gate itself from a snapshot too. A parity run was discarded for exactly this.
2. **A snapshot taken on a different day fails the version check.** Osprey stamps a daily
   version (`YEAR.ORDINAL.BRANCH.DOY`) into every `.scores.parquet` and refuses to consume
   one written by a different daily build - `osprey version mismatch: parquet was scored
   with 26.1.1.208 but current binary is 26.1.1.209`. Prep artifacts one day and measure the
   next and it hard-fails in a way that looks like a code bug. Pin
   `OSPREY_VERSION_OVERRIDE` to the version that wrote the artifacts (`regression.ps1` pins
   `26.1.1.0` for the same reason; `Measure-Stage6Rescore.ps1` takes `-VersionOverride` and
   auto-detects from the prep log).

3. **`-NoBuild` trusts the Release tree, and the Release tree is not a function of HEAD.** The
   obvious check - "the binary is newer than my last commit, so it is current" - is not sound.
   Any experiment that builds a DIFFERENT tree leaves a newer binary behind: reverting the
   product code to prove a defect pre-exists on master, checking out a baseline commit, building
   a sibling worktree into the same path. A later `-NoBuild` run then gates the EXPERIMENT's
   code and reports a confident red for a branch that fixes the very thing. This has happened
   in both directions - a Debug build followed by `-NoBuild` (which reads Release) cost 25
   minutes, and a leftover reverted-to-master Release build cost a full Stellar+Astral cycle,
   reproducing the pre-change failure signature exactly. Rebuild Release, or simply drop
   `-NoBuild` and let `regression.ps1` build - a second invocation's build is a no-op. Reach for
   `-NoBuild` only when you built Release yourself in this session and nothing has run since.

Related: `Run-SeaAd.ps1`'s `-SourceRoot` warning covers the sibling hazard - taking the exe
from a shared worktree someone else is actively developing in means the run measures THEIR
in-progress branch and holds THEIR DLLs so their builds fail. Both halves are silent.

### Hard-linking artifacts between runs: safe when you own the validity state

Staging `.scores.parquet` / `.calibration.json` into a new `--output-dir` by HARD LINK is
the normal, cheap way to chain runs, and it has been used successfully many times. A copy of
82 Astral parquets is ~135 GB; a link is instant.

The hazard is narrower than "hard links are unsafe", and worth stating precisely because the
over-broad version costs an hour of pointless copying. **The source run is never overwritten
through a link.** Every durable artifact is written with `SimpleFileSaver` (sibling temp + rename,
above), which replaces the *directory entry*; the other links keep the old content - verified
on this machine with a two-link probe (`New-Item -ItemType HardLink`, rewrite one side, read
the other), and it is what makes the `D:\test\osprey-runs\chs-seer\runs\*` link farm safe,
where one 446-file bed's sidecar is shared by ten run dirs. The hazard when the validity key
does NOT match is an unexpected re-score into your OWN directory: hours of Stage 1-4, and a
run dir that silently diverges from the bed you thought you staged, so an A/B against a
sibling is no longer comparing what you meant. So:

- **Chaining your own runs in one session** - you just produced those artifacts and know the
  key. Link freely. This is the common case.
- **Picking a run up COLD from a prior session** - the key is unverified. `pick=`,
  `pickmodel=`, the library hash and the daily version all participate, and any of them can
  have moved since. Either copy, or verify first.

**Verifying is cheap, so prefer it to copying.** Seed a scratch `--output-dir` with ONE
file's `.scores.parquet` + `.calibration.json` and their `.PerFileScoring.osprey.task`
sidecars, run that single file, and look for:

```
[TASK] PerFileScoring:skipping (outputs valid)
```

`SearchParameterHash` covers scoring parameters, NOT the input file list, so a one-file probe
proves the key for the whole set. Minutes and ~2 GB, after which linking the other 81 is
safe. If it says `PerFileScoring:starting` instead, the key moved and the full set would
have re-scored into your directory.

Do not generalise the "links are safe" half to non-Osprey writers: a tool that opens the
destination and truncates it writes THROUGH every link. When in doubt, run the two-link
probe - it takes seconds.

## Test data locations

Not committed; lives on the developer workstation:

- `D:\test\osprey-runs\stellar\` -- 3 Stellar mzML files, ~1 GB each
- `D:\test\osprey-runs\astral\` -- 3 Astral HRAM mzML files, ~5-10 GB each

Dataset-specific configuration:
`ai/scripts/Osprey/Dataset-Config.ps1`.

## Large named datasets: USE THE EXISTING RUNNER, do not write a harness

The 3-file gate datasets above are not the only ones. Each large cohort has **one sanctioned
runner** in its own folder, with a README carrying the measured facts (wall time, disk, the
traps). Read that README before running anything at that scale.

| Dataset | Folder | Runner |
|---|---|---|
| SEA-AD Pilot-MTG, 82 Astral DIA files | `ai/scripts/Osprey/SEA-AD/` | `Run-SeaAd.ps1` |
| TDP-43 Plasma EV-Quant | `ai/scripts/Osprey/TDP43/` | `Run-Tdp43.ps1` |

Everything dataset-independent lives in `ai/scripts/Osprey/Common/OspreyDatasetRun.psm1`, shared
by both; each runner contributes only the descriptor (where the data is, what the files are
called, the defaults). Arms that differ only in decoy mode, entrapment ratio or pass-2 mode are
**parameters**, not new scripts - running them through one script with identical logging is what
makes them comparable.

**Do not adapt a one-off script out of `ai/.tmp/` into a new harness, even when a handoff points
at one.** A `.tmp` runner is a previous session's shortcut. `Run-SeaAd.ps1` says in its own
synopsis that it "replaces the one-off harnesses" that preceded it. Writing another one
re-acquires every trap these folders already document. Measured cost of doing exactly that on
2026-08-11:

* `--work-dir` **relocates the `.spectra.bin` cache**, so a data directory that already holds
  the caches rebuilds all 82 of them - ~70 min and ~340 GB of pointless writes. The runners pass
  `--output-dir` for this reason. Mechanism, since the error surfaces somewhere else entirely:
  `_config.CacheDir = _cacheDir ?? _workDir` (`OspreyCommandArgs.cs`) and an explicit `CacheDir`
  wins outright in `ArtifactPaths.ResolveCacheDir`, so the "beside the data file" preference is
  never reached. Use `-CacheDir` only when the input directory is genuinely read-only.
* `--fdrbench-pass` is **inert without `--fdrbench <input.tsv>`** - it warns and writes nothing.
  The runners supply the input path automatically.
* The **peak-pick model appears nowhere in Osprey's log.** The runners export `OSPREY_PICK_LDA`
  in both directions and record it, the experiment aggregation and the qualify-by mode in the
  banner, the `run.log` START line and the output directory name. A hand-rolled script produces
  numbers whose discovery-set configuration cannot be reconstructed afterwards.
* The runners propagate Osprey's exit code (without it a failed run exits 0 and an overnight
  harness reads failure as success) and refuse to adopt a populated output directory unless you
  pass `-Resume`, because Osprey silently adopts per-file caches it finds there.

**Fix the committed script; do not rebuild one.** Before writing any runner, gate or harness,
`ls ai/scripts/Osprey` and read its `README.md` - the tool usually exists
(`New-OspreyResumeStage.ps1`, `Test-Snapshot.ps1`, `Test-Full-Regression.ps1`,
`Measure-Pipeline.ps1`, `ModelDiagnostics/`), and it has absorbed defects a fresh one would
re-acquire: a one-off written to test a partial resume amputated artifacts IN PLACE in a run
directory, while `New-OspreyResumeStage.ps1` already stages a disposable hard-link copy for
exactly that reason. Starting from the committed script is also how its own gaps get found and
fixed. **A new regression assertion is a MODE in `pwiz_tools/Osprey/regression.ps1`**, next to
the existing modes, not a sibling script - that is what gives it the golden-comparison machinery
and gets it run on TeamCity.

**Run `-WhatIf` first.** It prints the resolved exe, data dir, library, cache count and the full
command line without starting anything - the cheap way to confirm a multi-hour run is pointed at
what you think it is. Paths resolve from parameter, then environment variable
(`OSPREYDEV_SEAAD_DIR` / `OSPREYDEV_SEAAD_LIB`, `OSPREYDEV_TDP43_DIR` / `OSPREYDEV_TDP43_LIB`), then a known
fallback, and hard-fail with a README pointer rather than searching an empty directory for hours.

Also in `ai/scripts/Osprey/SEA-AD/`: `Convert-SeaAdRaw.ps1` (raw -> mzML),
`New-SeaAdLibrary.ps1` (derive a library variant without Carafe or a GPU),
`Clear-StandbyCache.ps1` (evict the Windows standby list so the next read of a large file is
genuinely cold - a new *session* does not do this, the cache is machine-wide),
`Test-SpectraCache.ps1`, and `Measure-Stage6Rescore.ps1`.

**Choosing a NEW large dataset** - what exists, how big, how to get access, and how to budget the
download: `ai/docs/osprey-large-datasets.md`.

## Cross-implementation parity testing

### The parity gate is a STANDING requirement -- mirror every substantive change in Rust

The C#<->Rust byte-identity gate is **not** being retired soon. It is kept
deliberately because it is too valuable: Mike's parallel Rust work plus the
byte-identity comparison keep catching real divergences, and that extra testing
outweighs the double-PR overhead. Treat it as a durable gate, not an
about-to-go one.

**Rule: every SUBSTANTIVE C# change ships with a companion Rust PR** in
`maccoss/osprey` that keeps the two implementations at bit-parity. "Substantive"
= anything that can move the numbers or the discovery set: scoring, calibration,
LOESS/KDE, SVM/Percolator, FDR, decoy generation, reconciliation, blib output.
Pure-C# refactors that are byte-neutral (file moves, comments, renames that don't
touch output) do NOT need a Rust mirror.

Workflow:
- Open the C# PR and a companion Rust PR in `maccoss/osprey`, branched off the
  **current parity base** (e.g. `reconciliation-v3-first-pass-base-ids`).
- Validate the pair with `Compare-EndToEnd-Crossimpl` at 1e-9 on **Stellar AND
  Astral** before merging either side.
- **Stellar + Astral is NOT sufficient for a change that touches library protein
  identity.** Both use the clean `SkylineAI_spectral_library.tsv`; only
  `StellarLibraryDecoy` / `AstralLibraryDecoy` use a Carafe-built
  `carafe_spectral_library.tsv`, and those are the ONLY cross-impl datasets that
  carry Carafe's per-peptide `_pepNNNNN` pseudo-accessions (199,999 of the first
  200,000 rows on stellar-libdecoy). A change to protein identity - stripping,
  grouping, parsimony, the pairing manifest - moves protein FDR and the blib on
  those datasets and moves NOTHING on the default two, so the documented pair
  passes green while the implementations disagree. Add the LibraryDecoy datasets
  whenever the change can reach a protein accession. Found on #4573, whose
  `CarafeProteinIdNormalizer` is a no-op on Stellar and Astral by construction.
- **Confirm `C:\proj\osprey` is actually on `origin/main` before believing ANY
  cross-impl result.** Companion Rust PRs are branched there, so it is routinely
  sitting on a feature branch, and `git fetch` alone does not move it. A stale checkout
  produces a divergence that looks exactly like a real parity break, and the
  natural (wrong) reading is "a prior C# PR shipped without its Rust companion".
  That happened on 2026-08-16: `experiment_protein_qvalue` diverged on 2,370
  records per file, which was the #4569 companion (maccoss/osprey#64) already
  merged to main and simply absent from the checkout under test. Check
  `git rev-list --count HEAD..origin/main` before drawing any conclusion, and
  rebuild after moving - the binary is what the comparison actually runs.
- For a **parity-affecting** change (one that deliberately changes the numbers --
  e.g. making Percolator streaming-only, which drops the direct/no-stream path),
  switch BOTH tools together and re-baseline the golden. Parity stays green
  because both sides move to the same new behavior; only the absolute values
  change.

Canonical template pair: **pwiz#4390 (C#) <-> maccoss/osprey#49 (Rust)** -- the
experiment-q best-of-runs clamp. The Rust PR is a single-commit diff whose body
opens with "Mirrors the C# Osprey ... (ProteoWizard/pwiz#NNNN) so the two
implementations stay in cross-impl parity," validated on Stellar + Astral.

The cross-impl bisection infrastructure lives on the C# side (under
`ai/scripts/Osprey/`) but drives both tools:

```
# Stellar parity (fast, ~2 min)
pwsh -File ./ai/scripts/Osprey/Test-Features.ps1 -Dataset Stellar

# Astral parity (slow, ~18 min)
pwsh -File ./ai/scripts/Osprey/Test-Features.ps1 -Dataset Astral

# Re-use existing Rust output (skip the ~16 min Rust run)
pwsh -File ./ai/scripts/Osprey/Test-Features.ps1 -Dataset Astral -SkipRust
```

All 21 PIN features must remain bit-identical at the `1E-06`
threshold. Run this gate after every Rust change that could affect
scoring or calibration.

**Perf benchmark**:

```
pwsh -File ./ai/scripts/Osprey/Bench-Scoring.ps1 -Dataset Stellar -Files Single -Iterations 3
```

Compares upstream Rust (`osprey-mm`), our fork Rust (`osprey`), and
Osprey (C#). `-SkipUpstream` skips the upstream Rust run.

## FDRBench entrapment validation (the correctness oracle)

Cross-impl parity (above) proves the two implementations *agree*. It
says nothing about whether the FDR they both report is *correct*.
**FDRBench is the independent oracle that answers the second question**,
and it is now a first-class gate for any change that can move the
discovery set or the reported q-values (scoring, calibration, FDR,
compaction, reconciliation, decoy handling).

**FDRBench** ([Noble-Lab/FDRBench](https://github.com/Noble-Lab/FDRBench))
is an external Java tool that measures the *true* false-discovery
proportion (FDP) of a search result by the entrapment method: the
search library is spiked with **entrapment** sequences that are known
to be absent from the sample, so any entrapment peptide reported at a
given q-value is a known-false discovery. FDRBench counts them across
the reported ranking and produces an FDP-vs-reported-q curve. Perfect
calibration is the `y = x` line; a curve **above** it means the search
is anti-conservative (under-reporting its true error rate).

- Local install: **FDRBench v1.1.1** jar at `D:\test\fdrbench\`.
- Ground-truth data: Carafe-built entrapment libraries delivered by
  Mike via Panorama (`StellarTest-TargetDecoyLibraries/`,
  `AstralTest-TargetDecoyLibraries/`), each with `target+decoy/` and
  `target+decoy+entrapment/` variants (a `carafe_spectral_library.tsv`
  + an `osprey_library_db_pairing.tsv` FDRBench pairing manifest +
  fasta). Entrapment ratio is 1:1. Staged at
  `D:\test\osprey-runs\{stellar,astral}-libdecoy\`; decoy-stripped
  "generated-decoy" variants at `...-gendecoy\`.

### The doctrine: the oracle wins over parity

When entrapment FDP and cross-impl parity disagree, **the oracle
wins.** Matching a late-breaking (possibly-incorrect) reference is not
a correctness proof. Two decisive precedents:

- **The base_id reconciliation fix** reached Rust byte-parity
  (30674 = 30674, stage-7 + blib @ 1e-9) yet **degraded** entrapment
  FDP on Stellar library-decoy from 0.82% to 1.46% (above the line).
  It was held back rather than shipped to match Rust -- see
  the gendecoy salvage record (ai/todos/completed/2026/07/TODO-20260725_osprey_gendecoy_salvage_or_deadend.md) and
  "Treating both patched sides agree as the fix is a no-op" in debugging-principles.md. Rust HEAD was simply anti-conservative
  there too.
- **The pass-2 protein-FDR investigation:** the oracle showed the
  `--protein-fdr` rescue removal was a near no-op on output and that the
  real anti-conservative source was the 2nd-pass Percolator
  *recalibration* on a decoy-depleted null -- a conclusion no parity
  gate could have reached. See
  pwiz_tools/Osprey/docs/12-second-pass-fdr.md (the retrain was removed in #4528).

Corollary: report every measured cell honestly, and judge any
FDR-affecting code change on the entrapment oracle, not on parity or on
raw discovery count. More raw IDs at a claimed 1% q is *worse*, not
better, if the extra IDs are disproportionately entrapment hits.

### The pipeline (Osprey run -> FDRBench input -> FDP curve)

The committed driver **`ai/scripts/Osprey/Run-FdrBench.ps1`** runs all three
stages below for one cell and prints the calibration metrics (it dot-sources
`Dataset-Config.ps1`, resolves the jar, and parses `fdp.csv` natively -- no
Python needed for the numbers):

```
# Calibrated reference cell (library-supplied decoys, reported level):
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -Dataset StellarLibraryDecoy

# Anti-conservative demonstration (Osprey-generated reverse decoys):
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -DecoySource Generated

# The --protein-fdr pass-2 A/B (same binary, cell A off vs cell B on):
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -ProteinFdr '' -FragmentTolerance 0.4 -OutName A_noprotein
pwsh -File ./ai/scripts/Osprey/Run-FdrBench.ps1 -ProteinFdr 0.01 -FragmentTolerance 0.4 -OutName B_proteinfdr
```

The three stages it wraps:

1. **Osprey emits the FDRBench input TSV.** The committed CLI is
   `--fdrbench <input.tsv>` (one row per precursor, experiment-level
   q) plus `--fdrbench-per-run` (one row per precursor+run, run-level
   q; adds a `run` column). The writer is
   `pwiz_tools/Osprey/Osprey.Tasks/FdrBenchInputWriter.cs` (a port of
   Rust `osprey-io/src/output/fdrbench.rs`
   `write_fdrbench_peptide_input`). It emits **every reported
   (compaction-surviving) target regardless of q-value**, with the raw
   SVM discriminant as the `score` column, so FDRBench sees the full
   reported ranking without truncation at Osprey's threshold.
   Entrapment sequences are marked by `_p_target` in the protein
   accessions and pass through as targets; decoys are excluded. The
   `protein` column is capped at 4000 chars (FDRBench's bundled
   Univocity CSV parser aborts past 4096).

2. **Run the FDRBench jar** on that TSV. The score is
   "higher-is-better", so invoke with `-score 'score:1'`. Runs to date
   are **precursor-level** (`-level precursor`); the FDP is
   parameter-sensitive, so pin `-fold` / `-r`, `-pick first`, and
   `-seed` (the pass-2 oracle used `-level precursor -fold 1
   -pick first -seed 2000`). Entrapment is recognized via the
   `_p_target` marker. FDRBench emits an FDP CSV.

3. **Read the curve.** FDRBench reports **combined FDP** and **paired
   FDP** vs Osprey's reported q. Plot both against `y = x`, **zoomed to
   q,FDP in [0, 0.02]** -- the whole point is deviations below 1%, and
   a 0->1.0 axis hides them. For comparing two methods fairly, also
   read **discoveries at true 1% FDP** (walk the ranking to the point
   where true FDP crosses 1%): a method with a better score recovers
   more real IDs at matched true FDP even if its reported q is equally
   calibrated.

**Pass 1 vs pass 2.** Osprey can emit the FDRBench input at either
pipeline point via `--fdrbench-pass <1|2|both>`.
Pass 1 = the full **pre-compaction** first-pass pool with first-pass q
(byte-equal to Rust `write_fdrbench_peptide_input`); pass 2 (default) =
the **post-compaction** reported set with final q; `both` (#4386) emits
both in one run, suffixing the `--fdrbench` path with `.pass1` /
`.pass2` so a single run validates both passes. **Quote pass-2 for reported FDR** (it
is what the user sees). The p1->p2 delta is itself diagnostic:
library-supplied decoys *tighten* calibration from p1 to p2, generated
decoys *degrade* it.

### The `--model-diagnostics` report (in-process FDP + model views)

`--model-diagnostics` is the SELF-CONTAINED alternative to the FDRBench-jar
pipeline above: Osprey computes the entrapment FDP **in-process** (no jar, no
Python for the numbers) and writes ONE interactive HTML report (printable to
PDF) beside the run output. It carries the FDRBench-matching FDR-calibration
curve (both passes, experiment + per-run scope), the trained-model
feature-contribution table, composite + per-feature score distributions, the
paired decoy-win-fraction, and a per-file summary. Opt-in and off the default
output path -- production scoring output is byte-identical without it. Merged
in #4377.

**Generate + validate one dataset (the committed runner):**

```
# default run -- as of #4395 this already produces BOTH models + the inflated
# pass 2 (the second pass is always on; compare via the report's Pass 1/Pass 2 selector):
bash ai/scripts/Osprey/ModelDiagnostics/Run-ModelDiagnostics.sh stellar
# adds --protein-fdr 0.01 (now only sets the protein-q THRESHOLD, into a separate -pfdr dir):
bash ai/scripts/Osprey/ModelDiagnostics/Run-ModelDiagnostics.sh stellar pfdr
```

The runner clears the FDR-stage caches but KEEPS `*.scores.parquet`, so Osprey
resumes from the (expensive) per-file scoring checkpoint and only re-runs the
fast FDR / rescore / merge stages (~2 min Stellar; Astral re-scores under
`--resolution hram`, ~15-20 min). The report is emitted INSIDE those stages
(`FirstPassFdrTask` writes pass 1 + a data sidecar; `SecondPassFdrTask` appends pass 2
and re-renders) -- there is **no standalone "render the HTML from disk" path**,
and FirstPassFDR must actually RETRAIN (the runner clears the 1st-pass sidecars
to force it) or the model table + per-feature histograms are absent. The runner
then diffs the HTML pass-2 curve vs a stock-FDRBench run of the same TSV via
`Compare/Compare-Fdrbench-Html.py --pass <1|2>` (`RESULT: MATCH` at each gated q).

**The second pass is always on (as of pwiz #4395).** Reconciliation fires a
SECOND Percolator retrain on the post-reconciliation reported pool on ANY run
where Stage 6 rescored entries, independent of `--protein-fdr` (matching Rust,
whose `protein_fdr` is a plain f64 that always runs; the C# gate is
`SecondPassFdrTask.AnyReconciledParquet`). `--protein-fdr` now only sets the
protein-q THRESHOLD (default 0.01), NOT whether the machinery runs. So both
things the retrain does are visible on a plain run with NO `--protein-fdr`:
1. **The Model tab's "1st pass / 2nd pass" selector is populated** -- you see how
   the retrained model reweights the features (e.g. Stellar SG-weighted cosine
   ~44% -> ~30% contribution) and can switch the composite + per-feature
   distributions between the two models.
2. **The pass-2 FDR is shifted upward**, because that retrain runs against a
   decoy-DEPLETED null -- the known anti-conservative source
   (pwiz_tools/Osprey/docs/12-second-pass-fdr.md (the retrain was removed in #4528)). On Stellar libdecoy the
   pass-2 combined FDP is ~1.47% vs the well-calibrated pass-1 ~0.90% (reproduced
   2026-07-09 on the #4395 binary, no `--protein-fdr`). This is now the DEFAULT,
   with no committed off-switch; the fix + a kill-switch
   (`OSPREY_PASS2_QVALUE`) are tracked in
   ai/todos/completed/2026/07/TODO-20260710_osprey_pass2_recalibration_fix.md. Compare the two via the report's
   Pass 1 vs Pass 2 selector within a single run -- no need to toggle
   `--protein-fdr`. (Its interaction with #4390's best-of-runs q-clamp, formerly
   ~5% ID drop, now happens by default too; re-measure its post-#4395 ID effect.)

**Screenshots** (the browser extension can't screenshot `file://`): headless
Chrome via `ai/scripts/Osprey/ModelDiagnostics/Shot-ModelDiagnostics.py <html>
<outdir> <stem>` (it drives the tab / view / feature / pass clicks first). And
the standing gotcha: **NEVER run two Osprey processes at once** (SQLite /
parquet cache corruption) -- serialize dataset runs.

**Library-type behavior** (a quick robustness + degeneracy check): with **no
entrapment** (a plain target+decoy library) the report DROPS the
FDR-calibration tab and keeps the rest; with **Osprey-generated decoys**
(gendecoy) it loudly flags the anti-conservative decoys -- ~11-12% combined FDP
at a reported 1% q with the KPIs in red.

### Validated reference anchors (as of 2026-07-03)

Use these as regression anchors -- a change that moves them needs a
science explanation, not just a green build:

- **Library-supplied (Carafe) decoys are near-calibrated** at the
  reported pass-2 level: Stellar 0.82% (below the line), Astral 1.32%
  (just above). **Osprey-generated reverse decoys are severely
  anti-conservative**: Stellar 16.05%, Astral 12.19% true FDP at a
  claimed 1%. Confirmed on both instruments -- this is Mike's original
  motivation for library-supplied decoys, and the product guidance is
  to prefer them on entrapment libraries.
- **The 2nd-pass Percolator recalibration is anti-conservative and now
  runs by default** (pwiz #4395 made it independent of `--protein-fdr`):
  Stellar library-decoy combined FDP ~1.47% (pass 2) vs ~0.90% (pass 1),
  reproduced 2026-07-09 on the #4395 binary with no `--protein-fdr`.
  Historically measured as 0.92% (2nd pass off) -> 1.57% (on); carrying
  the full 1st-pass score->q null to Stage 7 and transferring q through it
  (TRIC-style) restores 0.86%. Fix + kill-switch:
  ai/todos/completed/2026/07/TODO-20260710_osprey_pass2_recalibration_fix.md.

### Caveats

- **Precursor-level only** so far. Peptide-level FDRBench has errored
  ("entrapment hits > k=1") on these libraries; get Mike's exact
  peptide-level invocation before trusting it.
- The oracle rests on entrapment assumptions: the entrapment sequences
  are truly absent from the sample, the 1:1 target:entrapment ratio,
  and FDRBench's own estimator. It is the best independent signal we
  have, not an absolute truth.
- **The committed driver is `ai/scripts/Osprey/Run-FdrBench.ps1`**
  (single-cell: Osprey run -> FDRBench jar -> metrics). It replaces the
  per-session bash scripts that used to live under `ai/.tmp/`
  (`run-cell.sh`, `run-fdrbench.sh`, `drive-all.sh`, `strip-decoys.sh`).
  Its `Get-FdrBenchCalibration` metric parser is validated against the
  recorded Stellar libdecoy pass-2 reference (28517 disc @ 1% q, 0.82%
  combined FDP, 30503 disc @ 1% true FDP). The **q-q calibration
  *plots*** (the zoomed 2x2 grid) still come from a Python helper
  (`plot-calibration.py`, matplotlib) that reads each cell's `fdp.csv`
  -- promote that too if plotting becomes routine; the numeric gate does
  not need it.

## Do the work in the PerFile* tasks, not the JOIN tasks

The rule and its rationale are principle P3 in
`pwiz_tools/Osprey/docs/00-pipeline-architecture.md`: work goes in the fan-out tasks, and a
join holds O(distinct), never O(runs x entries). Read that before moving a step. What follows
is the decision procedure and what getting it wrong has actually cost us.

Issue #4486's 40 GB survivor pool is the worked example: not a memory bug that grew inside
Stage 7, but a work-placement bug that could only ever have shown up as memory. Frozen-model
scoring and a WITHIN-FILE target-decoy competition were being done in the join stage, and the
pool is what that costs.

**The test for where a step belongs**: does it need more than one file at a time?

* **No** -> it belongs in the per-file task. Say so even if it is currently elsewhere.
* **Yes, but it is a fold over per-file results** (best-per-key, a distinct set, a max) -> the
  per-file task emits its contribution, the join merges. The join's resident cost is then
  O(distinct), not O(files x entries).
* **Yes, genuinely** -> the join. Experiment-scope competition, parsimony, the blib.

Measured cost of getting this wrong, Stage 7 at 257 CHS files: it re-read **47.4 GB** of
reconciled features that `PerFileRescoring` had just held in memory and dropped; it streamed
the 1st-pass scalar sidecars (**52.3 GB**) two to three times; and it held **40 GB** resident.
None of that was FDR being expensive. No SVM training happens in Stage 7 at all.

Before adding a step to a join task, check whether its inputs are already staged in a per-file
worker. `regression.ps1`'s HPC-chain staging is the authoritative list of what a phase-3 worker
already holds - the 1st-pass sidecar, calibration, reconciliation JSON, and the 1st-pass model
sidecar (which the protein-compact stratum rides inside).

## HPC split CLI flags (Rust side)

> **C# side, read these instead.** The architecture of the split - the four tasks, the two
> tiers of sidecar, and the exact file list each node must be shipped - is
> `pwiz_tools/Osprey/docs/00-pipeline-architecture.md`. The C# `--task <Name>` CLI, the
> membership truth table and `--input-scores` ordering are
> `pwiz_tools/Osprey/docs/15-hpc-scoring-split.md`. The flag family below is **Rust's**
> (`--no-join` / `--join-only` / `--join-at-pass`); the C# port does not have it.

Since the 2026-04-19 HPC split sprint, the Rust tool exposes CLI flags
that break the pipeline at Stage 4 / Stage 5 so workers can score in
parallel and a SecondPassFDR node runs FDR + .blib output.

The pipeline alternates per-file fan-out phases (Stages 1-4 scoring,
Stage 6 per-file rescore) with join phases (Stage 5 first-pass FDR
+ reconciliation planning, Stages 7-8 second-pass Percolator +
protein FDR + .blib). The Rust CLI exposes two orthogonal axes: an
**entry-point selector** (`--join-at-pass=<N>`) and a **phase-shape
modifier** (`--no-join` runs only the per-file fan-out from the
entry; `--join-only` runs only the join from the entry).

| Flag | Behavior |
|---|---|
| `--no-join` (modifier) | Run only the per-file fan-out from the entry point. With `-i ...` (Stage 1 entry), runs Stages 1-4 — per-file `.scores.parquet` written next to each input mzML, no FDR, no blib. With `--join-at-pass=<N>`, runs only the per-file phase that follows that join (PR 2 wires this for `--join-at-pass=1`). |
| `--join-only` (modifier) | Run only the join phase at the entry point, stopping before the per-file fan-out that follows. Used when an HPC coordinator wants to ship plan files to N worker nodes. Requires `--join-at-pass=<N>`; not valid alone. (PR 2 wires this for `--join-at-pass=1`.) |
| `--join-at-pass=<N>` | Enter the pipeline at a specific join checkpoint, consuming per-file Parquet score files via `--input-scores`. `1` = post-Stage-4 (raw scoring) → run Stages 5-8. `2` = post-Stage-6 (reconciled scoring) → run Stages 7-8. Mutually exclusive with `--input`. |
| `--input-scores <PATH...>` | One or more `.scores.parquet` files (or a directory; non-recursive glob). Required when `--join-at-pass` is set. |
| `--parquet-compression {zstd,snappy}` | Write the scores Parquet with the requested codec. Rust default is `zstd`; use `snappy` when the output must be read back by Osprey (Parquet.Net 3.x on .NET Framework supports Snappy only). Production default stays Zstd; Snappy is a cross-impl interop affordance. |

Parquet interop gotchas:

- **Version lock**: the Parquet footer validator aborts on a `major.minor`
  mismatch between the writer's `osprey.version` and the reader's.
  Rust and Osprey must share the same `major.minor` for a
  cross-impl Parquet to round-trip. When Rust bumps to a new minor
  (e.g., `26.4.0`), bump Osprey's `Program.VERSION` in lockstep.
- **Library hash is NOT path-dependent** (corrected 2026-09-02; this entry said
  the opposite for months). Both sides hash file *name* + size + mtime with the
  directory deliberately excluded (`lib_path.file_name()` / `Path.GetFileName`),
  so `/d/test/...` and `D:\test\...` hash the same and a library reached by
  different paths on different nodes still identifies. That path-independence is
  deliberate - P15 in `pwiz_tools/Osprey/docs/00-pipeline-architecture.md` - not
  an accident to work around with path-style discipline.
- **Snappy disables dictionary encoding** in Rust (RLE_DICTIONARY
  isn't supported by Parquet.Net 3.x). Expect ~3x larger files on
  the Snappy path compared to the default Zstd.

## Environment variable reference

**The full, current list is `Osprey --help-env`**, generated from the `EnvVar` declarations and
grouped by kind (behavior, allowance, performance, harness, diagnostic). Do not keep a hand list
in a doc or a script; point at it. **Adding a switch** means declaring a `static readonly EnvVar`
beside the code that reads it (`new EnvVar(@"OSPREY_X", EnvVarGroup.<kind>, @"<description>")`)
and reading `.Value`; `CodeInspectionTest.TestEnvironmentReadThroughEnvVar` fails on a raw
`Environment.GetEnvironmentVariable`, and startup refuses any `OSPREY_*` name no declaration holds.
Give `Values` when the switch selects an arm, so a mistyped value is refused rather than run as the
default under the requested arm's name.

**Adding a switch that exists only for parity with a superseded path** (including the OFF arm a default
flip leaves behind)? Register it in **ai/todos/backlog/TODO-osprey_parity_path_retirement.md** in the
same change - the central catalogue of parity-only code that must eventually be removed.

### What an env var IS here, and how much hardening it deserves

**Environment variables are development and diagnostic instrumentation. They are not a
supported user interface, and they are not held to one.** They exist to serve the
development cycle: turning an experiment on, pinning an A/B arm, forcing a code path for
measurement. The audience is the developer who set them.

**When a capability becomes genuinely user-facing it gets PROMOTED to a command argument**,
and *that* is the point at which it earns bulletproofing - full validation, a stable
contract, localized messages, and its own tests. A promoted capability often also becomes
default behavior, at which point its environment variable is **sunset** rather than kept
alive in parallel.

The practical consequence, which reviewers and AI review passes get wrong repeatedly:

* **Do NOT spend code hardening env vars against abuse.** A malformed value, an
  out-of-range number, a typo, a stale export, someone setting a test seam from outside -
  these are developer errors found by the developer, in a loop measured in minutes.
  Guarding them costs real complexity in exchange for protecting a scenario that does not
  reach a user.
* **A review finding of the form "env var X accepts a bad value and does something
  unhelpful" is usually NOT worth acting on.** Weigh it as instrumentation, not as
  interface. Say so and move on rather than adding a validator.
* **What DOES still matter**, because it is not env-var hardening even when an env var is
  the trigger:
  * **Docs that describe a guard which does not exist**, or a behavior that is not the
    behavior. A wrong doc is worse than no doc.
  * **Destructive or expensive side effects.** Losing hours of cached pipeline state, or
    corrupting a measurement an operator will trust, is a real cost regardless of what
    triggered it. Order checks before destructive steps.
  * **Silently reporting one arm's numbers as another's.** The whole reason these
    variables exist is measurement; output that misattributes an arm defeats their
    purpose. This is the one place a hard failure is usually right.

Example of the lifecycle: `OSPREY_EXPERIMENT_AGG=mean-best-<N>` (issue #4484) is at the
instrumentation stage - still establishing whether the method is worth having. If it proves
out it is expected to become default behavior with a command argument, and the environment
variable goes away. Hardening its parsing today would be work thrown away at promotion.

**Changing or REMOVING an env var needs no deprecation ceremony.** The same reasoning that
says do not harden them says do not preserve them. A value, a name, or a whole variable can
change when the algorithm behind it changes; there is no compatibility promise to keep, no
deprecation window to serve, and no alias to carry forward. A command argument would earn
all three - that is the difference the promotion step buys.

What a removal DOES owe, and it is the same short list as above:

* **Fail loudly on the removed spelling.** A caller still passing it must not silently get
  the new default under the old name - that is the "reporting one arm's numbers as another's"
  case, and it is exactly where these variables have to be strict. Prefer aborting at
  startup over aborting deep in the pipeline: a stale sweep script should die in seconds,
  not after Stage 1-5.
* **Fix the docs in the same change.** A doc describing a variable that no longer exists is
  the "wrong doc is worse than no doc" case.

Worked example: `OSPREY_PASS2_QVALUE=percolator` was removed outright in #4484 rather than
aliased to the new default, and an unrecognized value became a startup error instead of a
warn-and-fall-back. Existing sweep scripts that passed it now fail immediately and say what
to use instead.

### Control / throttling

| Name | Purpose |
|---|---|
| `OSPREY_EXIT_AFTER_CALIBRATION` | Exit after Stage 3; skip main search |
| `OSPREY_LOAD_CALIBRATION` | Path to `.calibration.json` to load instead of running Stage 3 |
| `OSPREY_MAX_SCORING_WINDOWS` | Cap main-search windows for fast iteration under profilers |
| `OSPREY_TRACE_PEPTIDE` | Modified-sequence filter for the per-peptide diagnostic trace (`[trace]` log lines across Stages 3-7). Comma-separated for multiple. Paired decoys auto-matched. |

`OSPREY_EXIT_AFTER_SCORING` (retired 2026-04-19) was replaced by the
`--no-join` CLI flag; bench/profile scripts have migrated.

### Memory bounding (no resident A/B arms remain)

Every switch that turned a bounded path back OFF as an A/B byte-identity oracle is gone, and
Osprey REFUSES each name at startup rather than silently ignoring it:

| Retired | When | What it selected |
|---|---|---|
| `OSPREY_STAGE7_STREAM=0` | 2026-09-10 | the resident Stage 7 join |
| `OSPREY_STAGE6_STREAM_SURVIVORS=0` | 2026-10-11 (#4820) | the resident post-compaction Stage 6 handoff (28 GB at 163 files) |
| `OSPREY_FDR_PROJECTION=0` | 2026-10-11 (#4821) | the legacy resident pre-compaction `FdrEntry` pool for all of Stage 5 |

**The last two could not be banked as a final A/B:** by then both arms aborted in Stage 7 on every
dataset (an experiment-fold scope violation), a breakage nothing saw because no gate ran them. That
is the case against keeping an oracle arm alive outside the gate. The committed golden
(`regression.ps1`, 1e-9) is the oracle for "did streaming change results?" from here on. If you
add an A/B toggle in future, give it a gate leg or expect it to rot.

### No resident routes, and no allowance

The named-token ratchet (`ResidentPaths.KNOWN_UNFIXED` + `OSPREY_ALLOW_UNFIXED_RESIDENT`, which
had replaced the blanket `OSPREY_ALLOW_UNBOUNDED_MEMORY=1` after that let a
`OSPREY_PASS2_QVALUE=transfer` regression ride along for ten days) shrank from five tokens to
none and was removed on 2026-10-12 with the last resident routes (PR 3b of
`TODO-20261010_osprey_no_resident_pools_sprint.md`): the all-runs reconciliation bundle, the
whole-run survivor builds behind `RescoredEntries.Value` (which now throws) and the resident
first-pass projection. Osprey refuses the variable at startup like any other unknown `OSPREY_*`
name.

The rule the ratchet enforced still holds for new code: **no route may hold every run's
precursor candidates or survivors at once** - tokened, untokened, diagnostic or default. A new
O(files x entries) structure is a design question for review, not something an environment
variable can admit. Two lessons from getting here are worth keeping:

- **Measure before planning against a resident path.** Post-GC probes in `SecondPassFdrTask`
  (#4486) put Stage 7's live set at a fixed ~4.4 GB library plus **0.196 GB/file** of
  survivors, while `--memstamp` overstated it 5.3x at 16 files (40.17 GB vs 7.53 GB live) - and
  the overstatement GROWS with file count. What actually did not scale was the
  `--task SecondPassFDR` node's reload of every input's pre-compaction stubs at 2.07 GB/file.
- **Name the consumer, not a proxy for it.** That reload was forced by a `!NoJoin` test standing
  in for "will `FirstPassFdrTask` run here?", which is false on exactly that task. A proxy that
  is right for every case but one is indistinguishable from a correct test until someone
  measures the case it is wrong about.

### Diagnostic dumps (cross-impl bisection)

Each dump has a `_DUMP` flag (write the file) and often an `_ONLY`
flag (exit after writing). Filenames begin with `cs_` on the C#
side and `rust_` on the Rust side.

| Name | Output | Use |
|---|---|---|
| `OSPREY_DUMP_CAL_SAMPLE` + `_SAMPLE_ONLY` | `*.cs_cal_sample.txt`, `cs_cal_scalars.txt`, `cs_cal_grid.txt` | Stage 2 calibration sample |
| `OSPREY_DUMP_CAL_WINDOWS` + `_WINDOWS_ONLY` | `cs_cal_windows.txt` | Per-entry cal window selection |
| `OSPREY_DUMP_CAL_PREFILTER` + `_PREFILTER_ONLY` | `cs_cal_prefilter.txt` *(Rust-only for now)* | Pre-filter candidates |
| `OSPREY_DUMP_CAL_MATCH` + `_MATCH_ONLY` | `cs_cal_match.txt` | Per-entry calibration match |
| `OSPREY_DUMP_LDA_SCORES` + `_SCORES_ONLY` | `cs_lda_scores.txt` | LDA discriminant + q-value |
| `OSPREY_DUMP_LOESS_INPUT` + `_INPUT_ONLY` | `cs_loess_input.txt` | LOESS input pairs |
| `OSPREY_DUMP_STANDARDIZER` + `_STANDARDIZER_ONLY` | `*_stage5_standardizer.tsv` | Per-feature mean/std from `FeatureStandardizer` (Stage 5 boundary) |
| `OSPREY_DUMP_SUBSAMPLE` + `_SUBSAMPLE_ONLY` | `*_stage5_subsample.tsv` | Stage 5 best-per-precursor subsample membership + fold assignment per entry |
| `OSPREY_DUMP_SVM_WEIGHTS` + `_SVM_WEIGHTS_ONLY` | `*_stage5_svm_weights.tsv` | Per-fold final SVM weights + bias + iteration count |
| `OSPREY_DUMP_PERCOLATOR` + `_PERCOLATOR_ONLY` | `*_stage5_percolator.tsv` | **Rust only.** End-of-Stage-5 per-entry dump: score, pep, 4 q-values. Removed from C# Osprey with the resident first pass (#4821); C# REFUSES both names at startup. To stop C# after Stage 5 use `--task FirstPassFDR` |
| `OSPREY_DIAG_XIC_ENTRY_ID` + `OSPREY_DIAG_XIC_PASS` | `cs_xic_entry_<ID>.txt` | Per-entry cal XIC (exits after dump) |
| `OSPREY_DIAG_SEARCH_ENTRY_IDS` | `cs_search_xic_entry_<ID>.txt` | Main-search XIC for specific entries (no exit) |
| `OSPREY_DIAG_MP_SCAN` | `cs_mp_diag.txt` | Median polish for a specific scan |
| `OSPREY_DIAG_XCORR_SCAN` | `cs_xcorr_scan.txt` *(Rust-only)* | XCorr detail at a specific scan |

Stage 5 dumps all land via `osprey-fdr/src/percolator.rs` (Rust) and, in C#, the
`PercolatorTrainer` training path configured by `PercolatorDiagnosticsConfig` (Osprey.FDR);
the Rust end-of-stage Percolator dump also uses the main-crate `osprey/src/diagnostics.rs`.
Floats route through `osprey_core::diagnostics::format_f64_roundtrip`
(normalizes `-0.0` to `0`, stable for `NaN`/`inf`).

The C# side consolidates cal-phase dumps in
`pwiz.Osprey.OspreyDiagnostics` / `OspreyFileDiagnostics`; the three surviving Stage 5 dumps
(standardizer, subsample, SVM weights) are configured through `PercolatorDiagnosticsConfig` and
written from `PercolatorTrainer` (the `Osprey.FDR` assembly cannot reference main-crate helpers
due to a circular-dep risk).

## Cross-impl bisection methodology

When the two tools diverge on a dataset, debug from the first
divergent stage downstream. **Do not start by comparing top-level
counts or summary statistics** -- they hide the structure of the
drift. Bisect stage-by-stage, prove each matches via `diff`, never
compare downstream values before upstream is proven identical.

**The method is general: whenever two routes must produce the same result, find
the first stage where they can diverge and measure THERE, with a check that names
the differing field, before any long gate runs.** "Two routes" has meant two
implementations (Rust vs C#, the stage dumps below), and it equally means two
SOURCES into one implementation (a `.tsv` library vs its `.blib` export, where the
first stage that can diverge is the library load and the check is
`SubsetPipelineTest.TestLibraryLoadsIdenticallyFromTsvAndBlib`: load, write, load
back, compare every field of every entry, half a second). A loop that instead
iterates on an end-of-pipeline indicator - the precursor count at 1% FDR, a golden
PASS/FAIL - is **guess-and-test** (Brendan's term): it is long, AND its indicator
carries almost no information, one scalar summed over library load, typing, decoys,
extraction, scoring and two FDR passes, so each iteration returns about one bit
against a hypothesis space the size of the pipeline, and no hypothesis discipline
makes it converge. Bisecting fixes both at once: the loop shortens and every
iteration returns a root cause. This correction has been needed twice, six months
apart, both times by the developer, both times after a session had spent hours on
the count. **What it looked like**, so the next session recognizes it in itself:

- **2026-04, the original port.** Claude had ported enough of maccoss/osprey to C#
  for the pipeline to produce identification counts on the data that are now the
  regression datasets, and the two tools did not agree. The session then read the
  code, trying to guess which of the ported stages explained the difference, and
  re-ran whole searches to see whether the count moved. Brendan stopped it, had
  Claude diagram its understanding of the pipeline, load the debugging skill, and
  add diagnostics from the FIRST stage forward, comparing short-cycle dumps to
  isolate the cause of ULP-level differences stage by stage. That work is the
  dump/compare infrastructure in this section.
- **2026-10-17, #4860.** A `.tsv` library and its `.blib` export had to load as
  the same object. The session changed the loaders and judged each change by the
  `-LibraryAsBlib` sweep's PASS/FAIL and the four golden counts, 40 minutes per
  iteration; a `.libcache` diff script from the previous night existed and had
  not been promoted to a test. Brendan named the narrower loop. The round-trip
  test took ten minutes to write, started at 485 differences, and five
  half-second runs located three loader asymmetries and a real defect
  (`StripFlankingChars` cutting peptides with two mass brackets) that no count
  could have found.

The symptoms are the same both times: two things that should agree do not; the
session is reading code to guess which stage is responsible; the only measurement
is a number from the end of the pipeline; the loop is long enough that iterations
are overlapped with other work rather than shortened. When you notice yourself
re-running an hour-long gate to see whether a number moved, stop and write the cut.

### Bisection walk order

Walk the checkpoints in sequence; advance only after the previous
one matches:

**Stages 1-4 (calibration + scoring):**

1. **Calibration sample** (`OSPREY_DUMP_CAL_SAMPLE=1 + OSPREY_CAL_SAMPLE_ONLY=1`)
2. **Calibration match** (`OSPREY_DUMP_CAL_MATCH=1 + OSPREY_CAL_MATCH_ONLY=1`)
3. **LDA scores + q_values** (`OSPREY_DUMP_LDA_SCORES=1 + OSPREY_LDA_SCORES_ONLY=1`)
4. **LOESS input** (`OSPREY_DUMP_LOESS_INPUT=1 + OSPREY_LOESS_INPUT_ONLY=1`)
5. **Main-search XICs** (`OSPREY_DIAG_SEARCH_ENTRY_IDS=id1,id2,...`)
6. **21 PIN features** (via `Test-Features.ps1` — Stellar + Astral must pass at ULP)

**Stage 5 (Percolator FDR) via `--join-at-pass=1` on a canonical
Rust Parquet input** — the Stage 5 bisection uses the `OSPREY_DUMP_*`
dumps added by PR #18 (osprey) / the C# Osprey mirror PR:

7. **Feature standardizer** (`OSPREY_DUMP_STANDARDIZER=1 + OSPREY_STANDARDIZER_ONLY=1`)
   → per-feature mean + std. Divergence means feature extraction or
   standardizer math differs.
8. **Subsample + fold assignment** (`OSPREY_DUMP_SUBSAMPLE=1 + OSPREY_SUBSAMPLE_ONLY=1`)
   → per-entry `in_subsample` + `fold_id` + `native_position`.
   Divergence means input-array ordering or the stratified CV
   selection differs.
9. **Per-fold SVM weights** (`OSPREY_DUMP_SVM_WEIGHTS=1 + OSPREY_SVM_WEIGHTS_ONLY=1`)
   → 21 feature weights + bias per fold, plus iteration count. Isolates
   SVM training drift from Granholm calibration.
10. **End-of-Stage-5 Percolator** - **no C# counterpart since #4821.** The per-entry dump
    (`OSPREY_DUMP_PERCOLATOR` + `OSPREY_PERCOLATOR_ONLY`, score / pep / 4 q-values) needed the
    resident first-pass pool, which is gone; C# refuses both names, Rust still writes the dump.
    A streamed C# version (off the per-file `.1st-pass.fdr_scores.bin` sidecars, which carry
    the same score and q-values) can be written when a bisection needs it. Until then, compare
    the sidecars directly or stop at step 9.

Diff the SORTED output at each stage. Look for structural patterns
(all decoys? all short peptides? all charge-3?), not aggregate stats.

**Tool support**:

- `ai/scripts/Osprey/Compare-Diagnostic.ps1` — row-wise `diff`
  with context, drives Stages 1-4 dumps. Fails if the two tools
  render rows in different orders even when values match; invest in
  stable sort on both sides before diffing.
- `ai/scripts/Osprey/Compare-Percolator.ps1` — hash-joined
  per-column numeric compare with per-column thresholds; drives the
  Stage 5 Percolator dump. Extendable to other Stage 5+ dumps with
  `(file_name, entry_id)` keys.

### Numeric formatting is NOT just noise

.NET `F10` default rounds half-away-from-zero; Rust `{:.10}` rounds
half-to-even (banker's). A value like `0.15` can format differently.
Osprey's `OspreyDiagnostics.F10()` (C#) rounds half-to-even
before formatting to match Rust's `{:.10}`. The Rust diagnostics
side uses `{:.10}` directly.

**Cast `float` to `double` before F10 formatting** to defeat the
shortest-round-trip float formatter. When a "just formatting" drift
of 3e-15 appears on a LOESS input line, reproduce bit-identical
output by re-running through F10 before dismissing it. This
distinguishes true noise from a real algorithmic drift that happens
to round identically in 999 of 1000 cases.

## Parallel Rust + C# gotchas

Hard-won patterns from the Osprey port:

### Shared mutable state across parallel files

`OspreyConfig` is passed by reference to `ProcessFile`. Any mutation
during file processing leaks to sibling parallel files. Session 14
caught `config.FragmentTolerance = calibratedTolerance` overwriting
concurrently. Fix: `OspreyConfig.ShallowClone()` at the top of
`ProcessFile`. When Batch 2b brings parallel files to Rust, add
`OspreyConfig::clone()` with the same semantics.

Treat config as immutable post-entry. If you must adjust per-file,
clone first.

### f32 vs f64 in XCorr

`maccoss/osprey` stores f32 in the per-window `preprocessed_xcorr`
cache. Preprocessing runs in f64 internally; only the per-window
cache store narrows to f32. This halves the 100K-bin HRAM cache
memory without losing precision. C# mirrors via
`SpectralScorer.PreprocessSpectrumForXcorrInto(spec, scratch, float[]
output)`. Drift vs a pure-f64 cache is ~1e-7 absolute on xcorr score
(confirmed on Astral 945K entries).

Cross-language sqrt parity: `(intensity as f64).sqrt() as f32` in
Rust, `(float)Math.Sqrt((double)intensity)` in C#. Both go through
f64 sqrt then round to f32, avoiding double-rounding drift.

### Randomness

Never use unseeded randoms in the scoring pipeline. .NET's
`new Random()` defaults to `Environment.TickCount`; Rust defaults to
thread time. The calibration sampler uses seed 43 deliberately
(matches Rust's `42 + attempt=1` on first attempt). Always pass an
explicit seed.

**Custom `Xorshift64` PRNG**: both sides implement `Xorshift64`
(not stdlib `Random` / `thread_rng`) for fold-assignment shuffles
and SVM coordinate descent. `Osprey.ML.LinearSvmClassifier.cs`
has a unit test verifying byte-parity of the Rust and C# outputs at
`seed=42` (`MLTest.TestXorShiftMatchesRust`). Don't swap one side to
a different PRNG without the matching swap on the other.

### Determinism: sorted iteration + serial reduction

HashMap iteration in Rust is randomized per process; `.NET
Dictionary<,>` is insertion-ordered but not stable across logically
equivalent inserts. Any pipeline step that iterates a HashMap and
then feeds the output into a float accumulation has a per-process
drift risk that shows up as 1-ULP differences across runs.

Patterns the pipeline now relies on:

- **Sort the union of base_ids** before building competition
  winners in `compute_fdr_from_stubs` (`osprey-fdr/src/percolator.rs`).
  Don't iterate `targets.iter().chain(decoys.iter())` directly —
  that leaks HashMap order into `PepEstimator::fit_default`.
- **Serial `iter().fold()`** for the KDE `pdf` sum in
  `osprey-ml/src/pep.rs`. Rayon's `par_iter().sum()` is non-deterministic
  across calls; serial accumulation is left-to-right and
  deterministic for a fixed input (it is still order-dependent
  across different input permutations — same-input reproducibility is
  the invariant the downstream pipeline requires).
- **Deterministic tie-break** in `grid_search_c` (first-C wins on
  ties; matches the comment "first C as tiebreaker" that the Rust
  code didn't originally implement). `Iterator::max_by_key` returns
  the *last* tied element per stdlib docs — don't use it for
  tie-sensitive selection. The strict-`>` scan is now the tolerance-0
  case: since pwiz #4703 and maccoss/osprey#69 both implementations keep
  the most regularized C within 1% of the best count (C#
  `PercolatorTrainer.SelectC`, Rust `svm::select_c`). The `Compare/`
  scripts clear an inherited `OSPREY_SVM_C_TOLERANCE` so the two match.
- **Non-conservative FDR formula `n_decoy / n_target`** for
  internal grid-search counting in
  `count_passing_targets_svm` — matches `compute_qvalues` on the
  same path and `Osprey.FDR.PercolatorQValues.ComputeQvalues`. The
  conservative `(n_decoy + 1) / n_target` formula is reserved for
  final reported q-values (`ComputeConservativeQvalues`), not for
  hyperparameter-tuning heuristics.
- **`-0.0` normalized to `"0"`** in
  `osprey_core::diagnostics::format_f64_roundtrip`. Rust's default
  `{}` emits `-0` for `-0.0`; .NET's G17 emits `0`. Without
  normalization the two texts disagree even when the values are
  numerically equal. Route every float in a cross-impl dump
  through the shared formatter.

### Steel-thread parity doctrine

Cross-impl parity projects stall when a small bit-level gap blocks
the rest of the pipeline (a compression codec, a numerical
ordering, etc.). The working discipline, proven in Brendan's
K-score / Comet effort (Keller et al. 2006):

1. Establish bit-parity gates at every stage boundary (dumps + a
   compare script).
2. When a single stage won't close, add the **smallest possible
   switch** (env var, Cargo feature, or runtime flag) that lets the
   "non-default" side match the other for end-to-end testing. Keep
   the production default fast/correct.
3. Ship the switch as a **debt item** — always retire it by fixing
   the underlying gap, not by making it the default.

Active steel-thread switches:

- `--parquet-compression snappy` (Rust default Zstd; Snappy bridges
  to Osprey's Parquet.Net 3.x reader). Retires when Osprey
  grows Zstd support.

Historical (retired the same session they were introduced):

- `OSPREY_CSHARP_SCALAR_SVM` — was planned as a scalar-SVM shim;
  the root cause turned out to be a formula mismatch in
  `count_passing_targets_svm`, not the SVM math. Switch was removed
  before it landed upstream; see the TODO for the audit.

When proposing a new switch, ask: **is the underlying difference
worth fixing on one side instead?** If so, fix it and skip the
switch. The session where Stage 5 parity landed ended up replacing a
fully-drafted `OSPREY_CSHARP_SCALAR_SVM` switch with a 20-LOC fix in
`count_passing_targets_svm` once the switch had localized the gap.

### Stable vs unstable sort

Rust `slice::sort_by` is stable. .NET `Array.Sort` and
`List<T>.Sort` are introsort (unstable). When the C# comparator
can return 0 (a true tie), unstable reorder produces a different
output from the Rust stable sort on the same input — silent
cross-impl divergence the moment an actual tie shows up.

**Default for new sort sites**: use LINQ `OrderBy(...).ThenBy(...)`
in C# (stable). Matches Rust `sort_by` semantics without further
thought.

**Enforcement (Array.Sort only)**: `CodeInspectionTest.TestNoUnstableArraySort`
in `Osprey.Test/CodeInspectionTest.cs` scans production code
for `Array.Sort(` calls and fails the test unless an inline
`// Array.Sort OK: <reason>` comment is on the same line. New
`Array.Sort` uses MUST carry that exemption explaining why ties
cannot occur (typically: the comparator's key is unique per
element by construction, so 0 is unreachable). The test catches
new violations at PR time.

**Same rule applies to `List<T>.Sort` even though the regex
doesn't catch it**: when you write `someList.Sort(Comparison)`,
add the same `// Array.Sort OK: <reason>` inline comment when the
key is unique by construction. The tag is a convention — the
inspection just happens to not enforce it on `List<T>.Sort` yet.
If the comparator CAN return 0, switch to
`someList.OrderBy(...).ThenBy(...).ToList()` instead.

**Why this matters for parity, not just within-C# correctness**:
upstream arithmetic drift can mask the failure for a long time —
the sort never actually hits a tie because float noise breaks
every would-be equality. Once the upstream becomes bit-equal
cross-impl (the goal of every parity push), every previously-
hidden tie surfaces at once and the unstable sort is suddenly
the only thing standing between you and a clean gate.

### Explicit element types in tests

C# `var xs = new[] { 1, 2, 3 }` infers `int[]`, not `double[]`.
ReSharper's auto-fix to drop the explicit type broke
`MLTest.TestMatrixSlice` in Session 18 (integer inference mismatched
`double[]` on the comparison target). Keep `new double[] {...}` in
test assertions that compare against typed arrays. See STYLEGUIDE.md
"Array Literal Type Inference".

### Bug-class regression tests

Each time you close a cross-impl divergence, add a regression test
named after the bug class (e.g. `TestXcorrFragmentBinDedup`,
`TestPerFragmentDaTolerance`, `TestPercentileValueRounding`). Pattern:

1. Synthetic library + spectrum that triggers the bug
2. Expected output precomputed from a known bit-identical reference
3. Test passes iff output matches expected

Catches regressions during refactors months later.

## Performance patterns

### Never guess "native code" as the cause of a performance gap

When another tool (DIA-NN, Radiant, Rust osprey) is faster than Osprey, do NOT offer C++ or Rust versus
C#/.NET, the JIT, or the garbage collector as a possible cause - not as a conclusion, and not as one of the
candidates in a hedge ("the logs can't say how much is the native build and how much is a cheaper score").
It is the modern form of believing hand-written assembly beats an optimizing C++ compiler: not true in
general, and stated without a profile it reads as naive.

The team's own history is the evidence. Osprey began in Rust on exactly this hope; by the end the C# side
was handing the Rust code large performance fixes just to keep it close.

Look for what work differs: how many candidates or rows are processed, what is done per candidate, what is
written, what is repeated per file. If the cause is not known, say it is not known and name the measurement
that would find it. A runtime explanation needs a profile that pins down the exact case for one algorithm,
and even then the first question is whether that algorithm has a faster form inside the JIT and GC
environment - it usually does. (Brendan, 2026-12-21.)

### Memory: read the band before you profile

For any question of the form "does this scale to N files?", the first tool is
`--timestamp --memstamp` teed to a log, read with `ai/scripts/perfviz.html` (visual) or
`ai/scripts/perfviz.py` (numbers: peak, floor drift, MB/file, reporting-gap list). A
sawtooth whose FLOOR returns to the same level is bounded; a rising floor is O(files)
accumulation. This is the metric that found the Stage-6 accumulation and the resume-path
rehydrate peak, and it needs no profiler.

**Full method, and the six traps that have each produced a wrong conclusion, are in
[memory-band-guide.md](memory-band-guide.md)** - including why `--memstamp` shows shape but
not magnitude (it includes uncollected garbage; `OSPREY_LOG_MEMORY=1` gives the post-GC
live set that answers "will it fit"), and why a per-stem driver flattens the band by
construction. The guide is shared with Skyline: both tools emit this format from the same
`CommandStatusWriter`.

### Allocation hotspots

On .NET Framework 4.7.2, the two worst hot-path patterns are:

1. **Per-call `double[NBins]`** for XCorr preprocessing (800 KB at
   HRAM NBins=100K hits LOH -> gen-2 pressure). Fixed by
   `XcorrScratchPool` at
   `pwiz_tools/Osprey/Osprey.Scoring/XcorrScratchPool.cs` --
   grows to NThreads sets, never shrinks, gen-2 holds the arrays.
2. **Per-candidate `bool[NBins]`** for fragment dedup (100 KB each).
   Fixed by `WindowXcorrCache.VisitedBins` with O(n_fragments)
   selective clear.

When `gen2_count` stays constant across a run, LOH churn is
eliminated. The `[MEM pre/post-main-search]` log line reports it.

**Update (#4398):** the HRAM per-spectrum XCorr cache is no longer a
dense `float[NBins]`. `HramStrategy` now stores the sparse
pre-subtraction source (`SparseXcorrSpectrum`: ~1-3 k nonzero bins +
a prefix sum, ~20 B/peak) and recomputes each probed bin on demand,
so `XcorrScratchPool.RentBins`/`ReturnBins` and its never-shrinking
`ConcurrentBag<float[]>` are gone — that bag was the resident ~15 GB.
The `double[]` scratch (Binned/Windowed/Prefix) the pool still hands
out is unchanged. Bit-exact vs the dense path because the dense prefix
adds `0.0` at empty bins and `x + 0.0 == x` in IEEE-754 (see
`SparseXcorrSpectrum.CenteredAt` and `TestSparseXcorrCacheMatchesDenseCache`).
Counterintuitively this is also **~9% faster** on scoring: three binary
searches per probe cost less than the LOH allocation + gen-2 pressure of
a 391 KB array per spectrum. This is C#-only for now; the Rust side keeps
the dense cache (Brendan's `xcorr_sparse` is sparse over *fragments*, not
the observed spectrum).

Rust has Vec allocation instead of LOH but the pattern is the same.
Batch 2a of `TODO-OR-20260417_osprey_rust_upstream.md` brings the
pool + per-window cache pattern to Rust.

### Release vs debug

Both sides must run release mode for benchmarks. `cargo build
--release` and `Build-Osprey.ps1 -Configuration Release`. A
Debug C# build vs release Rust is 10x misleading.

### Server vs workstation GC

`Osprey.exe.config` sets `gcServer enabled="true"`. Without it
you lose 30-50% on parallel workloads. Confirm with `GC.IsServerGC`
or check the .config file.

### Measuring memory: the live set vs GC weather

This is the single most error-prone measurement in the project, and
during the #4398/#4400/#4406 memory work every "obvious" number turned
out to be misleading. Read this before quoting a memory figure in a PR
or an issue; two public claims had to be retracted for ignoring it
(#4404 correction, and a "native memory = negative 10 GB" subtraction).

Set `OSPREY_LOG_MEMORY=1` to emit the `[MEM ...]` probes. They come from
`ProfilerHooks.LogMemoryStats` / `LogManagedHeapAfterGcIfEnabled`
(`Osprey.Tasks/ProfilerHooks.cs`). A line looks like:

```
[MEM stage5-start] working_set=37.02 GB (peak=42.50 GB), managed_heap=22.74 GB,
    peak_paged=44.78 GB, gen2_count=339, loh_count=339,
    gc_committed_last_gc=31.74 GB, gc_heap_last_gc=24.96 GB, gc_fragmented_last_gc=8.30 GB
```

**None of the fields on that line is the live set.** What each one is,
and how it lies:

- **`managed_heap`** — `GC.GetTotalMemory(false)`: bytes allocated since
  the last collection, WITHOUT forcing one. It carries uncollected
  garbage, so it is a function of GC *timing*, not workload. On an
  82-file run, three builds executing **byte-identical** first-pass
  Percolator code reported `26.57`, `29.25`, and `54.53 GB` at the same
  probe. A 25 GB spread that means nothing. Never quote `managed_heap`
  as "memory used".
- **`working_set` / `peak`** — resident memory, but Server GC (one heap
  per core) expands toward the high-memory-load threshold (~90% of
  physical) before collecting. On a 64 GB box the peak lands near
  ~55 GB almost regardless of demand: three builds whose **live** Stage-5
  memory spanned `53.13 -> 24.45 -> 22.74 GB` all peaked within
  **0.13 GB** of each other. **Peak working set measures the machine,
  not the workload — do not use it to size a run or to claim a
  reduction.** This is why cutting 30 GB out of Stage 5 (#4400) moved the
  peak by ~0.
- **`gc_committed_last_gc` / `gc_heap_last_gc` / `gc_fragmented_last_gc`**
  — from `GC.GetGCMemoryInfo()`, which reports the **most recent GC**,
  not the present moment (hence the `_last_gc` suffix). They are a stale
  snapshot. **Do not subtract them from the live `working_set`:**
  `working_set - gc_committed_last_gc` mixes a current value with a stale
  one and went **negative by 10 GB** at one probe. `gc_fragmented_last_gc`
  alone is directionally meaningful (free bytes stranded between live
  objects; it reached 8-12 GB during first-pass FDR).
- **`peak_paged`** — peak committed address space. This one actually
  tracks the workload: across the same three builds it fell
  `77.47 -> 68.53 -> 64.20 GB`. Prefer it over peak working set when you
  need a single "footprint" number from a non-forced probe.

**The only trustworthy "will it fit in N GB" number is a forced-GC live
probe.** `LogManagedHeapAfterGcIfEnabled` does
`GC.Collect(); GC.WaitForPendingFinalizers(); GC.Collect();` then reads
`GetTotalMemory` — so the reported heap is the live set with transient
garbage reclaimed. The probes that use it:

- `stage5-start-live` — live set entering first-pass FDR
- `first-pass-fdr-live` — after first-pass Percolator
- `reconciliation-floor` — entering Stage-6 rescore

`reconciliation-floor` is why the #4405 retention bug was caught at all:
because it forces a GC, its `8.40 -> 18.30 GB` jump was unambiguously
*live* data (a ~5.7 GiB `FdrProjectionSet` pinned in `PipelineContext`
past its only consumer), not GC slack. The non-forced probes would have
buried it in noise.

**Practical recipe for measuring a memory change:**

1. Compare the same **build composition** on both sides. Memory deltas
   are worthless if the two runs differ by unrelated merged PRs — an
   80-file run was invalidated this way because the "baseline" lacked
   #4381/#4376 that the branch carried. Pin the comparison build and
   record exactly which output-affecting and memory-affecting commits it
   does and does not contain (the run-script header is a good place).
2. Read the `*-live` (forced-GC) probes, not `managed_heap` or peak WS.
3. If a stage lacks a forced-GC probe, add one via
   `LogManagedHeapAfterGcIfEnabled` — it is a zero-cost no-op (including
   the collection) when `OSPREY_LOG_MEMORY` is unset. As of #4398 the
   scoring *plateau* still has no live probe; a forced GC every ~20th
   file in `PerFileScoringTask` would close that gap (4 collections per
   82-file run).
4. `ai/scripts/Osprey/Get-MemoryReport.ps1` parses all of this into a
   side-by-side markdown table; it puts the LIVE rows first and labels
   peak WS as "GC-expanded, NOT demand".

The corollary for a **32 GB** target: GC tuning
(`DOTNET_GCConserveMemory`, `DOTNET_GCHeapHardLimitPercent`, fewer heaps)
reclaims the *elastic* part — slack and fragmentation shrink on their own
on a smaller box, paid for in throughput — but it **cannot** move the
live set. First-pass Percolator's live feature arrays (~30 GB at 82
files) are the wall a 32 GB machine hits, and no GC flag touches them.
Distinguish the two before proposing either fix (see #4404).

### Profiling C# via dotTrace

`ProfilerHooks.cs` wraps `JetBrains.Profiler.Api.MeasureProfiler`.
Drive via:

```
pwsh -File ai/scripts/Osprey/Profile-Osprey.ps1 \
    -Dataset Astral -ScopeToMainSearch -MaxWindows 2 -TopN 30
```

`-MaxWindows N` sets `OSPREY_MAX_SCORING_WINDOWS=N` so profile cycle
time stays small (Astral ~15 min -> ~2 min with `-MaxWindows 2`).

Rust equivalent: `cargo flamegraph` or `perf record / perf report`
with `OSPREY_MAX_SCORING_WINDOWS` equally applicable.

### Retention diagnosis via dotMemory (who holds it)

The `[MEM ...]` printf layer answers *how much* is live; it cannot name
*what* object is live or *who* is holding it. That is dotMemory's job.
`ProfilerHooks.cs` also wraps `JetBrains.Profiler.Api.MemoryProfiler`:
at each forced-GC memory boundary (`perfile-scored-live`,
`stage5-start-live`, `first-pass-fdr-live`, `reconciliation-floor`,
`reconciliation-resident`) it calls `MemoryProfiler.GetSnapshot(label)`
**iff** a dotMemory session is attached AND `OSPREY_LOG_MEMORY` is set --
a caught no-op otherwise, so ordinary and headless-batch runs are
unaffected. Drive it via:

```
pwsh -File ai/scripts/Osprey/Profile-Osprey.ps1 -Dataset Astral -MemoryProfile
```

This runs the Release net10.0 build, sets `OSPREY_LOG_MEMORY=1`, runs ONE file through
Stage 1-4 scoring under `dotMemory start --use-api`, and writes a `.dmw`
to `ai/.tmp`. It is a **scoped diagnosis run, not the batch** -- memory is
stable file-to-file, so one file captures the whole per-file envelope;
the full 82-file run stays the printf layer's job. Add `-MaxWindows N`
for a fast smoke pass, or `-Stage Full` (single file, still) to also hit
the Stage 5/6 join boundaries.

**Reading it (human-in-the-loop; do NOT guess retention paths):** open
the `.dmw`, pick the `perfile-scored-live` snapshot, and read Biggest
Retained Types / Dominators, then retention paths on the top objects.
The snapshot is a *post-GC live* figure, so pair it with the boundary's
own pre-GC `[MEM ...]` `working_set`/`managed_heap` crest:

- **big crest, small post-GC floor** -> the peak is GC heap-growth /
  uncollected garbage + native, not retention. The lever is *allocate
  less* or *cap the GC heap* (`DOTNET_GCHeapHardLimitPercent`, fewer
  heaps -- see "the live set vs GC weather" above), not "hold less". For
  what *allocates* that crest, use `-MemoryProfile -TrackAllocations`
  (drives dotMemory `-c`), since a forced-GC snapshot cannot see
  transient garbage. **`-c` is heavy** -- ~32x slowdown and a
  multi-tens-of-GB workspace even at `-MaxWindows 6` (it records every
  allocation), so it auto-caps windows and captures the front-loaded
  setup churn. On the Astral per-file envelope this showed the managed
  peak is a **fixed setup cost** (6 windows churns as much as 167):
  the target+decoy library build and loading all ~200k HRAM spectra at
  once dominate, not per-window scoring temporaries.
- **crest ~= post-GC floor** -> the peak is genuinely live; the snapshot
  names the retaining reference (the #4405 `FdrProjectionSet`-in-
  `PipelineContext` class of bug). *Hold less.*

The `perfile-scored-live` boundary also gives the single-file scoring
path the forced-GC live probe the plateau previously lacked (the gap
noted under "the live set vs GC weather").

**Read the `perfile-scoring-peak` snapshot, not `perfile-scored-live`, for
"what is held at the peak."** `perfile-scored-live` fires *after* the #4355
write-then-null (`PerFileScoringTask.cs:1759`) drops the heavy per-entry arrays,
and a dotMemory snapshot forces a GC first -- so it can never show those arrays
(they are unreferenced by then) and only captures the post-release floor
(library + stubs). `perfile-scoring-peak` fires right after `ScoreAndDeduplicate`,
while the arrays *and* the resident spectra are still live, so it is the snapshot
that shows the ~25 GB in-scoring retained set. Concretely, on Astral file 49 the
peak snapshot held 48.73M objects vs the floor's 34.45M -- the delta is the
streamable scored-entry payload. Lesson: place a retention snapshot at the live
high-water, before any deliberate release, or the forced GC hides the target.

## Validation before pushing to a PR

**Cross-impl parity tests are not gated by CI on either side.** The
`maccoss/osprey` GitHub Actions workflow runs only the basic unit
tests (`cargo fmt --check`, `cargo clippy -D warnings`, `cargo test`).
ProteoWizard/pwiz has **no CI applied at all** for Osprey.

The cross-impl harnesses (`Test-Features.ps1`,
`Compare-Stage5-AllFiles.ps1`, `Compare-Stage6-Planning.ps1`) are
the only thing that catches divergences between Rust and Osprey,
and they run only when a developer (or Claude) invokes them locally.
Treat them as *required* gates — not optional checks.

**Before opening or updating a PR**, run the parity harness for the
stage(s) the change touches. For Stage 4 / scoring changes, run
`Test-Features.ps1` on both Stellar and Astral. For Stage 5 / FDR
changes, add `Compare-Stage5-AllFiles.ps1`. For Stage 6 / consensus
+ reconciliation changes, add `Compare-Stage6-Planning.ps1`.

**Be especially careful with late changes** — every commit pushed
into an existing PR (e.g. addressing review feedback) needs the
appropriate harness re-run before merge. A real incident:
PR #4173 (Osprey Stage 6 planner) passed 9-of-9 dumps before
the Copilot review, then a "minor" follow-up commit (`f964cc45e`)
added a `cwtRows.Count == kvp.Value.Count` defensive guard from
Copilot's *first* of two suggested checks. The first was wrong
(post-compaction stubs are smaller than the parquet's raw Stage-4
rows by design); the second (`>= max ParquetIndex+1`) was correct.
Without re-running the Stage 6 harness on the post-review commit,
the regression slipped through merge and only surfaced when the
next sprint tried to start from a green baseline. Lesson: re-run
the harness after every push to an open PR, not just on the first
push.

The `Compare-*` harnesses are the project's substitute for CI; the
discipline that they get re-run is on us.

## Commit and PR conventions

**Follow the upstream convention** -- do NOT apply Skyline's 10-line
past-tense-title format to `maccoss/osprey` work. Look at recent
`maccoss/osprey` merge commits:

```bash
git log --oneline -20 --author="MacCoss"
git show <hash>
```

Differences from Skyline WORKFLOW.md:

- **No CRLF requirement.** Rust convention is LF. Do NOT run
  `fix-crlf.ps1` on the Rust working tree. `maccoss/osprey` is LF-only
  (`.gitattributes` has `* text=auto`, blobs are LF); the global
  `core.autocrlf=true` that pwiz needs makes the working tree CRLF, so set
  `core.autocrlf=input` locally in that checkout. **Checking EOL is a byte
  question**: `grep -c $'\r'` over a Git Bash pipe returns the LINE count, not
  the CR count (a false CRLF positive that nearly triggered a needless "fix"),
  and `git show` applies the checkout smudge, so neither is a raw-bytes view.
  Use `git cat-file blob <sha>:<path> | tr -cd '\r' | wc -c` (or `| od -c |
  head`, `| file -`).
- **`Co-Authored-By: Claude <noreply@anthropic.com>` trailer**, the same line as pwiz (Mike's
  and Brendan's merged Rust commits carry it since #68, and `Deny-HarnessAttribution.ps1`
  requires it). Still no `Claude-Session:` line, model name or emoji.
- **Reasonable prose is fine.** The Skyline 10-line cap is a
  Skyline-team convention.
- **Cross-references** to related PRs are welcome
  (`Follow-up to #3`, `Relates to osprey#12`).

**PR creation**:

```bash
gh pr create --repo maccoss/osprey \
    --base main \
    --head diagnostics-extraction \
    --title "Add cross-implementation bisection diagnostics" \
    --body "$(cat <<'EOF'
## Summary
- ...
## Test plan
- [x] ...
EOF
)"
```

### Base branch: master

C# Osprey work branches from and returns to `master` (`gh pr create --label osprey`, squash
subjects `osprey: ... (#N)`). From 2026-06 to 2026-10-08 it lived on the .NET 10 port branch
`Skyline/work/20260612_net8_port` (pwiz#4619), which then merged into master. A branch still
based on the port branch: `git merge origin/master` (both sides already hold the port, so the
merge reconciles rather than re-derives; `-X renormalize` absorbs the #4789 LF normalization)
and retarget its PR to master. After the merge the PR should show only its own files.

- MARS (`maccoss/mars`) vendors `Osprey.ML/GradientBoostedTrees.cs` and `XorShift64`
  (`dotnet/scripts/sync-osprey-ml.ps1`); re-sync it from a current master checkout.
- Build **x64** in Visual Studio: the solution's Any CPU configuration fails there
  because VS never builds out-of-solution project references (`ProteowizardWrapper`
  and pwiz-sharp are not in `Osprey.sln`); command-line `msbuild` is fine either way.
- Pass `-SourceRoot <checkout>` to `Build-Osprey.ps1` for any checkout other than the
  default `<project-root>\pwiz`; without it the script builds that tree and reports success
  on the wrong one.

## Differences from Skyline's WORKFLOW.md

| Topic | Skyline default | Osprey Rust |
|---|---|---|
| Shell | `pwsh` required | Any shell; `cargo` is the tool |
| Build | MSBuild / quickbuild.bat | `cargo build --workspace` |
| Tests | `TestRunner.exe` + vstest.console.exe | `cargo test --workspace` |
| Static analysis | ReSharper / `jb inspectcode` | `cargo clippy -- -D warnings` |
| Code format | CRLF, space indent | LF, rustfmt defaults |
| Naming | `_camelCase` private, `PascalCase` types | snake_case everywhere |
| Commit title | Past tense, <=10 lines total | Upstream-style prose |
| Co-author trailer | `Co-Authored-By: Claude <noreply@anthropic.com>` | Only if maintainer opts in |
| PR target | `ProteoWizard/pwiz:master` | `maccoss/osprey:main` |
| Review gate | Brendan / Nick | Mike (maccoss) |
| Resource strings | Required for user text | N/A -- `log::info!` and CLI output are plain |

## Glossary

- **CWT** -- Continuous Wavelet Transform. A signal-processing technique
  for finding peaks in noisy 1-D data by convolving with wavelets
  (typically Mexican Hat / Ricker) at multiple scales. Osprey uses CWT
  for chromatographic peak detection: given an extracted ion chromatogram
  (XIC) -- intensity vs RT for one fragment -- CWT returns a list of peak
  candidates with start / apex / end indices. The `cwt_consensus_peaks`
  function in Rust and `CwtPeakDetector.DetectConsensusPeaks` in C# are
  the entry points; both produce the `CwtCandidate` records that Stage 6
  reconciliation reads to choose alternate peak boundaries.
- **ULP** -- Unit in the Last Place. The gap between two adjacent
  representable f64 values at a given magnitude. Around 0.1, ULP is
  about 1.4e-17; around 1000, about 1.1e-13. "1-ULP difference" means
  two doubles' bit patterns differ by exactly 1 (the smallest possible
  non-zero difference at that precision). The natural unit for measuring
  cross-impl numeric closeness: 0 ULP = bit-identical, 1 ULP = one
  rounding step apart, etc. Distinct from the `Test-Features.ps1`
  absolute-tolerance gate of 1e-6 -- a value can be within 1e-6 yet
  hundreds of ULPs apart in the high-precision range, or bit-identical
  yet drift to 1 ULP if a downstream `min` or `max` chooses differently.

## Never conditionally write an output artifact

The rule is principle P13 in `pwiz_tools/Osprey/docs/00-pipeline-architecture.md`: a phase
with nothing to say writes the header-only or 0-record file rather than skipping the write,
because absence is otherwise ambiguous. What follows is how to hold the line in review.

- Keep any gate on the **computation** (e.g. Rust's `total_rescored > 0`) and let it
  decide what values go in the file, **never whether the file exists**.
- Declare the artifact **unconditionally** in `Outputs()`. Gating the declaration makes
  absence a supported resume state, and every consumer then grows a silent skip for it.
- In consumers, an absent artifact is a reported fault, not a `continue`.
- **Ordering trap**: on a resume the in-memory values can be staler than the file, so
  reload before an unconditional rewrite - otherwise "write it again" downgrades good
  output. The rewrite is safe-by-determinism only once both sides hold the same values.

Precedents, so this does not get re-argued: `.scores-reconciled.parquet`
(`WriteUnchangedReconciled`), the Stage 6 reconciliation dump (`Stage6Planner` - "fires
unconditionally ... so the skipped / empty paths still produce a header-only TSV"), the
1st-pass `.fdr_scores.bin` (`FdrProjectionSinks.OnFinish` writes a 0-record file for a
file with no scored rows), and the 2nd-pass `.fdr_scores.bin` (2026-08-27).

The counter-example to learn from is `TODO-20260508_osprey_sharp_audit.md` item 3: the
cross-impl comparator flagged an "asymmetric absence", and that session deleted the FILE
instead of fixing the COMPARATOR - then taught `Compare-DumpSha` to accept symmetric
absence, which entrenched it and is why the instruction had to be given again.

## Decide which artifact from the task, never from what is on disk

When code needs to know WHICH artifact to read (which file, which mode, which path),
the answer comes from the task or the config, never from probing disk for what happens
to be there. `File.Exists(reconciled) ? reconciled : scoresPath` is the shape to refuse:
it is only right as far as the stages happen to run in order, so it cannot be read
locally - every reader has to reconstruct the pipeline to know what it does, and a
review with the architecture doc open still got it wrong. It also fails in exactly the
case nobody tests: re-run an early task over a COMPLETED directory, both files exist,
and the probe hands the first pass the last pass's data with every hash matching.
Confusing-if-harmless under correct operation is still wrong.

Ask what makes the answer true. If it is "the stages run in order" rather than "this
task needs that artifact", replace the probe with a task-membership predicate that names
the ADMITTED set, so it fails closed; an absent declared artifact is then a reported
fault, not a fallback. The same shape recurs as a proxy flag standing in for a question
nobody re-asks once the flag is retired.

## An untested capability is blocked, not left enabled

"It happens to still work, so leave it enabled" is not free: anything left reachable is
in the contract, and anything in the contract either gets a test kept green forever or
rots into a bug report on a promise nobody made. The cost is paid later, which is why the
call feels free at the time. When removing or replacing something, ask whether the old
path is worth a permanent test; if it is not important, BLOCK it with an actionable error
naming what to do instead (the precedent: `--task ModelDiagnostics` over a pre-survivor-
subset reconciled parquet would have produced a correct report, and is refused with
"re-run the analysis"). Do not leave a comment explaining that the old path would have
worked - that documents a guarantee nobody signed up for and invites a later session to
re-enable it. State the decision, not the workaround.

## Hard failure over warn-and-proceed

When a validity or compatibility check cannot establish that proceeding is safe, abort
with a clear error rather than logging a warning and continuing. A warning in a log is
missed; a run that completes is trusted, so warn-and-proceed ships silently invalid output
as if it were valid. `ParquetScoreCache.CheckParquetMetadata` hard-fails on ANY
`osprey.version` mismatch - daily-build drift and unparseable legacy versions included -
for this reason. Reserve warn-and-proceed for cases that are genuinely expected and valid,
not "probably fine". (The env-var section above carves out the one place this is about
instrumentation rather than interface: misattributing one arm's numbers as another's
still earns the hard failure.)

## Format changes before the first public release

Osprey has not had its first public release. Until it does, the only readers of its
on-disk intermediates (`.scores.parquet`, `.spectra.bin`, the FDR sidecars, the derived `<lib>.blib`)
are development sessions and the regression harness, so an incompatible artifact costs a
**re-run, not a wrong answer shipped to a user** - and with the code moving this fast a
fresh run is usually wanted anyway. For a format or semantics change, ask who reads the
artifact today; if the answer is only dev sessions and the harness, take the simpler change
and record the revisit trigger rather than adding a version guard or compat shim that
rejects still-good data to protect a user who does not exist yet.

Two things that stay strict regardless: the cross-build `osprey.version` hard-fail (the
section above), and the cross-impl comparator's refusal of a sidecar version mismatch -
that refusal is what let a layout be *proven* identical across implementations rather
than assumed. And a format bump does NOT cost a golden re-record, so do not argue against
one on that basis: `osprey-regression.data/<dataset>/` holds only the reported output
(`blib_summary.tsv`, `protein_fdr.tsv`, `tables/`), never a binary intermediate, so a bump
costs one `ExpectedVersion` line in `Regression/FdrSidecars.ps1` plus landing C# and Rust
together. Revisit at the first public release; anything a user CAN already see through
Skyline (a document, a reported q-value) is not covered by this latitude.

## Critical rules

- **Byte-identical dump preservation** when touching diagnostic
  code. Cross-impl bisection depends on it. `diff` before/after
  every dump extraction.
- **Never conditionally write an output artifact** - see the section above.
- **`cargo clippy -- -D warnings`** must pass before pushing.
- **Parity gate after any scoring/calibration change**: Stellar +
  Astral `Test-Features.ps1` at ULP.

## See also

- `C:\proj\osprey\CLAUDE.md` -- project overview (architecture, CI,
  critical invariants). Read this first when joining the Rust side.
- `ai/WORKFLOW.md` -- Skyline-mainline conventions (different
  product, different rules)
- `ai/docs/debugging-principles.md` -- "Cross-implementation
  bisection" section (generic protocol; this guide is the
  dataset-specific workflow)
- `ai/todos/active/TODO-OR-20260417_osprey_rust_upstream.md` --
  staged sprint to upstream diagnostics + perf to `maccoss/osprey`
- `ai/todos/active/TODO-20260423_osprey_sharp.md` -- Osprey
  Phase 4 sprint (Stages 6-8 cross-impl parity walk). Bisection
  methodology + Stage 5 resolution documented in
  `ai/todos/completed/2026/04/TODO-20260422_ospreysharp_stage5_diagnostics.md`.
- `ai/scripts/Osprey/` -- cross-impl test tooling (C# side):
  `Test-Features.ps1` (Stages 1-4 parity), `Compare-Diagnostic.ps1`
  (row-wise dump diff), `Compare-Percolator.ps1` (hash-joined
  Stage 5 compare), `Bench-Scoring.ps1` (perf),
  `Profile-Osprey.ps1` (C# profiling),
  `Run-FdrBench.ps1` (FDRBench entrapment-calibration driver)
- `pwiz_tools/Osprey/Osprey/OspreyDiagnostics.cs` --
  C# diagnostic constants + cal-phase dump methods
- `pwiz_tools/Osprey/Osprey.FDR/PercolatorEngine.cs`, `PercolatorTrainer.cs`,
  `PercolatorQValues.cs` -- C# Stage 5 implementation (the three surviving Stage 5 dumps are
  in the trainer, configured by `PercolatorDiagnosticsConfig.cs`)
- `pwiz_tools/Osprey/Osprey.Scoring/XcorrScratchPool.cs`
  -- per-window buffer reuse pattern Batch 2a will mirror

## Skyline's tests run the tree's own Osprey - pinning and downloading are release work

Skyline's Osprey-dependent tests (`OspreyTestUtil.EnsureOsprey`: the Osprey Search wizard,
Build Library's Carafe source) run the **sibling build** in the same checkout -
`pwiz_tools/Osprey/Osprey/bin/x64/{Debug,Release}/net10.0/Osprey.exe` - on a developer's
machine and on TeamCity alike. `pwiz_tools/Skyline/tcbuild.bat` builds `Osprey.csproj`
(Release, x64) before the Skyline build for exactly that reason (PR #4925, 2026-10-27). The
same rule as BlibBuild.exe and BlibFilter.exe, which Skyline also runs as external processes
from the tree's own build even though an installed Skyline ships them.

Why not the downloaded package, which is what a user gets: a change to Osprey and Skyline
together can only be tested against the Osprey built from the same change. The alternatives
were tried and failed on the first attempt (the TODO of PR #4925 has the record): a lookup of
the PR's own TeamCity Osprey build loses the race with the Skyline build's tests, and
Osprey's package version is the commit's day of year, so same-day builds on any branch share
a package name and the agents' download cache serves the wrong one.

**Pinning and downloading belong to the release process and release testing** (release-guide.md,
Phase 1 step 6: pin the build, set `OSPREY_VERSION` / `OSPREY_BUILD_ID`), not to the per-commit
tests. Brendan, 2026-10-27: "Let pinning and downloading be part of the release process and
release testing process." The download path itself is still exercised by `OspreySearchTest`'s
install-gate step, against the last successful master build.

## TeamCity Perf/Regression gate (manual - ask, then trigger)

The **Osprey Windows .NET Perf/Regression Tests** config
(`ProteoWizard_OspreyWindowsNetPerfRegressionTests`) runs
`pwiz_tools/Osprey/tctest.bat` as its command-line step, which is exactly:

```
pwsh -NoProfile -File regression-parallel.ps1 -TeamCity -Dataset All
```

### It runs in TWO LANES now - stop running Stellar-only to save time

**This is the thing to know before planning a session.** The suite used to be
serial, and `-Dataset All` cost roughly double a Stellar-only run, so sessions
routinely ran one dataset as a stand-in. **That trade is gone.**
`regression-parallel.ps1` runs Astral in one lane and the three Stellar variants
in the other, and the wall time is now the longer lane rather than the sum:

| | wall |
|---|---:|
| serial `-Dataset All` (as it was) | 2:04 local / ~1:46 on TCA1 |
| **parallel `-Dataset All`** | **1:14 local / ~1:06 on TCA1** |

Astral is 51.8 % of the serial work and almost exactly equals the other three
combined, which is why the split is balanced. **So `-Dataset All` is now the
default expectation for anything heading to merge**, and running Stellar alone no
longer buys back a long Astral validation - it only skips it.

Running one dataset is still right for FAST LOCAL ITERATION when you are
debugging that dataset's red. It is no longer right as a stand-in for the gate.

Why lanes rather than a bigger `-Threads`: measured on a 32-logical box, doubling
threads bought **3.9 %** while running two processes bought **40 %**. Osprey
saturates well below 16 threads, so the only way to use a bigger machine is more
processes. Threads per lane are sized as logical processors / lane count, which is
16 here and 8 on MacCoss TeamCity Agent 1 (8 cores / 16 logical).

Two shared-path collisions had to be fixed before two gates could coexist, and
anything new that is shared between lanes needs the same care: `SQLite.Interop.dll`
was overwritten while the other lane held it open, and the run root was keyed on a
whole-second timestamp so lanes starting in the same second shared - and deleted -
one directory. See `regression-parallel.ps1`'s header.

**Locally: one dataset per `pwsh` process, and never from a sub-agent's background.**
`regression-parallel.ps1` is the sanctioned way to run two lanes; anything else that
overlaps on one checkout collides on the shared Release tree and `SQLite.Interop.dll`.
Two rules that follow:

- Chaining datasets in ONE script (`regression.ps1 -Dataset Stellar; regression.ps1
  -Dataset Astral`) kills the second in seconds with `SQLite.Interop.dll ... being used
  by another process` - nothing is concurrent; the first dataset's blib comparison loaded
  System.Data.SQLite into the hosting pwsh, and a native DLL stays loaded for that
  process's lifetime, so the script waits on itself. The tell is a dataset log a few
  dozen bytes long. Run each dataset as its own `pwsh -NoProfile -File
  .../regression.ps1 -Dataset <one>`, or use `-Dataset All` / `regression-parallel.ps1`.
- A delegated sub-agent must run the gate **foreground, exactly once**, and capture
  `$LASTEXITCODE` - never via `run_in_background` or a poll-until loop. Background
  launches persisted after the sub-agent completed and respawned fresh runs on every
  re-notification; killing PIDs did not stop them (`TaskStop` the agent first). Prefer
  running the correctness gate yourself in the parent after reviewing the sub-agent's
  diff - verdict clarity is worth more than the wall clock.

It is deliberately **manual / overnight**, NOT
triggered on every commit or push, so opening or pushing a PR does **not** start
it. When a PR is otherwise ready (review findings settled, the
`Osprey Windows .NET` unit build green), it must run before human review / merge.

**Every dataset, and on each one the modes its SkipModes leaves.** No `-Skip*`
switch is passed (`-SkipResume`, `-SkipWarmRerun`, `-SkipHpcChain` all default
false), so the config runs whatever `regression.ps1`
currently defines per dataset - which since 2026-09-12 is deliberately NOT every
mode everywhere. Do not maintain a mode list here: this sentence read "mode1/2/3"
for months after modes 4-6 were added, and was quoted back as fact.
`pwiz_tools/Osprey/regression.html` is generated from the script and is the map.

**"Four datasets" is two acquisitions searched four ways**, not four separate
acquisitions. There are 6 distinct mzML files: `stellar` (3, unit resolution) and
`astral` (3, hram). The Stellar mzML is searched three times, against two library
files - the third configuration is the second library with its decoy rows stripped
at setup (`StripDecoys`), not a third library:

| Dataset | mzML | Library | Decoys | `--model-diagnostics` |
|---|---|---|---|---|
| `Stellar` | `stellar`, 3 | default stellar lib | generated, no entrapment | - |
| `StellarLibDecoy` | the same 3 | `stellar-libdecoy` as-is, `DecoysInLibrary` | supplied by the library; `DecoyGenerator` never runs | yes |
| `StellarGenDecoyEntrap` | the same 3 | the SAME file + `StripDecoys` | generated, entrapment peptides retained | yes |
| `Astral` | `astral`, 3 | astral lib | generated, no entrapment | yes |

### What each dataset does NOT run - the complete accounting

Leg parity across datasets is **not** a goal, and the asymmetries are deliberate. They
are listed together here because a partial accounting is worse than none: it implies the
one thing it names is the only omission.

**Which assertion runs on which dataset is a generated page**: `pwiz_tools/Osprey/regression.html`, written by `pwiz_tools/Osprey/Regression/Write-RegressionMatrix.ps1` from the script's own dataset specs plus a mode table the generator carries, and verified against a run's summary lines with `-VerifyAgainst`. Read it BEFORE adding an assertion: the recurring mistake is adding a check to every dataset when one covers its property, a 4x wall-time multiplier for no coverage. Regenerate and re-verify whenever a mode or a spec key changes.

**The rule, since 2026-09-12: one dataset per property.** The four datasets are two
acquisitions searched four ways, so a leg added to all of them inherits a 4x wall-time
multiplier and buys coverage only where the property actually differs by dataset. Each
dataset's `SkipModes` now carries that decision for every mode, not just mode 2, and a cut
mode emits NO summary line - a designed omission is not a SKIP. **SKIP now means a `-Skip*`
switch was passed**, i.e. the run was not a full one.

**And since 2026-09-29 (#4728): pipeline behavior is not a leg here at all.** Resume,
rehydrate, rescore-resume, the alternate pass-2 arm, diagnostics regeneration and pay-later
(modes 5 and 7-11) moved to `Osprey.Test\SubsetPipelineTest.cs`, which runs them on subset
data on every commit, each red-checked against the defect its leg was written for. What
stays is results at real-data scale: goldens, FDR bounds, and mode 3's chain against
straight-through at full size. A new check of pipeline behavior goes in the subset tests;
the rule is at the top of `regression.ps1`.

| dataset | what it is FOR | runs | cut |
|---|---|---|---|
| `StellarLibDecoy` | the recommended product path, and the cheapest full-coverage config | 1, 1b, 1c, 2, 3, 4, 6 | - |
| `Stellar` | the default product path (generated decoys, unit, no diagnostics) | 1, 1c, 4, 6 | 2, 3 |
| `StellarGenDecoyEntrap` | the decoy-construction oracle | 1, 1b, 1c, 2, 4, 6, 12 | 3 |
| `Astral` | hram scoring and the gap-fill rows only hram produces | 1, 1b, 1c, 3, 4, 6 | 2 |

Summary-line counts on a green `-Dataset All`: **Stellar 5, StellarLibDecoy 17,
StellarGenDecoyEntrap 12, Astral 14** (48 total). A short count is what distinguishes an
aborted run. Mode 2 stays on `StellarGenDecoyEntrap` because it carries the second half of
mode 12 (the FDRBench resume identity); mode 3 stays on Astral because it is the only leg
that ships hram's gap-fill rows across a process boundary, at a scale no subset reproduces.
Measured 2026-09-29 on the dev box: 33:41 wall, lanes 1,288 s (Stellar+StellarLibDecoy) and
2,020 s (Astral+StellarGenDecoyEntrap). The Astral lane is the wall; the Stellar-only smoke
test went from 839 s of legs to ~260 s.

The accounting below predates both cuts and is kept for the asymmetries that are about the
DATASETS rather than the mode list - which library each is searched against, which tier-2
bound applies, and what reads a leg's log.

**Do not read those totals as coverage depth** - they sum two different things, and the
comparison inverts depending on which you mean:

| | Stellar | Astral |
|---|---:|---:|
| workflow-DETECTION legs (modes 2, 3, 4, 5-equality, 8, 9) | **12** | 11 |
| model-diagnostics REPORTING legs | 0 | 6 |
| total | 15 | 19 |

**Stellar omits 6 legs** - it carries no `ModelDiagnostics` key, so mode 1b (2 legs),
mode 5's diagnostics-vs-golden and FDR-sanity legs (2), mode 3's "chain report is
two-pass" (1) and mode 7 (1) cannot exist there: there is no report to check. That is the
whole reason its total is the smallest, and it is NOT a statement about how much workflow
testing it does. On the detection axis Stellar runs MORE than Astral - it keeps both mode 2
legs that Astral now omits - which is the intended division of labour, not an accident.

**Astral omits the entire library-decoy axis.** It is never searched against a
library-supplied decoy library, so nothing on Astral exercises `DecoysInLibrary`, and
`DecoyGenerator` is always the decoy source there. This is the largest asymmetry in the
suite and predates every other one - it was a deliberate call on library size and run
time.

**Astral carries no entrapment**, so the entrapment-derived tier-2 bounds do not apply to
it: it is gated on `MaxAbsTilt` (null-alignment tilt) where the entrapment datasets are
gated on `MaxPass1Fdp` and the paired-win coin.

**Astral omits mode 2** (the resume-vs-straight-through leg) and, since 2026-09-12, modes 5,
7, 8, 9 and 11 with it. It is a workflow-DETECTION test - delete the FirstPassFDR stamp,
re-run, assert the answer is unchanged - and detection plus resume is Stellar's job. Astral's
job is proving it reproduces the same answer one task at a time, which is mode 3's HPC chain
parity, and that stays. Mode 2 alone cost ~20 min on TCA1.

**Only `StellarGenDecoyEntrap` can catch a decoy-construction regression** - it is the
sole configuration where `DecoyGenerator` runs AND an entrapment true-FDP oracle exists
to measure it. Do not cut it to save time.

**Before cutting any leg, check what reads its log.** Mode 6 asserts the library-fragment
release fired on every leg that HOLDS the library, and it inspects **eight** legs, not the
four KINDS its header lists - the `--task PerFileRescoring` kind expands to one check per
file stem (three of them), and `resume.log` (mode 2) and `rehydrate.log` (mode 5) are
among the rest. Its check list is gated on `SkipModes` for exactly this reason, and it
reports its leg count on PASS so a shrinking set is visible. Since #4728 a green
`-Dataset All` shows `PASS (7 leg(s))` on StellarLibDecoy, `PASS (6 leg(s))` on Astral,
`PASS (2 leg(s))` on StellarGenDecoyEntrap and `PASS (1 leg(s))` on Stellar (straight only).
The own-sidecar rehydrate's release moved with mode 5: `SubsetPipelineTest` asserts it,
#4650 count oracle included. Cutting a mode therefore silently shrinks mode 6's evidence
too; that count is how you see it, and the cut's subset twin must pick up what it read.

`StellarGenDecoyEntrap` is the only leg that can catch a decoy-construction
regression: it is the sole configuration where `DecoyGenerator` runs AND an
entrapment true-FDP oracle exists to measure it. The library-decoy leg never calls
the generator; the entrapment-free legs have nothing to measure against. Its
`MaxPass1Fdp = 0.02` ceiling is committed and deliberately NOT regenerated by
`-CreateGolden` - the pre-fix b<->y decoy construction measured 11.81% there.

### Claude MAY trigger it - but ASK FIRST, every time

The rule is **ask-then-trigger, not never-trigger.** The gate exists because
Claude Code once fired this config on every commit, which was expensive and left
Brendan hand-cancelling runs in the queue or as they started. One asked-for
trigger when a PR is genuinely ready is exactly what the config is for; an
unasked trigger, or a second trigger for the same PR without asking again, is the
abuse it guards against.

- Ask when the PR is genuinely ready, then trigger on approval. Do **not**
  silently hand the trigger to a maintainer when you could just ask - that is an
  over-correction from an earlier, stricter reading of this rule.
- Ask **again** before any re-trigger of the same PR. One approval is not a
  standing licence for the branch.
- Never trigger unprompted, and never as a routine per-commit or per-push step.

### NEVER on internal commits - only on a ready PR candidate

**Commits made while iterating are verified LOCALLY, not on TeamCity.** WIP
commits, review-feedback fixes, a rebase onto master, a doc tweak: all of them
gate on `regression.ps1 -Dataset Stellar` and then `-Dataset All` on the
developer's machine. The TeamCity gate runs **once**, when the branch is a genuine
merge candidate - findings settled, unit build green, nothing further expected to
change the diff.

This is the specific failure the rule exists to prevent, and it is worth stating
plainly because it reads as diligence at the time: multiple night sessions
triggered the config on **every commit and push through the review process**. That
built a queue Brendan had to cancel out of, on a shared, contended agent, and
other developers on the team complained about the wait. One asked-for run on a
ready candidate is the entire budget.

If you find yourself wanting a second run because the branch moved, the answer is
almost always another local `-Dataset All`, not another ~1 hour 40 minutes of the shared agent.

Judgment about whether the run is warranted at all still applies: a small
identity-only follow-up to an already-green PR can reasonably merge on local
gates. Weigh what the CI run uniquely buys (below) against ~1 hour 40 minutes of a shared,
contended agent (49 legs, builds #401-408, 2026-11-25 to 12-10; check a recent build before
quoting it).

#### How the run time grew (measured 2026-12-11 from 130 builds, all on Agent 1)

| From | Build total | Osprey regression wall | Cause |
|---|---|---|---|
| 2026-10-05 | 41-44 min | 40-43 min | the low point after #4728 moved the mechanics legs to `SubsetPipelineTest` |
| 2026-10-13 | 58-62 min | 40-43 min | #4717 added the CarafeSharp regression after the Osprey one (14 min; ~19 when its data is re-extracted) |
| 2026-10-18 | 62-66 min | 44-47 min | #4865, the `.blib` derived from a `.tsv` library (builds holding #4863 alone stayed at 39) |
| 2026-11-15 | 75-85 min | 62-65 min | #5038, HRAM searches default to the SEA-AD Astral scoring recipe |
| 2026-11-23 | 98-109 min | 80-92 min | #5070: one first-pass model per run, and gbdt as the unit-resolution default |

The leg count hardly moved (48 to 49); the legs got slower. #4997 (the MS2 calibration curve) is
NOT a cause: a same-build A/B on Stellar ran 347 / 376 s with the curve against 371 / 398 s with
`OSPREY_MS2_CAL_MEAN=1`. The per-run model costs a fixed 55-90 s per Stellar file (of ~110 s in
PerFileScoring), which a 3-file run pays in full and the HPC chain legs pay twice; an 82-file
cohort gets it back from cheaper joins and rescoring (#5070's SEA-AD table: -2.9% overall). So
this suite is near the worst case for that change and overstates its cost on real cohorts.

Local phase costs behind the ~58 min two-lane wall (16 threads per lane, 2026-12-10):
StellarGenDecoyEntrap straight 9.6 min, Astral straight 21.9 and HPC chain 24.3 | Stellar
straight 9.6, StellarLibDecoy straight 11.6 and HPC chain 18.4. TeamCity keeps no per-leg
timings (the lane logs are not published), so a per-leg history has to be measured locally.
Neither committed subset produces gap-fill rows (0 missing peaks on both; full-size Astral has
4,491 and StellarLibDecoy 343), so the Astral chain leg is still the only coverage of hram
gap-fill rows crossing a process boundary - do not cut it before a subset test covers that.

### Check whether you can actually trigger it

The TeamCity MCP server is not configured on every machine - on Mike's it is
absent (`~/.claude.json` defines only `labkey`), and `ai/claude/settings.json`
pre-approves three read-only teamcity tools (`get_build_log`, `get_build_status`,
`search_builds`) for a server that does not exist. `trigger_build` is not even in
that allow-list. If `mcp__teamcity__*` does not resolve, say so plainly and hand
the trigger to a maintainer rather than claiming the gate is pending on nothing.

Where the MCP *is* connected, trigger via:

```
mcp__teamcity__trigger_build(
    build_type_id="ProteoWizard_OspreyWindowsNetPerfRegressionTests",
    branch="pull/<N>",
    agent_name="MacCoss TeamCity Agent 1")
```

### Always use `branch="pull/<N>"`, NEVER the named branch

The Osprey configs watch PR refs (`refs/pull/<N>/head`). A named
`Skyline/work/...` branch is not recognized and TeamCity **silently falls back to
building master** - a green result that tested the wrong commit. (The MCP now
refuses a named branch for Osprey configs and tells you to use `pull/<N>`.)
Always verify the build's reported commit matches your branch HEAD.

### Pin `agent_name="MacCoss TeamCity Agent 1"`, and read the steps before the status

The perf/regression config only works on that agent. On an AWS ephemeral
`pwiz-windows-i-*` agent it dies in ~10 seconds with **exit code 9009** (Windows
"command not recognized" - a tool missing from the agent's PATH), so an unpinned
trigger has a good chance of returning a meaningless 10-second red that reads exactly
like a real regression, and the config's last state on master is red for that
environmental reason.

Two more reds that are not yours:

- **`freeze.settings.error`** - TeamCity stamps `FAILURE 'Failed to load build settings
  from VCS'` at the *trigger* moment, before any step runs (this is a versioned-settings
  build type and the `pull/<N>` ref does not carry them). Compare the failure timestamp
  with the first step's start time; if the failure predates the steps, read the step
  results instead - a genuine run shows `Osprey regression PASSED` and
  `Process exited with code 0` under a red banner. `get_failed_tests` reporting "No
  failed tests" is the tell.
- **Cross-impl parity tests shown as ignored / `Assert.Inconclusive`** ("reference
  parquet not present") on agents without the Rust reference data. Normal, not a failure.

### Triaging a red: split self-consistency from vs-golden before blaming the code

Modes come in two kinds. **Self-consistency** compares the build with itself (mode 2
`resume == straight`, mode 3 `HPC chain == straight` and per-file sidecars `== straight`,
mode 4 warm re-run all cached). **Vs-golden** compares the build with a stored baseline
(mode 1, the diagnostics modes, mode 7). **All self-consistency green and only vs-golden
red means the build agrees with itself and disagrees with a baseline - an input or
baseline mismatch, not a code defect.** A real defect reds the self-consistency modes
first, because they compare the very paths a change touches.

Two cheap corroborations:

1. **Dataset partition** - which datasets share a library or input? A red confined to the
   datasets sharing one non-git artifact points at that artifact. (The case: two Stellar
   variants red, Stellar and Astral green to the record count; the two red ones were
   exactly the two sharing `stellar-libdecoy/carafe_spectral_library.tsv`, which another
   session's script had overwritten in place on the shared agent.)
2. **Anchor the baseline** - compare the date of the config's last GREEN run with the last
   golden rebaseline (`git log -- pwiz_tools/Osprey/osprey-regression.data`). If no green
   run exists since the goldens changed, there is no baseline the PR could have broken.

Why this happens: the Perftests tree is mutable state outside git, and acquisition is
skip-if-present on the extracted root, so a machine that already holds the tree never
updates and cannot tell its inputs are wrong.

### What this gate uniquely buys

The local Stellar gates (`regression.ps1 -Dataset Stellar` +
`Compare-EndToEnd-Crossimpl`) already cover Stellar. This CI gate's unique value
is the **Astral** legs, which are too slow to run locally each session - plus, for
any change that touches `regression.ps1` / `Regression/*.ps1` themselves, it is
the only place the `tctest.bat` -> `regression.ps1` path is exercised on the
actual build agent.

## Osprey backlog overview (`Get-OspreyBacklog.ps1`)

The Osprey backlog lives in **GitHub Issues labelled `osprey`**, not in
`ai/todos/backlog/`. There is deliberately **no committed markdown index** - it
would go stale on every issue open or close. Instead there is a stored query you
run when you want the picture:

```bash
# open Osprey issues as a self-contained HTML page in ai/.tmp/ (default)
pwsh -File './ai/scripts/Osprey/Get-OspreyBacklog.ps1'

# open it in the browser when done
pwsh -File './ai/scripts/Osprey/Get-OspreyBacklog.ps1' -Show

# markdown instead, e.g. to paste into a session note
pwsh -File './ai/scripts/Osprey/Get-OspreyBacklog.ps1' -Format Markdown

# include closed issues
pwsh -File './ai/scripts/Osprey/Get-OspreyBacklog.ps1' -State all
```

It groups the issues by type label (bug / performance / enhancement /
tech-debt / untyped), links every row to the issue, and shows age plus last-updated
with a generated-at stamp and totals. The HTML is self-contained (inline CSS, no
external assets) and follows the browser's light/dark theme.

Output always goes to **`ai/.tmp/`**, never into the repo tree - it is a review
artifact, not a committed file. Re-running overwrites the same path, so refresh
the browser rather than saving a copy. `-Label` and `-Repo` let you reuse it for
another area. Requires `gh`, authenticated.


<!--
  New Machine Setup Guide for LLM Assistants
  ===========================================
  This document is designed to be fetched and followed by Claude Code or similar
  LLM assistants. It guides setup of a pristine Windows machine for Skyline development.

  Target audience: LLM assistants helping a human set up their development environment.
  Human-readable version: https://skyline.ms/wiki-page.view?name=HowToBuildSkylineTip

  FETCHED FROM: https://raw.githubusercontent.com/ProteoWizard/pwiz-ai/master/docs/new-machine-setup.md

  IMPORTANT: This document must be downloaded with curl (Bash tool), not WebFetch.
  WebFetch processes content through a summarization model and returns a summary
  instead of the full document, which loses critical details like exact commands.

  Changes committed to this file are immediately available to new setup sessions.
-->

# Skyline Development Environment Setup

You are helping a developer set up a Windows machine for Skyline development. Follow these phases in order, verifying each step before proceeding.

## Important Notes for the LLM Assistant

- **Complete ALL phases**: Do not declare success until you have worked through every phase in this document. Phases marked "optional" should still be offered to the user.
- **Ask before installing**: Always confirm with the user before running installers
- **Verify each step**: Run verification commands to confirm success before moving on
- **Guide GUI steps**: For Visual Studio and other GUI installers, tell the user exactly what to click
- **Track progress**: Keep the user informed of what's done and what's next
- **Final report required**: At the end, produce a comprehensive report covering ALL items (completed, skipped, and deferred). See "Final Report" section at the end of this document.
- **Track improvements**: Keep notes on any issues, corrections, or friction points encountered during setup. After the final report, you will update this document with improvements.
- **When the auto-mode classifier blocks a step, ask the developer for permission explicitly.** Use the
  `AskUserQuestion` tool and name the exact change and its target (for example, "May I add a statusLine
  entry to `~/.claude/settings.json`?"). Once the developer says yes, the classifier usually lets the
  same operation through. Verified 2026-12-10 with the statusline edit in 1.12. **Ask only when you know
  the developer is at the keyboard**, for example because they answered a moment ago. The question has
  no timeout, so an unanswered one stops the session indefinitely. If they may be away, give them the
  command or JSON to apply themselves, and carry on with the other phases.

---

## How This Guide Improves

**For the developer:** As we work through this guide, simply mention any issues or confusion you encounter - things like unclear instructions, missing steps, commands that didn't work as expected, or anything that caused friction.

You don't need to do anything special to record these. I'll take notes as we go and update the documentation at the end of the session. This is how the guide stays current: each setup session makes it a little better for the next person.

---

## Determine Setup Mode

**Before starting, ask the developer which scenario applies:**

> "What type of machine are we setting up?
> 1. **Pristine machine** - Just completed new-machine-bootstrap.md (Git and Claude Code installed)
> 2. **Existing development machine** - Already has Visual Studio, build environment, and other tools"

**Based on their answer:**

- **Pristine mode**: The developer followed `new-machine-bootstrap.md`, so Git and Claude Code are already installed and working. Proceed through each phase without checking for existing installations—install commands will run directly. Start at Phase 1.1 (Node.js).

  > **For LLM assistants - clone pwiz-ai FIRST in pristine mode too.** The repository is public,
  > so it needs no SSH key: as soon as Git exists, clone it over HTTPS and point the remote at
  > SSH for later pushes. That gives you `Verify-Environment.ps1`, `CLAUDE.md` and the rest of
  > the project context before any installer runs, instead of after Phase 1.10.
  >
  > ```powershell
  > git clone https://github.com/ProteoWizard/pwiz-ai.git ai
  > git -C ai remote set-url origin git@github.com:ProteoWizard/pwiz-ai.git
  > ```
  >
  > `Verify-Environment.ps1` needs PowerShell 7, so install that (1.3) next, then let the
  > verifier drive the order of everything else. Observed 2026-11-20 on a new laptop: a session
  > that followed the phases in order installed Visual Studio before it had read any project
  > documentation.
  >
  > **Pristine mode also covers a machine with Claude Desktop and no console `claude`.** The
  > Code tab runs the same engine and can follow this guide from a session opened in the project
  > root. The console is still worth installing (`winget install Anthropic.ClaudeCode`, which
  > sets PATH itself): `claude mcp add` (7.2) and `claude plugin` (7.6) are run from a shell, and
  > the statusline (1.12) and taskbar launcher (7.7) exist only for console sessions.

- **Existing mode**: The machine has a working Skyline development environment (via HowToBuildSkylineTip or prior setup).

  > **For LLM assistants — CRITICAL: Clone pwiz-ai FIRST.**
  > The `ai/` repository is your highest priority. It provides:
  > - `Verify-Environment.ps1` — comprehensive status check for all prerequisites
  > - `CLAUDE.md`, `CRITICAL-RULES.md`, `MEMORY.md` — full project context for Claude Code
  > - `.claude/` junction target — skills, commands, and settings
  > - Build and test scripts, MCP servers, and all AI tooling
  >
  > **Without `ai/`, you have none of these tools** and will waste time checking components individually. Jump to Phase 1.10 first to clone pwiz-ai and set up the junction. Then come back here to run the verification script.
  >
  > Do NOT fall back to checking tools one by one. Clone `ai/` first.

  **Once `ai/` is cloned**, run the verification script to get a comprehensive status report:

  ```powershell
  pwsh -File './ai/scripts/Verify-Environment.ps1'
  ```

  This script checks all prerequisites and reports what's OK, missing, or needs attention. Use the output to:
  - Skip phases where all components show OK
  - Focus on phases with MISSING or ERROR items
  - Note WARN items that may need user decision

  > **For LLM assistants:** The verification script is your primary tool for existing machines. Share the summary with the user, then propose which phases to work through based on the results. This is much faster than checking each component individually.
  >
  > **Actively offer optional items:** Items showing `[INFO]` status are optional but should still be explicitly offered to the user with a brief explanation of what they're for. Don't just list them as "not required"—ask if the user wants to install them. For example:
  > - **Pillow** (Python package): Enables clipboard image capture in StatusMcp. Critical on Windows 10 where screenshots aren't auto-saved. Less necessary on Windows 11 which saves Win+Shift+S screenshots to `~/Pictures/Screenshots`, but still useful for capturing images from other sources.
  > - **dotMemory/dotTrace**: JetBrains profiling tools for investigating memory leaks and performance issues.
  >
  > Present these as choices, not afterthoughts.
  >
  > **A PASS does not cover everything.** The verifier does not check these, so check them by
  > hand on an existing machine:
  > - **Statusline (1.12):** look for `statusLine` in `~/.claude/settings.json`. Without it,
  >   `mcp__status__get_context_usage` has nothing to read.
  > - **TortoiseGit SSH client (3.1):** `(Get-ItemProperty HKCU:\Software\TortoiseGit).SSH` should
  >   be `C:\Program Files\Git\usr\bin\ssh.exe`. If the value is empty, TortoiseGit uses its
  >   default, TortoiseGitPlink, which cannot use the OpenSSH key.
  > - **Optional utilities (3.2):** use the `winget list --id` probes in that section.
  > - **Nightly scheduled task (8):** `Get-ScheduledTask -TaskName '*Skyline*'`.
  > - **Vendor license props (4.5):** `Test-Path <checkout>\Directory.Build.user.props`, per
  >   checkout. A machine whose `b.bat` passes `--i-agree-to-the-vendor-licenses` can still lack
  >   it, and Visual Studio builds then get stub vendor readers. Observed 2026-12-17.
  > - **C# LSP workspace (7.6):** run a `workspaceSymbol` query for `SrmDocument`. A registered
  >   plugin says nothing about whether a workspace loaded.
  > - **Visual Studio settings (Phase 5), the Markdown viewer (7.5) and the Defender exclusion
  >   (8.3):** these are GUI-only, so ask the developer.
  >
  > Observed 2026-12-10: the verifier passed with 34 OK on a machine with no statusline and no
  > TortoiseGit SSH setting.

Record their choice and reference it throughout setup.

### New Windows Profile on an Existing Machine

A third case looks like existing mode and is not: **the machine is set up, but the developer is
signed in to a Windows account that has never been used for development on it.** Observed
2026-12-04 on SKYLINE-DEV6, where everything had been installed under one account and the
session ran under a second account created that morning.

Recognize it from the first `Verify-Environment.ps1` run: machine-wide tools are all OK while
nearly everything else is MISSING at once. The split is per-machine against per-user:

| Per-machine - already there | Per-user - absent in the new profile |
|---|---|
| Git, Node.js, PowerShell 7, GitHub CLI | Git global config (`~/.gitconfig`), SSH key, `gh auth` |
| Visual Studio and its workloads, .NET SDK | Python (a per-user install) and its packages |
| TortoiseGit, Notepad++ | .NET global tools: `jb`, `dotCover`, `dottrace` |
| The repositories and their build output | Claude Code CLI, MCP registrations (`~/.claude.json`), statusline |
| | `~/.netrc`, `~/.teamcity-mcp/config.json`, `PWIZ_LSP_DIR`, VS Code + C# extension |
| | TortoiseGit SSH client setting, all of Phase 5 (Visual Studio settings) |

Do not read the long MISSING list as a broken machine and start reinstalling machine-wide
tools. Work through the per-user column only. Four things are specific to this case:

- **The repositories belong to the other account, so git refuses them** with
  `fatal: detected dubious ownership in repository`. Nothing git-related works until this is
  settled, and it is the developer's decision, not the assistant's. Either take ownership, from
  an **elevated** PowerShell (name the account explicitly - in an elevated shell opened with
  another account's credentials, `$env:USERNAME` is that other account):

  ```powershell
  icacls C:\proj /setowner "<MACHINE>\<user>" /T /C /L /Q
  ```

  or leave ownership alone and run `git config --global --add safe.directory <path>` once per
  repository. Taking ownership moves the same error to the original account if it is still in
  use; `safe.directory` does not. `/L` matters: it changes the `.claude` junction itself rather
  than following it.
- **`python` resolves to the Microsoft Store alias stub**, not an interpreter. Install Python
  for the new user (`winget install Python.Python.3.12 --scope user`), then the packages.
- **`npm install -g` succeeds but `claude` is not found.** The Node.js installer adds
  `%APPDATA%\npm` to the PATH of the account that ran it, not to every account's. Add it:

  ```powershell
  $u = [Environment]::GetEnvironmentVariable("Path","User")
  [Environment]::SetEnvironmentVariable("Path", "$($u.TrimEnd(';'));$env:APPDATA\npm", "User")
  ```
- **The account may not be an administrator.** Use `--scope user` on winget installs where the
  package supports it (Python, VS Code, WinMerge), and expect a credential prompt rather than a
  Yes/No UAC dialog for anything machine-wide.

A session started before these installs keeps its old PATH, so `Verify-Environment.ps1` goes on
reporting the new tools MISSING until the app or terminal is restarted (see the stale-PATH note
in 7.1).

---

## Check CPU Architecture (Do This First)

**Before installing anything, confirm the machine is x64.** Skyline's build chain is x64-only:
the build scripts pass `address-model 64` with `toolset=msvc-14.3`, output lands in `bin\x64\`,
and the vendor SDKs (Thermo, Bruker, Waters, Sciex, Agilent) ship as closed-source x64 binaries.
Nightly testing requires x64 Visual Studio. On master (Boost.Build) that means VS 2022; on the
.NET 10 port branch (PR #4619) VS 2026 alone is sufficient - see the VS 2026 note in Phase 2.

```powershell
$env:PROCESSOR_ARCHITECTURE   # AMD64 = supported. ARM64 = read the note below.
```

> **For LLM assistants — Windows on ARM (Snapdragon X, e.g. Surface Laptop 7) is not a
> supported Skyline development platform.** Most of this guide still works, but three things
> diverge, and you must surface them rather than paper over them:
>
> - **Python / MCP servers.** `mcp` depends on `cryptography`, which publishes **no
>   `win_arm64` wheel** (Windows gets `win_amd64` only; aarch64 wheels exist for Linux and
>   macOS but not Windows). `pip install mcp` on an ARM64 interpreter therefore falls back to
>   the source dist and dies compiling the Rust extension under `maturin`/`cargo`. See Phase 1.4.
> - **C++ toolchain — the stock `b.bat` silently builds the WRONG architecture.** boost.build
>   derives its `architecture` feature from the host CPU (`msvc.jam` sets
>   `.default-cpu-arch = arm64` when `PROCESSOR_ARCHITECTURE` is `ARM64`). Combined with
>   `address-model 64` that resolves to **ARM64**, not x64: it runs `vcvarsx86_arm64.bat`,
>   compiles with `bin\HostX86\ARM64\cl.exe`, and links against `lib\ARM64` — while still
>   labelling the output directory `adrs-mdl-64`. The build does **not** announce this. It dies
>   later in BiblioSpec (`_InterlockedIncrement` overloads clash with the ARM64 intrinsics in
>   `winbase.h`), which is a confusing symptom of a wrong-architecture build, not a code bug.
>   ARM64 binaries could never load the x64 vendor SDKs anyway.
>
>   **Fix: add `architecture=x86` to `b.bat`** (Phase 4.2). boost.build already supports the
>   native ARM64→x64 cross toolchain (`msvc.jam` maps
>   `default-global-setup-options-amd64 = arm64_x64` on ARM64 hosts); the build scripts simply
>   never request it. With `architecture=x86 address-model=64` the setup script becomes
>   `vcvars64.bat` / `Platform=x64` / `lib\x64`, output moves to `...\adrs-mdl-64\archt-x86\`,
>   and the build completes clean. **Verified 2026-07-08** on a Snapdragon X Elite (Surface
>   Laptop 7): 2078 targets, 0 errors, 6m31s, producing x64 `Skyline-daily.exe`, `TestRunner.exe`,
>   and x64 native vendor readers (`baf2sql_c.dll`, `pwiz_data_cli.dll`).
>
>   If you switch a checkout between architectures, **delete `build-nt-x86` first** — before the
>   `archt-x86` token appears in the path, stale ARM64 objects sit at paths an x64 build reuses.
> - **Nightly tests.** Not supported on ARM64. Skip Phase 8.
>
> Get an explicit decision from the developer before installing Visual Studio. Do not silently proceed.

---

## Phase 1: Prerequisites

> **For LLM assistants — elevated winget installs need a visible UAC prompt.** Machine-scope
> installers (Node.js, GitHub CLI, Visual Studio, TortoiseGit, .NET runtimes) request
> elevation. Do **NOT** run them with `--disable-interactivity`, and do **NOT** launch them
> as a detached/background task: the UAC prompt is auto-cancelled and winget fails with
> **exit code 1602** ("user cancelled") even though the command looks like it ran. Run these
> in the foreground so the UAC dialog appears, and tell the user to click **Yes**. Verify the
> real exit status — a `... | tail` pipe returns 0 regardless, so read winget's own
> "Successfully installed" line, not the pipe's exit code.

### 1.1 Check for Node.js

Node.js provides npm, used for installing Claude Code and other development tools.

```powershell
node --version
npm --version
```

If not found, install Node.js LTS:
```powershell
winget install OpenJS.NodeJS.LTS --accept-source-agreements --accept-package-agreements
```

After installation, **restart the terminal** (type `exit`, then <kbd>Win</kbd>+<kbd>X</kbd>, <kbd>I</kbd>) to get node/npm in PATH.

### 1.2 Check for Git

> **Pristine mode**: Skip this step—Git was installed during new-machine-bootstrap.md.

```powershell
git --version
```

If not found, install Git for Windows:
```powershell
winget install Git.Git --accept-source-agreements --accept-package-agreements
```

After installation, **restart the terminal** (type `exit`, then <kbd>Win</kbd>+<kbd>X</kbd>, <kbd>I</kbd>) to get git in PATH.

### 1.3 PowerShell 7

PowerShell 7 (`pwsh`) is required for build scripts and AI tooling. Windows PowerShell 5.1 is not sufficient.

```powershell
pwsh --version
```

If not found or version is below 7.0, install:
```powershell
winget install Microsoft.PowerShell --accept-source-agreements --accept-package-agreements
```

> **For LLM assistants:** After installing PowerShell 7, you MUST guide the user through configuring Windows Terminal to use it as the default. Do not skip these steps - they are required, not optional.

**Configure Windows Terminal to use PowerShell 7 as default:**

1. **Exit and restart Terminal** (close the window completely, then reopen)
2. Click the **dropdown arrow (∨)** next to the tab bar → **Settings**
3. Under "Startup", change **Default profile** to **PowerShell** (the PowerShell 7 profile, not "Windows PowerShell")
4. Click **Save**
5. Close and reopen Terminal

The new terminal should show PowerShell 7 as the default:
```
PowerShell 7.6.0
PS C:\Users\username>
```

**Wait for the user to confirm** they see the PowerShell 7 prompt before proceeding.

### 1.4 Python

Python is required for AI tooling (MCP servers, LabKey integration).

```powershell
python --version
```

If not found, install Python 3.12:
```powershell
winget install Python.Python.3.12 --accept-source-agreements --accept-package-agreements
```

> **On a fresh Windows 11 install `python` is "found" but is not Python.** It resolves to the
> zero-byte Microsoft Store alias in `%LOCALAPPDATA%\Microsoft\WindowsApps\python.exe`, so
> `Get-Command python` succeeds and `python --version` prints *"Python was not found; run
> without arguments to install from the Microsoft Store"*. Treat that message as not found and
> run the winget install above. Observed 2026-11-20.

After installation, **restart the terminal** (type `exit`, then <kbd>Win</kbd>+<kbd>X</kbd>, <kbd>I</kbd>) and verify `python --version` works.

> **On ARM64 machines, `python` must not be the interpreter that runs the MCP servers.**
> An ARM64 interpreter accepts only `*-win_arm64` wheel tags, and `cryptography` (a hard
> dependency of `mcp`, via `PyJWT[crypto]`) ships no such wheel — `pip install mcp labkey Pillow`
> fails building the Rust extension. A venv does not help by itself: it inherits its base
> interpreter's architecture.
>
> Install an x64 Python side-by-side and give the MCP servers their own venv on top of it:
>
> ```powershell
> # winget refuses a second install of the same package id (exit 43, "no available upgrade"),
> # so verify with `winget list --name Python` afterwards, or install from python.org directly.
> winget install Python.Python.3.12 --architecture x64 --accept-source-agreements --accept-package-agreements
>
> C:\Python312-x64\python.exe -m venv <project root>\.mcp-venv
> <project root>\.mcp-venv\Scripts\python.exe -m pip install mcp labkey Pillow
> ```
>
> Then register each MCP server against the venv interpreter instead of bare `python`:
>
> ```powershell
> claude mcp add status -- ./.mcp-venv/Scripts/python.exe ./ai/mcp/StatusMcp/server.py
> claude mcp add labkey -- ./.mcp-venv/Scripts/python.exe ./ai/mcp/LabKeyMcp/server.py
> ```
>
> The default `python` stays ARM64 for everything else. Note that `Verify-Environment.ps1`
> probes packages by globbing `C:\Python3*`, `%LOCALAPPDATA%\Programs\Python\Python3*` and
> `%ProgramFiles%\Python3*` — it does not look inside venvs, so it can report
> `Python packages ... MISSING` even when the servers connect fine.

### 1.5 Configure Git Line Endings

```powershell
git config --global core.autocrlf true
git config --global pull.rebase false
git config --global merge.renormalize true
```

Git stores every text file with LF line endings (`.gitattributes` has `* text=auto`, since the
2026-10-08 normalization, #4789). `core.autocrlf` gives you CRLF in the Windows working copy, which
is what Visual Studio expects. `merge.renormalize` makes merges, cherry-picks and rebases compare
files after line-ending normalization, so they work across a branch that is still stored with
CRLF: a branch cut before the normalization, or `Skyline/skyline_26_1_1` and older .NET 4.7.2
release branches, which were never normalized. Without it, those need `-X renormalize` on every
command, and a plain merge conflicts on every formerly CRLF-stored file the branch touched.

These three need nothing cloned. After the repositories are cloned (1.10),
`ai/scripts/Configure-Git.ps1` (or `/pw-configure-git`) applies them again together with the
blame setting; on an existing machine, that command alone is all you need.

Verify:
```powershell
git config --global core.autocrlf
# Should output: true

git config --global pull.rebase
# Should output: false

git config --global merge.renormalize
# Should output: true
```

### 1.6 SSH Key Setup

Check for existing SSH key:
```powershell
Test-Path ~/.ssh/id_rsa.pub
# or
Test-Path ~/.ssh/id_ed25519.pub
```

If no key exists, guide the user:

0. **Create `~/.ssh` first if it is missing.** On a pristine machine the directory does not
   exist yet and `ssh-keygen` does not create it — it fails with
   `Saving key "C:\Users\<user>\.ssh\id_ed25519" failed: No such file or directory`.
   Observed 2026-07-30 on a fresh Windows 11 install:
   ```powershell
   New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.ssh" | Out-Null
   ```
1. Generate a key: `ssh-keygen -t ed25519 -C "their-email@example.com"`
2. Accept default location, set a passphrase
3. Display the public key: `Get-Content ~/.ssh/id_ed25519.pub`
4. Tell user: "Copy this key and add it to GitHub at https://github.com/settings/keys"
5. **Wait for user to confirm** they've added the key before proceeding

> **For LLM assistants — PowerShell passphrase quoting gotcha.** If you generate the
> key non-interactively (so the tool shell doesn't hang on the passphrase prompt), do
> NOT write the empty-passphrase flag as `-N '""'` in PowerShell — that passes the
> literal two-character string `""` as the passphrase. The symptom is a later
> `ssh -T git@github.com` that logs **`Server accepts key`** immediately followed by
> **`Permission denied (publickey)`** (and interactive `ssh` hangs waiting for the
> passphrase). PowerShell 7 passes a genuine empty string with single quotes, so use
> `-N ''`. To fix an already-created key in place (public key unchanged, no GitHub
> re-add needed): `ssh-keygen -p -f ~/.ssh/id_ed25519 -P '""' -N ''`.

### 1.7 Test GitHub SSH Access

```powershell
ssh -T git@github.com
```

Expected: "Hi username! You've successfully authenticated..."

If it fails with host key verification, the user needs to type "yes" to accept GitHub's fingerprint.

### 1.8 Configure Git Identity

After successful GitHub authentication, configure the Git identity for commits. Ask the user for their GitHub username and email, then run:

```powershell
git config --global user.name "their-github-username"
git config --global user.email "their-email@example.com"
```

> **Tip:** The username shown in the SSH test output ("Hi username!") is their GitHub username.

### 1.9 Choose Project Location

**Ask the developer where they want to put their development folder.**

Examples below use `C:\proj` as the project root. This is just an example -- any short path works. If the developer prefers a different location (e.g., `C:\Dev`, `D:\proj`, `E:\repos`), substitute it throughout. Record their choice and use it consistently.

**Why short paths are recommended:**

| Factor | `C:\proj` | `C:\Users\brendanx\Documents\projects` |
|--------|-----------|----------------------------------------|
| Path length | 6 chars | 40 chars |
| Windows indexing | Not indexed | Indexed by default |
| OneDrive sync | Not synced | May be synced |

**Non-C: drives are fine.** Examples: `D:\proj`, `E:\projects`, `E:\repos`. On many machines, C: is SSD and D:/E: are HDD - developing from an HDD works fine. The nightly test machines run 9-12 hours of stress testing from HDD drives without issues.

**Path length matters** because some build tools and tests create deeply nested temporary paths. Windows has a 260-character path limit that can be exceeded with long root paths.

**Spaces in usernames** (e.g., `C:\Users\Kaipo Tamura\...`) can break scripts that don't properly quote arguments. If the username contains spaces, a short root path like `C:\proj` or `D:\proj` avoids this entirely.

**Windows indexing** is important for nightly testing. Windows Search indexes `Documents` by default, and this indexing competes with nightly tests for disk I/O. If the developer chooses a location under `Documents`, they must add an exclusion:
1. Open **Indexing Options** (search for it in Start menu)
2. Click **Modify**
3. Uncheck the project folder or add it to excluded locations

**OneDrive sync** can cause issues with large repositories and build artifacts. Ensure the project folder is not in a OneDrive-synced location.

> **For LLM assistants:** If the developer chooses a different project root, note this in the final report. Remind them to substitute their chosen path wherever the guide shows example paths.

### 1.10 Clone the Repositories

> **Existing mode**: Check what's already present before cloning (substitute your project root):
> ```powershell
> Test-Path ai\.git           # pwiz-ai already cloned?
> Test-Path pwiz\.git         # pwiz already cloned?
> Test-Path .claude           # .claude junction exists?
> ```
> Skip any steps for components that already exist.

> **For LLM assistants — the `.claude` junction + `settings.local.json` steps are usually
> BLOCKED by the auto-mode self-modification classifier.** Creating `.claude` (a junction into
> the `ai` repo) and copying `settings.local.json` (permission config sourced from that repo)
> is flagged as the agent modifying its own configuration from an external source, and the
> Bash call is denied. If the developer is at the keyboard, ask for explicit permission first
> (see "Important Notes" at the top); that usually unblocks it. Otherwise **have the developer
> run these steps themselves** — paste the block
> below for them to run in their own PowerShell window (not via the Claude `!` prefix, where
> PowerShell parses `!` as an operator). The `git clone` lines are fine for the assistant to
> run; only the `mklink`/`Copy-Item` config steps are blocked. Note also: a plain `.claude`
> folder is often auto-created in the project root by the running session (holding a few
> throwaway permissions) and must be removed before `mklink /J .claude` will succeed.

```powershell
# Create project directory (if needed) - substitute your preferred location
New-Item -ItemType Directory -Path C:\proj -Force
cd C:\proj

# Clone the AI tooling repository
git clone git@github.com:ProteoWizard/pwiz-ai.git ai

# Create .claude junction (enables Claude Code commands and skills)
cmd /c mklink /J .claude ai\claude

# Create root CLAUDE.md as a hard link to ai/root-CLAUDE.md
# (StatusMcp re-creates this link automatically if it ever gets broken
# by an editor's rename-style save or a `git pull` of pwiz-ai.)
cmd /c mklink /H CLAUDE.md ai\root-CLAUDE.md

# Copy default Claude settings (pre-approved read operations)
# NOTE: settings-defaults.local.json must NOT contain $schema or $comment fields.
# Claude Code validates settings files and rejects unrecognized top-level keys,
# causing the entire file to be skipped with a "Settings Error".
Copy-Item ai\claude\settings-defaults.local.json ai\claude\settings.local.json

# Clone pwiz
git clone git@github.com:ProteoWizard/pwiz.git

# Apply the git settings, including making git blame skip tree-wide formatting commits
# (the LF normalization, the BOM pass). Safe to rerun; same as /pw-configure-git.
pwsh -File .\ai\scripts\Configure-Git.ps1
```

> **If the pwiz clone dies mid-transfer** with `Connection reset by peer` /
> `fetch-pack: unexpected disconnect while reading sideband packet` / `fatal: early EOF`,
> that is a transport failure on the large pack, not an auth problem. Delete the partial
> checkout and retry over HTTPS, then restore the SSH remote so pushes still use the key:
>
> ```powershell
> Remove-Item -Recurse -Force pwiz
> git -c http.postBuffer=1048576000 clone https://github.com/ProteoWizard/pwiz.git
> git -C pwiz remote set-url origin git@github.com:ProteoWizard/pwiz.git
> ```

The pwiz clone takes several minutes (large repository). Verify:
```powershell
Test-Path CLAUDE.md                              # Should be True (stub)
Test-Path ai\CLAUDE.md                           # Should be True (full docs)
Test-Path .claude\commands                       # Should be True
Test-Path pwiz\pwiz_tools\Skyline\Skyline.sln   # Should be True
```

> **For LLM assistants:** Now that the repositories are cloned, the master copy of this setup guide is available locally at `ai\docs\new-machine-setup.md`. If you fetched this document from the web, you can now reference and even edit the local copy for improvements.

### 1.11 Restart Claude Code

The `.claude` junction now points to project configuration (CLAUDE.md, skills, commands). Restart Claude Code to load this context:

1. Run `/exit` in Claude Code
2. In the terminal, run: `claude --continue`

This resumes the same conversation but with full project context loaded. You should see a `<system-reminder>` with the contents of `CLAUDE.md` after your next tool use.

> **For LLM assistants:** After the restart, you will have access to project-specific skills and commands. The setup continues from where you left off.

> **In Claude Desktop there is no `/exit` or `claude --continue`.** The hooks in `.claude/`
> start firing in the running session as soon as the junction exists, but skills, slash
> commands and MCP servers load only at session start: quit and reopen the app (or start a new
> session in the project root) to get them. Observed 2026-11-20.

### 1.12 Configure Claude Code Statusline (Recommended)

**For LLM assistants:** You MUST offer to configure the statusline. Do not skip this step silently. Ask: "Would you like me to configure the Claude Code statusline? It shows the current project, git branch, model, and context usage."

This is a personal preference setting, but most developers find it useful.

> **For LLM assistants — editing `~/.claude/settings.json` is BLOCKED by the auto-mode
> self-modification classifier** (wiring a repo-provided script to run on every prompt is
> flagged as agent self-modification). If the developer is at the keyboard, ask for explicit
> permission with `AskUserQuestion`, naming the file and the entry. After a yes, the Edit tool
> usually goes through (verified 2026-12-10; see "Important Notes" at the top). Otherwise give
> the developer the final JSON to paste into `~/.claude/settings.json`, keeping their existing
> keys. It is a personal preference, so it is fine for them to decline or defer.

Example statusline output: `pwiz [Skyline/work/20260113_feature] | Opus | 36% used`

> **The statusline runs ONLY in the Claude Code console application - NOT in Claude Desktop.**
> This matters more than it looks. `mcp__status__get_context_usage` reads the snapshot file the
> statusline writes on each tick, so **in a Claude Desktop session that MCP tool always returns
> `Context state file not found` and context is simply unmeasurable.** Combined with the root
> `CLAUDE.md` rule *"NEVER state a context-remaining number that did not come from
> `mcp__status__get_context_usage`"*, the correct behaviour in Desktop is to say nothing about
> context at all and ask the developer if it matters.
>
> Assistants should NOT diagnose this as a broken statusline path. Observed 2026-07-29: a
> Desktop session found a stale `ai/.tmp/context-state-<pid>.json` from seven weeks earlier plus
> a double-backslash `command` path, and concluded the path formatting was the cause. It was not
> - Desktop never invokes the statusline at all. Confirm which application is in use before
> attributing a cause. Fixing the path is still worthwhile, but it only affects console sessions.

> **Existing mode**: Check if statusline is already configured:
> ```powershell
> Get-Content ~/.claude/settings.json | Select-String "statusLine"
> ```
> If already configured, skip this step unless the user wants to update it.

Read `~/.claude/settings.json` and add the statusLine configuration, preserving any existing settings:

```json
{
  "statusLine": {
    "type": "command",
    "command": "pwsh -NoProfile -File C:/proj/ai/scripts/statusline.ps1"
  }
}
```

> **Note:** Replace `C:/proj` with the actual project root. Use **forward slashes** — double-backslash escaping (`C:\\proj\\...`) stopped working in recent Claude Code versions. Reference the script directly from the pwiz-ai checkout rather than copying it. This ensures you always have the latest version.

The statusline takes effect on the next Claude Code restart. Since the user just restarted in 1.11, no immediate restart is needed—the statusline will activate at the next natural restart point (e.g., after MCP server configuration in Phase 7).

The statusline integrates with the StatusMcp server (configured in Phase 7.3) to show the active project's git branch in sibling mode setups.

The user can decline if they prefer the default Claude Code display.

### 1.13 About the Directory Structure

This setup uses **sibling mode** - the AI tooling (`ai/`) is a sibling to project checkouts (`pwiz/`):

```
<your project root>\        <- Claude Code runs from here (and stays here)
├── .claude/                <- Junction to ai/claude/
├── ai/                     <- AI tooling repository (pwiz-ai)
└── pwiz/                   <- Skyline source code
```

**Benefits of sibling mode:**
- Claude Code stays in your project root throughout - no context loss from directory changes
- Can assist across multiple project checkouts (e.g., `pwiz/`, `skyline_26_1/`, `scratch/`)
- Simple setup - just clone, no nested repos

> **Note:** An alternative "child mode" embeds `ai/` inside a pwiz checkout (the pwiz `.gitignore` ignores the `ai/` folder). See `ai/docs/ai-repository-strategy.md` for details. Sibling mode is recommended for most developers.

---

## Phase 2: Visual Studio Installation

### 2.1 Check for Visual Studio

List installed Visual Studio versions:
```powershell
Get-ChildItem "C:\Program Files\Microsoft Visual Studio" -Directory | Select-Object Name
```

Expected output shows a version folder:
- **VS 2022**: Folder named `2022`
- **VS 2026**: Folder named `18`

If no Visual Studio folder exists, install **Visual Studio 2022 Community** (required for nightly testing).

> **A machine that will only build master can install VS 2026 alone.** Master has been .NET 10
> since 2026-10-08 (see the VS 2026 note below and Phase 4), so VS 2022 is needed only for the
> older Boost.Build release branches. Same command with the VS 2026 package id:
>
> ```powershell
> winget install Microsoft.VisualStudio.Community --source winget --override "--add Microsoft.VisualStudio.Workload.ManagedDesktop --add Microsoft.VisualStudio.Workload.NativeDesktop --add Microsoft.Net.Component.4.7.2.TargetingPack --includeRecommended --passive --norestart"
> ```
>
> **Then install the .NET 10 SDK separately - VS 2026 no longer brings it.** VS 18.12 ships the
> .NET 11 SDK only, and `pwiz\global.json` pins `10.0.100` with `rollForward: latestFeature`,
> which accepts 10.0.x and nothing else. Without a 10.0.x SDK the verifier reports `.NET 10 SDK
> [MISSING]` and no build can start.
>
> ```powershell
> winget install Microsoft.DotNet.SDK.10 --source winget
> ```
>
> Verified 2026-11-20 on a new laptop with VS 2026 18.12.1 (MSVC 14.52) and SDK 10.0.404 beside
> 11.0.100: `.\bs.bat`, `Build-Skyline.ps1`, `CodeInspection` and `TestAuditLogSerialization`
> all passed with no VS 2022 installed.
>
> **A VS 2026 update can also REMOVE a .NET 10 SDK that is already installed.** Observed
> 2026-12-10 on an existing machine: `dotnet --list-sdks` showed 10.0.401 at the start of a
> session and, about 25 minutes later, only 9.0.318 and 11.0.101. Nothing in the session had
> touched .NET, so the likely cause is an update in the background that swapped the bundled SDK
> for .NET 11. Because `global.json` accepts only 10.0.x, every build then fails. The verifier
> reports it as `.NET 10 SDK [MISSING]`. Reinstall with the `winget install` line above (it gave
> 10.0.405), and re-check `dotnet --list-sdks` after any Visual Studio update.
>
> **Stay on .NET 10. Do not answer this by moving to .NET 11.** .NET 10 is the current LTS
> release and the team's chosen target. .NET 11 is a standard-term (STS) release, so having its
> SDK on the machine is not a reason to retarget `global.json` or the projects. The .NET 11 SDK
> can stay installed beside 10.0.x, where `global.json` keeps it from being used.

**Option A - Winget (recommended):**

Install VS 2022 with required workloads in one command:
```powershell
winget install Microsoft.VisualStudio.2022.Community --source winget --override "--add Microsoft.VisualStudio.Workload.ManagedDesktop --add Microsoft.VisualStudio.Workload.NativeDesktop --add Microsoft.Net.Component.4.7.2.TargetingPack --passive"
```

This installs with:
- .NET desktop development (`ManagedDesktop`)
- Desktop development with C++ (`NativeDesktop`)
- .NET Framework 4.7.2 targeting pack

The `--passive` flag shows progress without requiring interaction.

> **For LLM assistants — winget can report success while the C++ workload is absent.**
> On at least one Windows 11 (26200) / VS 17.14 machine, the winget one-liner above
> printed *"Successfully installed"* but left the install **incomplete**
> (`vswhere -all -property isComplete` = 0) with `VC\Tools\MSVC` **empty** — i.e. no
> `cl.exe`. Always verify against the filesystem after install, and repair with an
> explicit component add if needed:
>
> **FIRST, though — check whether the installer is still running.** winget frequently returns
> *"Successfully installed"* while `setup.exe` continues in the background, so an immediate check
> shows exactly the same symptoms as a genuinely failed install: `isComplete=0`, empty
> `VC\Tools\MSVC`, no `cl.exe`. Firing the repair recipe below at that moment launches a **second,
> conflicting installer**. Verified 2026-07-30 (Win 11 26200 / VS 17.14.37): two `setup` processes
> were still active with 45s of CPU; ~5 minutes later `cl.exe` appeared and `isComplete` flipped
> to 1 with no intervention at all.
>
> ```powershell
> # If this returns anything, the install is still in progress - poll, do not repair.
> Get-Process setup, vs_installer -ErrorAction SilentlyContinue |
>     Select-Object Name, Id, @{L='CPU';E={[math]::Round($_.CPU,1)}}
> ```
>
> Poll until `cl.exe` exists **and** no installer processes remain. Only then treat a missing
> compiler as a real failure.
>
> ```powershell
> # Verify cl.exe actually exists (checkboxes/"installed" status can lie):
> Get-ChildItem "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC\*\bin\Hostx64\x64\cl.exe"
>
> # If missing, add the workload AND the explicit toolset component, ELEVATED:
> $setup = "C:\Program Files (x86)\Microsoft Visual Studio\Installer\setup.exe"
> $args = 'modify --installPath "C:\Program Files\Microsoft Visual Studio\2022\Community"' +
>         ' --add Microsoft.VisualStudio.Workload.NativeDesktop' +
>         ' --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64' +
>         ' --add Microsoft.VisualStudio.Workload.ManagedDesktop' +
>         ' --add Microsoft.Net.Component.4.7.2.TargetingPack' +
>         ' --includeRecommended --passive --norestart'
> Start-Process -FilePath $setup -ArgumentList $args -Verb RunAs   # then poll for cl.exe
> ```
>
> Three gotchas learned the hard way:
> - **Do NOT pass `--wait`** — the installed `setup.exe` (v4.7.25) rejects it with
>   **exit code 87** (`Option 'wait' is unknown`). Launch without it and poll for
>   `cl.exe` / `isComplete=1` instead.
> - **Must be elevated.** A silent `setup.exe modify --quiet/--passive` from an
>   admin-but-not-elevated shell **silently no-ops** (no log, nothing installed). Use
>   `Start-Process -Verb RunAs` so it actually elevates via UAC.
> - **`-Verb RunAs -ArgumentList` array quoting** mangles `--installPath "...spaces..."`.
>   Pass the whole argument line as a single string (as above), or drive the GUI.

**Option B - Manual download:**

1. Open browser to: https://visualstudio.microsoft.com/downloads/
2. Download and run **Visual Studio 2022 Community** installer
3. Select these workloads:
   - **.NET desktop development** (required)
   - **Desktop development with C++** (required)
4. Verify in "Individual components": **.NET Framework 4.7.2 targeting pack**
5. Click Install and wait for completion

If the targeting pack is not available in the VS installer, download the Developer Pack directly:
- https://dotnet.microsoft.com/download/dotnet-framework/net472

> **Note on VS 2026 (updated 2026-09-17):** The team is moving to VS 2026 with the .NET 10 port
> (PR #4619). **On that branch VS 2026 alone is sufficient** - verified on a machine with VS 2022
> uninstalled: `build.bat` compiles Hardklor.exe and MobilionShim.dll with the `v145` toolset
> (both `.vcxproj` files fall back from `v143` to `v145` when VS 2022 is absent), and a Release
> IDE build plus a test run succeeded. What VS 2026 needs for that branch: the **Desktop
> development with C++** workload (MSVC 14.5x), **.NET desktop development**, and the **.NET 10
> SDK** (`dotnet --list-sdks` shows `10.0.x`; the VS .NET workload installs it).
>
> **On master (Boost.Build) VS 2022 is still required**: the nightly and `b.bat` use
> `toolset=msvc-14.3`, and earlier VS 2026 builds of the C++ tree showed vendor-DLL access
> violations. `SKYLINE_BUILD_TOOLSET=msvc-14.5` selects VS 2026 there for experiments only.
> A developer who works on both branches needs both VS versions installed side by side.

### 2.2 Verify Installation

After VS installation, verify the edition is installed:
```powershell
# For VS 2026:
Get-ChildItem "C:\Program Files\Microsoft Visual Studio\18" -Directory -ErrorAction SilentlyContinue | Select-Object Name

# For VS 2022:
Get-ChildItem "C:\Program Files\Microsoft Visual Studio\2022" -Directory -ErrorAction SilentlyContinue | Select-Object Name
```

Expected output shows one of: `Community`, `Professional`, or `Enterprise`.

> **Note:** The C++ compiler (`cl.exe`) is NOT in the system PATH. This is expected. It's only available from the Developer Command Prompt or when invoked through MSBuild. The real verification is whether the build succeeds in Phase 4.

If the Visual Studio folder is empty or missing the edition subfolder, the user needs to:
1. Open Visual Studio Installer
2. Click "Modify" on their VS installation
3. Ensure both workloads are checked:
   - ".NET desktop development"
   - "Desktop development with C++"
4. Click "Modify" to install

---

## Phase 3: Developer Tools

These tools are essential for productive Skyline development.

### 3.1 Essential Tools

Install these core tools (all available via winget except ReSharper).

> **Existing mode**: Check each tool before installing. Winget will skip already-installed packages, but checking first provides clearer feedback.

**TortoiseGit** - Windows Explorer integration for Git:
```powershell
# Existing mode check:
Test-Path "C:\Program Files\TortoiseGit\bin\TortoiseGitProc.exe"

# Install if missing:
winget install TortoiseGit.TortoiseGit --accept-source-agreements --accept-package-agreements
```
After installation, restart Windows Explorer to enable TortoiseGit status icons:
1. Open **Task Manager** (Ctrl+Shift+Esc)
2. Find **Windows Explorer** in the list
3. Right-click it → **Restart**
4. Open File Explorer and navigate to your pwiz checkout - you should see green checkmarks on files indicating Git status

**IMPORTANT - Configure TortoiseGit SSH client:**

This step is critical. Without it, TortoiseGit will fail to authenticate with GitHub when pushing or pulling.

1. Right-click on your pwiz checkout folder → **Show more options** → **TortoiseGit** → **Settings**
2. Select **Network** in the left panel
3. Set **SSH client** to: `C:\Program Files\Git\usr\bin\ssh.exe`
4. Click **OK**

> **For LLM assistants:** Do not skip this verification. Ask the user to confirm they have set the SSH client path. A missing or incorrect setting will cause confusing authentication failures later.

**Notepad++** - Lightweight text editor with syntax highlighting:
```powershell
# Existing mode check:
Test-Path "C:\Program Files\Notepad++\notepad++.exe"

# Install if missing:
winget install Notepad++.Notepad++ --accept-source-agreements --accept-package-agreements
```

**ReSharper** - JetBrains code analysis extension for Visual Studio (check in VS Extensions menu):
1. Go to: https://www.jetbrains.com/resharper/download/
2. Download and run the installer
3. A JetBrains license is required (30-day trial available)
4. Restart Visual Studio after installation

> **Do not use `winget install JetBrains.ReSharper`.** On a VS 2026 machine it printed
> *"Successfully installed"* and installed nothing: no entry under
> `%LOCALAPPDATA%\JetBrains\Installations`, no Visual Studio extension, and `winget list` no
> longer showed the package. Use the JetBrains installer (or the install offer Visual Studio
> itself makes), with Visual Studio closed - a running instance shows as *"In use"* and blocks
> the integration. Verify on disk, not from the installer's exit message:
>
> ```powershell
> Get-ChildItem "$env:LOCALAPPDATA\JetBrains\Installations" | Select-Object Name
> # expect ReSharperPlatformVs18_<id> (VS 2026) or ReSharperPlatformVs17_<id> (VS 2022)
> ```
>
> Selecting standalone **dotTrace** in the same installer also provides the `Reporter.exe` that
> `Run-Tests.ps1 -PerformanceProfile` needs. Observed 2026-11-20.

> **Note:** ReSharper requires a paid license but is highly recommended. The Skyline team uses it extensively.

### 3.2 Optional Utilities

These are useful but not required.

> **For LLM assistants:** You MUST explicitly offer these to the user. Do not skip this section. Ask: "Would you like me to install the optional utilities (WinMerge, EmEditor, WinSCP, PuTTY)? They're quick winget installs and useful for development."

> **Do NOT probe for these with `Test-Path "C:\Program Files\<tool>\<tool>.exe"`.** All three
> commonly install somewhere else — WinMerge in particular registers as
> *"WinMerge x64 (Current user, 64-bit)"* under `%LOCALAPPDATA%`, and EmEditor ships as an MSI.
> Verified 2026-07-29: all three `Test-Path` probes returned False on a machine where all three
> were **already installed**, so an assistant following them will re-offer tools the developer
> already has. Check the package database instead, which is where winget itself looks:
>
> ```powershell
> winget list --id WinMerge.WinMerge
> winget list --id Emurasoft.EmEditor
> winget list --id WinSCP.WinSCP
> ```
>
> Re-running `winget install` on an installed package is harmless — it upgrades in place and
> reports *"Found an existing package already installed. Trying to upgrade..."* — so a wrong
> probe wastes time rather than breaking anything.

**WinMerge** - File and folder comparison tool:
```powershell
winget install WinMerge.WinMerge --accept-source-agreements --accept-package-agreements
```

**EmEditor** - Text editor optimized for very large files (useful for large .sky XML and .mzML files):
```powershell
winget install Emurasoft.EmEditor --accept-source-agreements --accept-package-agreements
```

**WinSCP** - SFTP/SCP client for file transfers and WebDAV access to LabKey servers:
```powershell
winget install WinSCP.WinSCP --accept-source-agreements --accept-package-agreements
```

**PuTTY** - SSH/telnet/serial terminal client:
```powershell
winget install PuTTY.PuTTY --accept-source-agreements --accept-package-agreements
```

> PuTTY is for terminal sessions only. Git and TortoiseGit stay on OpenSSH and the `id_ed25519`
> key from Phase 1.6 - do not switch TortoiseGit's SSH client to PuTTY's `plink` (see 3.1).

### 3.3 AI Development Tools

These CLI tools support AI-assisted development workflows.

> **Existing mode**: Check each tool with the verification command before installing.

**GitHub CLI** - For PR creation, issue management:
```powershell
# Existing mode check:
gh --version

# Install if missing:
winget install GitHub.cli --accept-source-agreements --accept-package-agreements
```

After installation (or if already installed but not authenticated), authenticate:
```powershell
gh auth status    # Check if already authenticated
gh auth login     # If not authenticated
```
(Choose GitHub.com, HTTPS, authenticate with browser)

> **Note:** When the browser asks for an 8-digit code, look in the terminal window you started from - the code is displayed there, not in an authenticator app.

**ReSharper CLI** - Code inspection from command line:
```powershell
# Existing mode check:
Get-Command jb -ErrorAction SilentlyContinue

# Install if missing:
dotnet tool install -g JetBrains.ReSharper.GlobalTools

# Update an existing install (install does NOT update a frozen version):
dotnet tool update -g JetBrains.ReSharper.GlobalTools
```

> **Note:** The `jb` command doesn't support `--version`. Use `dotnet tool list -g | Select-String jetbrains` to see installed versions.
>
> **Require 2026.1.x or newer.** Older CLIs (e.g. 2025.3.x) ignored inline
> `// ReSharper disable` suppressions in `jb inspectcode`, reddening the local
> `-RunInspection` gate nondeterministically on annotated code (issue #4379).
> `dotnet tool install` freezes at whatever version was current when first
> installed and never auto-updates, so existing machines must run
> `dotnet tool update` to pick up the fix.

**dotCover CLI** - Code coverage analysis:
```powershell
# Existing mode check:
dotCover --version

# Install if missing (pin the version - see note):
dotnet tool install --global JetBrains.dotCover.CommandLineTools --version 2025.1.7
```

> **Pin 2025.1.7.** An unversioned install takes the latest (2026.2.0.1 as of 2026-07-30), and
> `Verify-Environment.ps1` then WARNs that 2025.3.0+ carries a JSON export bug and asks for
> 2025.1.7 — so the unpinned command in this guide produces an install its own verifier rejects.
> To correct an existing machine:
> ```powershell
> dotnet tool uninstall --global JetBrains.dotCover.CommandLineTools
> dotnet tool install --global JetBrains.dotCover.CommandLineTools --version 2025.1.7
> ```

**dotMemory CLI** - Memory profiling (optional, for leak investigation):
```powershell
# Existing mode check:
Test-Path "$env:USERPROFILE\.claude-tools\dotMemory"

# Install if missing:
pwsh -File ai\scripts\Install-DotMemory.ps1
```

> **Note:** Unlike dotCover, dotMemory is NOT a .NET global tool. The install script downloads and extracts the NuGet package to `~/.claude-tools/dotMemory/`. Use with `Run-Tests.ps1 -MemoryProfile`.

**dotTrace CLI** - Performance profiling (optional, for performance investigation):
```powershell
# Existing mode check:
dottrace --version

# Install if missing:
dotnet tool install --global JetBrains.dotTrace.GlobalTools
```

> **Note:** The dotTrace CLI is a .NET global tool for capturing performance snapshots. For XML report export (automated analysis), `Reporter.exe` from the dotTrace GUI installation is also required. Developers with the JetBrains All Products Pack already have this at `%LOCALAPPDATA%\JetBrains\Installations\dotTrace*\Reporter.exe`. Use with `Run-Tests.ps1 -PerformanceProfile`.
>
> **Known issue (.NET 9):** dotTrace CLI 2025.3.x ships with a broken `runtimeconfig.json` that targets `net6.0` with `rollForward: Major`, but its assemblies require .NET 8. On machines with .NET 9 SDK, the tool rolls forward to .NET 9 and crashes with `FileLoadException: System.Runtime, Version=8.0.0.0`. Fix by editing both runtimeconfig files in `~/.dotnet/tools/.store/jetbrains.dottrace.globaltools/<version>/.../tools/net8.0/any/`: change `tfm` to `"net8.0"`, `rollForward` to `"LatestMinor"`, and framework version to `"8.0.0"` in both `dottrace.runtimeconfig.json` and `dottrace.runtimeconfig.win.json`.

**Python packages** - For MCP servers and LabKey integration:
```powershell
# Existing mode check:
python -c "from mcp.server.fastmcp import FastMCP; import labkey; print('OK')"

# Install if missing:
pip install "mcp<2" labkey Pillow
```

> **CRITICAL — pin `mcp` below 2.0.** An unpinned `pip install mcp` now resolves to **mcp 2.0.0**,
> which **removed the `mcp.server.fastmcp` module** that both StatusMcp and LabKeyMcp import. The
> servers then crash on startup and `claude mcp list` reports the unhelpful
> `✘ Failed to connect — -32000: MCP error -32000: Connection closed`, which names neither the
> module nor the version. Run the server by hand to see the real cause:
>
> ```powershell
> python ./ai/mcp/StatusMcp/server.py     # ModuleNotFoundError: No module named 'mcp.server.fastmcp'
> ```
>
> Fix with `pip install "mcp<2"`. Verified 2026-07-30: mcp 1.29.0 works, 2.0.0 does not.
> Note the "existing mode check" above deliberately imports `mcp.server.fastmcp` rather than bare
> `mcp` — a bare `import mcp` succeeds on 2.0.0 and hides the breakage.

---

## Phase 4: Initial Build

> **Master is .NET 10 since 2026-10-08 (PR #4619 merged).** On current master
> `pwiz_tools\build-apps.bat` no longer exists, so the Boost.Build `b.bat` in 4.2 fails. Build
> master with the `build.bat` scripts in **4.5**; 4.2-4.4 now apply only to older release
> branches (e.g. `Skyline/skyline_26_1`). An existing machine's `b.bat`/`bs.bat` are gitignored
> and nothing replaces them - check for `build-apps.bat` in them and swap in the 4.5 versions.
> Observed 2026-10-11 on SKYLINE-DEV6.

> **Existing mode**: Check if build artifacts already exist (from your pwiz checkout):
> ```powershell
> # master (.NET 10) - the artifact is Skyline-daily.exe, not Skyline.exe
> Test-Path "pwiz\pwiz_tools\Skyline\bin\x64\Release\net10.0-windows\Skyline-daily.exe"
>
> # Older Boost.Build release branches
> Test-Path "pwiz\pwiz_tools\Skyline\bin\x64\Release\Skyline-daily.exe"
> ```
> On .NET 10 `TestRunner.exe` is not beside Skyline-daily.exe; tests run from the staging
> directory (`bin\staging\<Config>`) that `Run-Tests.ps1` sets up.
> If they exist and the user confirms the build is recent, skip to Phase 5.
>
> **Check the path, not just the folder.** A .NET 10 checkout builds to
> `bin\x64\Release\net10.0-windows\` (verified 2026-10-11 on master; a 2026-09-20 note here gave
> `bin\Release\net10.0-windows\`), so a `Skyline-daily.exe` directly in `bin\x64\Release\` is
> stale pre-port Boost output rather than a current build. Observed 2026-09-20: a port-branch checkout
> held `pwiz\pwiz_tools\Skyline\bin\x64\Release\Skyline-daily.exe` dated five months before its
> actual port-branch binaries, with 888 MB of Boost output behind it.

### 4.1 Vendor License Agreement

Before creating the build scripts, **ask the user to review the vendor licenses**:

> "Building Skyline requires accepting vendor SDK licenses. Please review the licenses at:
> http://proteowizard.org/licenses.html
>
> Do you agree to these license terms?"

**Wait for explicit confirmation before proceeding.** The build scripts include `--i-agree-to-the-vendor-licenses` which indicates acceptance.

### 4.2 Create Build Scripts

Once the user agrees to the licenses, create two batch files in the pwiz checkout root:

**b.bat** - General build script (single line):
```batch
@call "%~dp0pwiz_tools\build-apps.bat" 64 --i-agree-to-the-vendor-licenses toolset=msvc-14.3 %*
```

**bs.bat** - Skyline-specific build:
```batch
call "%~dp0b.bat" pwiz_tools\Skyline//Skyline.exe
```

> **Note on toolset**: Use `toolset=msvc-14.3` for VS 2022 (recommended for nightly testing). Use `toolset=msvc-14.5` for VS 2026 (experimental).

> **On ARM64 hosts, `b.bat` MUST also pass `architecture=x86`**, or boost.build inherits
> `architecture=arm` from the host CPU and silently produces ARM64 binaries that cannot load the
> x64 vendor SDKs:
>
> ```batch
> @call "%~dp0pwiz_tools\build-apps.bat" 64 --i-agree-to-the-vendor-licenses toolset=msvc-14.3 architecture=x86 %*
> ```
>
> `architecture=x86` + `address-model 64` is boost.build's spelling for "the x86 family, 64-bit"
> — i.e. x64. It is harmless on x64 hosts (where it is already the default), so it can be added
> unconditionally. See the ARM64 note under "Check CPU Architecture".

### 4.3 Run the Build

**Important:** The build must run in a native Windows environment, not through Claude Code's bash shell.

Tell the user:
1. Open a **new Command Prompt or PowerShell window**
2. Run (from the pwiz checkout):
   ```cmd
   cd <your pwiz checkout>
   bs.bat
   ```
   > **PowerShell:** run `.\bs.bat` (with the leading `.\`). PowerShell does not run
   > scripts from the current directory without it, and errors with
   > *"bs.bat is not recognized"*.
   >
   > **Command Prompt usually accepts plain `bs.bat` — but not always.** If the machine has
   > `NoDefaultCurrentDirectoryInExePath=1` set (checked with `echo %NoDefaultCurrentDirectoryInExePath%`,
   > or `$env:NoDefaultCurrentDirectoryInExePath` in PowerShell), cmd drops the current directory
   > from its search path and fails with the **identical** message:
   > *'bs.bat' is not recognized as an internal or external command*. Observed 2026-07-30 on a
   > fresh Windows 11 install. **Use `.\bs.bat` in both shells** — it is always correct and costs
   > nothing. Do not read this error as a missing or misnamed batch file; confirm with
   > `dir bs.bat` before investigating further.
3. Wait for the build to complete (10-20 minutes on first run)
4. The build downloads vendor SDKs on first run

> **Note on the artifact name:** the standard build brands the output as
> `Skyline-daily.exe` (not `Skyline.exe`). `Skyline-daily.exe` + `TestRunner.exe` in
> `bin\x64\Release` is the expected successful result. The 4.4 check for `Skyline.exe`
> may read as missing even on a good build — check for `Skyline-daily.exe` too.

### 4.4 Verify Build Artifacts

After the user reports the build completed, verify:
```powershell
Test-Path "pwiz\pwiz_tools\Skyline\bin\x64\Release\Skyline.exe"
```

If the build failed, check `pwiz\build64.log` for errors. Common issues:
- Missing C++ tools: See Phase 2.3
- NuGet errors: See Troubleshooting section

### 4.5 Building the .NET 10 Port Branch

**Everything above describes the master build, which is Boost.Build.** The .NET 10 port
branch (`Skyline/work/20260612_net8_port`, and work branches taken from it) builds a
completely different way, through the .NET SDK. The two share the `b.bat` / `bs.bat`
*names* and nothing else, so do not carry instructions across.

**Prerequisite:** the .NET 10 SDK. Check with `dotnet --list-sdks` and look for a `10.0.x`
entry. **Visual Studio with the Desktop C++ workload is still required**, even though the managed
projects build through the .NET SDK: `build.bat` uses VS MSBuild (found via `vswhere`) for the
native `Hardklor.exe`, and `Mobilion.csproj` does the same for `MobilionShim.dll`. Either VS 2022
(`v143`) or VS 2026 (`v145`) works - both `.vcxproj` files fall back to `v145` when `v143` is not
installed. The Boost.Build toolchain from Phase 2 is not used.

`pwiz-sharp/` is **tracked on this branch** and arrives with the checkout - there is no
second repository to clone. (On master the same directory is untracked, so a checkout
switched from this branch back to master leaves it behind as an untracked leftover. That
is cruft, not a missing dependency.)

#### Agreeing to the vendor licenses once, per checkout

This branch adds something master has no equivalent for, and it is worth doing first:

```cmd
cd <checkout>\pwiz-sharp
.\i-agree-to-the-vendor-licenses.bat
```

It writes `pwiz-sharp\Directory.Build.user.props` containing
`<IAgreeToVendorLicenses>true</IAgreeToVendorLicenses>`, which
`pwiz-sharp\Directory.Build.props` imports when present. That is equivalent to passing
`-p:IAgreeToVendorLicenses=true` on every build, for this checkout, permanently. The
generated file is gitignored; the script is in the repository. Re-running it is a no-op,
and deleting the file opts back out.

**The reason to bother: it is the only way to get the real vendor readers in an IDE
build.** Visual Studio and Rider have nowhere to put a command-line `-p:` flag, so without
this file they build the vendor projects in no-vendor-support mode - which fails at
runtime when opening Thermo, Bruker, Waters, Agilent or Sciex data, rather than at build
time. `build.bat --i-agree-to-the-vendor-licenses` covers command-line builds only.

Run it once per checkout, and note it lives in `pwiz-sharp\`, not the checkout root.

> **On current master the script is in the checkout ROOT and there is no `pwiz-sharp\` folder.**
> Observed 2026-11-20 on a fresh clone of master: `i-agree-to-the-vendor-licenses.bat`,
> `build.bat` and `Directory.Build.props` sit at `<checkout>\`, and the script writes
> `<checkout>\Directory.Build.user.props`. Look before you `cd`:
>
> ```powershell
> Get-ChildItem <checkout> -Filter i-agree-to-the-vendor-licenses.bat -Recurse -Depth 1
> ```
>
> Run it as `.\i-agree-to-the-vendor-licenses.bat`, with the leading `.\`, for the reasons
> given under 4.3. The `pwiz-sharp\` paths elsewhere in this section predate that move.
There is no Linux equivalent; on Linux pass the property or set it in your own props file.

**The real entry point is in the repository:** `pwiz_tools\Skyline\build.bat`. It is
thoroughly self-documenting - open it and read the header comment for the full flag list,
the distro-zip targets, and the `SKYLINE_TEST_*` environment variables. It is the same
script TeamCity runs through `tcbuild.bat`, so a local build is the CI build.

```cmd
cd <checkout>\pwiz_tools\Skyline
build.bat Release --i-agree-to-the-vendor-licenses --build-only
```

`--build-only` compiles and stops. Its sibling `--no-tests` goes further - it stages the test
binaries and produces any requested distro zips, and skips only the test *run*. That is the one
SkylineTester's build step passes, because it runs the staged tests itself afterwards under its
own duration budget.

**The root `b.bat` / `bo.bat` / `bs.bat` are per-developer files.** They are gitignored, so
each developer creates their own - a fresh checkout has none, and nothing in the repository
will create them. On master they only save typing. On this branch they are also **the
bootstrap that makes an IDE build work at all** (see "Iterating in Visual Studio" below), so
create them before opening the solution. Three short files in the checkout root:

**b.bat**
```batch
@if not exist "%~dp0Directory.Build.user.props" call "%~dp0i-agree-to-the-vendor-licenses.bat"
@findstr /c:"<IAgreeToVendorLicenses>true<" "%~dp0Directory.Build.user.props" >nul 2>&1 || echo WARNING: Directory.Build.user.props does not turn on IAgreeToVendorLicenses. Visual Studio builds will have no vendor support.
@call "%~dp0pwiz_tools\%~1\build.bat" --build-only --i-agree-to-the-vendor-licenses %2 %3 %4 %5 %6 %7 %8 %9
```

The first two lines write `Directory.Build.user.props` when the checkout has none (a new worktree
never does: the file is gitignored). Without it, `bs.bat` still builds with vendor readers, but the
next Ctrl+Shift+B in Visual Studio that has to recompile `ProteowizardWrapper.dll` or a vendor
project does so in no-vendor mode, and the first sign is a Waters lockmass test failing minutes
into a run (seen 2026-12-17 on a worktree whose `b.bat` was the old single line).

**bs.bat** - Skyline
```batch
@call "%~dp0b.bat" Skyline %*
```

**bo.bat** - Osprey
```batch
@call "%~dp0b.bat" Osprey %*
```

Note what `b.bat` bakes in: `--build-only` and `--i-agree-to-the-vendor-licenses`. So
`.\bs.bat` compiles Release - no staging, no distro zips, and none of the hour of tests that
`build.bat` otherwise runs after a build - and it accepts the vendor SDK EULAs on your behalf,
the same agreement Phase 4.1 asks for. Pass a configuration through as an argument:

```cmd
.\bs.bat            REM Release, build only
.\bs.bat Debug      REM Debug, build only
.\bo.bat            REM Osprey instead of Skyline
```

> Use `.\bs.bat` with the leading `.\` in both PowerShell and Command Prompt, for the
> reasons given under 4.3.

> **If your `b.bat` predates 2026-09-10, it passes `--no-tests`, which now means something
> different.** `--no-tests` had been added twice within three days with two meanings - "compile
> only" and "build, stage and zip but do not run tests" - and the compile-only reading won,
> which is why a `--no-tests` build silently produced neither a staged directory nor a
> requested zip. The two are now separate flags. An old `b.bat` still works, but `.\bs.bat`
> will start staging on every build; change it to `--build-only` for the previous behaviour.
> These files are gitignored, so nothing updates them for you.

#### Iterating in Visual Studio

**Build once from the command line, then iterate in the IDE.** This is the same rhythm master
has always had, and the reason is the same: ProteoWizard is built by a separate build system,
and Skyline consumes its output.

```cmd
.\bs.bat            REM or .\bs.bat Debug - do this FIRST, once
```

Then open `pwiz_tools\Skyline\Skyline.sln` and build normally. Incremental IDE builds of
Skyline and its own projects work exactly as they do on master.

> **Bootstrap the configuration you intend to build in the IDE.** Bare `.\bs.bat` builds
> **Release**; `.\bs.bat Debug` builds Debug. They are separate output trees, so having run
> one does nothing for the other - build Debug in the IDE with only a Release bootstrap
> behind it and the pwiz-sharp Debug assemblies simply are not there. Run whichever you
> iterate in, or both.

Verified end to end on 2026-09-02: `clean.bat`, then `.\bs.bat` (succeeded in 10.8s), then a
Release x64 build in Visual Studio 2026 - succeeded in 25 seconds, from clean, with no
pwiz-sharp projects in `Skyline.sln`.

**Visual Studio does not rebuild pwiz-sharp, and is not supposed to.** On master, ProteoWizard
is C++ built by Boost.Build and Skyline links the results; the IDE never rebuilds it. On this
branch ProteoWizard is `pwiz-sharp`, C# built through the .NET SDK by `build.bat` - but the
relationship is deliberately the same one. **Updating ProteoWizard for Skyline still requires
an external build.** If you change anything under `pwiz-sharp\`, re-run `.\bs.bat`; an IDE
build will not pick it up.

So on a working machine you will find `pwiz-sharp\**\bin\<config>\net10.0\*.dll` sitting at
whatever date `bs.bat` last ran, while Skyline's own output is current. That is the design
working, not stale binaries. It is also why `Skyline.sln` contains no pwiz-sharp projects:
adding them would connect the two builds, which is a change in the model rather than a fix.

**What the first command-line build does that the IDE cannot.** `build.bat` is not just a
convenience wrapper:

* it builds **native `Hardklor.exe`** from a C++ `vcxproj` using VS MSBuild located via
  `vswhere`, because - in its own words - *"`dotnet build` (the .NET SDK MSBuild) cannot build
  a C++ vcxproj"*. `Skyline.csproj` then deploys that exe beside Skyline through a `Content`
  include, so the Hardklor/Bullseye pipeline can shell out to it
* it runs `dotnet restore` across the whole target set (the IDE does this too, so on its own
  this is not a reason)
* it passes `--i-agree-to-the-vendor-licenses` - redundant once `i-agree-to-the-vendor-licenses.bat`
  has written `Directory.Build.user.props`, which covers IDE and command-line builds alike

So the two things that genuinely require a command-line build before the IDE can build are the
pwiz-sharp binaries (Visual Studio only calls `GetTargetPath` on project references outside the
solution; PR #4634 fixed which configuration it looks in, not whether the binaries exist) and
`Hardklor.exe`. Whether to fold both into `Skyline.sln` instead, as Nick prototyped on 2026-09-01,
is an open design question for Matt and Nick - not something to work around per machine.

> **The top-level `b.bat`/`bs.bat`/`bo.bat` are optional.** They are gitignored per-developer
> state that has to be hand-swapped whenever you move between master and the port branch, and a
> stale master-style one (hard-coded `toolset=msvc-14.3`) fails outright on a VS 2026-only
> machine. `pwiz_tools\Skyline\build.bat Release --build-only` is the same build with no file
> to maintain.

Skip it and the IDE has no restored packages, no Hardklor, and - unless you ran
`i-agree-to-the-vendor-licenses.bat` - stub vendor readers.

> **If an IDE build fails on a fresh checkout, the first question is whether `.\bs.bat` has
> ever been run in it** - not whether project references or solution membership are wrong.
> `ProteowizardWrapper.csproj` and `Skyline.csproj` reference the pwiz-sharp projects by
> `<ProjectReference>` to their `.csproj` files, so the references resolve by path and do not
> depend on anything being listed in `Skyline.sln`.


To run tests, call `build.bat` directly with neither `--build-only` nor `--no-tests`, or use
the SkylineTester and `ai/scripts/Skyline/Run-Tests.ps1` paths described in
[build-and-test-guide.md](build-and-test-guide.md). `TestPerf` and `TestTutorial` are
deliberately excluded from `build.bat`'s standard scope; run those separately.

---

## Phase 5: Visual Studio Configuration

### 5.1 Open Skyline Solution

Tell the user:
1. Open Visual Studio
2. On first launch, Visual Studio asks about keyboard shortcuts - recommend **IntelliJ** keybindings (the existing team preference)
3. File > Open > Project/Solution
4. Navigate to: `<your pwiz checkout>\pwiz_tools\Skyline\Skyline.sln`

### 5.2 Configure ReSharper Menu

Give ReSharper its own top-level menu (instead of being buried under Extensions):

Tell the user:
1. Extensions menu > **Customize Menu...**
2. In the "Menu items in the Extensions menu" list, **uncheck "ReSharper"**
3. Click OK
4. **Restart Visual Studio** (required for the change to take effect)
5. Reopen the Skyline solution

ReSharper should now appear as a top-level menu item.

### 5.3 Configure Test Settings

Tell the user:
1. Test menu > Configure Run Settings > Select Solution Wide runsettings File
2. Navigate to: `<your pwiz checkout>\pwiz_tools\Skyline\TestSettings_x64.runsettings`

### 5.4 Disable "Just My Code"

Tell the user:
1. Tools > Options > Debugging > General
2. Uncheck "Enable Just My Code"
3. Click OK

### 5.5 Build in Visual Studio

Tell the user:
1. Build menu > Build Solution (or Ctrl+Shift+B)
2. Wait for build to complete
3. Check Output window for "Build succeeded"

---

## Phase 6: Verify Setup

> **For LLM assistants:** Read `ai/docs/build-and-test-guide.md` for detailed information about the AI build and test scripts. Key points: always use `Build-Skyline.ps1` and `Run-Tests.ps1` (never call MSBuild or TestRunner directly).

### 6.1 Build with AI Scripts

Verify the AI build scripts work correctly (from your project root):
```powershell
pwsh -File './ai/scripts/Skyline/Build-Skyline.ps1'
```

This builds the entire Skyline solution using MSBuild (matching Visual Studio's Ctrl+Shift+B). The script auto-detects the `pwiz/` folder as a sibling to `ai/`.

### 6.2 Run CodeInspection Test

Run the CodeInspection test to verify test execution works:
```powershell
pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -TestName CodeInspection
```

This validates that ReSharper code inspection passes. Success means the environment is fully working.

### 6.3 Summary Checklist

Run these verification commands:
```powershell
# Git configured
git config --global core.autocrlf  # Should be: true
git config --global merge.renormalize  # Should be: true

# Repository cloned (run from your project root)
Test-Path pwiz\pwiz_tools\Skyline\Skyline.sln  # Should be: True

# Build artifacts exist (from bs.bat in Phase 4) - master (.NET 10, since 2026-10-08)
Test-Path pwiz\pwiz_tools\Skyline\bin\x64\Release\net10.0-windows\Skyline-daily.exe  # Should be: True

# On an older Boost.Build release branch check these instead
Test-Path pwiz\pwiz_tools\Skyline\bin\x64\Release\Skyline-daily.exe  # Should be: True
Test-Path pwiz\pwiz_tools\Skyline\bin\x64\Release\TestRunner.exe  # Should be: True
```

---

## Phase 7: AI Tooling Configuration

The AI tooling is already set up from Phase 1.9 (sibling mode). This phase configures optional integrations.

### 7.1 Verify Environment

Run the verification script to check all AI tooling components (from your project root):
```powershell
pwsh -File './ai/scripts/Verify-Environment.ps1'
```

This checks for all required tools and reports any missing components.

> **A stale PATH produces false MISSINGs.** The verifier resolves tools through the calling
> shell's PATH, and a shell started before an install never sees it. Observed 2026-07-30: right
> after installing them, Node.js, npm, and GitHub CLI all reported MISSING while being perfectly
> installed. Either open a fresh terminal, or refresh PATH in place before running the script:
>
> ```powershell
> $env:Path = [Environment]::GetEnvironmentVariable("Path","Machine") + ";" +
>             [Environment]::GetEnvironmentVariable("Path","User") + ";$env:USERPROFILE\.dotnet\tools"
> ```
>
> Re-run before chasing any MISSING that you believe you just installed.

**The verification must PASS before proceeding.** If any items are missing:
- Fix the missing items, OR
- Use `-Skip` to explicitly defer optional components (netrc credentials for LabKey access)

```powershell
# Skip netrc if deferring LabKey API setup
pwsh -File './ai/scripts/Verify-Environment.ps1' -Skip netrc
```

> **For LLM assistants:** You MUST achieve a passing verification (exit code 0) before continuing to Phase 8. If the user chooses to skip optional components, use the `-Skip` parameter explicitly. Do not proceed with MISSING or ERROR items.

### 7.2 MCP Server Setup

Follow the detailed instructions in **[ai/docs/mcp/setup.md](mcp/setup.md)** to configure:

- **Core servers** (required): StatusMcp, LabKey MCP
- **Optional servers**: TeamCity MCP (PR build monitoring), Gmail (automated reports), ImageComparer (tutorial screenshots)

> **`claude mcp add` registers PER PROJECT, into the current directory's scope.** Registrations
> live in `~/.claude.json` under `projects.<path>.mcpServers`, keyed by the directory Claude was
> launched from - not globally. Two consequences, both observed on a working machine 2026-07-29:
>
> - **Run `claude mcp add` from the project root** (the same directory the root `CLAUDE.md`
>   requires you to launch from). Running it from a subdirectory such as `<root>\pwiz` silently
>   registers the server into a *different* project scope, where the session will never see it.
> - **`claude mcp list` also resolves by current directory**, so a correctly-registered server
>   can appear absent purely because of your shell's cwd. On the machine above, `status` was
>   registered under `C:/proj` and working, yet `claude mcp list` run from `C:/proj/pwiz` did not
>   list it at all. Verify against the file before concluding anything is missing:
>
>   ```powershell
>   python -c "import json;d=json.load(open(r'$env:USERPROFILE\.claude.json'));[print(k,sorted((v.get('mcpServers') or {}).keys())) for k,v in (d.get('projects') or {}).items() if v.get('mcpServers')]"
>   ```
>
> If a sibling checkout is also registered as its own project, its server list can legitimately
> differ from the root's. That is not drift to "fix" - just confirm the root scope is complete.

The setup guide covers LabKey API keys (`~/.netrc`, with `login apikey` - an API key, not the account password), TeamCity API tokens (`~/.teamcity-mcp/config.json`), server registration commands, and verification steps.

### 7.5 Browser Markdown Viewer (Recommended)

The `ai/` folder contains extensive documentation in Markdown format. Install a browser extension for easy viewing:

**Chrome or Edge:**
1. Install [Markdown Reader](https://chromewebstore.google.com/detail/markdown-reader/medapdbncneneejhbgcjceippjlfkmkg)
2. Click the Extensions icon (puzzle piece) → find Markdown Reader → click "⋮" → "Manage Extension"
3. **Enable "Allow access to file URLs"** (critical - won't render local files without this)

**Verify:** Open `ai\README.md` (in your project root) in Chrome/Edge - it should render with formatted headings, links, and code blocks.

> **Tip:** On Windows 11, you can associate `.md` files with Chrome for one-click viewing. On Windows 10, drag-and-drop `.md` files from File Explorer into Chrome.

For full AI tooling documentation, see: `ai/docs/developer-setup-guide.md`

### 7.6 LSP Code Intelligence (Recommended)

Claude Code can drive a language server for symbol-precise navigation
(go-to-definition, find-references, hover types, call hierarchy) and
automatic post-edit diagnostics. This replaces grep-based search with
semantic queries on the same projects Visual Studio understands.

Anthropic's article ["How Claude Code works in large
codebases"](https://claude.com/blog/how-claude-code-works-in-large-codebases-best-practices-and-where-to-start)
specifically calls out LSP as a high-value investment for large C# and
C++ codebases. Skyline (~900 KLOC of C#) is exactly that.

The primary install for nearly every developer:

- **Microsoft.CodeAnalysis.LanguageServer** (Roslyn LSP) for all C# under
  `pwiz_tools/` (Skyline, Osprey, AutoQC, SkylineBatch, Shared, etc.).
  Handles both .NET Framework 4.7.2 and modern .NET in one workspace.

Optional, only for the small number of developers actively working on the
Rust `maccoss/osprey` implementation:

- **rust-analyzer** for `C:\proj\osprey`. With the team consolidating on
  Osprey (C#), this path is shrinking. Skip the Rust steps unless the
  developer explicitly works on the Rust side.

> **For LLM assistants:** Offer the C# (Roslyn LSP) setup. It is a meaningful
> upgrade to Claude Code's effectiveness on Skyline. Do NOT proactively offer
> the Rust path - ask whether the developer works on `maccoss/osprey` first;
> if not, skip the Rust steps entirely.

> **Existing mode**: Check whether the pwiz-lsp marketplace is already
> registered. Inside Claude Code run `/plugin marketplace list` and look
> for `pwiz-lsp`. If already configured, skip this phase or verify by
> running an LSP query (Step 4).

> **Why not the official `csharp-lsp@claude-plugins-official`?** That plugin
> uses `csharp-ls`, a community Roslyn LSP that only discovers the .NET SDK
> MSBuild and cannot load .NET Framework 4.7.2 projects. Confirmed empirically:
> csharp-ls silently fails on Skyline.sln, AutoQC.sln, and SkylineBatch.sln
> (all .NET Framework). Microsoft.CodeAnalysis.LanguageServer (from VS Code's
> C# extension) bundles both `BuildHost-net472` and `BuildHost-netcore`
> runtimes and handles the full pwiz_tools mix.

**Step 1 - Ensure VS Code with the C# extension is installed:**

The Roslyn LSP server ships inside the VS Code C# extension. You do NOT
need to use VS Code to edit code - this is just where the binary lives.

```powershell
# Check VS Code is on PATH
code --version

# If missing:
winget install Microsoft.VisualStudioCode --accept-source-agreements --accept-package-agreements

# Install the C# extension
code --install-extension ms-dotnettools.csharp

# Confirm the server binary exists (path uses whichever version is installed)
Get-ChildItem "$env:USERPROFILE\.vscode\extensions\ms-dotnettools.csharp-*\.roslyn\Microsoft.CodeAnalysis.LanguageServer.exe"
```

> **For LLM assistants — `code` not on PATH right after a fresh install.** When
> you install VS Code via winget in the same session, `code` will NOT be on PATH
> until the terminal restarts, so `code --install-extension ...` fails with
> "term not recognized". Invoke the CLI by full path instead (user install
> location):
> ```powershell
> $code = Join-Path $env:LOCALAPPDATA "Programs\Microsoft VS Code\bin\code.cmd"
> & $code --install-extension ms-dotnettools.csharp
> ```

> **Verify the runtime the Roslyn host needs.** Read its `runtimeconfig.json`
> (`...\.roslyn\Microsoft.CodeAnalysis.LanguageServer.runtimeconfig.json`) for
> the pinned `tfm` (e.g. `net10.0`), then confirm that runtime is installed with
> `dotnet --list-runtimes | Select-String "Microsoft.NETCore.App 10"`. A missing
> match is the exit-code-150 crash described below. Installing VS 2026 also
> provides .NET 10.

The wrapper script (`ai/scripts/lsp/Invoke-RoslynLsp.ps1`) discovers the
latest installed C# extension dynamically, so subsequent updates do not
break the plugin.

**Step 2 - Install the C# plugin:**

In Claude Code (these are slash commands, not shell commands):

```
/plugin disable csharp-lsp@claude-plugins-official
/plugin marketplace add C:/proj/ai/claude/plugins/pwiz-lsp
/plugin install csharp-lsp@pwiz-lsp
/reload-plugins
```

The same three steps work from a shell, which is the only way to do them from a Claude
Desktop session (verified 2026-11-20, plugin v0.5.1):

```powershell
claude plugin marketplace add C:/proj/ai/claude/plugins/pwiz-lsp
claude plugin install csharp-lsp@pwiz-lsp
claude plugin list
```

The plugin is picked up by sessions started afterwards.

> **Note on slash paths:** `/plugin marketplace add` requires forward
> slashes - backslashes get interpreted as escape characters and the path
> fails. This is the same gotcha as the statusline path in Phase 1.12.

**Step 3 - Verify:**

In Claude Code, run `/plugin` and tab to the **Errors** tab. It should be
empty. Then trigger an initial query (e.g., ask Claude to read any `.cs`
file under `pwiz_tools/Skyline`). That spawns the LSP server lazily.

While indexing is in progress, monitor the server from a PowerShell window:

```powershell
# Confirm the Roslyn LSP process is running and watching memory climb
Get-Process Microsoft.CodeAnalysis.LanguageServer -ErrorAction SilentlyContinue |
    Select-Object Id, @{L='WS_MB';E={[math]::Round($_.WorkingSet64/1MB,1)}}, CPU
```

Process metrics are **ambiguous on their own** — read them carefully:

- **Still indexing:** WorkingSet climbs slowly toward 1.3-3 GB and CPU ticks
  up. First-load indexing of the full `pwiz_tools` workspace can take **tens of
  minutes**, not the "couple of minutes" you might expect. Low-but-nonzero CPU
  growth over a long stretch is normal.
- **Done indexing (healthy):** a **flat plateau at 1.3-3 GB with CPU no longer
  climbing means the server is idle and ready** — NOT stuck. Do not mistake a
  high, stable memory plateau for a hang.
- **Genuinely stuck:** the process *starts* at ~150-270 MB and **never rises**,
  with no CPU growth from the outset (the failure mode csharp-ls exhibits on
  .NET Framework projects). If you see that on the Roslyn LSP, check the VS Code
  C# extension is installed and the binary exists at the path from Step 2, and
  that a compatible .NET runtime is installed (see the runtime note below).

**The definitive readiness test is a query, not a metric.** Ask Claude: "find
references to `SrmDocument` in Skyline." A fully-loaded workspace returns
**several thousand references across hundreds of files** (vs. grep's noisy
textual matches in comments and strings). If the *first* query right after
startup returns only same-file hits (e.g. ~100 references all inside
`SrmDocument.cs`), the workspace is still loading — that is a partial index,
not a misconfiguration. Wait and re-run; do not start "fixing" the config.

> **Known issue — .NET runtime / exit code 150.** The Roslyn server's
> `runtimeconfig.json` pins a specific .NET major version (e.g. C# extension
> 2.120.x requires .NET 10). If that runtime is not installed, the LSP host
> crashes immediately with **exit code 150** ("no compatible framework found"),
> visible in `/plugin` → Errors. Fix by installing the matching runtime
> (`winget install Microsoft.DotNet.Runtime.10`, or the SDK) — installing VS 2026
> also brings .NET 10. After installing, `/reload-plugins`. Check the required
> version with:
> ```powershell
> Get-Content "$env:USERPROFILE\.vscode\extensions\ms-dotnettools.csharp-*\.roslyn\Microsoft.CodeAnalysis.LanguageServer.runtimeconfig.json"
> ```

**Path independence.** The launcher-script path is anchored on
`${CLAUDE_PROJECT_DIR}` (the directory Claude Code was launched from), not a
hard-coded `C:/proj`, so it works unchanged for any project root — `C:\proj`,
`D:\Dev`, `E:\repos` — as long as you launch Claude Code from that root (which
the root `CLAUDE.md` already requires).

**Selecting the workspace — `PWIZ_LSP_DIR`.** Roslyn LSP indexes exactly one
workspace folder, fixed when the server starts (set via LSP `initialize`, not a
CLI arg — so it cannot be switched in-session). The plugin resolves it from an
environment variable with a fallback:

```jsonc
"workspaceFolder": "${PWIZ_LSP_DIR:-${CLAUDE_PROJECT_DIR}/pwiz/pwiz_tools}"
```

`PWIZ_LSP_DIR` is the **full `pwiz_tools` path** (not the checkout root): the
`pwiz` segment belongs only to the single-clone fallback, where the clone is
named `pwiz`. In multi-checkout layouts the clone is named something else and
contains `pwiz_tools` directly, so that segment lives inside the `:-` default.

- **Single-clone layout** (one `pwiz/` clone beside `ai/`): **set `PWIZ_LSP_DIR` anyway.**
  The documented zero-config fallback to `${CLAUDE_PROJECT_DIR}/pwiz/pwiz_tools` was
  **confirmed broken on 2026-07-30** — see the nested-default caveat below. One-time
  setup, then restart Claude Code from a **new** terminal:

  ```powershell
  [Environment]::SetEnvironmentVariable("PWIZ_LSP_DIR", "<project root>\pwiz\pwiz_tools", "User")
  ```

  A User-scope variable is only inherited by processes started afterwards, so the terminal
  that ran the command — and any Claude Code session already open — will not see it. Verify
  with `$env:PWIZ_LSP_DIR` in the new terminal before launching.
- **Multi-checkout layout** (many named clones beside `ai/` — e.g. `BugFix/`,
  `IMoffset/`, `master_clean/` — and no `pwiz/` folder): set `PWIZ_LSP_DIR` to
  that checkout's `pwiz_tools` folder *before* launching Claude Code. Dot-source the
  helper from your PowerShell `$PROFILE` (use your own project root):

  ```powershell
  . C:\Dev\ai\scripts\lsp\Enable-PwizLsp.ps1
  $PwizLspDefault = 'master_clean'   # optional: checkout for a no-arg launch
  ```

  Then start Claude Code with `skyclaude` instead of `claude`:

  ```powershell
  skyclaude IMoffset   # scope the C# LSP to <root>\IMoffset\pwiz_tools, then launch
  skyclaude            # use $PwizLspDefault, or the 'pwiz' fallback in single-clone layouts
  ```

  Each session is typically dedicated to one checkout, so per-session scoping
  fits naturally and avoids mid-session reindex churn. `Enable-PwizLsp.ps1`
  derives the project root from its own location, so it needs no per-developer
  path edits.

  After an unexpected restart (a Windows Update reboot, power loss), resume the
  session that was killed in a given checkout:

  ```powershell
  skyclaude IMoffset -Resume   # reopen IMoffset's interrupted session
  ```

  Use this rather than `claude --continue`: all checkouts share one transcript
  store, so `--continue` reopens whichever session died last across *any*
  checkout. See [restart-recovery.md](restart-recovery.md).

> **Nested-default caveat — CONFIRMED BROKEN, not hypothetical (2026-07-30).**
> `${VAR:-default}` is documented for `.mcp.json` and LSP config claims parity, but the
> *nested* `${CLAUDE_PROJECT_DIR}` inside the default is not separately documented — and on a
> clean single-clone machine (`D:\Dev` with `ai/` + `pwiz/`, plugin v0.5.1) it **did not resolve**.
> The server started and stayed up, but no workspace was ever loaded. Multi-checkout machines
> always set `PWIZ_LSP_DIR`, so they were never affected; **single-clone machines are the ones
> this hits**, which is the opposite of what the previous wording implied.
>
> **How it presents** — easy to misread as slow indexing, because the server looks alive:
>
> | Signal | Broken (no workspace) | Healthy |
> |---|---|---|
> | `findReferences` on `SrmDocument` | ~101 refs, **all in `SrmDocument.cs`** | **3317 refs across 577 files** |
> | `workspaceSymbol` | "No symbols found in workspace" | resolves |
> | Working set | flat ~340 MB | climbs to 1.3–3 GB, then plateaus |
> | CPU | static (8.0 s → 8.2 s over a full minute) | accumulates while indexing |
> | `ai/.tmp/state/roslyn-logs/` | empty | written |
>
> The same-file-only result is the tell: Roslyn serves those from the single open document
> without any workspace, so a partial answer is not necessarily a partial *index*.
>
> **The fallback is not broken everywhere, so test before setting anything.** Observed
> 2026-12-17 (Claude Code 2.1.352, plugin v0.5.1, `C:\proj` with `ai/` + `pwiz/` and
> `PWIZ_LSP_DIR` unset): `workspaceSymbol` for `SrmDocument` returned "No symbols found" on the
> first call, right after the server started, and 77 symbols across Skyline, Shared and
> SharedBatch about 90 seconds later. The process metrics alone looked like the broken column
> (332 MB flat, no `roslyn-logs`), so only the repeated query settles it.
>
> **Fix:** set `PWIZ_LSP_DIR` to the full `pwiz_tools` path (see the single-clone bullet above),
> then relaunch Claude Code from a new terminal. Verified 2026-07-30: the same query went from
> 101 same-file references to **3317 across 577 files**.

**Memory pressure.** Roslyn LSP on the full pwiz_tools workspace can sit at
2-3 GB resident. If that becomes a problem, `/plugin disable csharp-lsp@pwiz-lsp`
and fall back to grep until the LSP is needed again. A future iteration could
narrow `workspaceFolder` to just `Skyline/` or just `Osprey/`.

**Optional: Rust toolchain + LSP for maccoss/osprey work.** Only if the
developer is actively working on the Rust `osprey` implementation (a shrinking
population as the team consolidates on Osprey).

**Install the toolchain first.** `rustup component add` below assumes `rustup`
already exists; on a machine that has never built Rust it does not, and the
failure is confusing (`cargo` simply is not a command, and `Build-OspreyRust.ps1`
reports "The term 'cargo' is not recognized"). Install it with winget:

```powershell
winget install --id Rustlang.Rustup --accept-source-agreements --accept-package-agreements
```

That installs `rustup` plus the default stable `x86_64-pc-windows-msvc`
toolchain, which already includes **clippy** and **rustfmt** - the two
components the `maccoss/osprey` CI gates on. Nothing else needs adding for
build/test/lint.

The MSVC toolchain links with the Visual Studio C++ tools, which Phase 2
already installed; verify with:

```powershell
& "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
```

`%USERPROFILE%\.cargo\bin` is added to the USER PATH by the installer, so
**already-open terminals and any running Claude Code session will not see
`cargo` until they are restarted**. Either restart, or prepend it for the
current session:

```powershell
$env:PATH = "$env:USERPROFILE\.cargo\bin;$env:PATH"
```

Verify:

```powershell
rustc --version; cargo --version
rustup component list --installed   # expect clippy-* and rustfmt-*
```

`ai/scripts/Verify-Environment.ps1` reports all of this (rustup, clippy/rustfmt, vcpkg +
OpenBLAS/OpenSSL, rust-analyzer). The rows stay **INFO** on a machine with no Rust toolchain -
they never fail the check for a developer who does not touch `maccoss/osprey` - and only become
warnings once `cargo` is present, i.e. once the machine has declared intent. `-Skip rust`
silences them on a machine that has Rust for unrelated reasons.

**The toolchain alone is not enough to build `maccoss/osprey`.** It links
against native OpenBLAS (via the `openblas-src` crate) and OpenSSL, which on
Windows come from **vcpkg**. Without them `cargo check` dies in a build script
with a message that names vcpkg but not what to install:

```
panicked at openblas-src-0.10.14/build.rs:
vcpkg failed to find OpenBLAS package ... VcpkgNotFound("No vcpkg installation
found. Set the VCPKG_ROOT environment variable or run 'vcpkg integrate install'")
```

The GitHub runners have vcpkg preinstalled, so `.github/workflows/ci.yml` only
runs the `vcpkg install` line; a dev machine needs vcpkg itself first:

```powershell
git clone https://github.com/microsoft/vcpkg.git C:\vcpkg
C:\vcpkg\bootstrap-vcpkg.bat -disableMetrics
C:\vcpkg\vcpkg.exe install openblas:x64-windows openssl:x64-windows
[Environment]::SetEnvironmentVariable('VCPKG_ROOT', 'C:\vcpkg', 'User')
```

Notes:

- **`C:\vcpkg`, not under `C:\proj`.** `mcp__status__get_project_status`
  auto-discovers git repos by scanning subdirectories of the project root; a
  vcpkg clone there would show up as a repo in every status call.
- The package triplet is `x64-windows`, matching CI. These build from source -
  budget a long, unattended first run.
- `VCPKG_ROOT` must be set for `openblas-src` to find the packages, and like
  the Cargo PATH entry it is not visible to already-running processes.

**Then** the LSP component:

```powershell
# In a terminal
rustup component add rust-analyzer
rust-analyzer --version
```

```
# In Claude Code
/plugin install rust-analyzer-lsp@claude-plugins-official
/reload-plugins
```

If `rust-analyzer --version` errors with "Unknown binary 'rust-analyzer.exe'
in official toolchain", the component is missing - re-run `rustup component
add rust-analyzer`. The Cargo `bin\rust-analyzer.exe` shim is a rustup
proxy and needs the actual component installed.

For developers not touching `maccoss/osprey`, skip this entirely.

### 7.7 Claude Code Taskbar Launcher (Optional)

One click on the taskbar opens a Windows Terminal tab already in the project root and
running `claude`. It replaces the steps open a terminal, `cd <project-root>`, `claude`.
`Verify-Environment.ps1` reports it as `Claude Code launcher`: `OK` if it is set up,
`INFO` if not. It never fails verification.

> **For LLM assistants:** Ask the developer whether they want this. Don't install it
> unasked: it edits their Windows Terminal settings. If they decline, move on.

It has two parts: a Windows Terminal profile, and a shortcut to that profile that the
developer pins to the taskbar.

**1. Add a "Claude Code" profile to Windows Terminal.** The settings file is usually
`%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json`.
For Terminal Preview it is under `Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe`. For an
unpackaged install it is `%LOCALAPPDATA%\Microsoft\Windows Terminal\settings.json`. Back it
up first, then add this entry to `profiles.list`:

```powershell
$s = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
Copy-Item $s "$s.bak-$(Get-Date -Format yyyy-MM-dd)"
[guid]::NewGuid().ToString()   # use for the profile's guid
(Get-Command claude).Source    # use for the icon
```

```json
{
    "commandline": "\"C:\\Program Files\\PowerShell\\7\\pwsh.exe\" -NoLogo -NoExit -Command claude",
    "guid": "{<new-guid>}",
    "hidden": false,
    "icon": "C:\\Users\\<user>\\.local\\bin\\claude.exe",
    "name": "Claude Code",
    "startingDirectory": "<project-root>"
}
```

> **Check that the `pwsh.exe` path exists before writing it.** `winget install Microsoft.PowerShell`
> can install the Store-packaged build, which has no `C:\Program Files\PowerShell\7` folder:
> `(Get-Command pwsh).Source` is then under `%LOCALAPPDATA%\Microsoft\WindowsApps`. In that case
> use `"commandline": "pwsh.exe -NoLogo -NoExit -Command claude"` and let PATH resolve it.
> The same goes for the icon: a winget-installed Claude Code is not in `.local\bin`, so take
> the path from `(Get-Command claude).Source`. Observed 2026-11-20 (PowerShell 7.7.0).

Make this change with the Edit tool. Don't round-trip the file through
`ConvertFrom-Json`/`ConvertTo-Json`: the settings file is JSON with comments, and a
round-trip deletes the comments and reformats the whole file. Terminal reloads the file
by itself as soon as it is saved.

`-NoExit` is intentional. When `claude` exits, you're left at a `pwsh` prompt in the
project root instead of watching the tab close.

**2. Create a shortcut and pin it.**

```powershell
$lnk = "$env:USERPROFILE\Desktop\Claude Code.lnk"
$sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
$sc.TargetPath = "$env:LOCALAPPDATA\Microsoft\WindowsApps\wt.exe"
$sc.Arguments = '-p "Claude Code"'
$sc.WorkingDirectory = '<project-root>'
$sc.IconLocation = "$((Get-Command claude).Source),0"
$sc.Save()
```

Scripts can't pin to the Windows 11 taskbar, so the developer does it by hand: right-click
the shortcut → **Show more options** → **Pin to taskbar**. After that, the desktop copy can
be deleted. If they would rather not add a taskbar icon, the profile also shows in the
jump list when they right-click a pinned Windows Terminal icon.

---

## Phase 8: Nightly Test Setup (Optional)

Set up this machine to run Skyline nightly tests. This downloads the latest test harness from TeamCity and configures a scheduled task.

> **New or repaired hardware**: nightly testing is also the lab's hardware acceptance test. Run it 21 hours a day (one 9-hour standard run plus one 12-hour perf or leak-detection run) for at least 2 days before handing the machine to a developer. See [failing-hardware-detection.md](failing-hardware-detection.md#machine-acceptance-test).

> **Existing mode**: Check if nightly tests are already configured:
> ```powershell
> # Check for existing scheduled task
> Get-ScheduledTask -TaskName '*Skyline*' -ErrorAction SilentlyContinue
> ```
> If a SkylineNightly task exists, nightly tests are already configured. SkylineNightly is self-updating, so no further action is needed—skip this phase.
>
> If no task exists but the user has a preferred nightly folder, check if SkylineNightly is already downloaded:
> ```powershell
> Test-Path "<NightlyFolder>\SkylineNightly.exe"
> ```
> If present, skip to 8.4 (Configure Nightly Tests) to create the scheduled task.

### 8.1 Choose a Nightly Folder Location

**Ask the developer where they want to store nightly test data.**

> **Important:** Nightly tests generate significant disk I/O. If the machine has a spinning hard drive (HDD), use that instead of the SSD. SSDs wear out faster under the sustained write stress that nightly tests cause.

Common locations:
- `D:\Nightly` - if D: is an HDD
- `E:\Nightly` - on machines where E: is the HDD
- `C:\Nightly` - only if no HDD is available (SSD will work, but has longevity trade-offs)

For the commands below, replace `<NightlyFolder>` with the chosen path.

### 8.2 Download SkylineNightly

Download and extract the nightly test harness:

```powershell
# Create the nightly directory (replace <NightlyFolder> with chosen path)
New-Item -ItemType Directory -Force -Path '<NightlyFolder>'

# Download SkylineNightly.zip from TeamCity. The old /guestAuth/ path is no longer accepted:
# a read-only TeamCity token must be in the machine-level TEAMCITY_NIGHTLY_TEST_AUTH_TOKEN
# variable (the shim also requires it on every run). See
# https://skyline.ms/home/development/wiki-page.view?name=SkylineNightly for obtaining it.
$token = [Environment]::GetEnvironmentVariable('TEAMCITY_NIGHTLY_TEST_AUTH_TOKEN','Machine').Trim()
$url = 'https://teamcity.labkey.org/repository/download/bt209/.lastFinished/SkylineNightly.zip?branch=master'
Invoke-WebRequest -Uri $url -Headers @{ Authorization = "Bearer $token" } -OutFile '<NightlyFolder>\SkylineNightly.zip'

# Extract the archive
Expand-Archive -Path '<NightlyFolder>\SkylineNightly.zip' -DestinationPath '<NightlyFolder>' -Force
```

Verify the extraction:
```powershell
Get-ChildItem '<NightlyFolder>'
# Should show: SkylineNightly.exe and SkylineNightlyShim.exe (single-file .NET 10 builds,
# 8.6 MB and 0.7 MB) with their .pdb files - nothing else (PR #4801, 2026-10-08).
# They need the .NET 10 Desktop Runtime.
```

### 8.3 Configure Antivirus Exclusions

**This step requires Administrator privileges.**

Nightly tests create and delete thousands of files. Real-time antivirus scanning significantly slows tests and can cause spurious failures. Add exclusions for both the source code and nightly test folders:

1. Open **Windows Security** (search for it in Start menu)
2. Go to **Virus & threat protection** → **Manage settings**
3. Scroll to **Exclusions** → **Add or remove exclusions**
4. Click **Add an exclusion** → **Folder**
5. Add these folders:
   - Your project root folder (source code and AI tooling)
   - `<NightlyFolder>` (nightly tests)

> **Security note:** These exclusions reduce protection for these folders. Only add them on development machines where you understand the trade-offs.

### 8.4 Configure Nightly Tests

Run SkylineNightly as Administrator to configure the scheduled task:

**Option A - File Explorer (easiest):**
1. Open Windows File Explorer
2. Navigate to `<NightlyFolder>`
3. Right-click **SkylineNightly.exe** → **Run as administrator**

**Option B - PowerShell:**
1. Open an **elevated PowerShell** (Run as Administrator)
2. Run:
   ```powershell
   cd <NightlyFolder>
   .\SkylineNightly.exe
   ```

In the GUI that appears:
1. Configure your preferred test schedule (typically overnight, e.g., 10 PM or later)
2. Save the configuration

The scheduled task will run `SkylineNightlyShim.exe` at your chosen time, which:
- Updates itself and `SkylineNightly.exe` from TeamCity
- Downloads the latest Skyline build
- Runs the full test suite
- Uploads results to skyline.ms

### 8.5 Verify Scheduled Task

Check that the task was created:
```powershell
Get-ScheduledTask -TaskName '*Skyline*'
```

You can also view it in Task Scheduler (taskschd.msc).

### 8.6 Test the Nightly Build (Recommended)

Before relying on the scheduled task, verify everything works by running a quick test:

1. In the SkylineNightly GUI, click the **"Now"** button
2. Wait for SkylineTester to appear and show progress
3. Verify these steps complete successfully:
   - **Checkout**: Status bar shows "Checking out Skyline (master)"
   - **Build**: Skyline compiles without errors
   - **First test**: `AaantivirusTestExclusion` passes (this test fails if antivirus exclusions aren't configured correctly)
4. Once you see tests running successfully, you can click **Stop** to end the test run

This validates that the build environment works, tests can execute, and antivirus exclusions are properly configured.

---

## Troubleshooting

### `cl.exe` Not Found / "Did not find command for MSVC toolset"

**Symptoms** (building from `b.bat` / `bs.bat`, even with `toolset=msvc-14.3`):
- `'cl' is not recognized as an internal or external command`
- `warning: Did not find command for MSVC toolset. If you have Visual Studio 2017 installed you will need to ... set VS150COMNTOOLS ...` (this VS 2017/VS150 wording is misleading boost.build fallback chatter — it really means "the requested MSVC toolset isn't installed")

**Cause:** Visual Studio is installed but the **Desktop development with C++** workload is not, so there is no C++ compiler. This commonly happens after:
- A bare `winget install Microsoft.VisualStudio.2022.Community` **without** the `--override` workload flags (see Phase 2.1) — installs the IDE but no compiler.
- A partial, interrupted, or repaired install where the VS Installer records the workload as *selected* but never finishes installing its component payloads.

**Do NOT trust the VS Installer checkboxes.** A workload can show as checked while its files are absent on disk. Verify against the filesystem / vswhere instead:

```powershell
# Authoritative: does the C++ compiler toolset actually exist?
Get-ChildItem "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC" -ErrorAction SilentlyContinue | Select-Object Name
# Empty / missing folder = no C++ compiler installed (regardless of checkbox state)

# Which installs actually have C++ tools:
& "C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe" -all -products * `
    -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
```

**Fix — add the workload via the VS Installer:**
1. Open **Visual Studio Installer** → **Modify** on VS 2022
2. Check **Desktop development with C++** (and **.NET desktop development** if also missing)
3. Under **Individual components**, confirm **.NET Framework 4.7.2 targeting pack**
4. Click **Modify**

If the boxes already appear checked but the files are missing, **uncheck → re-check** them before clicking Modify to force the installer to reconcile and actually install the payloads.

Or from an **elevated** terminal:
```powershell
& "C:\Program Files (x86)\Microsoft Visual Studio\Installer\setup.exe" modify `
  --installPath "C:\Program Files\Microsoft Visual Studio\2022\Community" `
  --add Microsoft.VisualStudio.Workload.NativeDesktop `
  --add Microsoft.VisualStudio.Workload.ManagedDesktop `
  --add Microsoft.Net.Component.4.7.2.TargetingPack `
  --passive --norestart
```

After it finishes, re-run the `VC\Tools\MSVC` check above — a `14.3x.xxxxx` (or `14.4x`) folder confirms `cl.exe` is present and `toolset=msvc-14.3` will resolve.

> **Note on multiple VS versions:** `vswhere -latest` returns the highest version (VS 2026 = `...\18\Community`), which can mask a compiler-less VS 2022. Use `-all` to enumerate every install, and remember **master** nightly builds require VS 2022's `msvc-14.3` toolset specifically — having C++ tools only in VS 2026 is not enough there. (The .NET 10 port branch is the exception: VS 2026 alone builds it.)

### NuGet Package Errors (NU1101)

If you see "Unable to find package" errors:
1. In Visual Studio: Tools > NuGet Package Manager > Package Manager Settings
2. Click "Package Sources"
3. Add a new source:
   - Name: `nuget.org`
   - Source: `https://api.nuget.org/v3/index.json`
4. Click OK and rebuild

### Antivirus Blocking Tests

If tests fail randomly or builds are slow:
1. Open Windows Security
2. Virus & threat protection > Manage settings
3. Scroll to Exclusions > Add or remove exclusions
4. Add folder exclusion for your project root

**Note**: This requires admin privileges and the user should understand the security implications.

### SSH Connection Refused

If `ssh -T git@github.com` fails:
- Firewall may be blocking port 22
- Try HTTPS instead: `git remote set-url origin https://github.com/ProteoWizard/pwiz.git`
- User will need to set up a GitHub Personal Access Token for HTTPS auth

---

## Final Report

**Before declaring setup complete, you MUST produce a comprehensive final report.**

The report should be:
1. Written to `ai\.tmp\new-machine-setup-<date>.md` (the `.tmp` folder serves as a communication conduit between Claude Code and the developer)
2. Displayed to the user in a summary format

### Report Requirements

The report must cover EVERY item in this document, organized by phase:

| Status | Meaning |
|--------|---------|
| DONE | Completed and verified |
| SKIPPED | Not offered or intentionally bypassed by assistant |
| DEFERRED | User chose to skip, should return to later |
| NOT VERIFIED | Completed but verification step was missed |

**Include these sections:**
- Phase-by-phase breakdown with status for each step
- List of deferred items (things the user may want to return to)
- Any issues encountered during setup
- Process notes (what went well, what could be improved)
- **Completion timestamp** - Call `mcp__status__get_status` and use the `localTimestamp` field in the report footer

### After the Report

After writing the report to `ai\.tmp`, ask the user:
1. **Finish local config** - Continue resolving any remaining items (deferred, not verified, skipped)
2. **Done for now** - User will review the report and return later if needed

> **Note:** The `ai\.tmp\` folder is not tracked in git. It's a scratch space for session-specific notes, handoffs, and communication between the developer and Claude Code.

### Update Documentation (Required)

**Before ending the session**, review your notes from the setup process. If the user reported issues, corrections, or friction points:

1. **Edit `ai/docs/new-machine-setup.md`** to address the issues
2. **Commit the changes** to pwiz-ai (the `ai/` folder is the pwiz-ai repository - commit directly to master)
3. **Tell the user** what improvements you made

Even if the user reported no issues, consider whether any steps caused confusion or required extra explanation. Proactively improve unclear sections.

If the setup was interrupted before `ai/` was cloned, note the improvements needed in the final report so a future session can apply them.

---

## Success Criteria

The setup is complete when:
1. `git config --global core.autocrlf` and `git config --global merge.renormalize` both return `true`
2. `pwiz\pwiz_tools\Skyline\Skyline.sln` exists (relative to your project root)
3. `pwiz\pwiz_tools\Skyline\bin\x64\Release\net10.0-windows\Skyline-daily.exe` exists on master
   (.NET 10 since 2026-10-08; verified path 2026-10-11)
   (the standard build brands the artifact `Skyline-daily.exe`, **not** `Skyline.exe` — checking
   for `Skyline.exe` reports a false failure on a perfectly good build). On an older Boost.Build
   release branch the path is `pwiz\pwiz_tools\Skyline\bin\x64\Release\Skyline-daily.exe`, with
   `TestRunner.exe` beside it; a file at that path on master is stale pre-port output.
4. Visual Studio can build the solution without errors
5. A real test passes, run through the AI script rather than `TestRunner.exe` directly:
   ```powershell
   pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -TestName CodeInspection
   pwsh -File './ai/scripts/Skyline/Run-Tests.ps1' -TestName TestAuditLogSerialization
   ```

   > **This criterion used to read `TestRunner.exe test=TestA`. There is no test named `TestA`** —
   > `grep` for `class TestA` / `TestA\b` under `pwiz_tools/Skyline` returns nothing, and TestRunner
   > answers *"No tests found"* and exits 1. An assistant taking that literally will report a
   > perfectly good environment as broken. Corrected 2026-07-30.
   >
   > Note also that **`AaantivirusTestExclusion` is a poor smoke test for a fresh machine.** It
   > writes an EICAR probe file and fails by design if Defender quarantines it — so on any checkout
   > without an antivirus exclusion it fails for environmental reasons, not build reasons. Add the
   > exclusion (Phase 8.3) before treating its failure as meaningful; the exclusion is worth adding
   > on every development machine, not just nightly test boxes, because Defender's file locking
   > interferes with the wider test suite.

Congratulate the user and let them know they're ready to develop Skyline!

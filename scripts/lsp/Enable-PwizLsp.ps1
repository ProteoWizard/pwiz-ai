#Requires -Version 7.0

<#
.SYNOPSIS
    Selects the C# LSP workspace (PWIZ_LSP_DIR) and provides a launcher for
    starting Claude Code with the Roslyn LSP scoped to a chosen checkout.

.DESCRIPTION
    The csharp-lsp@pwiz-lsp plugin resolves its workspace from an environment
    variable:

        "workspaceFolder": "${PWIZ_LSP_DIR:-${CLAUDE_PROJECT_DIR}/pwiz/pwiz_tools}"

    PWIZ_LSP_DIR is the full pwiz_tools path. This function appends 'pwiz_tools'
    to the checkout you choose, so you name a checkout, not the full path. The
    Roslyn server indexes one workspace, fixed at startup (set via LSP
    'initialize', not a CLI arg), so it cannot switch mid-session -- but each
    session is typically dedicated to one checkout, so per-session scoping is the
    natural fit.

    Dot-source this from your PowerShell $PROFILE (use your own project root):

        . C:\Dev\ai\scripts\lsp\Enable-PwizLsp.ps1
        $PwizLspDefault = 'master_clean'   # optional: checkout for a no-arg launch
        $PwizClaudePinTab = $true          # optional: pin the tab title by default

    Then start Claude Code with the 'skyclaude' launcher instead of 'claude':

        skyclaude IMoffset     # scope the C# LSP to <root>\IMoffset\pwiz_tools, then launch
        skyclaude .\IMoffset   # a path starting with '.' is relative to the current directory
        skyclaude              # $PwizLspDefault if set, else a PWIZ_LSP_DIR you set
                               # yourself, else the checkout you are in (from any folder
                               # inside it), else <root>\pwiz in a single-clone layout

    The launch stops with an error when the chosen folder has no pwiz_tools.
    PWIZ_LSP_DIR is set only for the session and restored when it exits.
    Claude Code itself always starts in the project root, whatever folder you
    launched from.

    Optionally pin the terminal tab title for the session (off by default, so
    Claude Code's auto topic-summary title is preserved unless you opt in). A
    pinned title is "<PR> <checkout> <branch>" for the active checkout -- the
    open PR number (if any), the checkout name, and the git branch, space-
    separated, dropping any field that can't be resolved:

        skyclaude IMoffset -PinTab              # tab e.g. '4321 IMoffset im-fix'
        skyclaude IMoffset -TabTitle 'IM bug'   # tab shows a custom string instead

    After an unexpected restart (Windows Update, power loss), resume the session
    that was killed in a given checkout:

        skyclaude IMoffset -Resume     # reopen IMoffset's interrupted session

    A plain 'claude --continue' cannot do this on its own: all checkouts under
    the project root share ONE transcript store, so --continue reopens whichever
    session was most recently active anywhere. -Resume (and a --continue passed
    through this launcher, which is retargeted the same way) picks the newest
    interrupted session FOR THE NAMED CHECKOUT. A launch that finds interrupted
    work but is not resuming says so instead of starting silently.

    Pinning also suppresses Claude Code's own title updates for the session
    (CLAUDE_CODE_DISABLE_TERMINAL_TITLE); the prior title and env var are
    restored when the session exits.

.NOTES
    The project root is derived from this script's own location
    (<root>/ai/scripts/lsp/Enable-PwizLsp.ps1), so no per-developer path edits
    are needed -- it works for C:\Dev, C:\proj, D:\repos, etc.
#>

# Project root = three levels up from ai/scripts/lsp. Captured at dot-source
# time because $PSScriptRoot is not available inside the function when it runs
# later.
$Global:PwizClaudeRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..')).Path

# A full path's on-disk spelling, however it was typed ('i:\git_i\nowarn' -> 'I:\git_i\NoWarn').
# Windows resolves either, but the mis-cased path then spreads - into PWIZ_LSP_DIR, the session
# hook's cd, the C# LSP, and every build started from them - and Roslyn matches .editorconfig
# sections case-sensitively, so diagnostics the root .editorconfig turns off (WFO1000) come back
# as build errors. Segments that do not exist are kept as typed.
function Get-PwizOnDiskPath([string] $Path) {
    if ($Path -notmatch '^[A-Za-z]:') { return $Path }
    $onDisk = (Split-Path -Qualifier $Path).ToUpperInvariant() + '\'
    foreach ($segment in ($Path.Substring(2) -split '[\\/]' | Where-Object { $_ })) {
        $match = [IO.Directory]::GetDirectories($onDisk, $segment) | Select-Object -First 1
        $onDisk = if ($match) { $match } else { Join-Path $onDisk $segment }
    }
    $onDisk
}

# The pwiz_tools folder a skyclaude launch indexes, or $null when there is none to index.
# $Checkout is a checkout name under the project root ('IMoffset'), a path relative to the
# current directory ('.\IMoffset', '..'), or empty for the current directory. A relative path
# or the current directory may be anywhere inside a checkout (e.g. pwiz_tools\Skyline): the
# search walks up to the nearest folder holding pwiz_tools. Passing through the project root,
# the single-clone 'pwiz' beside 'ai' counts as the checkout. A checkout name is not searched
# for: a mistyped name fails rather than landing on some other checkout.
function Resolve-PwizLspDir([string] $Root, [string] $Checkout) {
    if ($Checkout -and -not $Checkout.StartsWith('.')) {
        $lspDir = Join-Path (Get-PwizOnDiskPath (Join-Path $Root $Checkout).TrimEnd('\', '/')) 'pwiz_tools'
        return (Test-Path -LiteralPath $lspDir -PathType Container) ? $lspDir : $null
    }
    $start = [IO.Path]::GetFullPath(($Checkout ? $Checkout : '.'), $PWD.ProviderPath)
    $dir = Get-PwizOnDiskPath $start.TrimEnd('\', '/')
    while ($dir) {
        $candidates = if ($dir -eq $Root) { @($dir, (Join-Path $dir 'pwiz')) } else { @($dir) }
        foreach ($candidate in $candidates) {
            $lspDir = Join-Path $candidate 'pwiz_tools'
            if (Test-Path -LiteralPath $lspDir -PathType Container) { return $lspDir }
        }
        $dir = Split-Path $dir -Parent
    }
    $null
}

function Start-PwizClaude {
    [CmdletBinding()]
    param(
        # Name of the checkout directory under the project root to scope the C#
        # LSP to (e.g. 'IMoffset', 'master_clean'), or a path starting with '.'
        # (e.g. '.\IMoffset'), which is taken relative to the current directory.
        # Omit to use $PwizLspDefault, else a PWIZ_LSP_DIR you set yourself,
        # else the checkout holding the current directory, else <root>\pwiz.
        # The launch fails when none of these has a pwiz_tools folder.
        [Parameter(Position = 0)]
        [string] $Checkout,

        # Pin the terminal tab title to "<PR> <checkout> <branch>" for this
        # session (open PR number if any, checkout name, git branch).
        # Defaults to $PwizClaudePinTab (set in your $PROFILE) when not passed;
        # pass -PinTab to force on or -PinTab:$false to force off for one session.
        # When neither this, -TabTitle, nor the preference applies, Claude Code
        # drives the tab title with its auto topic summary (the original default).
        [switch] $PinTab,

        # Pin the terminal tab title to an explicit string for this session.
        # Implies -PinTab. Overrides the checkout name when both are usable.
        [string] $TabTitle,

        # Resume this checkout's most recently interrupted session instead of
        # starting a fresh one -- the recovery path after a Windows Update
        # reboot. Equivalent to passing --continue, which is retargeted the same
        # way (see the restart-recovery block below).
        [switch] $Resume,

        # Anything after the checkout name is passed through to 'claude'.
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]] $ClaudeArgs
    )

    $root = $Global:PwizClaudeRoot

    # Which checkout, first match wins: the argument; $PwizLspDefault from the
    # profile; a PWIZ_LSP_DIR the developer set for themselves (single-clone setups
    # set it once at User scope - skyclaude restores its own on exit, so a value
    # here is never left over from an earlier launch); the checkout holding the
    # current directory; the single-clone <root>\pwiz.
    # A session with no workspace is not worth starting: the C# LSP would index
    # nothing, and the checkout hooks would have no checkout to scope to.
    $priorLspDir = $env:PWIZ_LSP_DIR
    if ($Checkout) {
        $lspDir = Resolve-PwizLspDir $root $Checkout
        $where = "'$Checkout'"
    }
    elseif ($Global:PwizLspDefault) {
        $lspDir = Resolve-PwizLspDir $root $Global:PwizLspDefault
        $where = "'$($Global:PwizLspDefault)' (`$PwizLspDefault in your profile)"
    }
    elseif ($priorLspDir) {
        $lspDir = if (Test-Path -LiteralPath $priorLspDir -PathType Container) { Get-PwizOnDiskPath $priorLspDir } else { $null }
        $where = "PWIZ_LSP_DIR ($priorLspDir)"
    }
    else {
        $lspDir = Resolve-PwizLspDir $root ''
        $where = "the current directory ($($PWD.ProviderPath)) or any folder above it, or in $root\pwiz"
        # Outside any checkout (a new terminal opens in the home folder), a single-clone
        # layout still has exactly one candidate.
        if (-not $lspDir) {
            $fallback = Join-Path $root 'pwiz\pwiz_tools'
            if (Test-Path -LiteralPath $fallback -PathType Container) { $lspDir = Get-PwizOnDiskPath $fallback }
        }
    }
    if (-not $lspDir -or (Split-Path $lspDir -Leaf) -ne 'pwiz_tools') {
        Write-Error "No pwiz_tools folder in $where. Pass a checkout name under $root, cd into a checkout, or set `$PwizLspDefault in your profile."
        return
    }
    $env:PWIZ_LSP_DIR = $lspDir
    Write-Host "C# LSP workspace: $env:PWIZ_LSP_DIR" -ForegroundColor DarkGray

    Set-Location -LiteralPath $root

    # Restart recovery. Sessions and runs register themselves under ai/.tmp and
    # remove their record on a clean exit, so anything still registered for this
    # checkout was interrupted -- by a Windows Update reboot, a power loss, or a
    # crash. SessionState tells those apart by boot ID.
    $stateScript = Join-Path $root 'ai\scripts\session\SessionState.ps1'
    $launchId = [guid]::NewGuid().ToString('n')
    $resumeId = $null
    if (Test-Path -LiteralPath $stateScript) {
        . $stateScript
        # The SessionStart hook stamps this onto the session record it writes;
        # it is how we recognize our own record and clear it when we exit.
        $env:SKYCLAUDE_LAUNCH_ID = $launchId

        $checkoutName = Get-PwizCheckoutName $env:PWIZ_LSP_DIR
        $interrupted = Get-PwizInterruptedState -Checkout $checkoutName -ExcludeLaunchId $launchId
        if ($interrupted -and $interrupted.Sessions) { $resumeId = $interrupted.Sessions[0].sessionId }

        # 'claude --continue' resolves against the PROJECT directory, and every
        # checkout under the project root shares one transcript store -- so with
        # several skyclaude windows open it reopens whichever session was most
        # recently active anywhere, not this checkout's. Retarget it to the right
        # one, out loud rather than silently.
        $wantsContinue = $Resume -or ($ClaudeArgs | Where-Object { $_ -in @('--continue', '-c') })
        if ($wantsContinue -and $resumeId) {
            $ClaudeArgs = @($ClaudeArgs | Where-Object { $_ -notin @('--continue', '-c') }) + @('--resume', $resumeId)
            $when = Format-PwizLocalTime $interrupted.Sessions[0].lastWrite
            Write-Host "Resuming $checkoutName session $resumeId (last active $when)" -ForegroundColor Cyan
        }
        elseif ($wantsContinue) {
            Write-Host "No interrupted $checkoutName session on record -- claude will pick the most recent session for the project." -ForegroundColor Yellow
        }
        elseif ($interrupted) {
            # Not resuming: say what was lost, so it is a choice rather than a surprise.
            $cause = if ($interrupted.RebootDetected) { 'a restart' } else { 'an unclean exit' }
            if ($interrupted.Sessions) {
                Write-Host "$checkoutName has $($interrupted.Sessions.Count) session(s) interrupted by $cause -- 'skyclaude $checkoutName -Resume' to pick up the newest." -ForegroundColor Yellow
            }
            foreach ($runRecord in $interrupted.Runs) {
                Write-Host "  interrupted $($runRecord.kind): $($runRecord.name) (started $(Format-PwizLocalTime $runRecord.startedUtc))" -ForegroundColor DarkYellow
            }
        }

        # Worth knowing before starting an unattended overnight run.
        $pending = Get-PwizPendingReboot
        if ($pending.Confirmed) {
            Write-Host "Windows has a reboot pending ($($pending.Reasons -join ', ')). Reboot now if you are about to start a long unattended run." -ForegroundColor Yellow
        }
    }

    # Optional: pin the tab title for this session. The tab is a single string
    # that Claude Code rewrites with its topic summary while running, so to make
    # a static title stick we also suppress CC's title updates. Both the title
    # and the env var are restored on exit so a later plain 'claude' in the same
    # window behaves normally.
    #
    # Pin when: an explicit -TabTitle is given; or -PinTab was passed; or the
    # personal preference $PwizClaudePinTab is set and -PinTab was not overridden.
    $pin = if ($PSBoundParameters.ContainsKey('PinTab')) { [bool]$PinTab }
           else { [bool]$Global:PwizClaudePinTab }
    $pinnedTitle =
        if ($TabTitle) { $TabTitle }
        elseif ($pin) {
            # Build "<PR> <checkout> <branch>" for the active checkout, dropping
            # any field we can't resolve. The checkout dir is the parent of
            # PWIZ_LSP_DIR (which is <checkout>\pwiz_tools).
            $checkoutDir = if ($env:PWIZ_LSP_DIR) { Split-Path $env:PWIZ_LSP_DIR -Parent } else { $null }
            if ($checkoutDir) {
                $checkoutName = Split-Path $checkoutDir -Leaf
                # Current branch of the checkout (silent if it isn't a git repo).
                $branch = if (Test-Path -LiteralPath $checkoutDir) {
                    git -C $checkoutDir rev-parse --abbrev-ref HEAD 2>$null
                } else { $null }
                # Open PR for that branch, if gh finds one. gh keys off the
                # working directory's repo, so query from inside the checkout.
                # One network call -- adds a beat to launch; failures are silent.
                $pr = $null
                if ($branch -and (Get-Command gh -ErrorAction SilentlyContinue)) {
                    Push-Location -LiteralPath $checkoutDir
                    try { $pr = gh pr view --json number --jq '.number' 2>$null }
                    catch { $pr = $null }
                    finally { Pop-Location }
                }
                (@($pr, $checkoutName, $branch) | Where-Object { $_ }) -join ' '
            }
            else { $null }
        }
        else { $null }
    if ($pinnedTitle) {
        $priorTitle = $Host.UI.RawUI.WindowTitle
        $priorDisable = $env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE
        $Host.UI.RawUI.WindowTitle = $pinnedTitle
        $env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE = '1'
    }

    try {
        claude @ClaudeArgs
    }
    finally {
        # Clearing the record IS the clean-exit signal: only a session that was
        # killed leaves one behind for the next launch to report.
        if (Get-Command Remove-PwizSessionRecord -ErrorAction SilentlyContinue) {
            Remove-PwizSessionRecord -LaunchId $launchId
        }
        $env:SKYCLAUDE_LAUNCH_ID = ''
        $env:PWIZ_LSP_DIR = $priorLspDir
        if ($pinnedTitle) {
            $Host.UI.RawUI.WindowTitle = $priorTitle
            $env:CLAUDE_CODE_DISABLE_TERMINAL_TITLE = $priorDisable
        }
    }
}

Set-Alias -Name skyclaude -Value Start-PwizClaude

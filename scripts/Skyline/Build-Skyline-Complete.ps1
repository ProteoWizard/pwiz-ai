#Requires -Version 7.2
<#
.SYNOPSIS
    Builds multi-platform Skyline: Skyline and its tests, the AI Connector with the JSON tool client
    package it ships, and Avalonia Skyline for Windows, macOS and Linux.

.DESCRIPTION
    For checkouts that carry the multi-platform work master does not have yet, such as the
    SkylineCore split (#5078, which adds TestUI and plain net10.0 projects) and Avalonia Skyline.
    Builds with dotnet only. Tests are Run-Tests.ps1's job and code
    inspection Build-Skyline.ps1's.

    What it does that Build-Skyline.ps1 does not:
      - The default project list skips projects the checkout does not have (TestUI before #5078).
      - A project that targets plain net10.0 (SkylineCore, Test, TestUtilCore) is built without
        -f net10.0-windows, which it does not have; restore fails with NETSDK1005 when -f names one.
      - AiConnector first builds the ProteoWizard.Skyline.JsonToolClient package into the local
        feed (pwiz_tools\Skyline\bin\nuget), in a checkout that has it (Executables\NuGet). The MCP server in the connector ZIP takes its pipe and
        protocol code from that package, not from SkylineTool, and only build.bat makes it otherwise,
        so a change to SkylineTool\JsonPipeMessages.cs and the like would ship in Skyline but not in
        the ZIP's server.
      - Avalonia publishes pwiz_tools\SkylineAvalonia for the platforms in -Runtime, through that
        folder's build.ps1, into pwiz_tools\SkylineAvalonia\bin\publish\<Configuration>.

    As in Build-Skyline.ps1, the vendor readers are built only with -VendorLicenses or after
    i-agree-to-the-vendor-licenses.bat (Directory.Build.user.props at the checkout root). A build
    without them writes the same bin folders, and Skyline built that way refuses vendor files.

.PARAMETER Target
    Solution (default): Skyline, the test projects and TestRunner, as build.bat builds them.
    Skyline, SkylineTester, CommonTest, Test, TestUI, TestData, TestFunctional, TestConnected,
    TestTutorial, TestPerf, TestPortable: that project alone.
    JsonToolClient: the ProteoWizard.Skyline.JsonToolClient package, into the local feed.
    AiConnector: the JsonToolClient package, then SkylineAiConnector.zip.
    ImageComparer, UniModCompiler: those DevTools projects.
    Avalonia: Avalonia Skyline for the platforms in -Runtime.
    Clean, Rebuild: the Solution projects, cleaned or rebuilt.

.PARAMETER Configuration
    Debug or Release. Debug by default, except Release for Avalonia.

.PARAMETER Runtime
    Avalonia only: win-x64, win-arm64, linux-x64, linux-arm64, osx-x64, osx-arm64 or all, comma
    separated. This machine's platform by default.

.PARAMETER Package
    Avalonia only: also make a .zip (Windows) or .tar.gz (macOS, Linux) of each platform's folder.

.PARAMETER ConnectorVersion
    AiConnector only: stamp the ZIP with this version (e.g. 26.1.2.343) instead of the commit date's,
    so several builds made for testing in one day can be told apart.

.PARAMETER VendorLicenses
    Agree to the vendor SDK licenses (-p:IAgreeToVendorLicenses=true), so the vendor readers are built.
    Avalonia builds always agree (pwiz_tools\SkylineAvalonia\build.ps1).

.PARAMETER SourceRoot
    The pwiz checkout to build. Found next to or around the ai folder if not given.

.PARAMETER Summary
    Show only errors and the result.

.EXAMPLE
    pwsh -File Build-Skyline-Complete.ps1 -SourceRoot I:\skygit_core\sky_avalonia -VendorLicenses -Summary
    Skyline, the tests and TestRunner, in Debug.

.EXAMPLE
    pwsh -File Build-Skyline-Complete.ps1 -SourceRoot I:\skygit_core\sky_avalonia -Target AiConnector -Configuration Release -VendorLicenses
    The JSON tool client package and the AI Connector ZIP.

.EXAMPLE
    pwsh -File Build-Skyline-Complete.ps1 -SourceRoot I:\skygit_core\sky_avalonia -Target Avalonia -Runtime osx-arm64,osx-x64 -Package
    Avalonia Skyline for both kinds of Mac, as .tar.gz files.
#>
[CmdletBinding()]
param(
    [ValidateSet('Solution', 'Skyline', 'SkylineTester', 'CommonTest', 'Test', 'TestUI', 'TestData',
        'TestFunctional', 'TestConnected', 'TestTutorial', 'TestPerf', 'TestPortable', 'JsonToolClient', 'AiConnector',
        'ImageComparer', 'UniModCompiler', 'Avalonia', 'Clean', 'Rebuild')]
    [string]$Target = 'Solution',

    [ValidateSet('Debug', 'Release')]
    [string]$Configuration,

    [string[]]$Runtime,

    [switch]$Package,

    [string]$ConnectorVersion,

    [switch]$VendorLicenses,

    [ValidateSet('quiet', 'minimal', 'normal', 'detailed', 'diagnostic')]
    [string]$Verbosity = 'minimal',

    [string]$SourceRoot,

    [switch]$Summary
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Claude Code's shell sets NoDefaultCurrentDirectoryInExePath, which breaks VsDevCmd.bat and with it
# the Native AOT link of the Windows MCP server (see Build-Skyline.ps1).
Remove-Item Env:NoDefaultCurrentDirectoryInExePath -ErrorAction SilentlyContinue

if (-not $Configuration) {
    $Configuration = if ($Target -eq 'Avalonia') { 'Release' } else { 'Debug' }
}

$aiRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if ($SourceRoot) {
    $pwizRoot = (Resolve-Path $SourceRoot).Path
} else {
    $pwizRoot = @((Join-Path (Split-Path -Parent $aiRoot) 'pwiz'), (Split-Path -Parent $aiRoot)) |
        Where-Object { Test-Path (Join-Path $_ 'pwiz_tools') } | Select-Object -First 1
    if (-not $pwizRoot) {
        Write-Host 'Cannot find pwiz_tools next to or around the ai folder. Use -SourceRoot.' -ForegroundColor Red
        exit 1
    }
    Write-Host "Target checkout: $pwizRoot (default; -SourceRoot not given)" -ForegroundColor Yellow
}
$skylineRoot = Join-Path $pwizRoot 'pwiz_tools' 'Skyline'

if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    Write-Host 'dotnet is not on PATH; install the .NET 10 SDK.' -ForegroundColor Red
    exit 1
}

$skylineCsproj = Join-Path $skylineRoot 'Skyline.csproj'
if ((Get-Content -Raw -LiteralPath $skylineCsproj) -notmatch '<TargetFrameworks?>[^<]*(net(?:[5-9]|\d{2,})\.0[^;<]*)') {
    Write-Host "$skylineCsproj targets .NET Framework; use Build-Skyline.ps1 for this checkout." -ForegroundColor Red
    exit 1
}
$sdkTfm = $Matches[1]

# Skyline, TestRunner or SkylineTester running from this checkout lock what the build writes.
# SkylineMcpServer locks nothing, and stopping it would break a chat app's session.
$skylineRootLower = $skylineRoot.Replace('/', '\').TrimEnd('\').ToLowerInvariant()
$blocking = @(Get-Process -Name 'SkylineTester', 'TestRunner', 'Skyline*' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -ne 'SkylineMcpServer' } |
    Where-Object {
        try { $_.MainModule.FileName.Replace('/', '\').ToLowerInvariant().StartsWith($skylineRootLower) }
        catch { $false }
    })
if ($blocking -and $Target -ne 'Avalonia') {
    Write-Host 'BUILD BLOCKED - these processes from this checkout may lock build output:' -ForegroundColor Yellow
    $blocking | ForEach-Object { Write-Host "  - $($_.Name) (PID: $($_.Id))" -ForegroundColor Gray }
    Write-Host '[LLM-AGENT-ACTION-REQUIRED] Ask the developer whether they may be stopped.' -ForegroundColor Cyan
    exit 2
}

$vendorProps = if ($VendorLicenses) { @('-p:IAgreeToVendorLicenses=true') } else { @() }
if (-not $VendorLicenses -and -not (Test-Path -LiteralPath (Join-Path $pwizRoot 'Directory.Build.user.props')) -and $Target -ne 'Avalonia') {
    Write-Host 'Vendor support DISABLED - vendor readers build in no-vendor mode.' -ForegroundColor Yellow
    Write-Host 'Pass -VendorLicenses, or run i-agree-to-the-vendor-licenses.bat (repo root) once.' -ForegroundColor Gray
}
$buildOutput = [System.Collections.Generic.List[string]]::new()

<#
    Runs dotnet with the given arguments from the Skyline folder. With -Summary its output is kept
    for the error report instead of shown. Returns whether it succeeded.
#>
function Invoke-Dotnet {
    param([string[]]$Arguments)

    # An empty optional argument list arrives as a null element
    $Arguments = @($Arguments | Where-Object { $_ })
    Write-Host "dotnet $($Arguments -join ' ')" -ForegroundColor Cyan
    Push-Location $skylineRoot
    try {
        if ($Summary) {
            & dotnet @Arguments 2>&1 | ForEach-Object { $buildOutput.Add("$_") }
        } else {
            & dotnet @Arguments | Out-Host
        }
        return $LASTEXITCODE -eq 0
    }
    finally {
        Pop-Location
    }
}

<#
    Builds one project. -f names the SDK's Windows framework only for a project that targets it:
    a plain net10.0 project has no such target. Platform x64 matches Visual Studio's output folders
    (bin\x64\<Configuration>), so the two never leave copies of one project in two places.
#>
function Build-Project {
    param(
        [Parameter(Mandatory)] [string]$Project,
        [string]$Verb = 'build',
        [string[]]$Extra = @(),
        [switch]$AnyCpu
    )

    $projectText = Get-Content -Raw -LiteralPath (Join-Path $skylineRoot $Project)
    $frameworkArgs = if ($projectText -match "<TargetFrameworks?>[^<]*\b$([regex]::Escape($sdkTfm))\b") { @('-f', $sdkTfm) } else { @() }
    $platformArgs = if ($AnyCpu) { @() } else { @('-p:Platform=x64') }
    return Invoke-Dotnet (@($Verb, $Project) + $frameworkArgs + @('-nologo', "-v:$Verbosity",
        "-p:Configuration=$Configuration") + $platformArgs + $vendorProps + $Extra)
}

$jsonToolClientProject = 'Executables\NuGet\SkylineJsonToolClient\SkylineJsonToolClient.csproj'
$mcpServerProject = 'Executables\Tools\SkylineMcp\SkylineMcpServer\SkylineMcpServer.csproj'
$connectorProject = 'Executables\Tools\SkylineMcp\SkylineAiConnector\SkylineAiConnector.csproj'
$connectorZip = Join-Path $skylineRoot 'Executables\Tools\SkylineMcp\SkylineAiConnector\SkylineAiConnector.zip'

$start = Get-Date
$succeeded = $true
switch ($Target) {
    { $_ -in 'Solution', 'Clean', 'Rebuild' } {
        # build.bat's list: Skyline brings in every project it references, the test projects add
        # the suites, and TestRunner runs them.
        $projects = @('Skyline.csproj', 'CommonTest\CommonTest.csproj', 'Test\Test.csproj',
            'TestUI\TestUI.csproj', 'TestData\TestData.csproj', 'TestFunctional\TestFunctional.csproj',
            'TestConnected\TestConnected.csproj', 'TestRunner\TestRunner.csproj') |
            Where-Object { Test-Path -LiteralPath (Join-Path $skylineRoot $_) }
        $verb = if ($Target -eq 'Clean') { 'clean' } else { 'build' }
        $extra = if ($Target -eq 'Rebuild') { @('--no-incremental') } else { @() }
        foreach ($project in $projects) {
            if (-not (Build-Project -Project $project -Verb $verb -Extra $extra)) { $succeeded = $false; break }
        }
    }
    { $_ -in 'Skyline', 'SkylineTester', 'CommonTest', 'Test', 'TestUI', 'TestData', 'TestFunctional',
           'TestConnected', 'TestTutorial', 'TestPerf', 'TestPortable' } {
        $project = if ($Target -eq 'Skyline') { 'Skyline.csproj' } else { "$Target\$Target.csproj" }
        if (-not (Test-Path -LiteralPath (Join-Path $skylineRoot $project))) {
            Write-Host "$project is not in this checkout." -ForegroundColor Red
            exit 1
        }
        $succeeded = Build-Project -Project $project
    }
    { $_ -in 'JsonToolClient', 'AiConnector' } {
        # The package builds itself into the local feed (GeneratePackageOnBuild), and removes any
        # older one there, so the MCP server's floating reference ("*") can only find this one.
        # A checkout from before the package has none: its MCP server compiles SkylineTool's sources.
        $hasClientPackage = Test-Path -LiteralPath (Join-Path $skylineRoot $jsonToolClientProject)
        if (-not $hasClientPackage -and $Target -eq 'JsonToolClient') {
            Write-Host "$jsonToolClientProject is not in this checkout." -ForegroundColor Red
            exit 1
        }
        $succeeded = if ($hasClientPackage) { Build-Project -Project $jsonToolClientProject -AnyCpu } else { $true }
        if ($succeeded -and $Target -eq 'AiConnector') {
            # The connector's nested build of the MCP server does not restore. --force re-resolves
            # its floating package reference, which otherwise keeps the version it last restored.
            $succeeded = Invoke-Dotnet @('restore', $mcpServerProject, '--force', '-nologo', "-v:$Verbosity")
            if ($succeeded) {
                # No Platform: the connector projects have no x64 configuration, and the ZIP is
                # packaged from bin\<Configuration>.
                $versionProps = if ($ConnectorVersion) { @("-p:SkylineNumericVersion=$ConnectorVersion") } else { @() }
                $succeeded = Build-Project -Project $connectorProject -AnyCpu -Extra $versionProps
            }
        }
    }
    'ImageComparer' {
        foreach ($project in 'Executables\DevTools\ImageComparer\ImageComparer.csproj',
                             'Executables\DevTools\ImageComparer.Mcp\ImageComparer.Mcp.csproj') {
            if (-not (Build-Project -Project $project -AnyCpu)) { $succeeded = $false; break }
        }
    }
    'UniModCompiler' {
        $succeeded = Build-Project -Project 'Executables\DevTools\UniModCompiler\UniModCompiler.csproj' -AnyCpu
    }
    'Avalonia' {
        $avaloniaScript = Join-Path $pwizRoot 'pwiz_tools' 'SkylineAvalonia' 'build.ps1'
        if (-not (Test-Path -LiteralPath $avaloniaScript)) {
            Write-Host "This checkout has no Avalonia Skyline ($avaloniaScript)." -ForegroundColor Red
            exit 1
        }
        $avaloniaArgs = @('-NoProfile', '-File', $avaloniaScript, '-Configuration', $Configuration)
        if ($Runtime) { $avaloniaArgs += @('-Runtime', ($Runtime -join ',')) }
        if ($Package) { $avaloniaArgs += '-Package' }
        Write-Host "pwsh $($avaloniaArgs -join ' ')" -ForegroundColor Cyan
        if ($Summary) {
            & pwsh @avaloniaArgs 2>&1 | ForEach-Object { $buildOutput.Add("$_") }
        } else {
            & pwsh @avaloniaArgs
        }
        $succeeded = $LASTEXITCODE -eq 0
    }
}
$seconds = ((Get-Date) - $start).TotalSeconds.ToString('F1')

if (-not $succeeded) {
    if ($Summary) {
        $buildOutput | Where-Object { $_ -match '(^|\s)error(\s+[A-Z]+[0-9]+)?\s*:|Build FAILED|^\s*Exception|failed' } |
            Select-Object -Unique | ForEach-Object { Write-Host $_ -ForegroundColor Red }
    }
    Write-Host "`n❌ $Target FAILED in ${seconds}s" -ForegroundColor Red
    exit 1
}

Write-Host "`n✅ $Target ($Configuration) built in ${seconds}s" -ForegroundColor Green

if ($Target -eq 'AiConnector') {
    # The version actually stamped into the ZIP and the client package it carries: a timestamp only
    # says it was rebuilt.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($connectorZip)
    try {
        $reader = [System.IO.StreamReader]::new($zip.GetEntry('tool-inf/info.properties').Open())
        $zipVersion = ($reader.ReadToEnd() -split "`r?`n" | Where-Object { $_ -match '^Version\s*=' }) -replace '^Version\s*=\s*', ''
        $reader.Dispose()
    }
    finally {
        $zip.Dispose()
    }
    Write-Host "SkylineAiConnector.zip version: $zipVersion" -ForegroundColor Cyan
    if ($hasClientPackage) {
        # The highest version in the feed, which is what the server's floating reference ("*") takes
        $clientPackage = Get-ChildItem (Join-Path $skylineRoot 'bin' 'nuget') -Filter 'ProteoWizard.Skyline.JsonToolClient.*.nupkg' |
            Sort-Object { [version]($_.BaseName -replace '^ProteoWizard\.Skyline\.JsonToolClient\.', '') } -Descending |
            Select-Object -First 1
        Write-Host "JSON tool client package: $($clientPackage.Name)" -ForegroundColor Cyan
    }
}
exit 0

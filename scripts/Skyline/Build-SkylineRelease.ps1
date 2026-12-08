<#
.SYNOPSIS
    Builds a signed, official Skyline release from a release clone: clean, build, signed
    installers, installer test.

.DESCRIPTION
    The build half of a Skyline or Skyline-daily release from master (.NET 10, Inno Setup
    installers). It uploads nothing. See "Skyline-daily (beta)" in ai/docs/release-guide.md.

    Steps, each of which must exit 0:
      1. clean.bat
      2. bs.bat Release --official          (official: no "developer build" label)
      3. pwiz_tools/Skyline/Executables/Installer/build.ps1 -Official, signing with KeyLocker
      4. pwiz_tools/Skyline/Executables/Installer/Test-Installer.ps1

    The version is the commit date of HEAD (YY.N.B.DDD), so check out the commit to release
    before running. Signing needs the DigiCert KeyLocker tools and the user environment
    variables SM_HOST and SM_CLIENT_CERT_FILE; they are read from the user environment, so a
    shell opened before they were set still works. A release costs 10 signatures.

    Run it detached and capture the output (ai/docs/long-running-jobs-guide.md); a full run
    takes a few minutes on a build machine with a warm package cache.

.PARAMETER SourceRoot
    The release clone. Default: <project root>\daily.

.PARAMETER SignKeyAlias
    The KeyLocker key alias.

.PARAMETER SignCertFile
    The public certificate (.crt) of that key.

.EXAMPLE
    pwsh -File ai/scripts/Skyline/Build-SkylineRelease.ps1 > ai/.tmp/sessions/<session>/release-build.log 2>&1
#>
param(
    [string] $SourceRoot = (Join-Path (Split-Path (Split-Path (Split-Path $PSScriptRoot))) 'daily'),
    [string] $SignKeyAlias = 'key_637015839',
    [string] $SignCertFile = 'C:\KeyLocker\University of Washington (MacCoss Lab).crt'
)

$ErrorActionPreference = 'Continue'
if (-not (Test-Path (Join-Path $SourceRoot 'bs.bat'))) {
    Write-Output "Not a release clone (no bs.bat): $SourceRoot"
    exit 1
}
if (-not (Test-Path $SignCertFile)) {
    Write-Output "Signing certificate not found: $SignCertFile"
    exit 1
}
Set-Location $SourceRoot

# Claude Code's shell sets this, and with it cmd.exe cannot run clean.bat, or a nested
# "call b.bat", from the current folder by name.
Remove-Item Env:NoDefaultCurrentDirectoryInExePath -ErrorAction SilentlyContinue
# A shell that predates the KeyLocker setup lacks its PATH entries and variables.
$env:PATH = [Environment]::GetEnvironmentVariable('PATH', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('PATH', 'User')
$env:SM_HOST = [Environment]::GetEnvironmentVariable('SM_HOST', 'User')
$env:SM_CLIENT_CERT_FILE = [Environment]::GetEnvironmentVariable('SM_CLIENT_CERT_FILE', 'User')

Write-Output "Release build of $(git rev-parse --short HEAD) on $(git branch --show-current) in $SourceRoot"
if (git status --porcelain --untracked-files=no) {
    Write-Output 'The clone has uncommitted changes to tracked files. A release is built from a commit.'
    exit 1
}

$sw = [Diagnostics.Stopwatch]::StartNew()
function Step($name, [scriptblock] $body) {
    Write-Output "`n=====[ $name ]===== $(Get-Date -Format HH:mm:ss)"
    & $body
    Write-Output "=====[ $name exit $LASTEXITCODE ]===== elapsed $([int]$sw.Elapsed.TotalMinutes) min"
    if ($LASTEXITCODE -ne 0) { Write-Output "RELEASE BUILD FAILED at $name"; exit 1 }
}
$installer = 'pwiz_tools/Skyline/Executables/Installer'
Step 'clean.bat'                         { cmd /c clean.bat 2>&1 | Select-Object -Last 5 }
Step 'build (bs.bat Release --official)' { cmd /c bs.bat Release --official 2>&1 }
Step 'installer build.ps1 (signed)'      { pwsh -NoProfile -File "$installer/build.ps1" -Official -SignKeyAlias $SignKeyAlias -SignCertFile $SignCertFile 2>&1 }
Step 'Test-Installer.ps1'                { pwsh -NoProfile -File "$installer/Test-Installer.ps1" 2>&1 }
Write-Output "`nRELEASE BUILD SUCCEEDED in $([int]$sw.Elapsed.TotalMinutes) min"
Write-Output "Installers and zips: $(Join-Path $SourceRoot 'pwiz_tools\Skyline\bin\installer')"

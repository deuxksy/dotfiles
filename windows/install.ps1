#Requires -Version 7.0
<#
.SYNOPSIS
Windows dotfiles bootstrap entrypoint using chezmoi (ava, kyolim).
.EXAMPLE
pwsh -NoProfile -File windows/install.ps1 -HostName ava -DryRun
pwsh -NoProfile -File windows/install.ps1 -HostName ava
pwsh -NoProfile -File windows/install.ps1 -Restore "$env:USERPROFILE\.local\state\dotfiles-backups\<backup>"
#>
[CmdletBinding()]
param(
    [ValidateSet("ava", "kyolim")]
    [string]$HostName,

    [switch]$DryRun,

    [string]$Restore,

    [string]$HomeDir,

    [string]$ConfigFile,

    [string]$PersistentState,

    [string]$CacheDir,

    [string]$ChezmoiBin = "chezmoi"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Worker = Join-Path $RepoRoot "scripts\windows-dotfiles.ps1"

# Machines whose hostname differs from their host name. scripts/windows-dotfiles.ps1 and
# chezmoi/.chezmoi.toml.tmpl read the same file.
$HostAliasesPath = Join-Path $RepoRoot "chezmoi\.chezmoitemplates\host-aliases.json"
$HostAliases = if (Test-Path -LiteralPath $HostAliasesPath) {
    Get-Content -LiteralPath $HostAliasesPath -Raw | ConvertFrom-Json -AsHashtable
} else {
    @{}
}

$CurrentHost = if ($env:TEST_HOST) {
    $env:TEST_HOST.ToLowerInvariant()
} else {
    ([System.Net.Dns]::GetHostName()).ToLowerInvariant()
}
if ($HostAliases.Contains($CurrentHost)) { $CurrentHost = $HostAliases[$CurrentHost] }

if ($Restore) {
    $restoreArgs = @{ Restore = $Restore }
    if ($HomeDir) { $restoreArgs.HomeDir = $HomeDir }
    & $Worker @restoreArgs
    exit 0
}

if (-not $HostName) {
    if ($CurrentHost -notin @("ava", "kyolim")) {
        throw "Unsupported Windows host '$CurrentHost'. Specify -HostName ava or kyolim on the matching host."
    }
    $HostName = $CurrentHost
}

if ($CurrentHost -ne $HostName) {
    throw "$HostName bootstrap requires the $HostName host (current: $CurrentHost)"
}

if ($DryRun) {
    if (-not (Get-Command $ChezmoiBin -ErrorAction SilentlyContinue)) {
        throw "$HostName dry-run requires chezmoi in PATH"
    }
} else {
    if (-not (Get-Command $ChezmoiBin -ErrorAction SilentlyContinue)) {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
            throw "chezmoi not found and winget is unavailable. Install chezmoi manually first."
        }
        Write-Host "==> Installing chezmoi via winget..."
        winget install --id twpayne.chezmoi --exact --source winget --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            throw "winget install twpayne.chezmoi failed with exit code $LASTEXITCODE"
        }
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    }
}

$workerArgs = @{
    HostName   = $HostName
    ChezmoiBin = $ChezmoiBin
}
if ($DryRun) { $workerArgs.DryRun = $true }
if ($HomeDir) { $workerArgs.HomeDir = $HomeDir }
if ($ConfigFile) { $workerArgs.ConfigFile = $ConfigFile }
if ($PersistentState) { $workerArgs.PersistentState = $PersistentState }
if ($CacheDir) { $workerArgs.CacheDir = $CacheDir }

& $Worker @workerArgs

if (-not $DryRun) {
    # Ensure chezmoi config file exists for daily `chezmoi --source ./chezmoi` usage
    $initArgs = @("-S", (Join-Path $RepoRoot "chezmoi"))
    if ($HomeDir) { $initArgs += @("-D", $HomeDir) }
    if ($ConfigFile) { $initArgs += @("-c", $ConfigFile) }
    if ($PersistentState) { $initArgs += @("--persistent-state", $PersistentState) }
    if ($CacheDir) { $initArgs += @("--cache", $CacheDir) }
    $initArgs += @("--override-data", (@{ host = $HostName } | ConvertTo-Json -Compress), "init")
    & $ChezmoiBin @initArgs | Out-Null
}

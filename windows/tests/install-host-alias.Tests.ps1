$ErrorActionPreference = "Stop"

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$install = Join-Path $repoRoot "windows\install.ps1"

function Invoke-InstallError([string]$TestHost, [string]$HostName) {
    $sandbox = Join-Path ([System.IO.Path]::GetTempPath()) ("install-host-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $sandbox -Force | Out-Null
    $err = $null
    try {
        $env:TEST_HOST = $TestHost
        $params = @{
            DryRun          = $true
            HomeDir         = $sandbox
            ConfigFile      = "$sandbox\chezmoi.toml"
            PersistentState = "$sandbox\state.boltdb"
            CacheDir        = "$sandbox\cache"
            ChezmoiBin      = "nonexistent-chezmoi-bin-xyz"
        }
        if ($HostName) { $params.HostName = $HostName }
        try {
            & $install @params | Out-Null
        } catch {
            $err = $_.Exception.Message
        }
    } finally {
        Remove-Item Env:TEST_HOST -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
    }
    return $err
}

Describe "windows install.ps1 - hostname alias" {
    It "accepts an aliased hostname for its host when -HostName is given" {
        $err = Invoke-InstallError "crong" "kyolim"
        if ($err -notmatch "kyolim dry-run requires chezmoi in PATH") { throw "crong은 kyolim으로 인정되어야 합니다: $err" }
    }
    It "resolves an aliased hostname to its host when -HostName is omitted" {
        $err = Invoke-InstallError "crong" ""
        if ($err -notmatch "kyolim dry-run requires chezmoi in PATH") { throw "hostname crong은 기본 host kyolim으로 풀려야 합니다: $err" }
    }
    It "still rejects a hostname that is neither a host nor an alias" {
        $err = Invoke-InstallError "wrong-host" "kyolim"
        if ($err -notmatch "kyolim bootstrap requires the kyolim host") { throw "알 수 없는 hostname은 거부되어야 합니다: $err" }
    }
    It "does not let an aliased hostname run another host" {
        $err = Invoke-InstallError "crong" "ava"
        if ($err -notmatch "ava bootstrap requires the ava host") { throw "alias host는 다른 host로 실행될 수 없습니다: $err" }
    }
}

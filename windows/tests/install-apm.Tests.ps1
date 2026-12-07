$ErrorActionPreference = "Stop"

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$installPath = Join-Path $repoRoot "windows\install.ps1"
$workerPath = Join-Path $repoRoot "scripts\windows-dotfiles.ps1"
$installContent = Get-Content $installPath -Raw
$workerContent = Get-Content $workerPath -Raw

function Assert-Contains {
    param([string]$Text, [string]$Expected, [string]$Message)
    if (-not $Text.Contains($Expected)) { throw $Message }
}

Describe "windows/install.ps1 - chezmoi & apm policy" {
    It "delegates deployment to scripts/windows-dotfiles.ps1" {
        Assert-Contains $installContent 'scripts\windows-dotfiles.ps1' "install.ps1은 scripts\windows-dotfiles.ps1을 호출해야 합니다"
    }
    It "installs chezmoi via winget when missing" {
        Assert-Contains $installContent 'twpayne.chezmoi' "chezmoi 미설치 시 winget twpayne.chezmoi 설치 경로가 있어야 합니다"
    }
    It "does not auto-run apm install -g and preserves local apm.lock.yaml" {
        if ($installContent.Contains('apm install -g')) {
            throw "Windows chezmoi 전환 후 install.ps1은 apm install -g를 자동 실행하면 안 됩니다"
        }
        Assert-Contains $workerContent '.apm/apm.lock.yaml' "로컬 apm.lock.yaml 보존 정책이 있어야 합니다"
    }
    It "chezmoi apm templates exist as Source of Truth" {
        if (-not (Test-Path (Join-Path $repoRoot "chezmoi\dot_apm\apm.yml.tmpl"))) {
            throw "chezmoi/dot_apm/apm.yml.tmpl이 존재해야 합니다"
        }
        if (-not (Test-Path (Join-Path $repoRoot "chezmoi\dot_apm\apm.lock.yaml.tmpl"))) {
            throw "chezmoi/dot_apm/apm.lock.yaml.tmpl이 존재해야 합니다"
        }
    }
}

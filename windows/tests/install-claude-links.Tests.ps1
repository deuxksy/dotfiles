$ErrorActionPreference = "Stop"

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$installContent = Get-Content (Join-Path $repoRoot "windows\install.ps1") -Raw
$chezmoiSettingsLocal = Join-Path $repoRoot "chezmoi\dot_claude\settings.local.json"
$windowsSettingsLocal = Join-Path $repoRoot "windows\.claude\settings.local.json"

Describe "windows Claude settings - chezmoi migration" {
    It "manages Windows settings.local.json in chezmoi source" {
        if (-not (Test-Path $chezmoiSettingsLocal)) {
            throw "chezmoi/dot_claude/settings.local.json이 존재해야 합니다"
        }
        $a = [System.IO.File]::ReadAllBytes($chezmoiSettingsLocal)
        $b = [System.IO.File]::ReadAllBytes($windowsSettingsLocal)
        if ($a.Length -ne $b.Length) {
            throw "chezmoi/dot_claude/settings.local.json은 windows/.claude/settings.local.json과 일치해야 합니다"
        }
    }
    It "does not symlink base/.claude/settings.json or base/.claude/settings.local.json" {
        if ($installContent.Contains('base\.claude\settings.json') -or $installContent.Contains('base\.claude\settings.local.json')) {
            throw "install.ps1은 base/.claude/settings*.json 심볼릭 링크를 생성하면 안 됩니다"
        }
    }
}

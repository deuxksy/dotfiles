$ErrorActionPreference = "Stop"

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$workerContent = Get-Content (Join-Path $repoRoot "scripts\windows-dotfiles.ps1") -Raw
$ignoreContent = Get-Content (Join-Path $repoRoot "chezmoi\.chezmoiignore") -Raw

Describe "windows Gemini & Antigravity settings - chezmoi migration" {
    It "rejects whole .gemini Junction via Linked parent directory guard" {
        if (-not $workerContent.Contains('Linked parent directory:')) {
            throw "windows-dotfiles.ps1에 상위 디렉터리 링크 차단 검사가 필요합니다"
        }
        if ($workerContent.Contains('".gemini"')) {
            throw ".gemini 전체 디렉터리는 허용된 접힌 Junction 목록에 들어가면 안 됩니다"
        }
    }
    It "preserves local antigravity-cli/settings.json and provides Windows template" {
        if (-not $workerContent.Contains('.gemini/antigravity-cli/settings.json')) {
            throw "로컬 antigravity-cli/settings.json 보존 정책이 필요합니다"
        }
        if (-not (Test-Path (Join-Path $repoRoot "chezmoi\dot_gemini\antigravity-cli\private_settings.json.tmpl"))) {
            throw "chezmoi/dot_gemini/antigravity-cli/private_settings.json.tmpl이 존재해야 합니다"
        }
    }
    It "excludes AppData and Windows settings.local.json on non-Windows hosts" {
        if (-not $ignoreContent.Contains('AppData') -or -not $ignoreContent.Contains('.claude/settings.local.json')) {
            throw ".chezmoiignore에 AppData 및 .claude/settings.local.json 격리 규칙이 필요합니다"
        }
    }
}

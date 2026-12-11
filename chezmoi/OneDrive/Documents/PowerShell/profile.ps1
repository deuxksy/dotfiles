# Environment Variables
$env:CUSTOM_AI_PROVIDER = "openai_compatible"
$env:OPENAI_API_BASE = "http://ai"
# $env:OPENAI_API_BASE = "https://api.z.ai/api/coding/paas/v4"
$env:HOLMES_MODEL = "glm-5.1"

# PSReadLine 2.4.5 NullReferenceException workaround for PS 7.6.0
$global:__OriginalErrorAction = $ErrorActionPreference
$ErrorActionPreference = 'SilentlyContinue'

# [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# $OutputEncoding = [System.Text.Encoding]::UTF8

# mise가 설치되어 있을 때만 활성화
if (Get-Command mise -ErrorAction SilentlyContinue) {
    mise activate pwsh | Out-String | Invoke-Expression
}

# ~/.key는 sops 암호문이다. POSIX .zshrc의 eval "$(sops -d ~/.key)"와 같은 역할.
# secret을 코드로 실행하지 않기 위해 Invoke-Expression 대신 KEY=VALUE를 파싱한다.
if (-not $env:SOPS_AGE_KEY_FILE) { $env:SOPS_AGE_KEY_FILE = "$HOME/.config/sops/age/keys.txt" }
if ((Test-Path "$HOME/.key") -and (Get-Command sops -ErrorAction SilentlyContinue)) {
    $sopsKeyLines = sops -d "$HOME/.key" 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "~/.key 복호화 실패 - sops age key(SOPS_AGE_KEY_FILE)와 ~/.key를 확인한다"
    } else {
        foreach ($sopsKeyLine in $sopsKeyLines) {
            if ($sopsKeyLine -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
                Set-Item -Path "Env:$($Matches[1])" -Value $Matches[2]
            }
        }
    }
}

# PATH 설정 (pnpm 이 설치되어 있을 때만)
if (Get-Command pnpm -ErrorAction SilentlyContinue) {
    $env:PATH = "$env:LOCALAPPDATA\pnpm;$env:PATH"
}

if (Get-Command nvim -ErrorAction SilentlyContinue) {
    function vi { nvim @args }
    function vim { nvim @args }
}

# eza가 설치되어 있으면 ll/lt 오버라이드 (없으면 Chris Titus 원본 ll 사용)
if (Get-Command eza -ErrorAction SilentlyContinue) {
    function ll { eza -lhF --icons --git --octal-permissions --group-directories-first --time-style=long-iso $args }
    function lt { eza --tree --level=2 --icons --git $args }
}

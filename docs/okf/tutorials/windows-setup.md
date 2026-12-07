# Windows Dotfiles Setup (chezmoi)

Windows 호스트(`ava`, `kyolim`)는 저장소 루트의 `chezmoi/`를 단일 소스로 사용하며, `windows/install.ps1`과 `scripts/windows-dotfiles.ps1`로 기존 심볼릭 링크·Junction을 안전하게 일반 파일/디렉터리로 전환합니다.

## 사전 요구사항

### 필수 도구

- [chezmoi](https://www.chezmoi.io/) (`winget install --id twpayne.chezmoi` — 미설치 시 `windows/install.ps1`이 자동 설치)
- [PowerShell 7 (`pwsh`)](https://github.com/PowerShell/PowerShell)
- [mise](https://github.com/jdx/mise) - 런타임 버전 관리
- [Neovim](https://neovim.io/) - 텍스트 에디터
- [Git](https://git-scm.com/) - 버전 관리

### mise로 Node.js 및 도구 설치

```powershell
mise use node@lts
```

### pnpm 활성화 (corepack 사용)

```powershell
corepack enable
corepack prepare pnpm@latest --activate
pnpm setup
```

### mcp-hub 설치

```powershell
pnpm install -g mcp-hub@latest
```

## 환경변수 설정

Neovim 플러그인(MCP Hub, CodeCompanion 등)에서 사용하는 API Key를 환경변수로 등록합니다.

```powershell
# User scope 환경변수 등록
$apiKey = "YOUR_API_KEY_HERE"
[System.Environment]::SetEnvironmentVariable("ANTHROPIC_API_KEY", $apiKey, "User")
[System.Environment]::SetEnvironmentVariable("Z_AI_API_KEY", $apiKey, "User")
[System.Environment]::SetEnvironmentVariable("BRAVE_API_KEY", $apiKey, "User")
[System.Environment]::SetEnvironmentVariable("CONTEXT7_API_KEY", $apiKey, "User")
[System.Environment]::SetEnvironmentVariable("WAKATIME_API_KEY", "YOUR_WAKATIME_KEY", "User")
```

> 환경변수 등록 후 **터미널을 재시작**해야 적용됩니다.

## 설치 및 전환 (`windows/install.ps1`)

설치·전환·복구, 일상 운영, apm 실행 방식은 [Chezmoi Usage Guide](../how-to/chezmoi-usage.md)의 Windows 절을 따릅니다.

## Neovim 초기 실행

설치 후 Neovim을 실행하면 Lazy.nvim이 자동으로 플러그인을 설치합니다.

```powershell
nvim
```

첫 실행 시 `:Lazy sync`를 수동으로 실행하면 모든 플러그인이 설치됩니다.

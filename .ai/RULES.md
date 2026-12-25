# AI Project Rules

Cross-platform dotfiles managed by chezmoi (eve, axiom, girl, walle, ava, kyolim 전환 경로, auxo는 `pi` 프로필) and GNU Stow, with sops encryption. Hosts/Hardware/Install → [README.md](../README.md)

## Hosts

| Host | OS | Role | 패키지 관리 |
| :--- | :--- | :--- | :--- |
| axiom | macOS | 개발/일상 | Brewfile |
| eve | macOS | 개발/일상 | Brewfile |
| girl | SteamOS | 게임/개발 | mise |
| auxo | Debian 13 (Raspberry Pi 3 Model B) | 휴대용 헤드리스 서버 | chezmoi `pi` 프로필 |
| walle | Proxmox (Debian) | Homelab 서버 (K8s, VM) | chezmoi 홈·시스템 SSH |
| ava | Windows 10 (Surface Pro 6) | SSH 클라이언트 | chezmoi, pwsh |
| kyolim | Windows 11 (Zenbook 14), hostname `crong` | 개발/일상 | chezmoi, pwsh |
| arv | OpenWrt (GL-MT3000) | 라우터 | - |
| steward | OpenWrt (GL-MT2500) | 라우터 | - |
| pad | iPadOS (iPad Pro 12.9) | 미디어 소비/원격접속 | - |

## Commands

```bash
# 1커맨드 bootstrap (auxo: stow + apm install -g, brew가 있으면 brew bundle)
# eve·axiom: chezmoi + brew bundle / girl·walle: chezmoi
./install.sh eve   # eve | axiom | girl | auxo | walle

# 패키지 배포 (호스트에 맞게 선택)
./install.sh eve --dry-run   # eve 홈은 chezmoi로 배포
./install.sh axiom --dry-run # axiom 홈 전환 사전 점검
./install.sh girl --dry-run  # girl 홈 전환 사전 점검
pwsh -NoProfile -File windows/install.ps1 -DryRun   # Windows (ava/kyolim) chezmoi 점검
pwsh -NoProfile -File windows/install.ps1           # Windows (ava/kyolim) chezmoi 배포
./install.sh walle --dry-run # Proxmox 홈 배포 점검
# auxo 실기기는 chezmoi pi 프로필 사용. install.sh auxo는 이전 Stow 경로

# Brewfile 설치 (stow 호스트 전용. chezmoi 호스트는 install.sh가 `brew bundle --file ~/.homebrew/Brewfile`을 실행)
brew bundle -g

# 기존 파일을 stow 패키지로 가져오기 (stow 호스트 전용 — chezmoi 호스트에서는 chezmoi 일반 파일과 충돌)
stow --adopt -t ~ base
stow --no-folding -t ~ base  # Git symlink 깨짐 방지

# secrets 복호화
eval "$(sops -d ~/.key)"

# walle (Proxmox) — 홈 배포
./install.sh walle

# Git hooks 설치
git config core.hooksPath .githooks

# mise tasks (검증 / 진단 / 복구)
mise run verify           # lint:shell + lint:secrets + stow:check + test:windows + test:chezmoi-{windows,eve,axiom,girl}
mise run doctor           # hooksPath, chezmoi/stow 배포 파일, sops, 필수 바이너리 점검
mise run sops:check       # ~/.key 복호화 점검
mise run hooks:install    # git config core.hooksPath .githooks
mise run apm:repair       # chezmoi 호스트: chezmoi status / stow 호스트: ~/.apm/apm.yml symlink 복구 + lock 이관
```

## Key Files (axiom/macOS)

- `axiom/.homebrew/Brewfile` — 전환 이전의 macOS 패키지 정의. 현재 배포 원본은 `chezmoi/`의 axiom Brewfile 템플릿이다.

## Key Files (girl/SteamOS)

- `girl/Brewfile` — 전환 이전의 SteamOS 패키지 정의. 현재 배포 원본은 `chezmoi/Brewfile`이다 (`stow`를 `chezmoi`로 교체).

## Key Files (eve/macOS)

- `chezmoi/private_Library/LaunchAgents/local.untether.plist.tmpl` — untether(Telegram ↔ Claude Code bridge) LaunchAgent 상시 구동 (eve·axiom 배포 원본, 호스트별 본문은 `chezmoi/.chezmoitemplates/<host>/Library/LaunchAgents/`). `eve/` 사본은 전환 이전 동결본. [사용 가이드](../docs/okf/how-to/2026-12-06-untether-launchagent-setup.md)

## Key Files (base — 이전 Stow 공통 구성)

- `base/.apm/` — 전환 이전 apm user-global manifest·lock 동결 사본 (AI agent layer: `targets: [claude, codex]`, MCP 포함). 배포 원본은 `chezmoi/dot_apm/`이다. 설계: docs/okf/explanation/2026-09-27-apm-agent-layer-design.md
- `base/.config/claude/managed-settings.json` — Claude Code managed settings(권한 rule + provider 무관 토글). 시스템 경로 `/Library/Application Support/ClaudeCode/managed-settings.json`이 symlink로 가리킴. provider 설정(token·base URL·모델 매핑)은 `~/.claude/settings.json`의 `env` 블록에 둔다
- `base/.claude/rules/`에 6개 규칙 파일 (00~05) — profile, operations, verification, coding, documentation, multi-agent. `chezmoi/`에도 있는 파일은 동결 사본 — 수정은 아래 `chezmoi/` 절의 사본에만 한다
- `base/CLAUDE.md`, `base/.claude/CLAUDE.md`는 각각 `~/CLAUDE.md`, `~/.claude/CLAUDE.md`로 Stow 배포(stow 호스트). chezmoi 호스트는 내용이 같은 `chezmoi/CLAUDE.md`, `chezmoi/dot_claude/CLAUDE.md`가 배포한다
- `base/.gemini/rules/`에 6개 규칙 파일 (00~05) — Gemini 공통 규칙
- `base/.gemini/antigravity-cli/settings.json` — Antigravity CLI 설정

## Key Files (Codex — stow 호스트, `base/.codex/`)

- `base/.codex/AGENTS.md` — Codex 에이전트 오케스트레이션 설정(동결 사본, oh-my-codex 본문 포함). chezmoi 호스트 배포본 `chezmoi/dot_codex/AGENTS.md`와 내용이 다르다
- `base/.codex/rules/default.rules` — Codex 승인 기록(execpolicy). 00~05 규칙 파일은 없음

## Key Files (chezmoi)

- eve, axiom, girl, walle, ava, kyolim 홈의 배포 원본은 `chezmoi/`다(auxo는 `pi` 프로필). POSIX 호스트에서는 `./install.sh <host> --dry-run`으로 점검하고 `./install.sh <host>`로 적용하며, Windows 호스트(`ava`, `kyolim`)에서는 `pwsh -NoProfile -File windows/install.ps1 -DryRun` / `windows/install.ps1`로 적용한다. 복구에는 생성된 백업을 사용한다. 시스템 Claude 설정 링크는 기존 base 파일을 참조한다.
- 공통 파일과 호스트별 템플릿이 같은 `chezmoi/` 소스에 있다. 예를 들어 `dot_tmux.conf`는 공통 원본이고, `dot_zshrc.tmpl`은 호스트에 맞는 `.chezmoitemplates/` 원본을 읽는다. Windows Neovim(`AppData/Local/nvim/`)은 `dot_config/nvim/` 원본을 템플릿으로 참조해 일반 파일로 배포한다.
- `axiom`, `eve`, `girl`, `walle`, `ava`, `kyolim`의 chezmoi 배포에서는 `apm install -g`를 자동으로 호출하지 않는다 (`girl`·`walle`·Windows는 `brew bundle`도 건너뛴다).
- `chezmoi/` — Claude, Codex, Antigravity, apm의 Source of Truth. [사용 가이드](../docs/okf/how-to/chezmoi-usage.md)
  - rule·설정은 이 디렉토리 사본에만 수정한다. `base/`의 같은 파일은 stow 배포 중인 호스트용 동결 사본이다 (2026-12-06 결정)
  - 배포는 경로 한정 `chezmoi --source ./chezmoi apply <path>` — 전체 `apply`는 agy 등이 로컬에서 갱신한 파일을 덮어쓴다
  - `.codex/rules/default.rules`는 호스트별 승인 기록이라 관리 제외 (`chezmoi/.chezmoiignore`)
- `chezmoi/OneDrive/Documents/` — ava·kyolim PowerShell profile 원본. `$PROFILE`이 OneDrive Known Folder redirect로 `%USERPROFILE%\OneDrive\Documents\`에 있다. pwsh 7과 Windows PowerShell 5.1은 `PowerShell/Microsoft.PowerShell_profile.ps1` 단일 원본을 공유하고(5.1은 `include` template), `PowerShell/profile.ps1`은 기동 때 `sops -d ~/.key`를 파싱해 secret env 변수를 채운다. [설계](../docs/superpowers/specs/2026-12-10-windows-powershell-profile-design.md)
- `chezmoi/.chezmoitemplates/windows/.key` — Windows용 secret 원본 (sops 암호문). `private_dot_key.tmpl`이 `ava`, `kyolim`에서 `include`한다.

## Key Files (Windows — kyolim, ava)

- `windows/install.ps1` + `scripts/windows-dotfiles.ps1` — Windows chezmoi 배포·백업·복구 진입점 (`AppData/Local/nvim`, AI/도구 설정, PowerShell profile을 일반 파일로 배포, 관리자 권한 불필요)
- `windows/`, `kyolim/`, `ava/` — chezmoi 전환 이전 Windows 동결 사본 (`windows/tests/`는 회귀 테스트 유지)
- `tests/chezmoi-windows.ps1` — Windows (`ava`, `kyolim`) chezmoi 렌더링·이전·복구 격리 회귀 테스트
- `chezmoi/.chezmoitemplates/host-aliases.json` — hostname이 논리 host 이름과 다른 머신의 대응 (`crong` → `kyolim`, `auxo` → `pi`). `windows/install.ps1`, `scripts/windows-dotfiles.ps1`, `chezmoi/.chezmoi.toml.tmpl`이 같은 파일을 읽는다

## Gotchas

- `CLAUDE.md`, `GEMINI.md`는 `@.ai/RULES.md` import 파일, `AGENTS.md`는 instruction 참조, `.github/copilot-instructions.md`는 symlink → 공통 AI 설정은 이 파일(`.ai/RULES.md`)에서만 수정
- `base/`·`chezmoi/`·`windows/` 밑의 `CLAUDE.md`·`GEMINI.md`·`AGENTS.md`·`rules/`는 홈 배포 원본이지 이 repo의 workspace instruction이 아니다. Claude Code는 해당 subtree 파일을 읽을 때 중복 로드하고 `windows/.claude/**`는 stale 동결 사본이다 — workspace rule은 `.ai/RULES.md`와 root 3개 파일만 따른다
- `.sops.yaml`로 age 키 관리, `~/.key`는 sops 암호화됨 (원본: 호스트별 `<host>/.key`)
- `.githooks/`에 커스텀 Git hooks, `.gitleaks.toml`로 시크릿 스캔
- stow 호스트(auxo) 한정 — `stow --no-folding` 필수: Git은 symlink 디렉토리 내 파일 변경을 추적하지 않음
- `stow` 충돌 시 기존 파일을 백업 후 제거, 또는 `--adopt` 사용
- 구형 도구(`~/.gitconfig`, `~/.bashrc`)는 XDG 미지원 → `stow --adopt` 시 충돌 포인트. 신규 CLI는 `~/.config/<app>/` 우선 (basedir 0.8)
- walle 시스템 SSH는 root 소유 chezmoi 원본에서 drop-in만 적용하고 `sshd -t`로 검증한다. sudoers는 수동 관리한다. 절차는 [chezmoi 사용 가이드](../docs/okf/how-to/chezmoi-usage.md#walle-홈과-ssh-설정)를 참조한다.
- Brewfile 배포 원본: macOS(eve·axiom)은 `chezmoi/dot_homebrew/Brewfile.tmpl`이 `chezmoi/.chezmoitemplates/<host>/.homebrew/Brewfile`을 읽고, girl은 `chezmoi/Brewfile`. `axiom/.homebrew/Brewfile`, `eve/.homebrew/Brewfile`은 전환 이전 동결 사본
- `chezmoi/dot_claude/private_dot_omc/hud-config.json` — OMC HUD 설정 (chezmoi 호스트는 일반 파일로 배포, `base/.claude/.omc/` 사본은 stow 호스트용)
- hermes-agent: built-in `anthropic` provider는 `ANTHROPIC_BASE_URL` 무시 — `custom_providers` + `api_mode: anthropic_messages` 필수 (Tailscale Aperture 등 프록시 사용 시)
- Windows 호스트(ava, kyolim)는 `chezmoi/` 단일 소스 + `pwsh` 기반 배포(`windows/install.ps1` + `scripts/windows-dotfiles.ps1`) — stow 미사용
- Windows에서 .ps1 실행은 `pwsh` 사용 — powershell.exe(PS 5.1)은 UTF-8 no-BOM 한글 파일을 ANSI로 오독해 파싱 실패
- ava·kyolim의 `$PROFILE`은 OneDrive로 redirect된 `%USERPROFILE%\OneDrive\Documents\{PowerShell,WindowsPowerShell}`에 있다. 두 머신이 OneDrive로 같은 파일을 공유하므로 profile 원본에 host 조건부 분기를 넣지 않는다. omp-manager·`Update-Profile`이 `$PROFILE`을 직접 고치면 apply가 `Preserve local change`로 막힌다 → `chezmoi re-add`로 원본에 반영하거나 되돌린다
- OneDrive로 redirect된 폴더의 항목은 모두 `ReparsePoint` attribute를 갖는다(`LinkType`은 비어 있음). `scripts/windows-dotfiles.ps1`의 link 판정은 bit와 `LinkType`을 함께 본다 — bit만 보면 OneDrive 경로를 legacy link로 오판해 `Linked parent directory`로 멈춘다
- `chezmoi --source ./chezmoi`의 경로 argument는 cwd 기준이다 — 저장소 안에서 실행할 때는 대상을 절대 경로로 넘긴다
- OpenWrt 라우터(arv, steward)의 네트워크 구성은 [인프라 문서](../docs/okf/reference/infrastructure.md) 참조. 라우터에는 Stow 미사용
- apm CLI가 manifest 쓰기 시 `~/.apm/apm.yml` symlink를 rename으로 교체할 수 있음(stow 호스트) → `rm -f ~/.apm/apm.yml && stow --no-folding -R -t ~ base` 복구 후 lock도 repo 이관(commit 필요). chezmoi 호스트는 `~/.apm/apm.yml`이 일반 파일이라 이 복구를 쓰지 않는다 — `mise run apm:repair`가 호스트별로 분기한다
- apm MCP config 변경은 기존 엔트리 제거 후 재설치 필요 (동일 이름 갱신 안 됨)
- untether는 token당 1 instance — foreground로 띄우기 전에 `launchctl unload ~/Library/LaunchAgents/local.untether.plist`. eve는 auto-login이 꺼져 있어 재부팅 후 로그인해야 시작된다
- ai-agent-skill repo는 plugin.json이 SoT — apm.yml 두지 않음 (gstack/bun-bull transitive 사고 방지)
- apm은 지원 primitive(skills·MCP·hooks·agents·plugin collection) 전부 사용 — 공통은 apm 단일 경로, LSP는 apm 경로 부재(registry·문법 무관측)로 plugin 유지(pyright/gopls-lsp)
- Claude Code 설정은 둘만 관리: managed settings(`base/.config/claude/managed-settings.json` — 권한 rule·provider 무관 토글)과 user settings(`~/.claude/settings.json` — provider `env`·hooks). Claude Code 지원 기능만 쓴다 — 자체 provider 로더·프로파일(`claude-profile`, `profiles/*.env.sops`)이나 project `.claude/settings.json`을 다시 만들지 않는다 (2026-11-28 제거)
- eve, axiom, girl에서는 chezmoi가 배치한 일반 파일과 `stow base <host>`가 충돌한다. 개별 설정은 위 chezmoi 절의 경로 한정 `apply`로 배포한다.

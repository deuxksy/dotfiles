# OKF (Open Knowledge Format) Documentation Hub

이 허브는 dotfiles 프로젝트의 세부 구현 가이드 및 아키텍처·설계 문서를 디아탁시스(Diátaxis) 4분면 체계로 관리하는 서브 허브입니다.

## 🧭 Diátaxis 문서 인덱스

### 🟢 Tutorials (시작하기)
- [Windows Dotfiles Setup](tutorials/windows-setup.md) - Windows(`ava`·`kyolim`) 사전 준비·환경변수, 설치 진입, Neovim 첫 실행

### 🟡 How-To Guides (사용 및 조치)
- [chezmoi 사용 가이드](./how-to/chezmoi-usage.md) - 설정 변경 미리보기, 적용 및 역반영
- [GNU Stow 사용 가이드](./how-to/stow-usage.md) - `walle`·`auxo`·`bazzite` Stow 배포, adopt 및 복구 절차
- [Bazzite Fcitx5 Setup](how-to/bazzite-fcitx5-hangul-setup.md) - Bazzite KDE Wayland 환경 Fcitx5 한글 입력기 설정
- [NixOS Fcitx5 Setup](how-to/fcitx5-wayland-kde.md) - NixOS KDE Wayland 환경 Fcitx5 한글 입력기 설정
- [ttyd LaunchAgent Setup](how-to/ttyd-brew-launchagent-setup.md) - macOS ttyd brew 설치 및 LaunchAgent 상시 실행, Tailscale 접속
- [WebSSH2 OrbStack Setup](how-to/2026-11-06-webssh2-orbstack-setup.md) - axiom OrbStack WebSSH2 SSH 게이트웨이 구축 및 웹폰트 적용
- [Project Optional MCP·plugin](how-to/2026-11-14-project-optional-mcp-plugin.md) - 프로젝트별 선택적 MCP·plugin snippet 카탈로그
- [untether LaunchAgent Setup](how-to/2026-12-06-untether-launchagent-setup.md) - eve에서 untether(Telegram ↔ Claude Code bridge)를 LaunchAgent로 상시 실행

### 🟣 Explanation (설계 및 개념)
- [GNU Stow Structure Design](explanation/2026-03-03-stow-structure-design.md) - multi-host Stow 패키지 레이아웃 설계 문서
- [sops Key Encryption Design](explanation/2026-04-03-sops-key-encryption-design.md) - sops/age 기반 시크릿 관리 구조 설계 문서
- [Desktop Terminal Stack](explanation/desktop.md) - WezTerm+tmux+Neovim 통합 환경 아키텍처
- [apm Agent Layer Design](explanation/2026-09-27-apm-agent-layer-design.md) - apm 기반 AI agent toolchain 공통화·자동화 설계 문서

### 🔵 Reference (참조 정보)
- [인프라 구성](./reference/infrastructure.md) - 하드웨어 사양과 네트워크 토폴로지
- [AI Agent 4-Layer 표준 및 의존성 인벤토리](reference/ai-agent-dependencies.md) - Skill·Hook·MCP·LSP 필수/옵션 기준 및 채널 분리

---
*설치를 처음 진행한다면 [루트 설치 가이드](../../README.md#install)를 참고하세요.*

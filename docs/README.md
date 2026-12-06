# Dotfiles Documentation Hub

이 서브 허브는 dotfiles 프로젝트의 세부 설계 문서, 가이드 및 플랫폼별 문서를 디아탁시스(Diátaxis) 4분면 체계로 안내합니다.

## 📂 디렉터리 구조

- `okf/`: Open Knowledge Format 기술 문서 허브 ([okf/README.md](okf/README.md))
- `superpowers/`: AI 에이전트 내부 명세 및 작업 계획 (일반 문서 인덱스 제외)

---

## 🧭 Diátaxis 4분면 문서 인덱스

### 🟢 Tutorials (시작하기)
- [Root Install Guide](../README.md#install) - 호스트별 chezmoi·Stow 배포 및 패키지 설치
- [Windows Setup Guide](../windows/README.md) - Windows 환경 PowerShell 배포 및 테스트

### 🟡 How-To Guides (사용 및 조치)
- [Chezmoi Usage Guide](okf/how-to/chezmoi-usage.md) - `chezmoi` 초기화, 적용(`apply`), 역반영(`re-add`) 및 주요 명령어
- [GNU Stow Usage Guide](okf/how-to/stow-usage.md) - `walle`·`auxo`·`bazzite` Stow 배포, adopt 및 복구 절차
- [sops Key Encryption Plan](okf/how-to/2026-04-03-sops-key-encryption-implementation.md) - sops/age 암호화 키 적용 및 복호화 절차
- [NixOS Fcitx5 Setup](okf/how-to/fcitx5-wayland-kde.md) - NixOS KDE Wayland 환경 Fcitx5 한글 입력기 설정
- [Bazzite Fcitx5 Setup](okf/how-to/bazzite-fcitx5-hangul-setup.md) - Bazzite KDE Wayland 환경 Fcitx5 한글 입력기 설정
- [ttyd LaunchAgent Setup](okf/how-to/ttyd-brew-launchagent-setup.md) - macOS ttyd brew 설치 및 LaunchAgent 상시 실행, Tailscale 접속
- [WebSSH2 OrbStack Setup](okf/how-to/2026-11-06-webssh2-orbstack-setup.md) - axiom OrbStack WebSSH2 SSH 게이트웨이 구축 및 웹폰트 적용
- [Project Optional MCP·plugin](okf/how-to/2026-11-14-project-optional-mcp-plugin.md) - 프로젝트별 선택적 MCP·plugin snippet 카탈로그

### 🔵 Reference (참조 자료)
- [Main README](../README.md) - 프로젝트 개요, 호스트별 구성 및 설치 방법
- [Infrastructure Reference](okf/reference/infrastructure.md) - 하드웨어 스펙, 네트워크 토폴로지, Application Manager 4-Layer, Git Credential
- [OKF Documentation Hub](okf/README.md) - OKF 세부 구현 및 아키텍처 문서 서브 허브
- [Neovim Configuration Guide](../base/.config/nvim/README.md) - lazy.nvim 기반 Neovim 모듈 구조 및 의존성
- [Neovim External Dependencies](../base/.config/nvim/DEPENDENCIES.md) - nvim 외부 도구 의존성
- [AI Agent 의존성 인벤토리](okf/reference/ai-agent-dependencies.md) - 전역/프로젝트 tier MCP·plugin 버전 및 상태

### 🟣 Explanation (설계 및 개념)
- [GNU Stow Structure Design](okf/explanation/2026-03-03-stow-structure-design.md) - multi-host Stow 패키지 레이아웃 설계 문서
- [sops Key Encryption Design](okf/explanation/2026-04-03-sops-key-encryption-design.md) - sops/age 기반 시크릿 관리 구조 설계 문서
- [Desktop Terminal Stack](okf/explanation/desktop.md) - WezTerm+tmux+Neovim 통합 환경 아키텍처
- [Neovim Design Specs](../base/.config/nvim/docs/plans/2026-03-03-cross-platform-neovim-design.md) - 크로스플랫폼 Neovim 모듈화 설계 명세
- [Neovim Implementation Plan](../base/.config/nvim/docs/plans/2026-03-03-cross-platform-neovim-implementation.md) - 크로스플랫폼 Neovim 구현 계획
- [apm Agent Layer Design](okf/explanation/2026-09-27-apm-agent-layer-design.md) - apm 기반 AI agent toolchain 공통화·자동화 설계 문서

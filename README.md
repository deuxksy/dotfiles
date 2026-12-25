# Dotfiles

chezmoi 단일 소스를 중심으로 macOS(`axiom`, `eve`)·SteamOS(`girl`)·Windows(`ava`, `kyolim`)의 셸·개발 도구·AI 에이전트 설정을 관리하는 크로스플랫폼 dotfiles 저장소입니다. Linux 호스트 `walle`과 `auxo`의 홈 설정도 chezmoi로 관리하며, 시크릿은 sops와 age로 암호화합니다.

- [Documentation](#documentation) · [Hosts](#hosts) · [Install](#install) · [Structure](#structure) · [License](#license)

## Documentation

상세 설계, 가이드 및 레퍼런스는 [docs/README.md](docs/README.md) 및 [OKF Hub](docs/okf/README.md)를 참조하세요.

- **🟢 Tutorials**: [Install Guide](#install) | [Windows Setup Guide](docs/okf/tutorials/windows-setup.md)
- **🟡 How-To**: [Chezmoi Usage Guide](docs/okf/how-to/chezmoi-usage.md) | [GNU Stow Usage Guide](docs/okf/how-to/stow-usage.md) | [ttyd LaunchAgent Setup](docs/okf/how-to/ttyd-brew-launchagent-setup.md) | [WebSSH2 OrbStack Setup](docs/okf/how-to/2026-11-06-webssh2-orbstack-setup.md) | [Project Optional MCP·plugin](docs/okf/how-to/2026-11-14-project-optional-mcp-plugin.md)
- **🔵 Reference**: [Docs Sub-Hub](docs/README.md) | [OKF Hub](docs/okf/README.md) | [Infrastructure Reference](docs/okf/reference/infrastructure.md) | [Neovim Config Guide](docs/okf/reference/neovim-configuration.md) | [AI Agent 의존성 인벤토리](docs/okf/reference/ai-agent-dependencies.md)
- **🟣 Explanation**: [GNU Stow Structure Design](docs/okf/explanation/2026-03-03-stow-structure-design.md) | [sops Encryption Design](docs/okf/explanation/2026-04-03-sops-key-encryption-design.md) | [apm Agent Layer Design](docs/okf/explanation/2026-09-27-apm-agent-layer-design.md)

## Hosts

| Host | Model | OS | Config | Role |
| :--- | :--- | :--- | :--- | :--- |
| axiom | Mac Studio | macOS | [chezmoi](docs/okf/how-to/chezmoi-usage.md) | Local LLM 서버 (LM Studio, MLX) + 개발 |
| eve | Mac mini | macOS | [chezmoi](docs/okf/how-to/chezmoi-usage.md) | iOS/AOS 개발 전용 |
| girl | Steam Deck | SteamOS | [chezmoi](docs/okf/how-to/chezmoi-usage.md) | 휴대용 서버 / 게임·개발 |
| walle | AOOSTAR WTR R1 | Proxmox (Debian) | [chezmoi](docs/okf/how-to/chezmoi-usage.md#walle-홈과-ssh-설정) | Homelab 서버 (K8s, VM) |
| auxo | Raspberry Pi 3 Model B | Debian 13 (trixie) | chezmoi `pi` 프로필 | 휴대용 헤드리스 서버 |
| ava | Surface Pro 6 | Windows 10 | [chezmoi](docs/okf/how-to/chezmoi-usage.md) | SSH 클라이언트 |
| kyolim | Asus Zenbook 14 UX3405C | Windows 11 | [chezmoi](docs/okf/how-to/chezmoi-usage.md) | 개발/일상 |
| pad | iPad Pro 12.9 | iPadOS | - | 미디어 소비, 원격접속 |
| arv | GL.iNet GL-MT3000 | OpenWrt | - | 휴대용 Wi-Fi 6 라우터 |
| steward | GL.iNet GL-MT2500 | OpenWrt | - | 상주 네트워크 서버 / VPN 라우터 |

## Install

```bash
git clone git@github.com:deuxksy/dotfiles.git ~/git/dotfiles
cd ~/git/dotfiles

# axiom · eve · girl · walle (chezmoi 사전 점검 및 적용)
./install.sh <axiom|eve|girl|walle> --dry-run
./install.sh <axiom|eve|girl|walle>
```

Windows(`ava`, `kyolim`)는 `pwsh -NoProfile -File windows/install.ps1 -DryRun`으로 점검하고 `pwsh -NoProfile -File windows/install.ps1`으로 적용합니다([Windows Setup Guide](docs/okf/tutorials/windows-setup.md)). `walle`의 시스템 SSH 설정은 [chezmoi 사용 가이드](docs/okf/how-to/chezmoi-usage.md#walle-홈과-ssh-설정)를 참고하세요. 기존 `./install.sh auxo`는 Stow 경로이므로 chezmoi로 전환한 호스트에서는 `chezmoi`를 직접 사용합니다.

### chezmoi 일상 운영

axiom과 eve에서는 저장소 루트에서 `chezmoi --source "$PWD/chezmoi" init`을 한 번 실행해 기본 원본을 지정합니다. 기존 chezmoi 설정을 직접 수정했다면 백업한 뒤 초기화합니다.

```bash
chezmoi status
chezmoi diff
chezmoi apply <대상 경로>   # 경로 한정 적용 권장
chezmoi re-add <대상 경로>  # 홈 일반 파일 수정분 역반영
```

전환 시 생성된 백업으로 복구(`python3 scripts/eve-dotfiles.py --restore "$HOME/.local/state/dotfiles-backups/<백업 이름>"`)할 수 있으며, 자세한 사용법은 [Chezmoi Usage Guide](docs/okf/how-to/chezmoi-usage.md)를 참조하세요.

### 검증 및 관리 (`mise` tasks)

```bash
mise run verify           # shellcheck, gitleaks, chezmoi/stow tests, Windows tests
mise run doctor           # hooksPath, chezmoi/symlink, sops, 필수 바이너리 점검
mise run sops:check       # ~/.key 복호화 점검
mise run hooks:install    # git config core.hooksPath .githooks
mise run apm:repair       # apm 상태 점검(chezmoi) 및 symlink 복구(Stow)
```

- **AI Agent Layer**: `apm install -g`로 Claude와 Codex에 외부 skill과 MCP 설정을 배포합니다. `axiom`, `eve`, `girl`, `ava`, `kyolim`에서는 이 명령을 수동으로 실행합니다.
- **Secrets**: [sops](https://github.com/getsops/sops) + [age](https://github.com/FiloSottile/age)로 암호화되며 `eval "$(sops -d ~/.key)"`로 복호화합니다.

## Structure

| 디렉토리 | 대상 | 설명 |
| :--- | :--- | :--- |
| `chezmoi/` | `axiom`, `eve`, `girl`, `walle`, `ava`, `kyolim` (`auxo`는 `pi` 프로필) | 단일 배포 원본 (공통 설정, `.chezmoitemplates/` 호스트·OS별 템플릿, AI agent layer, `.chezmoiignore`, Windows `AppData/Local/nvim/`) |
| `base/` | 레거시 Stow 구성 | POSIX 공통 설정 (`.zshrc`, `.gitconfig`, `.tmux.conf`, `.apm/`, `.claude/`, `.codex/`, `.gemini/`, `.config/nvim/`, `ghostty`, `himalaya`; chezmoi 호스트 기준 동결 사본) |
| `axiom/`, `eve/`, `girl/` | macOS / SteamOS | chezmoi 전환 이전의 호스트별 동결 사본 (`Brewfile`, `.tmuxp/`, `.holmes/`, `ttyd`/`webssh2`) |
| `walle/` | Linux | chezmoi 전환 이전의 동결 사본 (`walle-sudo/`는 시스템 SSH용 chezmoi 원본) |
| `auxo/` | Linux | 이전 Stow 환경 설정 (실기기는 chezmoi `pi` 프로필) |
| `windows/`, `kyolim/`, `ava/` | Windows | chezmoi 진입점(`windows/install.ps1`), Pester 테스트(`windows/tests/`), 전환 이전 동결 사본 |
| `docs/` | - | 설계/구현 문서 (OKF, superpowers specs & plans) |
| `.ai/`, `.githooks/`, `.github/` | - | AI 공유 규칙, Git hooks, Dependabot |

## License

MIT License. 자세한 내용은 [LICENSE](LICENSE)를 참고하세요.

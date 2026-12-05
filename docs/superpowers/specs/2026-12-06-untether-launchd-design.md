# untether launchd 상시 구동 설계

- **Date**: 2026-12-06
- **Status**: Approved
- **Scope**: Small Change (`eve/Library/LaunchAgents/local.untether.plist` 신설 + how-to 문서 + `.ai/RULES.md` 1줄)

- [1. Intent & Why](#1-intent--why)
- [2. Goals, Non-Goals & Anti-Goals](#2-goals-non-goals--anti-goals)
- [3. Constraints](#3-constraints)
- [4. Approaches Considered](#4-approaches-considered)
- [5. Decided Design](#5-decided-design)
- [6. 검증 계획](#6-검증-계획)

---

## 1. Intent & Why

Claude Code를 Telegram에서 쓰기 위해 설치한 untether(v0.36.1, `uv tool install untether@latest`)는 foreground process가 살아 있어야 동작한다. 터미널을 닫으면 bot이 멈추므로 eve(macOS)에서 launchd LaunchAgent로 상시 구동한다.

정식 Telegram plugin(`telegram@claude-plugins-official`)은 channel 등록에 Anthropic 계정 인증(OAuth·API key)으로 받는 원격 feature flag가 필요하다. 현재 Z.ai GLM 구성(`ANTHROPIC_AUTH_TOKEN` + `ANTHROPIC_BASE_URL`)에서는 그 조회가 skip되어 2026-12-06 spike에서 불가로 확정됐다. untether는 agent CLI를 subprocess로 띄우므로 인증 방식과 무관하다.

## 2. Goals, Non-Goals & Anti-Goals

- **Goals**
  - 로그인 시 자동 시작, 비정상 종료 시 재시작(`RunAtLoad` + `KeepAlive`).
  - plist를 dotfiles(stow)로 선언적으로 관리한다. axiom `local.ttyd.plist` 선례와 같은 패턴을 쓴다.
  - Telegram의 `/restart` 명령이 동작한다. untether는 launchd label(`XPC_SERVICE_NAME`)을 보고 `launchctl kickstart -k gui/<uid>/<label>`을 안내한다.
- **Non-Goals**
  - Bot token의 sops 암호화·repo 추적. `~/.untether/untether.toml`은 `~/.claude/settings.json`과 같은 비추적 평문 파일(권한 600)로 둔다.
  - 복수 repo 등록(`untether init`), axiom 등 타 호스트 배포.
- **Anti-Goals**
  - foreground `untether`와 동시 실행. token당 1 instance lock(`~/.untether/untether.lock`)이 있어 활성화 전에 foreground를 먼저 끈다.
  - 다른 LaunchAgent(`homebrew.mxcl.beszel-agent` 등) 변경.

## 3. Constraints

- launchd 환경에는 shell의 PATH·locale가 없다. plist에 명시해야 한다.
- `claude` CLI는 `~/.local/bin/claude`(native installer), `codex`·`agy`는 `/opt/homebrew/bin`, mise tool(node·pnpm·uv·python 등)은 `~/.local/share/mise/shims`로 접근한다.
- untether는 실행 cwd를 작업 디렉토리로 쓴다(등록 project 없음, `directories: none`). `WorkingDirectory`를 지정해야 한다.
- eve는 auto-login이 꺼져 있다. 재부팅 후에는 로그인 전까지 LaunchAgent가 뜨지 않는다.
- `eve/.stow-local-ignore`는 `Library/`를 제외하지 않아 stow 배포가 가능하다.

## 4. Approaches Considered

| Approach | 내용 | Trade-off |
| :--- | :--- | :--- |
| **1. launchd LaunchAgent (Selected)** | plist를 stow로 배포하고 `launchctl load -w`로 활성화 | axiom ttyd 선례와 동일한 선언적 관리. 로그인 세션에 의존한다. |
| 2. tmux 상주 | tmux 안에서 수동으로 `untether` 실행 | 설정 파일이 필요 없지만 재부팅·종료 때마다 수동 복구해야 한다. |
| 3. brew services | brew formula의 service stanza | untether는 brew가 아닌 uv tool이라 해당하지 않는다. |

**선택 이유**: 유일하게 재현 가능한 선언적 경로이고, repo에 검증된 선례가 있다.

## 5. Decided Design

### 5.1 `eve/Library/LaunchAgents/local.untether.plist`

| Key | 값 | 비고 |
| :--- | :--- | :--- |
| `Label` | `local.untether` | `local.ttyd` 선례와 같은 명명 |
| `ProgramArguments` | `/Users/crong/.local/bin/untether` | `default_engine`은 `untether.toml`의 `claude` |
| `WorkingDirectory` | `/Users/crong/git/claude` | onboarding 때 실행했던 작업 디렉토리 |
| `EnvironmentVariables` | `PATH`, `HOME`, `LANG`, `LC_ALL` | 아래 참조 |
| `RunAtLoad` | `true` | 로그인 시 자동 시작 |
| `KeepAlive` | `true` | 종료 시 재시작 |
| `StandardOutPath` | `/tmp/untether.log` | ttyd 선례와 동일 |
| `StandardErrorPath` | `/tmp/untether.err` | untether 로그는 stderr로 나온다 |

- `PATH`: `/Users/crong/.local/bin:/opt/homebrew/bin:/Users/crong/.local/share/mise/shims:/usr/bin:/bin:/usr/sbin:/sbin`
- `LANG`·`LC_ALL`: `ko_KR.UTF-8` (ttyd 선례와 동일)

### 5.2 배포·활성화

```bash
stow --no-folding -R -t ~ eve
launchctl load -w ~/Library/LaunchAgents/local.untether.plist
```

plist 변경 시에는 `launchctl unload` 뒤 다시 `load -w` 한다.

### 5.3 문서

- `docs/okf/how-to/2026-12-06-untether-launchagent-setup.md`: 설치·등록·검증·문제 해결 절차
- `.ai/RULES.md`: Key Files(eve)에 plist 1줄

## 6. 검증 계획

1. `plutil -lint eve/Library/LaunchAgents/local.untether.plist` → verify: plist 문법 통과
2. `stow --no-folding -R -t ~ eve` → verify: `~/Library/LaunchAgents/local.untether.plist`가 repo 파일을 가리키는 symlink
3. `launchctl load -w ~/Library/LaunchAgents/local.untether.plist` → verify: `launchctl list | grep untether`에 PID 출력
4. Telegram → verify: "untether is ready" 메시지 수신 뒤 메시지 1회 왕복

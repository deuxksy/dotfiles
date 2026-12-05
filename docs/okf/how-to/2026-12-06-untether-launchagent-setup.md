# untether LaunchAgent 상시 실행 (macOS eve)

- [전제 조건](#전제-조건)
- [구성](#구성)
- [설치 및 등록 절차](#설치-및-등록-절차)
- [검증](#검증)
- [문제 해결](#문제-해결)

eve(macOS)에 untether를 설치하고 LaunchAgent로 상시 실행한다. untether는 Telegram 메시지를 `claude` CLI로 전달하고 결과를 Telegram으로 돌려주는 bridge다. 로그인 시 자동 시작되고 비정상 종료 시 재시작된다.

> **Source**: 이 문서의 설정 원본은 dotfiles repo의 `eve/Library/LaunchAgents/local.untether.plist`이다. 설계 배경은 `docs/superpowers/specs/2026-12-06-untether-launchd-design.md`를 참조한다.

## 전제 조건

- dotfiles repo의 `base` + `eve` stow 패키지가 배포된 상태
- `uv`와 `claude` CLI가 설치되어 있고 `claude`의 provider 설정이 끝난 상태
- Telegram 계정

## 구성

| 구성 요소 | 역할 | 비고 |
| :--- | :--- | :--- |
| `uv tool install untether@latest` | 설치 | `~/.local/bin/untether`에 설치 |
| `~/.untether/untether.toml` | bot token·chat id·engine 설정 | onboarding wizard가 생성. 평문 token이 있어 repo에 추적하지 않음 |
| `eve/Library/LaunchAgents/local.untether.plist` | 실행 정의 | stow 배포 → `~/Library/LaunchAgents/` |
| `launchctl load -w` | 활성화 (최초 1회) | 이후 로그인 시 자동 실행 |

**왜 `brew services`가 아닌가**: untether는 brew formula가 아니라 uv tool이라 service stanza가 없다. 설치는 uv가 담당하고 실행은 launchd가 담당한다.

**실행 특성**:

- 작업 디렉토리는 plist의 `WorkingDirectory`(`/Users/crong/git/claude`)다. 다른 repo에서 쓰려면 plist 값을 바꾸거나 `untether init`으로 project를 등록한다.
- `PATH`에 `~/.local/bin`(`claude`, `serena`), `/opt/homebrew/bin`(`codex`, `agy`), `~/.local/share/mise/shims`(node·pnpm·uv·python 등)를 둔다. `npx`로 뜨는 MCP server가 이 PATH에 의존한다.
- token당 1 instance만 실행할 수 있어 foreground `untether`와 동시에 돌 수 없다.
- eve는 auto-login이 꺼져 있어 재부팅 후에는 로그인해야 시작된다.

## 설치 및 등록 절차

dotfiles repo에 이미 반영된 상태라면 3번부터 수행한다.

1. 설치:

```bash
uv tool install untether@latest
```

2. onboarding (TTY가 필요해 별도 터미널에서 실행):

```bash
untether --onboard
```

BotFather(`/newbot`)에서 받은 token을 입력하고 bot에 `/start`를 보내 chat id를 연결한 뒤 workflow(`assistant`)와 engine(`claude`)을 고른다. 설정은 `~/.untether/untether.toml`에 저장된다.

3. plist 배포 (repo root에서):

```bash
stow --no-folding -R -t ~ eve
```

4. LaunchAgent 활성화:

```bash
launchctl load -w ~/Library/LaunchAgents/local.untether.plist
```

plist 변경 시 unload 후 재load한다:

```bash
launchctl unload ~/Library/LaunchAgents/local.untether.plist
launchctl load -w ~/Library/LaunchAgents/local.untether.plist
```

## 검증

```bash
# 1. 프로세스 확인 — PID가 출력되어야 함
launchctl list | grep untether

# 2. 설정 점검
untether doctor
```

Telegram에서 bot이 "untether is ready" 메시지를 보내고, 메시지를 보내면 응답이 와야 한다. 부팅 후 자동 실행 검증은 재부팅·로그인 뒤 1번을 다시 실행한다.

## 문제 해결

| 증상 | 확인 |
| :--- | :--- |
| 실행 안 됨 | `launchctl list`에서 PID 자리에 exit code가 있으면 `/tmp/untether.err` 확인 |
| 뜨자마자 종료 | foreground `untether`가 먼저 도는지 확인 (token당 1 instance) |
| 응답 없음 | `untether doctor`, `/tmp/untether.err` |
| MCP가 안 뜸 | plist의 `PATH`에서 `npx`·`serena`가 해소되는지 확인 |
| plist 수정 반영 안 됨 | unload → load 재실행 (launchd는 로드 시점의 plist를 사용) |
| 로그 확인 | `/tmp/untether.log`, `/tmp/untether.err` |

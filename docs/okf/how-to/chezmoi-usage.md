# Chezmoi Usage Guide

## eve·axiom·girl 홈 설치와 이전

저장소 루트에서 실행한다. 일반 파일의 로컬 수정 또는 예상 밖 링크가 발견되면 해당 경로를 확인한 뒤 다시 실행한다.

```bash
./install.sh eve --dry-run
./install.sh eve
chezmoi --source ./chezmoi status
```

`axiom`과 `girl`에서는 `./install.sh <host> --dry-run`으로 점검하고 `./install.sh <host>`로 적용한다. Git에서 추적하는 기존 설정 링크를 이전한다. `girl`에서는 접힌(folded) Stow 디렉터리 심볼릭 링크(`.tmuxp`, `scripts`, `.claude/rules`, `.codex/rules`, `.config/nvim`, `.config/shell_gpt`)도 백업 후 일반 디렉터리로 풀어내며, `.codex/rules/default.rules` 등 비관리 추적 파일은 일반 파일로 분리해 보존한다. 앱이 생성한 비추적 파일의 링크는 유지한다. 다시 실행할 때도 같은 설치 진입점을 사용한다.

로컬 APM lock, Antigravity 설정, Claude Z.ai 설정(`axiom`)에 차이가 있으면 백업하고 현재 파일을 유지한다. `axiom`과 `girl`에서는 APM 설치와 자동 실행을 보류하며 기존 APM 설정을 보존한다 (`girl`에서는 `brew bundle`도 건너뛴다). 경로를 지정해 적용하기 전에 해당 경로의 로컬 차이를 확인한다.

전환 시 출력한 백업 경로로 기존 파일과 링크를 복구한다. 복구 후 새로 생성된 빈 상위 디렉터리는 남을 수 있다.

```bash
python3 scripts/eve-dotfiles.py --restore "$HOME/.local/state/dotfiles-backups/<백업 이름>"
```

다른 호스트에서는 기존 설치 절차를 따른다. 개별 파일을 반영할 때는 `chezmoi --source ./chezmoi apply <대상 경로>`를 사용한다.

## walle 홈과 SSH 설정

`walle`에서 chezmoi를 설치한 뒤 저장소 루트에서 실행한다. 기존 파일과 충돌이 있는지 먼저 점검한다.

```bash
./install.sh walle --dry-run
./install.sh walle
chezmoi status
```

시스템 설정의 원본은 `walle-sudo/`다. 실제 호스트에서는 저장소의 `walle-sudo/etc/ssh/sshd_config.d/10-root-login.conf`를 root 소유 원본 디렉터리에 복사해 배포한다. 대상 파일은 root 소유 일반 파일이다. sudoers는 수동으로 관리한다.

```bash
sudo install -D -m 0644 walle-sudo/etc/ssh/sshd_config.d/10-root-login.conf \
  /root/.local/share/chezmoi-walle-system/etc/ssh/sshd_config.d/10-root-login.conf
sudo sh -c 'umask 077
  /root/.local/share/chezmoi-walle-bin --config /root/.config/chezmoi-walle-system.toml \
    --source /root/.local/share/chezmoi-walle-system --destination / \
    apply /etc/ssh/sshd_config.d/10-root-login.conf'
sudo /usr/sbin/sshd -t
```

위 명령은 `/root/.local/share/chezmoi-walle-bin`에 root 소유 chezmoi 실행 파일, `/root/.config/chezmoi-walle-system.toml`에 전용 설정을 준비한 상태에서 실행한다. SSH 설정 내용을 변경할 때는 기존 세션을 유지하고 별도 세션에서 접속을 확인한다.

## Windows (`ava`·`kyolim`) 설치와 이전

Windows에서는 저장소 루트에서 `pwsh`로 실행한다. 관리자 권한 없이 일반 파일/디렉터리로 배포하며, 기존 `AppData/Local/nvim`, `.claude/rules`, `.codex/rules`, `.gemini/rules`, `.config/claude` Junction을 해제하고 추적 중이던 비관리 파일(`.codex/rules/default.rules`, `.claude/settings.aperture`, `.claude/settings.zai`, `.codex/config.toml`, `.config/claude/managed-settings.json`)은 일반 파일로 분리해 보존한다.

관리자 권한 없이 일반 `pwsh`에서 실행할 수 있습니다. (PowerShell 5.1 `powershell.exe`는 UTF-8 no-BOM 한글 파일을 오독할 수 있으므로 `pwsh`를 사용하세요.)

```powershell
pwsh -NoProfile -File windows/install.ps1 -DryRun
pwsh -NoProfile -File windows/install.ps1
chezmoi --source ./chezmoi status
```

로컬 `.apm/apm.lock.yaml`과 `.gemini/antigravity-cli/settings.json`에 차이가 있으면 백업 후 현재 파일을 유지하며, `apm install -g`는 자동 실행하지 않는다. `AppData/Local/nvim/`은 `chezmoi/dot_config/nvim/` 원본을 템플릿으로 참조해 Windows `%LOCALAPPDATA%\nvim`에 일반 파일로 배포한다. 백업 복구는 다음 명령을 사용한다.

```powershell
pwsh -NoProfile -File windows/install.ps1 -Restore "$env:USERPROFILE\.local\state\dotfiles-backups\<백업 이름>"
```

### 배포 및 보존 대상

| 대상 경로 | 원본 (`chezmoi/`) | 비고 |
| --- | --- | --- |
| `%LOCALAPPDATA%\nvim\*` | `AppData/Local/nvim/*.tmpl` (`dot_config/nvim/*`) | 기존 Junction 해제 후 일반 파일 배포 |
| `%USERPROFILE%\.claude\CLAUDE.md`, `rules\*`, `settings.local.json` | `dot_claude/*` | 일반 파일 배포 (기존 `rules` Junction 해제) |
| `%USERPROFILE%\.codex\AGENTS.md` | `dot_codex/AGENTS.md` | 일반 파일 배포 (`rules/default.rules`, `config.toml` 보존) |
| `%USERPROFILE%\.gemini\GEMINI.md`, `rules\*` | `dot_gemini/*` | 일반 파일 배포 (`antigravity-cli/settings.json` 로컬 차이 시 보존) |
| `%USERPROFILE%\.gitconfig` | `dot_gitconfig.tmpl` (`windows/.gitconfig`) | Windows 전용 설정 렌더링 |
| `%USERPROFILE%\.wezterm.lua` | `dot_wezterm.lua` | 공통 설정 |
| `%USERPROFILE%\.apm\apm.yml`, `apm.lock.yaml` | `dot_apm/*` | 로컬 `apm.lock.yaml` 차이 시 보존 |
| `%USERPROFILE%\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` | `OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1` | pwsh 7과 Windows PowerShell 5.1의 단일 원본. 5.1은 `OneDrive/Documents/WindowsPowerShell/`의 template이 같은 원본을 `include` |
| `%USERPROFILE%\OneDrive\Documents\PowerShell\profile.ps1` | `OneDrive/Documents/PowerShell/profile.ps1` | 기동 시 `sops -d ~/.key`를 파싱해 secret env 변수를 채움. 평문 없음 |
| `%USERPROFILE%\.key` | `private_dot_key.tmpl` (`.chezmoitemplates/windows/.key`) | sops 암호문 그대로 배포 |

### 주의사항

- `chezmoi`는 모든 관리 대상을 일반 파일로 배포하므로 파일 심볼릭 링크 생성을 위한 관리자 권한이나 Developer Mode가 필요하지 않습니다
- 전환 이전 `windows/`, `kyolim/`, `ava/` 원본은 참고용 동결 사본으로 유지됩니다
- `.claude`, `.codex`, `.gemini`의 runtime data는 Windows 로컬에 두고 추적 대상 설정만 관리합니다
- PowerShell profile은 `$PROFILE`이 OneDrive로 redirect된 경로에 있어 두 머신이 OneDrive로 같은 파일을 공유합니다. profile 원본에는 host별 분기를 넣지 않습니다. 한쪽 머신에 적용하면 다른 머신의 `$PROFILE`도 바뀌므로 `ava`를 먼저 준비합니다. 준비는 sops 설치, `~/.config/sops/age/keys.txt`, `windows/install.ps1`로 `~/.key`를 받는 것입니다. 준비되지 않은 머신에서는 API key 환경 변수가 비어 있습니다
- `~/.key`는 shell 기동 때 `sops -d ~/.key`로 풀립니다. `SOPS_AGE_KEY_FILE`이 비어 있으면 `~/.config/sops/age/keys.txt`를 씁니다
- 기존 비관리 파일을 원본과 다른 내용으로 처음 가져올 때는 worker가 `Preserve local change`로 멈춥니다. 해당 파일을 `~/.local/state/dotfiles-backups/` 아래로 옮긴 뒤 다시 실행합니다
- 이때 옮긴 원본은 `-Restore`로 되돌아오지 않습니다. backup directory에서 직접 복사합니다. OneDrive 폴더에서 파일을 옮기거나 지우면 반대편 머신에서도 사라지므로, 반대편 머신은 worker를 다시 실행해야 합니다
- 이 backup directory에는 평문 secret이 든 옛 `profile.ps1`이 남습니다. 새 profile이 동작하는지 확인한 뒤 삭제합니다
- omp-manager나 `Update-Profile`로 `$PROFILE`을 직접 고쳤다면 `chezmoi --source ./chezmoi re-add <대상 절대 경로>`로 원본에 반영합니다. 경로 argument는 cwd 기준이라 저장소 안에서는 절대 경로를 씁니다. template인 5.1 profile은 원본을 직접 고칩니다

## 2. 공통 설정과 호스트별 설정

`axiom`, `eve`, `girl`, `ava`, `kyolim`은 저장소의 `chezmoi/`를 단일 소스로 사용한다. 배포 대상은 각 호스트의 홈 디렉터리다.

- **공통 파일** · `chezmoi/dot_tmux.conf`가 세 호스트의 `~/.tmux.conf`에 배포된다.
- **호스트별 파일** · `chezmoi/dot_zshrc.tmpl`은 호스트 이름으로 원본을 고른다. `axiom`에서는 `chezmoi/.chezmoitemplates/axiom/.zshrc`가 `~/.zshrc`에 배포된다.
- **로컬 파일** · `~/.claude/settings.json`은 현재 chezmoi 관리 목록에 없다. Claude Code의 사용자 설정은 홈에서 직접 수정한다.

## 3. 홈에서 수정한 설정을 저장소로 가져오기

chezmoi가 관리하는 일반 파일은 `re-add`로 역반영한다. 예를 들어 홈에서 `~/.tmux.conf`를 수정한 뒤 변경을 저장소에 반영하려면 다음 명령을 실행한다.

```bash
chezmoi --source ./chezmoi diff ~/.tmux.conf
chezmoi --source ./chezmoi re-add ~/.tmux.conf
git diff -- chezmoi/dot_tmux.conf
```

`re-add`는 템플릿을 건너뛴다. `axiom`의 `~/.zshrc` 변경은 호스트별 원본에 직접 반영한다. `eve`의 APM lock 변경은 내용을 검토한 뒤 `chezmoi/.chezmoitemplates/apm/eve.lock.yaml`에 반영한다.

## 4. 자주 쓰는 명령어

| 명령어 | 설명 |
| :--- | :--- |
| `chezmoi --source ./chezmoi status` | 저장소와 `$HOME` 간 차이가 있는 파일 목록 확인 |
| `chezmoi --source ./chezmoi diff` | 실제 반영 전 diff 미리보기 |
| `chezmoi --source ./chezmoi apply` | 저장소 내용을 `$HOME`에 적용 |
| `chezmoi --source ./chezmoi re-add <path>` | `$HOME`에서 수정한 관리 대상 일반 파일을 저장소로 가져오기 |
| `chezmoi --source ./chezmoi edit <path>` | 저장소 원본 파일을 에디터로 열기 |
| `chezmoi --source ./chezmoi managed` | 현재 `chezmoi`가 관리 중인 파일 목록 확인 |
| `chezmoi doctor` | `chezmoi` 환경 및 의존성 진단 |

## OpenCode 2에서 Tailscale LiteLLM 사용

axiom과 eve는 [`opencode.jsonc`](../../../chezmoi/dot_config/opencode/opencode.jsonc)와 `litellm.md`를 공유합니다. LiteLLM은 Tailnet을 통해 axiom에 접속하며 API 키가 필요 없습니다. 기존 `~/.config/opencode/opencode.json`이 있으면 설정이 병합될 수 있으므로 먼저 별도 이름으로 백업합니다.

```bash
chezmoi --source ./chezmoi apply "$HOME/.config/opencode/opencode.jsonc" "$HOME/.config/opencode/litellm.md"
```

작업할 저장소에서 아래 명령으로 요청을 확인합니다. 대화형 세션에서는 `/models`에서 **Qwen4 35B A3B**를 선택합니다.

```bash
opencode run --model litellm-tailnet/qwen4-35b-a3b 'Reply with exactly OK. Do not use tools.'
```

LiteLLM이 제공하는 음성 인식·합성과 이미지 생성 모델은 각 HTTP API에서 호출합니다. 모델 ID와 요청 예제는 `~/git/lllm/docs/okf/reference/api.md`에 있습니다.

## 5. 자동 실행 스크립트 (`run_onchange_`)

- `axiom`, `eve`, `girl`, `ava`, `kyolim`에서는 설치 스크립트와 직접 실행한 `chezmoi apply` 모두 APM 훅을 건너뜁니다. 필요한 경우 사용자가 `apm install -g`를 직접 실행합니다.
- `axiom`의 Serena는 기존 Codex·Claude 연결을 사용합니다. `axiom`용 APM manifest와 lock에서는 Serena를 제외합니다.

설계: [apm Agent Layer Design](../explanation/2026-09-27-apm-agent-layer-design.md).

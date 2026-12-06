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

## 2. 공통 설정과 호스트별 설정

`axiom`, `eve`, `girl`은 저장소의 `chezmoi/`를 단일 소스로 사용한다. 배포 대상은 각 호스트의 홈 디렉터리다.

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

## 5. 자동 실행 스크립트 (`run_onchange_`)

- `axiom`, `eve`, `girl`에서는 설치 스크립트와 직접 실행한 `chezmoi apply` 모두 APM 훅을 건너뜁니다. 필요한 경우 사용자가 `apm install -g`를 직접 실행합니다.
- `axiom`의 Serena는 기존 Codex·Claude 연결을 사용합니다. `axiom`용 APM manifest와 lock에서는 Serena를 제외합니다.

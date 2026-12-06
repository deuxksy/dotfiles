# Chezmoi Usage Guide

## eve 홈 설치와 이전

저장소 루트에서 실행한다. 일반 파일의 로컬 수정 또는 예상 밖 링크가 발견되면 해당 경로를 확인한 뒤 다시 실행한다.

```bash
./install.sh eve --dry-run
./install.sh eve
chezmoi --source ./chezmoi status
```

전환 시 출력한 백업 경로로 기존 파일과 링크를 복구한다. 복구 후 새로 생성된 빈 상위 디렉터리는 남을 수 있다.

```bash
python3 scripts/eve-dotfiles.py --restore "$HOME/.local/state/dotfiles-backups/<백업 이름>"
```

다른 호스트에서는 기존 설치 절차를 따른다. Phase 1의 개별 파일을 반영할 때는 `chezmoi --source ./chezmoi apply <대상 경로>`를 사용한다.
eve의 apm lock은 apm 실행 결과를 검토해 `chezmoi/.chezmoitemplates/apm/eve.lock.yaml`에 반영한다.

## 2. 로컬 변경 사항 저장소로 역반영 (`re-add`)

`chezmoi`는 symlink가 아닌 일반 파일을 배치하므로, `apm install -g` 등이 `~/.apm/apm.lock.yaml`을 수정한 뒤에는 `re-add`로 저장소에 반영합니다.

```bash
# 특정 파일만 저장소(chezmoi/)로 역반영
chezmoi --source ./chezmoi re-add ~/.alias

# 변경된 관리 대상 전체 역반영
chezmoi --source ./chezmoi re-add
```

## 3. 자주 쓰는 명령어

| 명령어 | 설명 |
| :--- | :--- |
| `chezmoi --source ./chezmoi status` | 저장소와 `$HOME` 간 차이가 있는 파일 목록 확인 |
| `chezmoi --source ./chezmoi diff` | 실제 반영 전 diff 미리보기 |
| `chezmoi --source ./chezmoi apply` | 저장소 내용을 `$HOME`에 적용 |
| `chezmoi --source ./chezmoi re-add <path>` | `$HOME`에서 수정된 파일을 저장소로 가져오기 |
| `chezmoi --source ./chezmoi edit <path>` | 저장소 원본 파일을 에디터로 열기 |
| `chezmoi --source ./chezmoi managed` | 현재 `chezmoi`가 관리 중인 파일 목록 확인 |
| `chezmoi doctor` | `chezmoi` 환경 및 의존성 진단 |

## 4. 자동 실행 스크립트 (`run_onchange_`)

- [run_onchange_after_apm-install.sh.tmpl](../../../chezmoi/run_onchange_after_apm-install.sh.tmpl)은 `dot_apm/apm.yml`의 SHA256 해시가 바뀔 때만 `chezmoi apply` 후 `apm install -g`를 자동 실행합니다.
- `apm.yml`이 변경되지 않았다면 재실행되지 않습니다.

# Windows PowerShell profile의 chezmoi 관리와 secret 분리

> **Date**: 2026-12-10
> **Status**: 설계 승인 대기
> **Host**: ava, kyolim
> **Approach**: `$PROFILE` 위치에 직접 배치. 검토한 3안 중 1안을 2026-12-10에 선택했다.

- [배경과 의도](#배경과-의도)
- [목표와 범위](#목표와-범위)
- [현재 상태](#현재-상태)
- [접근 방식](#접근-방식)
- [설계](#설계)
- [사전 검증](#사전-검증)
- [검증과 확대 조건](#검증과-확대-조건)
- [위험](#위험)
- [구현자가 정할 사항](#구현자가-정할-사항)

## 배경과 의도

ava·kyolim의 PowerShell profile은 repo 밖에 있다. Documents 폴더가 OneDrive로 redirect되어 있어 `$PROFILE`이 `%USERPROFILE%\OneDrive\Documents\` 아래에 있다. `profile.ps1`은 API key와 PAT를 평문으로 env 변수에 넣고, 두 머신이 OneDrive로 같은 폴더를 공유한다.

이 파일들을 `chezmoi/` 단일 원본으로 가져와 `windows/install.ps1` 한 번에 재현한다. secret은 repo 표준인 sops + age로 옮겨 git과 `$PROFILE`에서 평문이 사라지게 한다. 원본 위치는 `kyolim/`이나 `windows/`가 아니라 `chezmoi/`다. 나머지 둘은 chezmoi 전환 이전의 동결 사본이다. `docs/superpowers/specs/2026-07-23-windows-kyolim-management-design.md`의 `kyolim/Documents/PowerShell/` 구조는 commit `a9f4f49`로 폐기됐다.

## 목표와 범위

### 목표

1. profile 2종이 `windows/install.ps1`로 배포되고 backup과 `-Restore`로 되돌릴 수 있다.
2. repo와 `$PROFILE` 어디에 평문 secret도 없다. secret은 sops 암호문인 `~/.key`로 배포되고 shell 기동 때 풀린다.
3. ava·kyolim 중 어디서 적용해도 결과 bytes가 같다.
4. worker의 보존 규칙이 OneDrive 경로에서도 그대로 동작한다. 로컬 변경은 보존하고, backup을 만들고, `-Restore`로 복구한다.

### 관리 대상

| 대상 경로 | 원본 (`chezmoi/`) | 내용 |
| :--- | :--- | :--- |
| `%USERPROFILE%\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` | `OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1` | pwsh 7과 5.1이 쓰는 단일 원본 |
| `%USERPROFILE%\OneDrive\Documents\PowerShell\profile.ps1` | `OneDrive/Documents/PowerShell/profile.ps1` | env 변수, mise 활성화, nvim·eza 함수. secret 9줄은 제거 |
| `%USERPROFILE%\OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` | `OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1.tmpl` | 단일 원본을 `include`한다 |
| `%USERPROFILE%\.key` | `private_dot_key.tmpl`이 `.chezmoitemplates/windows/.key`를 `include` | sops 암호문. 신규 |

### 가져오지 않는 것

| 항목 | 이유 |
| :--- | :--- |
| `Modules/` (55 MB) | Terminal-Icons 0.11.0, Microsoft.WinGet.Client 1.12.440, Microsoft.WinGet.CommandNotFound 1.0.6.0, Microsoft.PowerToys.Configure. PowerToys와 WinGet이 갱신하는 runtime 산출물 |
| `cobalt2.omp.json` | profile이 참조하지 않는다. 현재 theme은 `%LOCALAPPDATA%\omp-manager\themes\dracula.omp.json` |
| `LastExecutionTime*.txt`, `Scripts/`, `.claude/` | runtime state. `.claude/settings.local.json`은 그 폴더를 root로 삼는 Claude Code project 설정이다 |
| `C:\Users\deuxk\Documents\WindowsPowerShell\`의 5월 구 profile | pwsh가 읽지 않는다. 정리는 별도 승인 사항이다 |

### 하지 않는 것

- profile의 함수와 동작은 바꾸지 않는다. `Update-Profile`, oh-my-posh 줄의 `C:\Users\deuxk` 절대 경로, 5.1에서 깨지는 `Show-Help`는 그대로 둔다.
- profile에 host 조건부 분기를 넣지 않는다. OneDrive가 두 머신의 `$PROFILE`을 같은 파일로 맞추므로 분기가 있으면 서로 덮어쓴다.
- `$PROFILE`에 symlink나 Junction을 두지 않는다. Windows 배포는 일반 파일이다.
- secret을 template render 시점에 풀어 쓰지 않는다. `~/.key`는 암호문 그대로 배포한다.
- secret을 `Invoke-Expression`으로 실행하지 않는다. `KEY=VALUE`를 파싱한다.
- OneDrive 설정, module 설치, POSIX host의 pwsh profile은 다루지 않는다.

## 현재 상태

kyolim에서 측정한 값이다.

| 항목 | 값 |
| :--- | :--- |
| `$PROFILE` (pwsh 7.6.11) | `%USERPROFILE%\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` |
| `$PROFILE` (Windows PowerShell 5.1) | `%USERPROFILE%\OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` |
| `Personal` shell folder | `%USERPROFILE%\OneDrive\Documents`. Known Folder redirect가 켜져 있다 |
| profile 2부 | pwsh 7과 5.1의 `Microsoft.PowerShell_profile.ps1`은 byte 동일 |
| `profile.ps1` | pwsh 7에만 있다. env 변수 블록 앞쪽에 평문 secret 9줄 |
| OneDrive 항목 attribute | `OneDrive`, `Documents`, profile 파일이 모두 `ReparsePoint`를 갖는다. `LinkType`은 비어 있다 |
| worker | `scripts/windows-dotfiles.ps1`는 `$HomePath` 기준 relative path로만 동작한다. `Test-IsReparsePoint`는 `ReparsePoint` bit만 검사한다 |
| secret | Windows용 `.key` 원본이 없다. `.chezmoiignore`가 Windows host의 `.key`를 제외한다. `~/.key`가 없다 |
| 도구 | sops 3.12.2, age 1.3.1, `~/.config/sops/age/keys.txt`가 있다. `SOPS_AGE_KEY_FILE`는 어느 범위에도 설정되지 않았다. chezmoi는 설치되지 않았고 적용된 적도 없다 |
| EOL | `.gitattributes`가 `* text=auto eol=lf`다. live 파일의 EOL은 확인하지 않았다 |

worker는 `OneDrive`와 `Documents` ancestor를 link로 보고 `Linked parent directory`로 중단한다. 코드와 attribute 실측으로 판정했고 실행으로 확인하지는 않았다.

ava는 kyolim에서 확인할 수 없다. kyolim 폴더에 `LastExecutionTime-ava.txt`가 있으므로 ava의 Documents도 같은 OneDrive로 redirect되어 있다고 추정한다 (Unverified).

## 접근 방식

| 안 | 방식 | 비용 | 판정 |
| :--- | :--- | :--- | :--- |
| 1 | 원본을 `chezmoi/OneDrive/Documents/`에 두고 `$PROFILE` 위치에 직접 배치 | worker의 link 판정을 고친다. OneDrive 의존이 남는다 | 선택 |
| 2 | 실제 profile은 `~/.config/powershell/`에 두고 `$PROFILE`에는 dot-source stub | 비관리 stub 3개와 간접 계층. 자동화하면 worker에 절대 경로 매핑이 추가된다 | OneDrive 충돌이 관찰되면 재검토 |
| 3 | OneDrive Documents 백업을 끄고 `~\Documents\`에 직접 배치 | OS 설정 변경 2대, Documents 백업 상실, 구 profile 부활 | 기각 |

1안을 선택한 이유는 세 가지다. 요청을 그대로 매핑한다. nvim 선례(`AppData/Local/nvim` template이 `dot_config/nvim`을 `include`)와 구조가 같다. 새 간접 계층이 없다.

## 설계

### 원본 구조

```text
chezmoi/
├── .chezmoiignore
├── private_dot_key.tmpl
├── .chezmoitemplates/windows/.key
└── OneDrive/Documents/
    ├── PowerShell/
    │   ├── Microsoft.PowerShell_profile.ps1
    │   └── profile.ps1
    └── WindowsPowerShell/
        └── Microsoft.PowerShell_profile.ps1.tmpl
```

- `Microsoft.PowerShell_profile.ps1`은 live 파일을 내용 변경 없이 가져온 단일 원본이다. 5.1용 template은 `{{- include "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1" -}}` 한 줄이다.
- `.chezmoiignore`의 `ava`, `kyolim`이 아닌 host 묶음에 `OneDrive`를 추가한다. `.key`는 Windows host도 관리해야 하므로 `.gitconfig`가 있는 안쪽 묶음으로 옮긴다.
- `private_dot_key.tmpl`은 `dot_gitconfig.tmpl`과 같은 형식으로 `ava`, `kyolim`이면 `.chezmoitemplates/windows/.key`를 `include`한다.

### Secret 흐름

```mermaid
graph TD
  S[chezmoi 원본 - sops 암호문 .key] --> W[windows-dotfiles.ps1 적용]
  W --> K[홈의 .key 암호문 저장]
  P[profile.ps1 기동] --> D[sops 로 .key 복호화]
  K --> D
  D --> F{KEY=VALUE 형식 줄}
  F --> E[Process env 변수 설정]
```

- `.chezmoitemplates/windows/.key`는 sops 패턴 1(전체 파일 암호화)으로 만든다. 수신자는 `.sops.yaml`의 `.*/\.key` rule이 정한다. 평문은 `KEY=VALUE` 9줄(LF)이고 key 이름은 지금 `profile.ps1`의 env 변수 이름을 그대로 쓴다. `OPENAI_API_KEY`, `ZAI_API_KEY`, `Z_AI_API_KEY`, `CONTEXT7_API_KEY`, `BRAVE_API_KEY`, `ANTHROPIC_API_KEY`, `WAKATIME_API_KEY`, `GEMINI_API_KEY`, `FIGMA_PAT`. 값이 같은 줄도 그대로 둔다.
- 평문은 pipe로만 흐르고 disk에 쓰지 않는다. live `profile.ps1`의 `$env:NAME = "..."` 9줄을 읽어 stdin으로 암호화한다. 출력과 log에는 key 이름과 일치 여부만 남긴다.
- `profile.ps1`의 9줄 자리에는 기동 때 복호화하는 블록을 둔다. 블록은 `mise activate` 뒤에 놓는다. sops가 mise로 설치되어 있어 그 뒤에야 PATH가 보장된다. 블록의 동작은 다음 네 가지다.
  1. `SOPS_AGE_KEY_FILE`이 비어 있으면 `~/.config/sops/age/keys.txt`로 설정한다. POSIX `.path`와 같은 값이다.
  2. `~/.key`가 있고 `sops`가 있으면 `sops -d ~/.key`를 실행한다.
  3. 각 줄을 `^([A-Za-z_][A-Za-z0-9_]*)=(.*)$`로 나눠 Process env 변수로 설정한다.
  4. `sops`가 없거나 `~/.key`가 없으면 건너뛴다. 복호화가 실패하면 shell은 그대로 뜨고 경고 1줄만 출력한다.
- secret이 아닌 env 변수(`CUSTOM_AI_PROVIDER`, `OPENAI_API_BASE`, `HOLMES_MODEL`)와 mise, pnpm, nvim, eza 블록은 그대로 둔다.

### Worker 변경

`scripts/windows-dotfiles.ps1`에서 `Test-IsReparsePoint`만 바꾼다. `ReparsePoint` bit가 있고 `LinkType`이 비어 있지 않을 때만 link로 본다.

- OneDrive 항목은 bit만 있고 `LinkType`이 비어 있어 일반 파일과 일반 디렉터리로 분류된다.
- Junction과 symlink는 `LinkType`이 있어 기존과 같이 처리된다.
- `Find-FoldedDir`과 `-Restore`의 ancestor 검사가 이 함수를 공유하므로 같이 고쳐진다.

그 외 worker 논리는 바꾸지 않는다. `OneDrive/Documents/...`는 `$HomePath` 아래 relative path라 `managed`, `cat`, `apply`가 그대로 동작한다.

원본 경로의 전제는 `%USERPROFILE%\OneDrive\Documents`가 실제 Documents라는 것이다. Known Folder redirect가 꺼진 host에서는 원본이 `~/OneDrive/` 아래로 배포되지만 pwsh가 읽지 않는다. 코드로 막지 않는다. `.ai/RULES.md`와 사용 가이드에 전제로 적는다.

### 첫 적용

worker는 원본과 다른 기존 일반 파일을 덮어쓰지 않는다. `profile.ps1`은 secret 9줄이 빠지므로 처음부터 달라서 `Preserve local change`로 막힌다. 나머지 2개는 live EOL에 따라 같을 수도 있다. 셋 다 같은 절차로 가져온다.

1. `.key`를 만들고 복호화 결과가 live 값과 일치하는지 확인한다.
2. live 파일 3개를 `~/.local/state/dotfiles-backups/powershell-profile-manual-<stamp>/`로 옮긴다. worker backup과 달리 `manifest.json`이 없다.
3. `pwsh -NoProfile -File windows/install.ps1`로 적용한다.

2번은 사용자 승인 뒤에 실행한다.

### 적용 순서와 ava 전파

`$PROFILE`이 OneDrive로 동기화되므로 kyolim에서 적용하면 ava의 profile도 새 버전으로 바뀐다. 새 `profile.ps1`은 `~/.key`, sops, age key가 있어야 env 변수를 채운다. ava에 셋 중 하나가 없으면 ava에서 API key env 변수가 비어 있다.

- kyolim 적용 전에 ava에 sops와 `~/.config/sops/age/keys.txt`를 준비한다. ava에서 `windows/install.ps1`를 실행해 `~/.key`를 받는다.
- ava 상태는 Unverified다. ava를 먼저 준비할 수 없으면 kyolim 적용을 뒤로 미룬다.
- kyolim에서는 이 적용이 최초 chezmoi 적용이라 다른 관리 대상도 같이 배포된다. backup과 `-Restore`로 되돌릴 수 있다.

## 사전 검증

구현 전에 끝낸다. 하나라도 통과하지 못하면 중단하고 보고한다.

| # | 미확인 사항 | 방법 | 기준 |
| :--- | :--- | :--- | :--- |
| U1 | chezmoi가 OneDrive 항목을 일반 파일로 취급하는가 | chezmoi를 설치한다. 원본을 추가한 뒤 kyolim 실경로에서 `chezmoi --source ./chezmoi diff`를 OneDrive 경로로 한정해 실행한다 | 일반 파일에 대한 diff로 나온다. unsupported type 오류가 없다 |
| U2 | kyolim의 age key가 `.sops.yaml` 수신자와 짝인가. 복호화는 얼마나 걸리는가 | dummy 평문을 stdin으로 암호화했다가 복호화한다 | 왕복이 성공한다. 복호화 1회가 500ms 미만이다 |

U2의 측정 대상은 `pwsh -NoProfile`에서 부른 `sops -d` 한 번이다. kyolim 실경로의 `-DryRun`은 사전 검증이 아니라 검증과 확대 조건의 7번에서 본다.

## 검증과 확대 조건

격리 테스트는 `tests/chezmoi-windows.ps1`에 추가한다.

1. `ava`, `kyolim`의 관리 목록에 관리 대상 4개가 있다. POSIX host(`eve`, `axiom`, `girl`, `auxo`)에는 `OneDrive/*`가 없다.
2. 5.1 profile의 렌더 결과가 pwsh 7 원본과 byte 같다. `.key`의 렌더 결과가 `.chezmoitemplates/windows/.key`와 byte 같다.
3. 격리 홈에서 worker 적용 뒤 profile 3개가 일반 파일로 있고 내용이 원본과 같다. 두 번째 실행은 up to date다.
4. 적용 뒤 `profile.ps1`를 고치면 `Preserve local change`로 거부한다. `-Restore`로 원상태가 된다.
5. 기존 link guard(Junction 전체, 외부 symlink, `Unexpected link`)가 그대로 통과한다.
6. 렌더된 `profile.ps1`에 긴 따옴표 literal을 env 변수에 넣는 줄이 없다.

저장소 기준은 `mise run lint:secrets`와 `mise run test:chezmoi-windows` 통과다. POSIX 회귀는 1번 항목으로 대신한다.

실제 kyolim에서 확인할 것은 세 가지다.

7. worker 변경 전의 kyolim `-DryRun`은 `Linked parent directory`로 끝난다. 변경 후에는 OneDrive 경로가 `Preserve local change`까지 진행한다. 첫 적용 뒤에는 up to date다. 다른 관리 대상의 로컬 변경이 먼저 걸려서 거기까지 닿지 않으면 U1과 격리 테스트로 판단한다.
8. 적용 뒤 새 pwsh에서 9개 env 변수가 있다. 값은 출력하지 않는다. 함수와 oh-my-posh prompt가 동작한다. 기동 시간을 적용 전과 적용 후로 측정해 기록한다.
9. `powershell.exe`(5.1)가 profile을 읽고 기동한다.

kyolim 결과를 기록한 뒤 ava에서 같은 순서로 적용한다.

## 위험

- ava가 준비되지 않은 사이에 ava의 API key env 변수가 비게 된다. 적용 순서를 지킨다.
- OneDrive 버전 기록에는 과거의 평문 `profile.ps1`이 남는다. key를 교체할지는 사용자가 정한다.
- omp-manager와 `Update-Profile`은 `$PROFILE`을 직접 고친다. 고친 뒤에는 apply가 `Preserve local change`로 막힌다. `chezmoi re-add`로 원본에 반영하거나 되돌린다.
- Known Folder redirect를 끄면 `$PROFILE` 위치가 `~\Documents\`로 바뀌어 원본 경로가 어긋난다. 원본 디렉터리 이름을 바꿔 맞춘다.
- U1이 실패하면 1안을 계속할 수 없다. 2안으로 재검토한다.
- shell 기동 시간이 sops 실행만큼 늘어난다. U2에서 측정한다.

## 구현자가 정할 사항

- 테스트 코드 배치와 helper, 사전 검증과 첫 적용에 쓰는 구체적인 command. 평문을 disk에 쓰지 않고 값을 출력하지 않는다는 조건은 유지한다.
- 문서 갱신은 `.ai/RULES.md`의 Key Files과 Gotchas, `docs/okf/how-to/chezmoi-usage.md`의 Windows 배포 대상 table과 주의사항으로 한정한다.
- commit과 checkpoint tag는 사용자 요청이 있을 때만 실행한다.

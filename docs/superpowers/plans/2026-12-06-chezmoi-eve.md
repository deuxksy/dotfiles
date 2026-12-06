# eve chezmoi 전환 구현 계획

> **For agentic workers:** Use superpowers:executing-plans or superpowers:subagent-driven-development. Steps use checkbox syntax.

**Goal:** 기존 eve와 빈 홈 모두에서 동일한 배포 결과를 재현한다.

**Architecture:** chezmoi/를 원본으로 쓰고 기존 Phase 1 대상의 우선순위를 유지한다. 설치 진입점에서 eve 경로를 분리한다.

**Tech Stack:** chezmoi, GNU Stow (기존 배포 대조), Bash, mise, macOS launchd.

**Spec:** docs/superpowers/specs/2026-12-06-chezmoi-migration-design.md

## Global Constraints

실제 홈 반영 전 백업한다. 로컬 승인 기록과 앱 상태를 보존하고 SOPS 평문을 기록하지 않는다.

## Review Focus

Git 미추적 원본으로 향하는 활성 링크, 타 호스트 설정 유출, 시스템 경로의 외부 참조, 비밀 파일 권한, 재실행 시 apm 중복 설치를 검사한다.

## 1. 대상 확정 및 원본 이전

- [x] 임시 홈에 Stow base와 eve를 배포해 대상 개수를 현재 홈과 비교한다.
- [ ] tests/chezmoi-eve.sh에서 대상 목록을 Git 추적 원본 및 기존 Phase 1 목록과 대조한다. 미추적 원본은 로컬 전용과 공유 대상 판정 후 처리한다.
- [ ] chezmoi/에 누락된 원본을 추가하고 .chezmoiignore에서 호스트별 대상을 제한한다. 빈 홈 설치 후 모드와 내용 및 다른 호스트에서의 제외를 확인한다.

## 2. 설치와 복구

- [ ] install.sh의 eve 분기를 chezmoi로 교체하고 mise.toml의 진단과 apm 복구를 전환 방식에 맞춘다. 타 호스트의 dry-run 출력을 비교한다.
- [ ] 기존 링크, 일반 파일의 로컬 수정, 누락 파일을 가진 임시 홈으로 이전을 시험하고 원본 및 권한 보존, 복구 성공, 두 번째 적용 무변경을 검사한다.
- [ ] docs/okf/how-to/chezmoi-usage.md와 .ai/RULES.md에 검증한 명령을 반영한다.

## 3. 실기 검증

- [ ] eve 홈의 대상별 변경을 확인하고 백업 후 적용한다. 이후 상태와 두 번째 적용 결과를 검사한다.
- [ ] 셸 시작, LaunchAgent plist 및 등록 상태, apm 설정, SOPS 복호화를 검사한다. 결과를 기록한 뒤 다른 호스트의 순차 전환으로 이어간다.

## 구현 및 판정 세부 기준

### 대상 목록과 기존 상태

- [ ] Git 인덱스의 경로를 기준으로 대소문자를 보존한다. Stow 대상의 문자열과 Git 이름이 다르면 같은 파일인지 inode와 내용으로 확인한다. 특히 .tmuxp/Default.yaml과 추적 경로 .tmuxp/default.yaml은 새 홈에 한 번만 배포한다.
- [ ] 현재 홈에서 관찰한 나머지 18개 링크는 .omc 세션, .remember 로그와 부속 파일, ShellGPT 캐시 등이다. 전환 직전 목록을 다시 얻고 기존 홈에서는 내용과 권한을 보존한다. 새 홈 설치에 이 로컬 상태를 포함하지 않는다. 이미 Git에서 추적하는 파일은 별도로 판정한다.
- [ ] tests/chezmoi-eve.sh는 임시 대상뿐 아니라 chezmoi 설정·상태 파일도 격리한다. apm을 호출 기록용 대역으로 바꾸고, 정리 대상은 테스트가 생성한 임시 디렉터리로 제한한다. 기존 구현에서 관리 누락 예시인 .zshrc를 먼저 검사해 테스트 실패를 확인한다.

### 설치와 회귀 검사

- [ ] 정상 진입점은 ./install.sh eve와 ./install.sh eve --dry-run이다. dry-run 전후 홈 및 chezmoi 상태가 같아야 한다. 빈 홈에서는 apm CLI 설치와 manifest 적용 순서를 검증하고 두 번째 실행 시 apm 설치 훅 호출 횟수가 늘지 않아야 한다.
- [ ] 실제 링크, 다른 위치를 가리키는 링크, 수정된 일반 파일, 대상이 없는 경로를 각각 준비한다. 두 번째 경로 처리 직전 중단한 뒤 재시도해 최초 백업을 유지하는지 검사한다. 복구 후 링크 문자열, 일반 파일 내용, 권한을 원래 상태와 대조한다.
- [ ] mise run verify에 격리 테스트를 연결한다. eve의 mise run doctor는 chezmoi와 실제 파일을 검사하고, mise run apm:repair는 eve에서 Stow를 실행하지 않아야 한다. axiom dry-run에서는 기존 base 및 axiom 배포를 확인한다.
- [ ] macOS 시스템 경로의 Claude managed settings 링크가 가리키는 파일의 접근성을 전환 전후에 검사한다. 해당 원본을 참조하는 링크가 남아 있는 동안 원본을 보존한다.

### 실제 eve에서의 합격 조건

- [ ] 실제 홈의 변경 후보는 경로와 유형만 기록한다. 최초 적용 후 chezmoi status --exclude=scripts로 차이를 확인하고 동일한 대상에 두 번째 적용을 실행해 파일 해시·모드·훅 실행 기록이 같음을 확인한다.
- [ ] zsh -lic 'exit'의 종료 상태, plutil -lint로 LaunchAgent 문법, launchctl print로 기존 등록 상태 보존, apm CLI 및 manifest 읽기, sops -d로 .key 복호화 성공을 검증한다. 복호화 표준출력은 /dev/null로 보낸다.
- [ ] 격리 환경과 실제 eve의 결과를 구분해 기록한다. 새 홈 기준과 기존 홈의 로컬 상태 보존 기준을 모두 충족한 뒤 다음 호스트로 넘어간다.

## eve 검증 결과

2026-12-06 실제 eve에 파일 85개를 배포했다. 재적용 전후 SHA-256, 파일 모드, 수정 시간이 모두 같았으며 chezmoi status 출력은 비어 있었다. 전환 백업 manifest는 86개 경로를 기록했다. macOS의 기존 디렉터리 권한을 유지하고 사용자별 apm lock은 eve 템플릿으로 분리했다.

격리 홈에서 최초 설치, 기존 일반 파일의 변경 보존, Stow 링크 이전, 적용 중단 후 재시도와 역순 복구, apm 훅의 중복 실행 방지를 검증했다. 실제 eve에서 셸 초기화, LaunchAgent plist 문법 및 running 상태, SOPS 복호화, apm 훅과 mise doctor를 확인했다. Windows Pester는 pwsh 부재로 건너뛰었다.

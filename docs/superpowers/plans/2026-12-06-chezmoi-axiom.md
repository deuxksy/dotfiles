# axiom chezmoi 전환 구현 계획

> 실행은 superpowers:executing-plans 또는 superpowers:subagent-driven-development 스킬을 사용한다.

**목표** · `./install.sh axiom`으로 현재 Stow가 담당하는 axiom 홈 설정을 이전한다.

**구조** · 단일 chezmoi 소스에서 호스트별 설정을 렌더링한다. 기존 Python 이전 절차에서 호스트별 설정과 보호할 로컬 파일을 구분하고, 설치 진입점에서 대상 호스트를 검증한다.

**기술** · chezmoi, Bash, Python 표준 라이브러리, mise

**설계** · [axiom 전환 설계](../specs/2026-12-06-chezmoi-axiom-design.md)

## 공통 제약

- `eve` 배포, 다른 호스트의 Stow 배포, 시스템 설정과 서비스 상태를 유지한다.
- `.key`는 암호문과 파일 모드 `0600`을 유지한다. 점검 로그에는 경로와 파일 유형만 기록한다.
- `.codex/rules/default.rules`는 관리에서 제외한다. 실제 홈의 로컬 수정 파일은 확인 전까지 활성 상태를 보존한다.

## 리뷰 중점

- `axiom`의 SSH, Brewfile, LaunchAgent, 암호화 키가 `eve` 값으로 렌더링되는 경우를 작업 1에서 검사한다.
- 외부 링크나 링크된 상위 디렉터리를 작업 2에서 거부하는지 검사한다.
- 로컬 일반 파일의 보존과 부분 적용 후 재시도·복구를 작업 2에서 검사한다.
- 다른 호스트에서 설치하거나 dry-run에서 도구가 빠진 경우를 작업 3에서 검사한다.

## 작업 1. 관리 경로와 호스트별 원본

**파일** · `chezmoi/.chezmoiignore`, `chezmoi/.chezmoitemplates/`, `chezmoi/` 내 대상 파일, `tests/chezmoi-axiom.sh`, `tests/chezmoi-eve.sh`

- [ ] 격리 홈에서 `chezmoi --source ./chezmoi --override-data '{"host":"axiom"}' managed --include=files` 결과를 `base/`, `axiom/`의 Git 추적 경로와 Stow ignore에 대조한다. 적용 제외 경로별 근거를 테스트에 기록한다.
- [ ] `tests/chezmoi-axiom.sh`에서 `axiom` 전용 SSH, 셸, tmuxp, ttyd LaunchAgent, 암호화 키가 렌더링되고 Codex 승인 파일과 eve 전용 경로가 제외되는지 검사한다. 현행 소스로 실행해 실패를 확인한다.
- [ ] 공통 원본을 재사용하고 내용이 다른 파일만 호스트별로 분기한다. axiom Brewfile은 기존 패키지 목록에서 `brew "stow"`를 `brew "chezmoi"`로 교체한다.
- [ ] axiom이 `.zshrc`를 관리하지 않는다는 기존 eve 테스트를 다른 비전환 호스트로 옮긴다. 두 호스트의 렌더링 테스트를 실행한다.

## 작업 2. 링크 전환과 복구

**파일** · `scripts/eve-dotfiles.py`, `tests/chezmoi-axiom.sh`, `tests/chezmoi-eve.sh`

- [ ] 격리 홈 테스트에 base·axiom 링크, 외부 링크, 링크된 상위 디렉터리, 로컬 APM lock·Antigravity 설정·Claude Z.ai 파일을 준비한다. dry-run 무변경, 외부 링크 거부, 로컬 파일 내용 유지, 두 번째 실행 무변경을 검사한다.
- [ ] 이전 CLI에 `--host {eve,axiom}`을 추가하고 기존 기본값 `eve`를 유지한다. 호스트 값으로 관리 경로, 허용할 기존 패키지 경로, Brewfile 기준 경로, 백업 이름을 결정한다.
- [ ] axiom에서 위 세 일반 파일이 렌더링 결과와 다르거나 출처가 불명확하면 백업하고 쓰기 대상에서 제외한다. 나머지 예상치 못한 충돌은 쓰기 전에 중단한다. 적용하지 않은 백업 항목은 복구에서 현재 파일을 교체하지 않도록 표시한다.
- [ ] 강제 중단 후 재실행과 역순 복구로 원래 링크를 되살리는지 검증한다. `bash tests/chezmoi-axiom.sh`와 `bash tests/chezmoi-eve.sh`를 통과시킨다.

## 작업 3. 설치 진입점과 실제 호스트 검증

**파일** · `install.sh`, `mise.toml`, `README.md`, `ROADMAP.md`, `.ai/RULES.md`, `docs/okf/how-to/chezmoi-usage.md`

- [ ] 설치 진입점 테스트에서 잘못된 호스트는 쓰기 전에 실패하고, chezmoi가 없으면 dry-run이 실제 점검을 수행하지 못했음을 표시하는지 확인한다.
- [ ] `install.sh`의 macOS chezmoi 분기에 axiom을 연결한다. mise 검증·진단에서 axiom을 chezmoi로 점검하고, 문서에 dry-run, 백업 복구, 경로별 적용 명령을 반영한다.
- [ ] `bash -n install.sh tests/chezmoi-axiom.sh tests/chezmoi-eve.sh`, `git diff --check`, `mise run verify`를 실행한다.
- [ ] 실제 axiom에서 `./install.sh axiom --dry-run`으로 변경 대상과 충돌을 확인한다. 실제 홈 적용 범위 확인 후 적용하고, 파일 유형·모드, 셸 시작, `plutil -lint`, APM 실행, 잔여 Stow 링크, 두 번째 dry-run 결과를 기록한다.

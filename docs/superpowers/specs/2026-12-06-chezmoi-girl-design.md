# girl 홈의 chezmoi 전환

## 목표와 범위

`./install.sh girl`으로 현재 `base + girl`이 담당하는 `girl`(SteamOS) 홈 설정을 `chezmoi/` 단일 소스로 이전한다. 기존 `eve`·`axiom` 배포, 나머지 Linux 호스트(`auxo`, `walle`, `bazzite`)의 Stow 배포, Windows 배포, 시스템 경로와 서비스 상태는 유지한다. `girl/` 디렉터리는 전환 이전 동결 사본으로 남긴다.

## 접근 방식

- 공통 이전 스크립트(`scripts/eve-dotfiles.py`)에 `girl`을 추가한다. 기존 충돌 검사와 백업·복구를 재사용하고, `girl`에서만 저장소 소유 접힌(folded) Stow 디렉터리 링크 해제·복구를 지원한다. `eve`·`axiom` 회귀 테스트를 함께 실행한다. 이 방식을 채택한다.
- `girl` 전용 이전 스크립트(`scripts/girl-dotfiles.py`)로 분리하면 기존 macOS 경로를 건드리지 않지만, 충돌 검사와 복구 로직을 중복 관리하게 된다.
- 수동 `stow` 해제와 일회성 `chezmoi apply` 조합은 단순하지만, 전환 도중 실패 시 원자적 백업·재시도·복구와 로컬 수정 보호를 잃는다.

## 단계

1. **사전 점검.** `base/`, `girl/`의 Git 추적 파일과 Stow ignore, 실제 `$HOME`의 파일·디렉터리 심볼릭 링크, `chezmoi` 렌더링 경로를 대조한다. `girl` 홈에는 접힌 Stow 디렉터리 심볼릭 링크 6개(`.tmuxp`, `scripts`, `.claude/rules`, `.codex/rules`, `.config/nvim`, `.config/shell_gpt`)가 존재하며, `girl/.omc/`와 `girl/.remember/`는 비추적 런타임 경로다.
2. **전환 설계.**
   - **호스트별 원본과 공통 원본:** 공통 설정(`base/`, `.function`, `.config/shell_gpt/roles/*`)은 기존 `chezmoi/` 원본을 재사용한다. 호스트별로 값이 다른 11개 기존 템플릿(`.alias`, `.config/atuin/config.toml`, `.config/mise/config.toml`, `.config/shell_gpt/{.sgptrc,.sgptrc.langfuse,.sgptrc.zai}`, `.gitconfig.local`, `.key`, `.path`, `.ssh/config`, `.zshrc`)에 `girl` 분기를 추가하고, `.config/shell_gpt/.sgptrc.tailscale-zai`와 `scripts/install_nvtools.sh`를 호스트 분기 템플릿으로 전환한다. `girl` 전용 경로(`Brewfile`, `.tmuxp/work.yaml`, `.wakatime.cfg`, `.zshenv`)를 추가하고 `.chezmoiignore`로 타 호스트와 상호 격리한다.
   - **시크릿·권한·Brewfile·APM:** `.key`는 현재 `girl` 홈이 가리키는 워킹 트리의 최신 sops 암호문(2026-12-05, `sops -d` 정상)을 `chezmoi/.chezmoitemplates/girl/.key`에 반영하고 모드 `0600`을 유지한다. `.wakatime.cfg`는 `private_dot_wakatime.cfg`(`0600`, `.gitleaks.toml`의 `wakatime\.cfg` 허용 패턴 일치)로, `scripts/install_nvtools.sh`는 `0755`로 배치한다. `chezmoi/Brewfile`은 `girl/Brewfile`에서 `brew "stow"`를 `brew "chezmoi"`로 교체해 `~/Brewfile`에 배포한다. `./install.sh girl`에서는 macOS `cask` 호환성과 기존 정책에 따라 `brew bundle`과 `apm install -g`를 모두 건너뛴다. APM manifest/lock은 기본(`serena` 포함) 설정을 배포한다.
   - **접힌 디렉터리 해제와 로컬 파일 보존:** `scripts/eve-dotfiles.py --host girl`은 `git ls-files`로 `girl`·`base` 추적 파일만 스캔한다. `host == "girl"`일 때만 상위 디렉터리 심볼릭 링크가 저장소 내부 경로(`ROOT/{girl,base}/<rel_dir>`)와 정확히 일치하는 경우 백업 매니페스트(`dir_link`)에 기록하고 일반 디렉터리로 해제한다(`.config/shell_gpt/functions` 빈 디렉터리 포함). 외부 경로 링크나 `eve`/`axiom`의 링크된 상위 디렉터리는 기존대로 거부한다. 로컬 `.gemini/antigravity-cli/settings.json`과 `.apm/apm.lock.yaml`에 차이가 있으면 백업하고 현재 파일을 유지한다. `.codex/rules/default.rules`는 관리 제외를 유지하되 디렉터리 해제 전 `backup/detached/`에 스냅샷한 뒤 일반 파일로 분리해 보존한다(`base/.codex/rules/default.rules` Git 워킹 트리는 변경하지 않는다). `README.md`, `DEPENDENCIES.md`, `.stow-local-ignore`는 분리 대상에서 제외한다.
3. **적용과 검증.**
   - **원자적 적용과 복구:** `backup/manifest.json`에 `dir_link` 항목을 파일 항목보다 먼저 기록하고, 디렉터리 해제 → `detached` 파일 원자적 배치 → `chezmoi --force apply --exclude=scripts` 파일별 적용 순으로 실행해 부분 실패 시 `detached` 파일 유실을 방지한다. `--restore`는 역순으로 파일을 검증·제거한 뒤 `dir_link` 디렉터리에 전환 후 추가된 파일이 없음을 확인하고 원래 디렉터리 심볼릭 링크를 복원한다.
   - **격리 테스트와 실제 적용:** `tests/chezmoi-girl.sh`에서 렌더링 일치·제외, 외부 링크·예상 밖 링크 거부, 6개 접힌 디렉터리 해제·분리·부분 실패 재시도·역순 복구, 전환 후 추가 파일 보호, `install.sh` 호스트·도구·`brew`/`apm` 미호출 검증을 수행한다. `tests/chezmoi-eve.sh`, `tests/chezmoi-axiom.sh`, `mise run verify` 통과 후 실제 `girl`에서 `./install.sh girl --dry-run`과 `./install.sh girl`을 실행한다. 적용 후 잔여 Stow 링크 0건, 파일 유형·권한(`.key`·`.wakatime.cfg` `0600`, `install_nvtools.sh` `0755`), `sops -d ~/.key`, `zsh -ic 'true'`, 로컬 `settings.json`·`default.rules` 일치, 재실행 `up to date`, `mise run doctor`·`verify` 결과를 기록한다.

## 구현에 남긴 결정

파일별 템플릿 배치와 공통 스크립트 이름은 기존 저장소 관례에 맞춘다. 점검 로그에는 경로와 파일 유형만 기록하고 시크릿이나 일반 파일의 내용은 출력하지 않는다. 다른 호스트가 사용하는 Stow 원본과 `girl/` 동결 사본은 유지한다.

# girl chezmoi 전환 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `./install.sh girl`으로 현재 `base + girl` Stow 패키지가 담당하는 `girl`(SteamOS) 홈 설정을 `chezmoi/` 단일 소스로 이전하고, 접힌(folded) Stow 디렉터리 6개를 백업·해제·복구 가능하게 전환한다.

**Architecture:** 기존 `eve`·`axiom`과 동일한 `chezmoi/` 단일 소스와 `scripts/eve-dotfiles.py --host <host>` 진입점을 확장한다. `chezmoi/`에는 `girl` 전용 원본·템플릿과 상호 격리 `.chezmoiignore`를 두고, `scripts/eve-dotfiles.py`에는 `host == "girl"` 전용 저장소 소유 접힌 디렉터리 해제(`dir_link`) 및 역순 복구를 추가한다. `install.sh`와 `mise.toml`은 `girl`을 chezmoi 호스트로 연결하되 `girl`에서는 `brew bundle`과 `apm install -g`를 건너뛴다.

**Tech Stack:** chezmoi, Bash, Python 3 표준 라이브러리, mise, sops/age, gitleaks, shellcheck

**Spec:** [girl 홈의 chezmoi 전환 설계](../specs/2026-12-06-chezmoi-girl-design.md)

## Global Constraints

- `eve`·`axiom` 배포, 나머지 Linux 호스트(`auxo`, `walle`, `bazzite`)의 Stow 배포, Windows 배포, 시스템 경로와 서비스 상태를 유지한다. `girl/` 디렉터리는 동결 사본으로 보존한다.
- `.key`는 현재 워킹 트리 `girl/.key`(2026-12-05 최신 암호문, `sops -d` 정상)를 `chezmoi/.chezmoitemplates/girl/.key`에 반영하고 모드 `0600`을 유지한다. 점검 로그에는 경로와 파일 유형만 기록하고 시크릿·일반 파일 내용은 출력하지 않는다.
- `.wakatime.cfg`는 `private_dot_wakatime.cfg`(모드 `0600`, `.gitleaks.toml`의 `wakatime\.cfg` allowlist 일치)로, `scripts/install_nvtools.sh`는 `0755`로 배치한다.
- `.codex/rules/default.rules`는 관리 제외를 유지하고, 디렉터리 해제 전 스냅샷 후 일반 파일로 분리 보존한다(`base/.codex/rules/default.rules` Git 워킹 트리는 수정하지 않는다).
- `girl`의 로컬 `.gemini/antigravity-cli/settings.json`과 `.apm/apm.lock.yaml`이 렌더링 결과와 다르면 백업 후 덮어쓰지 않는다. APM은 기본(`serena` 포함) manifest/lock을 배포하며, `./install.sh girl`에서는 `brew bundle`과 `apm install -g`를 모두 건너뛴다.
- `girl` 호스트의 `chezmoi`, `mise`, `shellcheck`, `sops`는 `/home/linuxbrew/.linuxbrew/bin/`에 있다.

---

### Task 1: `chezmoi/` 관리 경로·호스트별 원본·렌더링 테스트

**Files:**
- Create: `chezmoi/.chezmoitemplates/girl/{.alias,.config/atuin/config.toml,.config/mise/config.toml,.config/shell_gpt/.sgptrc,.config/shell_gpt/.sgptrc.langfuse,.config/shell_gpt/.sgptrc.tailscale-zai,.config/shell_gpt/.sgptrc.zai,.gitconfig.local,.key,.path,.ssh/config,.zshrc,scripts/install_nvtools.sh}`
- Create: `chezmoi/.chezmoitemplates/axiom/.config/shell_gpt/.sgptrc.tailscale-zai` (moved from `chezmoi/dot_config/shell_gpt/private_dot_sgptrc.tailscale-zai`)
- Create: `chezmoi/.chezmoitemplates/eve/scripts/install_nvtools.sh` (moved from `chezmoi/scripts/executable_install_nvtools.sh`)
- Create: `chezmoi/dot_config/shell_gpt/private_dot_sgptrc.tailscale-zai.tmpl`, `chezmoi/scripts/executable_install_nvtools.sh.tmpl`
- Create: `chezmoi/Brewfile`, `chezmoi/dot_tmuxp/work.yaml`, `chezmoi/private_dot_wakatime.cfg`, `chezmoi/dot_zshenv`
- Modify: `chezmoi/.chezmoiignore`, `chezmoi/dot_alias.tmpl`, `chezmoi/dot_config/mise/config.toml.tmpl`, `chezmoi/dot_config/private_atuin/config.toml.tmpl`, `chezmoi/dot_config/shell_gpt/private_dot_sgptrc{.tmpl,.langfuse.tmpl,.zai.tmpl}`, `chezmoi/dot_gitconfig.local.tmpl`, `chezmoi/dot_path.tmpl`, `chezmoi/dot_zshrc.tmpl`, `chezmoi/private_dot_key.tmpl`, `chezmoi/private_dot_ssh/private_config.tmpl`
- Test: `tests/chezmoi-girl.sh` (렌더링 검증 절), `tests/chezmoi-eve.sh`, `tests/chezmoi-axiom.sh`

**Interfaces:**
- Produces: `chezmoi -S ./chezmoi --override-data '{"host":"girl"}' managed --include=files`가 `base/` + `girl/` 추적 파일(Stow ignore·`.codex/rules/default.rules` 제외)만 반환하고, `cat`이 각 `girl/` 원본(`Brewfile`은 `brew "stow"` → `brew "chezmoi"`)과 바이트 단위로 일치한다.

- [ ] **Step 1: `girl` 원본·템플릿·`.chezmoiignore` 일치 여부 확인 및 보완**
  - `chezmoi/.chezmoitemplates/girl/`의 13개 파일이 워킹 트리 `girl/`과 바이트 단위로 동일한지 확인한다.
  - `chezmoi/Brewfile`이 `girl/Brewfile`에서 `brew "stow"` → `brew "chezmoi"` 1줄만 다른지 확인한다.
  - `chezmoi/dot_tmuxp/work.yaml`, `chezmoi/private_dot_wakatime.cfg`, `chezmoi/dot_zshenv`가 `girl/`과 바이트 단위로 동일한지 확인한다.
  - `chezmoi/.chezmoiignore`가 `girl`에서 macOS/타 호스트 전용 경로(`.homebrew`, `Brewfile-sudo`, `Library`, `.tmuxp/default.yaml`, `.config/shell_gpt/.sgptrc.aperture`, `.config/opencode`, `.config/shell_gpt/{.gitignore,cache}`, `.claude/hooks`, `.config/ttyd`, `.config/webssh2`, `.holmes`, `.tmuxp/{claude,codex,gemini,ttyd}.yaml`)를 제외하고, `eve`·`axiom`·`auxo`에서 `girl` 전용 경로(`Brewfile`, `.tmuxp/work.yaml`, `.wakatime.cfg`, `.zshenv`)를 제외하는지 확인한다.

- [ ] **Step 2: 격리 홈에서 `girl`·`eve`·`axiom`·`auxo` 렌더링 검증 실행**
  - 실행:
    ```bash
    bash -c '
      set -eu
      sandbox=$(mktemp -d); trap "rm -rf $sandbox" EXIT
      export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config" XDG_CACHE_HOME="$sandbox/cache" XDG_DATA_HOME="$sandbox/data" XDG_STATE_HOME="$sandbox/state"
      mkdir -p "$HOME"
      cm() { chezmoi -S "$PWD/chezmoi" --override-data "{\"host\":\"$1\"}" "${@:2}"; }
      cm girl init
      cm girl managed --include=files > "$sandbox/girl.paths"
      for p in .zshrc .zshenv .ssh/config .key .wakatime.cfg .tmuxp/work.yaml .config/shell_gpt/.sgptrc .config/shell_gpt/.sgptrc.tailscale-zai scripts/install_nvtools.sh; do
        grep -Fxq "$p" "$sandbox/girl.paths"
        cm girl cat "$HOME/$p" | cmp "girl/$p" -
      done
      cm girl cat "$HOME/Brewfile" | grep -Fxq "brew \"chezmoi\""
      ! cm girl cat "$HOME/Brewfile" | grep -Fxq "brew \"stow\""
      cm auxo managed > "$sandbox/auxo.paths"
      ! grep -Eq "^(\.zshrc|Brewfile|\.zshenv|\.wakatime\.cfg)$" "$sandbox/auxo.paths"
      echo "rendering OK"
    '
    ```
  - 기대 결과: `rendering OK` 출력, 종료 코드 0.

---

### Task 2: `scripts/eve-dotfiles.py` 접힌 Stow 디렉터리 해제·분리·역순 복구

**Files:**
- Modify: `scripts/eve-dotfiles.py`
- Test: `tests/chezmoi-girl.sh`, `tests/chezmoi-axiom.sh`, `tests/chezmoi-eve.sh`

**Interfaces:**
- Consumes: Task 1의 `chezmoi/` 렌더링 결과(`--override-data '{"host":"girl"}'`).
- Produces:
  - CLI: `python3 scripts/eve-dotfiles.py --host {eve,axiom,girl} [--dry-run] [--restore <backup_dir>]`
  - `find_folded_dir(path, host, packages) -> str | None`: `host == "girl"`이고 상위 심볼릭 링크가 `ROOT / pkg / rel_anc`와 정확히 일치할 때만 상대 경로 반환; 외부 링크 및 `eve`/`axiom`의 링크된 상위 디렉터리는 `SystemExit("Linked parent directory: ...")`.
  - `manifest.json`: `folded_dirs`를 `{"dir_link": "<readlink>"}`로 파일 항목보다 먼저 기록; `detached` 파일은 `folded_dirs` 해제 전 `backup/detached/`에 스냅샷하고 해제 직후 원자적 배치.
  - `restore(backup)`: `reversed(manifest.items())` 순서로 파일을 먼저 검증·제거한 뒤 `dir_link` 디렉터리의 전환 후 추가 파일 유무를 검사하고 원래 디렉터리 심볼릭 링크를 원자적으로 복원.

- [ ] **Step 1: `scripts/eve-dotfiles.py` 구현 정합성 검토**
  - `LOCAL_PRESERVED["girl"]`에 `(".apm/apm.lock.yaml", ".gemini/antigravity-cli/settings.json")` 포함 확인.
  - `STOW_IGNORED_NAMES = {".stow-local-ignore", "README.md", "DEPENDENCIES.md"}`로 비관리 문서 파일 분리 제외 확인.
  - `git ls-files -z -- <pkg>`가 `host in ("axiom", "girl")`에 적용되어 `girl/.omc/`, `girl/.remember/`를 스캔하지 않는지 확인.
  - 적용 순서가 `folded_dirs` 해제(`.config/shell_gpt/functions` 생성 포함) → `detached` 파일 원자적 배치 → `chezmoi --force apply --exclude=scripts` 순인지 확인.
  - `restore()`가 `restored_dir_links` 멱등 처리 및 `Preserve post-migration file in directory:` 가드를 포함하는지 확인.

- [ ] **Step 2: 3개 호스트 격리 홈 테스트 전체 실행**
  - 실행:
    ```bash
    bash tests/chezmoi-eve.sh
    bash tests/chezmoi-axiom.sh
    bash tests/chezmoi-girl.sh
    ```
  - 기대 결과: 세 스크립트 모두 종료 코드 0 (`eve deployment checks passed`, `axiom rendering/migration checks passed`, `girl rendering/migration/install.sh checks passed`).

---

### Task 3: `install.sh`·`mise.toml`·문서 연동 및 저장소 종합 검증

**Files:**
- Modify: `install.sh`, `mise.toml`
- Modify: `.ai/RULES.md`, `README.md`, `ROADMAP.md`, `docs/okf/how-to/chezmoi-usage.md`
- Test: `tests/chezmoi-girl.sh` (`install.sh` 검증 절), `mise run verify`

**Interfaces:**
- Consumes: Task 2의 `scripts/eve-dotfiles.py --host girl`.
- Produces:
  - `./install.sh girl [--dry-run]`: `hostname -s == girl` 검증, `--dry-run` 시 `chezmoi` 존재 검증, 적용 시 `brew bundle`·`apm install -g` 건너뜀.
  - `mise run test:chezmoi-girl`, `mise run verify`, `mise run doctor`, `mise run apm:repair`의 `girl` 지원.

- [ ] **Step 1: 구문·린트·시크릿·전체 테스트 검증**
  - 실행:
    ```bash
    bash -n install.sh tests/chezmoi-eve.sh tests/chezmoi-axiom.sh tests/chezmoi-girl.sh
    git diff --check
    mise run verify
    ```
  - 기대 결과: `lint:shell`, `lint:secrets`(gitleaks, `private_dot_wakatime.cfg`·`.key` 오탐 없음), `stow:check`, `test:windows`, `test:chezmoi-eve`, `test:chezmoi-axiom`, `test:chezmoi-girl` 전부 통과(종료 코드 0).

---

### Task 4: 실제 `girl` 호스트 전환 적용 및 사후 불변 조건 검증

**Files:**
- Target: 실제 `girl`의 `$HOME` (`/home/deck`)
- Backup: `~/.local/state/dotfiles-backups/girl-*`

- [ ] **Step 1: 실제 `girl` dry-run 사전 점검**
  - 실행: `./install.sh girl --dry-run`
  - 기대 결과:
    - `Preserve local file: .gemini/antigravity-cli/settings.json` 출력
    - 6개 `[unfold]` 항목(`.claude/rules`, `.codex/rules`, `.config/nvim`, `.config/shell_gpt`, `.tmuxp`, `scripts`) 출력
    - 충돌·오류 없이 종료 코드 0.

- [ ] **Step 2: 실제 `girl` 적용 및 백업 경로 기록**
  - 실행: `./install.sh girl`
  - 기대 결과: `Backup: /home/deck/.local/state/dotfiles-backups/girl-...` 출력, 종료 코드 0.

- [ ] **Step 3: 사후 불변 조건 검증**
  - 잔여 Stow 심볼릭 링크 0건 확인(`$HOME` 전체 스캔 시 `/home/deck/git/dotfiles`를 가리키는 링크 없음).
  - 주요 파일 유형(일반 파일, non-symlink) 및 모드 확인:
    - `~/.key` (`0600`), `~/.wakatime.cfg` (`0600`), `~/scripts/install_nvtools.sh` (`0755`)
    - `~/.zshrc`, `~/.zshenv`, `~/Brewfile`, `~/.tmuxp/work.yaml`, `~/.apm/apm.yml`, `~/.codex/AGENTS.md`, `~/.codex/rules/default.rules`, `~/.claude/rules/00-profile.md`, `~/.config/nvim/init.lua`, `~/.config/shell_gpt/.sgptrc`
  - 로컬 보존 확인:
    - `cmp ~/.gemini/antigravity-cli/settings.json <backup>/files/.gemini/antigravity-cli/settings.json`
    - `cmp ~/.codex/rules/default.rules base/.codex/rules/default.rules`
  - 기능 검증:
    - `sops -d ~/.key >/dev/null 2>&1` (종료 코드 0, 평문 미출력)
    - `zsh -ic 'true'` (종료 코드 0)
  - 멱등성 및 저장소 진단:
    - `./install.sh girl --dry-run` → `girl dotfiles are up to date`
    - `mise run doctor` 및 `mise run verify` 실행 결과 기록.

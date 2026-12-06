# GNU Stow Usage Guide

`axiom`, `eve`, `girl`은 [chezmoi 사용 가이드](./chezmoi-usage.md)를 사용합니다. 이 문서는 GNU Stow로 관리하는 나머지 Linux 호스트(`walle`, `auxo`, 레거시 `bazzite`)의 배포·가져오기·복구 절차를 안내합니다.

## 1. 호스트별 배포

### `auxo` / `bazzite`

```bash
./install.sh auxo     # 또는 ./install.sh bazzite

# Stow만 단독 실행할 때
stow --no-folding -t ~ base auxo
stow --no-folding -t ~ base bazzite
```

### `walle` (Proxmox / Debian)

Proxmox 최소 설치에는 `stow`가 없으므로 먼저 설치한 뒤 홈(`~`)과 시스템(`/`) 영역을 나누어 배포합니다.

```bash
sudo apt install -y stow
stow --no-folding -t ~ base walle
sudo stow -t / walle-sudo
```

- `walle-sudo/`의 `/etc/sudoers.d/` 파일은 `visudo`의 root 소유 검사 때문에 Stow 심볼릭 링크를 사용할 수 없습니다. 수동으로 관리하며 `.stow-local-ignore`로 제외하고, `sshd_config.d` drop-in만 Stow로 연결합니다.

## 2. Stow adopt (기존 홈 파일 가져오기)

홈 디렉터리에 이미 있는 일반 파일을 `base/` 패키지로 가져올 때 사용합니다. 가져온 뒤에는 반드시 `git diff`로 의도치 않은 덮어쓰기가 없는지 확인하세요.

```bash
stow --no-folding --adopt -t ~ base
git diff
```

- `--no-folding` 옵션은 필수입니다. 디렉터리 자체가 심볼릭 링크로 접히면(folding) Git이 디렉터리 내부 파일 변경을 추적하지 못합니다.

## 3. 검증 및 복구 (`mise` tasks)

```bash
mise run stow:check auxo   # dry-run 심볼릭 링크 충돌 점검 (auxo | walle | bazzite)
mise run apm:repair        # R8 ~/.apm/apm.yml symlink 깨짐 복구 및 lock 이관
```

## 4. 주의사항 및 참고

- **`chezmoi` 호스트 혼용 금지**: `axiom`, `eve`, `girl`에서는 `chezmoi`가 배치한 일반 파일과 충돌하므로 `stow base <host>`를 실행하지 않습니다.
- **설계 배경**: [GNU Stow Structure Design](../explanation/2026-03-03-stow-structure-design.md)

# GNU Stow Usage Guide

이 문서는 남아 있는 Stow 동결 사본(`base/`, 호스트별 디렉터리)을 다룰 때 참고합니다. 어느 호스트도 Stow로 배포하지 않으며, `walle`과 `auxo`(`pi` 프로필) 포함 모든 호스트의 홈 설정은 [chezmoi](./chezmoi-usage.md)로 관리합니다.

## 1. 호스트별 배포

Stow로 배포하는 호스트는 없습니다. `./install.sh <host>`는 모든 POSIX 호스트(eve·axiom·girl·walle·auxo)에서 chezmoi로 배포합니다.

## 2. Stow adopt (기존 홈 파일 가져오기)

홈 디렉터리에 이미 있는 일반 파일을 `base/` 패키지로 가져올 때 사용합니다. 가져온 뒤에는 반드시 `git diff`로 의도치 않은 덮어쓰기가 없는지 확인하세요.

```bash
stow --no-folding --adopt -t ~ base
git diff
```

- `--no-folding` 옵션은 필수입니다. 디렉터리 자체가 심볼릭 링크로 접히면(folding) Git이 디렉터리 내부 파일 변경을 추적하지 못합니다.

## 3. 검증 및 복구 (`mise` tasks)

```bash
mise run stow:check        # 남아 있는 Stow 패키지의 dry-run 심볼릭 링크 충돌 점검
mise run apm:repair        # chezmoi 호스트는 ~/.apm 상태 점검, auxo·walle은 APM 미배포 안내
```

## 4. 주의사항 및 참고

- **`chezmoi` 호스트 혼용 금지**: 모든 호스트에서 `chezmoi`가 배치한 일반 파일과 충돌하므로 `stow base <host>`를 실행하지 않습니다.
- **설계 배경**: [GNU Stow Structure Design](../explanation/2026-03-03-stow-structure-design.md)

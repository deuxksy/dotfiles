# GNU Stow Usage Guide

이 문서는 이전 Stow 배포를 유지하거나 복구할 때 참고합니다. `walle`과 `auxo`의 현재 홈 설정은 [chezmoi](./chezmoi-usage.md)로 관리합니다.

## 1. 호스트별 배포

### `auxo`

```bash
./install.sh auxo

# Stow만 단독 실행할 때
stow --no-folding -t ~ base auxo
```

## 2. Stow adopt (기존 홈 파일 가져오기)

홈 디렉터리에 이미 있는 일반 파일을 `base/` 패키지로 가져올 때 사용합니다. 가져온 뒤에는 반드시 `git diff`로 의도치 않은 덮어쓰기가 없는지 확인하세요.

```bash
stow --no-folding --adopt -t ~ base
git diff
```

- `--no-folding` 옵션은 필수입니다. 디렉터리 자체가 심볼릭 링크로 접히면(folding) Git이 디렉터리 내부 파일 변경을 추적하지 못합니다.

## 3. 검증 및 복구 (`mise` tasks)

```bash
mise run stow:check auxo   # dry-run 심볼릭 링크 충돌 점검 (auxo 레거시 패키지)
mise run apm:repair        # R8 ~/.apm/apm.yml symlink 깨짐 복구 및 lock 이관
```

## 4. 주의사항 및 참고

- **`chezmoi` 호스트 혼용 금지**: `axiom`, `eve`, `girl`에서는 `chezmoi`가 배치한 일반 파일과 충돌하므로 `stow base <host>`를 실행하지 않습니다.
- **설계 배경**: [GNU Stow Structure Design](../explanation/2026-03-03-stow-structure-design.md)

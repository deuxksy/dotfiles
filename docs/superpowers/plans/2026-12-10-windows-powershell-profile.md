# Windows PowerShell profile Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ava·kyolim의 PowerShell profile 2종과 Windows용 `~/.key`를 `chezmoi/` 원본에서 `windows/install.ps1`으로 배포하고, `profile.ps1`의 평문 secret 9줄을 sops로 옮긴다.

**Architecture:** 원본은 `chezmoi/OneDrive/Documents/`에 두고 5.1은 `include` template으로 단일 원본을 참조한다. secret은 sops 암호문 `.key`로 배포되고 `profile.ps1`이 기동 때 복호화해 파싱한다. worker `scripts/windows-dotfiles.ps1`는 `Test-IsReparsePoint`만 고쳐 OneDrive 항목을 일반 파일로 분류한다.

**Tech Stack:** PowerShell 7.6, chezmoi, sops 3.12.2 + age, Pester 없는 격리 회귀 스크립트(`tests/chezmoi-windows.ps1`)

**Spec:** `docs/superpowers/specs/2026-12-10-windows-powershell-profile-design.md`

## 목차

- [Global Constraints](#global-constraints)
- [Review Focus](#review-focus)
- [Task 0: 환경 준비와 기준선](#task-0-환경-준비와-기준선)
- [Task 1: Windows .key 생성](#task-1-windows-key-생성)
- [Task 2: 원본 추가와 렌더 테스트](#task-2-원본-추가와-렌더-테스트)
- [Task 3: worker link 판정 수정](#task-3-worker-link-판정-수정)
- [Task 4: kyolim 첫 적용과 사용 가이드](#task-4-kyolim-첫-적용과-사용-가이드)

## Global Constraints

- 원본은 `chezmoi/`에만 둔다. `kyolim/`, `windows/`는 건드리지 않는다.
- profile에 host 조건부 분기를 넣지 않는다. `$PROFILE`에 symlink나 Junction을 두지 않는다.
- secret을 render 시점에 풀어 쓰지 않는다. secret을 `Invoke-Expression`으로 실행하지 않는다.
- 평문 secret은 disk에 쓰지 않는다. 출력과 log에는 key 이름과 일치 여부만 남긴다.
- 관리 대상은 spec의 표에 있는 4개뿐이다. `Modules/`, `cobalt2.omp.json`, runtime state는 가져오지 않는다.
- 원본 텍스트는 `.gitattributes`의 `* text=auto eol=lf`를 따른다. BOM은 live 파일과 같게 유지한다.
- `.ps1`은 `pwsh`로 실행한다. `powershell.exe`는 쓰지 않는다.
- 문서의 table은 좌측 정렬 `:---`만 쓴다.
- commit, tag, push는 사용자가 요청할 때만 한다. 그 전까지 working tree에만 남긴다.
- 사전 검증 U1, U2가 실패하면 중단하고 보고한다. 같은 논리로 2회 실패하면 재시도하지 않는다.

## Review Focus

1. OneDrive cloud 파일(`ReparsePoint`만 있고 `LinkType` 비어 있음)이 link로 분류되면 적용 자체가 막힌다. Task 3의 실경로 dry-run이 before와 after를 고정한다.
2. link target이 없는 dangling symlink는 수정 뒤에도 link로 판정되어야 한다. Task 3 Step 5의 guard 4.
3. hard link는 `LinkType` 값과 무관하게 일반 파일이어야 한다. Task 3 Step 5의 guard 5.
4. live 파일이 CRLF여도 배포 결과는 원본의 LF와 byte 같아야 한다. Task 4 Step 8.
5. age key가 없어도 shell은 뜨고 경고 1줄만 나와야 한다. Task 4 Step 11.
6. POSIX host가 `OneDrive/*`를 받으면 안 된다. Task 2 Step 1의 non-regression.

---

### Task 0: 환경 준비와 기준선

**Files:**
- Modify: 없음. 이 task는 설치와 측정만 한다.

**Interfaces:**
- Produces: PATH의 `chezmoi`, 실험 branch, 기준선 테스트 통과 기록, U2 측정값.

- [ ] **Step 1: 실험 branch를 만든다**

저장소 루트에서 실행한다.

```bash
git switch -c feat/windows-powershell-profile
git branch --show-current
```

Expected: `feat/windows-powershell-profile`. 기존 미commit 변경은 그대로 working tree에 남는다.

- [ ] **Step 2: chezmoi를 설치한다. 사용자 승인 필요(프로그램 설치)**

```bash
winget install --id twpayne.chezmoi --exact --source winget --accept-package-agreements --accept-source-agreements
```

새 pwsh에서 `chezmoi --version`이 버전을 출력해야 한다.

- [ ] **Step 3: 기준선 테스트를 돌린다**

Run: `mise run test:chezmoi-windows`
Expected: `windows rendering & POSIX non-regression checks passed`, `kyolim migration, retry, and restore checks passed`, `ava migration & install.ps1 checks passed` 세 줄. 하나라도 없으면 중단한다. 이미 깨진 기준선 위에 쌓지 않는다.

- [ ] **Step 4: U2. sops 왕복과 복호화 시간을 잰다. 사용자 승인 필요(age 개인키 사용)**

파일을 만들지 않는다. dummy 값 `A=1`만 stdin으로 왕복한다.

```bash
pwsh -NoProfile -Command "
\$env:SOPS_AGE_KEY_FILE = \"\$HOME/.config/sops/age/keys.txt\"
\$sops = \"\$HOME/AppData/Local/mise/installs/sops/3.12.2/sops.exe\"
\$cipher = \"A=1\`n\" | & \$sops -e --input-type binary --output-type json --age age1qw643dna4spaup6sr5ap0jf039ncjd54e8ekvrfy6p6x96ys2y4qn5vcsy /dev/stdin
'RoundTrip: ' + ((((\$cipher | & \$sops -d --input-type json /dev/stdin) -join \"\`n\") -eq 'A=1'))
'DecryptMs x5: ' + ((1..5 | ForEach-Object { [math]::Round((Measure-Command { \$cipher | & \$sops -d --input-type json /dev/stdin | Out-Null }).TotalMilliseconds) }) -join ', ')
"
```

Expected: `RoundTrip: True`, `DecryptMs x5`의 다섯 값이 모두 500 미만. 아니면 중단하고 보고한다. sops 경로가 다르면 `Get-Command sops`로 찾은 경로를 쓴다.

- [ ] **Step 5: live 파일 인코딩을 기록한다. 읽기 전용**

```bash
pwsh -NoProfile -Command "
foreach (\$f in 'PowerShell\Microsoft.PowerShell_profile.ps1','PowerShell\profile.ps1','WindowsPowerShell\Microsoft.PowerShell_profile.ps1') {
  \$b = [System.IO.File]::ReadAllBytes(\"\$env:USERPROFILE\OneDrive\Documents\\\$f\")
  '{0}: BOM={1} CR={2}' -f \$f, ((\$b[0] -eq 0xEF) -and (\$b[1] -eq 0xBB)), @(\$b | Where-Object { \$_ -eq 13 }).Count
}"
```

Expected: 세 줄의 BOM과 CR 개수. Task 2와 Task 4가 이 값을 참조한다.

---

### Task 1: Windows .key 생성

**Files:**
- Create: `chezmoi/.chezmoitemplates/windows/.key`

**Interfaces:**
- Consumes: live `profile.ps1`의 `$env:NAME = "..."` 9줄.
- Produces: sops 암호문 `.key`. 평문은 `KEY=VALUE` 9줄(LF). Task 2의 `private_dot_key.tmpl`이 `include`한다.

- [ ] **Step 1: 검증 스크립트를 먼저 돌려 실패를 확인한다**

저장소 루트의 새 pwsh에서 실행한다. 값은 출력하지 않는다. `sops`가 PATH에 없으면 Task 0 Step 4의 경로로 바꾼다.

```powershell
$ErrorActionPreference = "Stop"
$env:SOPS_AGE_KEY_FILE = "$HOME/.config/sops/age/keys.txt"
$names = @("OPENAI_API_KEY","ZAI_API_KEY","Z_AI_API_KEY","CONTEXT7_API_KEY","BRAVE_API_KEY","ANTHROPIC_API_KEY","WAKATIME_API_KEY","GEMINI_API_KEY","FIGMA_PAT")
$decrypted = sops -d chezmoi/.chezmoitemplates/windows/.key
$live = Get-Content "$env:USERPROFILE\OneDrive\Documents\PowerShell\profile.ps1"
foreach ($n in $names) {
    $null = ($decrypted | Where-Object { $_.StartsWith("$n=") }) -match '^([^=]*)=(.*)$'
    $fromKey = $Matches[2]
    $null = ($live | Where-Object { $_ -match ('^\$env:' + [regex]::Escape($n) + '\s*=') }) -match '="(.*)"\s*$'
    "{0}: {1}" -f $n, ($fromKey -ceq $Matches[1])
}
```

Expected: `sops`가 파일을 찾지 못해 실패한다.

- [ ] **Step 2: sops flag를 확인한다**

Run: `sops --encrypt --help | Select-String filename-override`
Expected: `--filename-override` 항목. 없으면 Step 3에서 그 flag 대신 `--age age1qw643dna4spaup6sr5ap0jf039ncjd54e8ekvrfy6p6x96ys2y4qn5vcsy`를 쓴다.

- [ ] **Step 3: live 9줄을 pipe로 암호화한다**

Step 1과 같은 pwsh에서 이어서 실행한다. `$names`, `$live`을 재사용한다.

```powershell
$pairs = foreach ($n in $names) {
    $hit = @($live | Where-Object { $_ -match ('^\$env:' + [regex]::Escape($n) + '\s*=\s*"(.*)"\s*$') })
    if ($hit.Count -ne 1) { throw "expected exactly one assignment for $n, found $($hit.Count)" }
    $null = $hit[0] -match ('^\$env:' + [regex]::Escape($n) + '\s*=\s*"(.*)"\s*$')
    "$n=$($Matches[1])"
}
$dest = Join-Path (Get-Location) "chezmoi/.chezmoitemplates/windows/.key"
New-Item -ItemType Directory -Path (Split-Path $dest) -Force | Out-Null
$cipher = ((($pairs -join "`n") + "`n") | sops -e --input-type binary --output-type json --filename-override chezmoi/.chezmoitemplates/windows/.key /dev/stdin) -join "`n"
[System.IO.File]::WriteAllText($dest, $cipher + "`n", [System.Text.UTF8Encoding]::new($false))
```

- [ ] **Step 4: Step 1의 검증을 다시 돌린다**

Expected: `NAME: True` 아홉 줄. 하나라도 `False`면 중단한다.

- [ ] **Step 5: secret scan**

Run: `mise run lint:secrets`
Expected: 유출 0건. 암호문이 pattern에 걸리면 중단하고 보고한다.

- [ ] **Step 6: commit. 사용자 승인 시만**

```bash
git add chezmoi/.chezmoitemplates/windows/.key
git commit -m "feat(chezmoi): Windows용 sops 암호화 .key 원본 추가

crong@kyolimsoft.com"
```

---

### Task 2: 원본 추가와 렌더 테스트

**Files:**
- Create: `chezmoi/OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1`
- Create: `chezmoi/OneDrive/Documents/PowerShell/profile.ps1`
- Create: `chezmoi/OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1.tmpl`
- Modify: `chezmoi/.chezmoiignore`
- Modify: `chezmoi/private_dot_key.tmpl`
- Test: `tests/chezmoi-windows.ps1:89-137`
- Modify: `.ai/RULES.md` (Key Files의 chezmoi 절과 Gotchas)

**Interfaces:**
- Consumes: Task 1의 `chezmoi/.chezmoitemplates/windows/.key`.
- Produces: Windows host(`ava`, `kyolim`)의 관리 목록 4개 경로. Task 3와 Task 4가 이 경로에 의존한다.

- [ ] **Step 1: 실패하는 렌더 테스트를 먼저 쓴다**

`tests/chezmoi-windows.ps1`의 Windows host 필수 목록에 `.key`와 아래 세 경로를 추가한다.

```powershell
            ".key",
            "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1",
            "OneDrive/Documents/PowerShell/profile.ps1",
            "OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1"
```

제외 목록에서 `.key`를 지운다. `$renderPairs`에 다섯 쌍을 더한다.

```powershell
        @("kyolim", ".key", "$Repo\chezmoi\.chezmoitemplates\windows\.key"),
        @("eve", ".key", "$Repo\chezmoi\.chezmoitemplates\eve\.key"),
        @("kyolim", "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"),
        @("kyolim", "OneDrive/Documents/PowerShell/profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\profile.ps1"),
        @("kyolim", "OneDrive/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1", "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1")
```

`$renderPairs` 반복문 바로 뒤에 평문 secret 검사를 넣는다.

```powershell
    # 렌더된 profile.ps1에 secret 평문 대입이 없어야 한다
    $profilePs1 = [System.Text.Encoding]::UTF8.GetString((Get-ChezmoiCatBytes -HomeDir $renderHome -CfgDir $renderCfg -HostName "kyolim" -RelPath "OneDrive/Documents/PowerShell/profile.ps1"))
    $secretNames = "OPENAI_API_KEY|ZAI_API_KEY|Z_AI_API_KEY|CONTEXT7_API_KEY|BRAVE_API_KEY|ANTHROPIC_API_KEY|WAKATIME_API_KEY|GEMINI_API_KEY|FIGMA_PAT"
    Assert-True (-not [bool]($profilePs1 -split "`n" | Where-Object { $_ -match ('^\$env:(' + $secretNames + ')\s*=') })) "profile.ps1 must not assign secrets"
    Assert-True (-not [bool]($profilePs1 -split "`n" | Where-Object { $_ -match 'sops' -and $_ -match 'Invoke-Expression' })) "secret block must not use Invoke-Expression"
```

POSIX non-regression 반복문에 한 줄을 더한다.

```powershell
        Assert-True (@($managed | Where-Object { $_ -like "OneDrive/*" }).Count -eq 0) "$h must not include OneDrive/*"
```

- [ ] **Step 2: 테스트가 실패하는지 확인한다**

Run: `mise run test:chezmoi-windows`
Expected: `ASSERT FAILED: ava missing .key`. 다른 오류로 죽으면 그부터 해결한다.

- [ ] **Step 3: 원본 3개를 만든다**

- `Microsoft.PowerShell_profile.ps1`은 live pwsh 7 파일을 내용 변경 없이 복사한다. CRLF는 LF로 바꾸고 BOM은 Task 0 Step 5의 값과 같게 유지한다.
- `WindowsPowerShell/Microsoft.PowerShell_profile.ps1.tmpl`의 내용은 한 줄이다.

```text
{{- include "OneDrive/Documents/PowerShell/Microsoft.PowerShell_profile.ps1" -}}
```

- `profile.ps1`은 live 파일을 복사한 뒤 secret 9줄을 지운다. 그 자리가 아니라 `mise activate` 블록 바로 뒤에 복호화 블록을 넣는다. 블록의 동작은 spec의 Secret 흐름에 있는 네 가지다. 정규식은 `^([A-Za-z_][A-Za-z0-9_]*)=(.*)$`이다. 값은 `Set-Item -Path "Env:$name"`으로 넣는다. sops의 stderr는 버리고 복호화 실패 시 `Write-Warning` 한 줄만 낸다. 블록에는 why를 적은 한국어 주석 한두 줄을 단다. 그 외 줄은 순서와 내용을 바꾸지 않는다.

- [ ] **Step 4: `.chezmoiignore`와 `private_dot_key.tmpl`을 고친다**

`.chezmoiignore`에서 `AppData` 바로 아래에 `OneDrive`를 넣는다. 바깥 묶음의 `.key`를 지우고 안쪽 묶음의 `.gitconfig`와 `.wezterm.lua` 사이에 넣는다.

`private_dot_key.tmpl`:

```text
{{- $host := default .chezmoi.hostname (get . "host") | lower -}}
{{- if eq $host "axiom" -}}
{{- include ".chezmoitemplates/axiom/.key" -}}
{{- else if eq $host "girl" -}}
{{- include ".chezmoitemplates/girl/.key" -}}
{{- else if has $host (list "ava" "kyolim") -}}
{{- include ".chezmoitemplates/windows/.key" -}}
{{- else -}}
{{- include ".chezmoitemplates/eve/.key" -}}
{{- end -}}
```

- [ ] **Step 5: 테스트가 통과하는지 확인한다**

Run: `mise run test:chezmoi-windows`
Expected: Step 3(Task 0)와 같은 세 줄.

- [ ] **Step 6: U1. chezmoi가 OneDrive 파일을 일반 파일로 읽는지 확인한다**

Run: `chezmoi --source ./chezmoi diff OneDrive/Documents/PowerShell/profile.ps1`
Expected: 일반 파일 diff. `unsupported` 오류가 나면 중단하고 보고한다.

- [ ] **Step 7: `.ai/RULES.md`를 갱신한다**

- Key Files의 chezmoi 절에 PowerShell profile 원본과 `.chezmoitemplates/windows/.key`를 적는다.
- Gotchas에 세 가지를 적는다. OneDrive 항목은 `ReparsePoint`를 갖는다. profile에 host 조건부 분기를 넣지 않는다. omp-manager와 `Update-Profile`이 `$PROFILE`을 고치면 apply가 막힌다.

- [ ] **Step 8: commit. 사용자 승인 시만**

```bash
git add chezmoi/OneDrive chezmoi/.chezmoiignore chezmoi/private_dot_key.tmpl tests/chezmoi-windows.ps1 .ai/RULES.md
git commit -m "feat(chezmoi): PowerShell profile을 Windows 배포 원본에 추가

crong@kyolimsoft.com"
```

---

### Task 3: worker link 판정 수정

**Files:**
- Modify: `scripts/windows-dotfiles.ps1:70-74` (`Test-IsReparsePoint`)
- Test: `tests/chezmoi-windows.ps1:202` 뒤(negative guard 4, 5), `:267-274` 뒤(배포 결과), `:301` 뒤(로컬 변경), `:323` 뒤(restore)

**Interfaces:**
- Consumes: Task 2의 관리 경로 4개.
- Produces: 바뀐 `Test-IsReparsePoint([string]$Path): bool`. true는 `ReparsePoint` bit가 있고 `LinkType`이 비어 있지 않은 경우뿐이다.

- [ ] **Step 1: 수정 전 실경로 dry-run이 실패하는지 확인한다**

Run: `pwsh -NoProfile -File windows/install.ps1 -DryRun`
Expected: `Linked parent directory`로 끝난다. OneDrive 경로 전에 다른 로컬 변경에 걸려 멈추면 그 오류를 기록하고 Step 5의 after 판정은 격리 테스트로 대신한다.

- [ ] **Step 2: 격리 테스트에 guard 4와 5를 추가한다**

`Negative guard 3`이 `.wezterm.lua` symlink를 원복한 직후에 넣는다.

```powershell
    # Negative guard 4: target이 없는 symlink도 link로 판정해야 한다
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$extDir\dangling-target.lua" -Force | Out-Null
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Unexpected link" "Dangling .wezterm.lua symlink"
    [System.IO.File]::Delete("$kHome\.wezterm.lua")

    # Negative guard 5: hard link는 일반 파일이다
    $hardSrc = Join-Path $extDir "hard-wezterm.lua"
    [System.IO.File]::WriteAllBytes($hardSrc, [System.IO.File]::ReadAllBytes("$Repo\windows\.wezterm.lua"))
    New-Item -ItemType HardLink -Path "$kHome\.wezterm.lua" -Target $hardSrc -Force | Out-Null
    $hardOut = @(& $Worker @kCommon -DryRun)
    Assert-True (-not (($hardOut -join "`n") -match "Unexpected link|Linked parent")) "Hard-linked .wezterm.lua must be a regular file"
    [System.IO.File]::Delete("$kHome\.wezterm.lua")
    New-Item -ItemType SymbolicLink -Path "$kHome\.wezterm.lua" -Target "$Repo\windows\.wezterm.lua" -Force | Out-Null
```

일반 파일 검사 목록(기존 `foreach ($f in @(".gitconfig", ...))`)에 `.key`와 `OneDrive\Documents\PowerShell\profile.ps1`를 더하고, 그 반복문 뒤에 배포 결과를 고정한다.

```powershell
    Assert-BytesEqual "$kHome\.key" "$Repo\chezmoi\.chezmoitemplates\windows\.key" ".key matches windows sops file"
    Assert-BytesEqual "$kHome\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "pwsh 7 profile matches chezmoi"
    Assert-BytesEqual "$kHome\OneDrive\Documents\PowerShell\profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\profile.ps1" "profile.ps1 matches chezmoi"
    Assert-BytesEqual "$kHome\OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" "$Repo\chezmoi\OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" "5.1 profile matches pwsh 7 source"
```

Idempotency check 바로 뒤에 로컬 변경 guard를 넣는다.

```powershell
    # 관리 중인 PowerShell profile의 로컬 수정은 거부되어야 한다
    $savedProfilePs1 = [System.IO.File]::ReadAllBytes("$kHome\OneDrive\Documents\PowerShell\profile.ps1")
    [System.IO.File]::WriteAllText("$kHome\OneDrive\Documents\PowerShell\profile.ps1", "local edit`n", $Utf8NoBom)
    Invoke-ExpectError { & $Worker @kCommon -DryRun } "Preserve local change" "Unreconciled PowerShell profile.ps1"
    [System.IO.File]::WriteAllBytes("$kHome\OneDrive\Documents\PowerShell\profile.ps1", $savedProfilePs1)
```

마지막 `Full restore + idempotent double restore`의 검사 뒤에 넣는다.

```powershell
    foreach ($f in @(".key", "OneDrive\Documents\PowerShell\profile.ps1", "OneDrive\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1")) {
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $kHome $f))) "Restore must remove newly created $f"
    }
```

- [ ] **Step 3: 테스트를 돌려 통과를 확인한다**

Run: `mise run test:chezmoi-windows`
Expected: 세 줄 모두 통과. 이 시점에는 worker가 바뀌지 않았으므로 격리 테스트는 이미 통과해야 한다.

- [ ] **Step 4: `Test-IsReparsePoint`를 고친다**

반환값을 `ReparsePoint` bit가 있고 `$item.LinkType`이 비어 있지 않은 경우로 좁힌다. OneDrive가 모든 항목에 bit를 붙이므로 bit만으로는 link와 구분되지 않는다는 why를 주석으로 단다.

- [ ] **Step 5: 수정 후 실경로 dry-run을 돌린다**

Run: `pwsh -NoProfile -File windows/install.ps1 -DryRun`
Expected: OneDrive 경로가 `Preserve local change`까지 진행한다. `Linked parent directory`가 나오면 되돌리고 중단한다.

- [ ] **Step 6: 격리 테스트를 다시 돌린다**

Run: `mise run test:chezmoi-windows`
Expected: 세 줄 모두 통과. 기존 link guard 1, 2와 guard 4, 5가 함께 통과해야 한다.

- [ ] **Step 7: commit. 사용자 승인 시만**

```bash
git add scripts/windows-dotfiles.ps1 tests/chezmoi-windows.ps1
git commit -m "fix(windows): OneDrive cloud 파일을 link로 오분류하는 guard 수정

crong@kyolimsoft.com"
```

---

### Task 4: kyolim 첫 적용과 사용 가이드

**Files:**
- Modify: `docs/okf/how-to/chezmoi-usage.md` (Windows 배포 대상 table과 주의사항)

**Interfaces:**
- Consumes: Task 0의 startup 시간, Task 3의 worker.
- Produces: kyolim에 배포된 profile 3개와 `~/.key`. 백업 경로 `~/.local/state/dotfiles-backups/powershell-profile-manual-<stamp>/`.

- [ ] **Step 1: ava 준비 확인. 중단 지점**

사용자에게 ava에 sops, `~/.config/sops/age/keys.txt`, `~/.key` 수신 준비가 됐는지 확인한다. OneDrive가 ava의 `$PROFILE`도 바꾸기 때문이다. 준비되지 않았으면 이 task를 멈추고 보고한다.

- [ ] **Step 2: 적용 전 startup 시간을 잰다**

```bash
pwsh -NoProfile -Command "1..5 | ForEach-Object { [math]::Round((Measure-Command { pwsh -NoLogo -Command exit }).TotalMilliseconds) }"
```

Expected: 다섯 개의 ms 값. 기록해 둔다.

- [ ] **Step 3: live 파일 3개를 백업 디렉터리로 옮긴다. 사용자 승인 필요**

```powershell
$stamp = Get-Date -Format "yyyyMMddHHmmss"
$bk = "$env:USERPROFILE\.local\state\dotfiles-backups\powershell-profile-manual-$stamp"
$d = "$env:USERPROFILE\OneDrive\Documents"
New-Item -ItemType Directory -Path "$bk\PowerShell", "$bk\WindowsPowerShell" -Force | Out-Null
Move-Item "$d\PowerShell\Microsoft.PowerShell_profile.ps1" "$bk\PowerShell\"
Move-Item "$d\PowerShell\profile.ps1" "$bk\PowerShell\"
Move-Item "$d\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" "$bk\WindowsPowerShell\"
$bk
```

Expected: 출력된 백업 경로에 세 파일이 있다. live 위치에는 없다.

- [ ] **Step 4: dry-run**

Run: `pwsh -NoProfile -File windows/install.ps1 -DryRun`
Expected: `N paths to update` 목록에 `OneDrive/Documents/...` 세 줄과 `.key`가 포함된다. link 오류가 없어야 한다. 최초 적용이라 다른 경로도 함께 나열된다.

- [ ] **Step 5: 적용. 사용자 승인 필요**

Run: `pwsh -NoProfile -File windows/install.ps1`
Expected: `Backup: <경로>` 한 줄. kyolim의 최초 chezmoi 적용이라 다른 관리 대상도 같이 배포된다.

- [ ] **Step 6: 재적용 없음 확인**

Run: `pwsh -NoProfile -File windows/install.ps1 -DryRun`
Expected: `kyolim dotfiles are up to date`.

- [ ] **Step 7: env 변수 9개가 있는지 확인한다. 값은 출력하지 않는다**

```bash
pwsh -NoLogo -Command "'OPENAI_API_KEY','ZAI_API_KEY','Z_AI_API_KEY','CONTEXT7_API_KEY','BRAVE_API_KEY','ANTHROPIC_API_KEY','WAKATIME_API_KEY','GEMINI_API_KEY','FIGMA_PAT' | ForEach-Object { '{0}: {1}' -f $_, [bool](Get-Item \"Env:$_\" -ErrorAction SilentlyContinue) }"
```

Expected: `NAME: True` 아홉 줄. 이어서 `Get-Command vi, ll, Show-Help`로 함수 존재를 확인하고, `$env:POSH_THEME`이나 prompt가 뜨는지 새 shell에서 육안 확인한다.

- [ ] **Step 8: 배포 bytes가 원본과 같은지 확인한다**

```bash
pwsh -NoProfile -Command "foreach (\$p in 'OneDrive\Documents\PowerShell\Microsoft.PowerShell_profile.ps1','OneDrive\Documents\PowerShell\profile.ps1') { '{0}: {1}' -f \$p, ((Get-FileHash "chezmoi/\$p").Hash -eq (Get-FileHash \"\$env:USERPROFILE/\$p\").Hash) }; 'CR in deployed: ' + @([System.IO.File]::ReadAllBytes(\"\$env:USERPROFILE\OneDrive\Documents\PowerShell\profile.ps1\") | Where-Object { \$_ -eq 13 }).Count"
```

Expected: 두 줄 모두 `True`, `CR in deployed: 0`.

- [ ] **Step 9: 값이 백업과 같은지 확인한다**

Task 1 Step 1의 검증 스크립트에서 `sops -d chezmoi/.chezmoitemplates/windows/.key`를 `sops -d "$HOME/.key"`로, live 경로를 Step 3의 `$bk\PowerShell\profile.ps1`로 바꿔 돌린다.
Expected: `NAME: True` 아홉 줄.

- [ ] **Step 10: 5.1 기동**

```bash
powershell.exe -NoLogo -Command "exit 0" 2>&1; echo "exit=$?"
```

Expected: profile 관련 오류 출력 없이 `exit=0`.

- [ ] **Step 11: age key가 없을 때 shell이 뜨는지 확인한다**

```bash
SOPS_AGE_KEY_FILE='X:\nope.txt' pwsh -NoLogo -Command "exit 0" 2>&1 | tail -3; echo "exit=${PIPESTATUS[0]}"
```

Expected: 경고 1줄과 `exit=0`. sops의 stderr 원문이 쏟아지면 `profile.ps1`의 `2>$null`을 점검한다.

- [ ] **Step 12: 적용 후 startup 시간을 잰다**

Step 2와 같은 명령. 다섯 개의 ms 값을 Step 2 값과 나란히 기록한다.

- [ ] **Step 13: 사용 가이드 갱신**

`docs/okf/how-to/chezmoi-usage.md`의 Windows 절에 세 가지를 더한다.

- 배포 대상 table에 profile 3개와 `.key` 행.
- 주의사항: ava를 먼저 준비할 것. OneDrive가 두 머신의 `$PROFILE`을 같은 파일로 맞춘다는 것.
- 기존 비관리 파일을 원본과 다른 내용으로 처음 가져올 때의 절차. 백업으로 옮기고 다시 실행한다.

- [ ] **Step 14: 전체 검증**

Run: `mise run verify`
Expected: 모든 check 통과. non-Windows 전용 task는 `[skip]`으로 표시된다.

- [ ] **Step 15: commit. 사용자 승인 시만**

```bash
git add docs/okf/how-to/chezmoi-usage.md
git commit -m "docs(okf): PowerShell profile 배포와 첫 적용 절차 안내

crong@kyolimsoft.com"
```

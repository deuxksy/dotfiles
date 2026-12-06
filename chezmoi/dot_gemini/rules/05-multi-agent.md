# Multi-Agent

## 검증 (zzizily verify로 이관)

검증 실행 로직(3단계 티어, Codex+Antigravity 2-Way, 라우팅, B/R/A/T 포맷, 충돌 해결)은
zzizily plugin의 `verify` 컴포넌트(skill + subagent)로 이관됨.

**자동 트리거**: 사용자 명시적 입력에서 '검증'/'verify'/'리뷰해줘' + 검증 대상(spec/plan/diff)
감지 시 `/review:verify` 자동 호출.
**제외**(무한 루프 방지): 이미 verify 실행 중 / 리포트 출력 중 / opt-out 플래그 세션에서는 트리거 안 함.

**인프라 설정**(아래 각 섹션 유지, Source of Truth): 검증 시 zzizily verify가 소비.

### 검증 및 서브 에이전트 라우팅 우선순위 (Claude Code 기준)

- **Plan A: Codex (MCP)** (`mcp__codex__codex` / `mcp__codex__codex-reply`): `gpt-5.6-sol`을 통한 대화형 코드 검증 및 심층 분석
- **Plan B: Antigravity CLI (`agy`)**: `agy -p "..."`를 통한 Gemini 대용량 컨텍스트 2-Way 교차 검증
- **Plan C (Option): LLM CLI (`llm`)**: Tailscale Aperture 게이트웨이를 통한 독립 3자 모델 교차 검증
  - `llm -t review` (Alibaba): 빠른 코드 diff 리뷰 & 버그 탐지
  - `llm -t audit` (Kimi): 시스템 아키텍처/기획/엣지케이스 심층 추론 감사

- Codex: MCP 설정·파라미터 → 아래 `## Codex` 섹션
- Holmes/Serena: 도메인 에이전트 → 아래 각 섹션

## Antigravity Subagent (Superpowers)

`subagent-driven-development` 등 Superpowers 실행 시 `invoke_subagent`의 `Model` 파라미터는 태스크 난이도에 따라 분배한다.

| 태스크 성격 | `Model` 파라미터 | 비고 |
| :--- | :--- | :--- |
| 단순 구현 / 보일러플레이트 / 단위 테스트 | `flash` | Plan이 구체적일 때 빠른 병렬 처리 |
| 일반 / 복합 기능 구현 | `inherit` | 메인 세션 모델 유지 |
| 핵심 아키텍처 / 디버깅 / 코드 리뷰 | `pro` | `requesting-code-review`, `systematic-debugging` 등 |

## Codex (MCP + Bash Hybrid)

Codex PRO 구독(gpt-5.6-sol)을 서브 에이전트로 활용.

### Routing

- **MCP** (`mcp__codex__codex` / `mcp__codex__codex-reply`): 코드 검증, 교차 비교, 대화형 위임
- **Bash** (`codex exec`): 일회성 코드 생성, PR 리뷰(`codex exec review --uncommitted` 또는 `--base BRANCH`)
- **Bash** (`codex cloud`): Cloud 태스크 제출/조회/적용

### Default Parameters

- 모델: `gpt-5.6-sol` (상기 모델 중 상황에 맞게 선택)
- 샌드박스: `workspace-write`
- 승인 정책: `on-failure`

### Available Models

GPT-5.6 세대는 번호(5.6)가 세대, 이름(Sol/Terra/Luna)이 영구 capability tier를 의미한다. Terra/Luna는 standard ChatGPT 대화에서 선택 불가, Codex/API에서만 사용 가능.

| 모델            | 용도                                           |
| :-------------- | :--------------------------------------------- |
| `gpt-5.6-sol`   | 기본, 복잡한 분석/설계 (플래그십, agentic)     |
| `gpt-5.6-terra` | 표준 작업, 비용 효율 (GPT-5.5 성능, 절반 비용) |
| `gpt-5.6-luna`  | 빠른 검증, 대용량 작업 (최저비용·최고속)       |

### Use Cases

1. **코드 검증**: 완성된 코드의 sandbox 실행, 버그 탐지
2. **PR 리뷰**: `codex exec review --uncommitted`로 변경사항 자동 리뷰
3. **교차 비교**: 동일 프롬프트를 양쪽에 실행 → 결과 비교/분석

## Holmes

- MCP 미지원, Bash로 호출
- 환경변수: `OPENAI_API_KEY` + `OPENAI_API_BASE=http://ai/v1`
- 모델: `--model openai/<model>` (litellm provider prefix 필수)
- 인프라/로그 종합 조사에 활용

## Serena

- MCP 서버(`serena start-mcp-server`)로 코드 심볼 분석
- 선언/참조/구현 탐색, 심볼 리네임/삭제 등 코드 내비게이션

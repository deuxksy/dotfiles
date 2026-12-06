#!/usr/bin/env bash
# Claude Code Stop hook
# 이번 턴(지난 Stop 이후 추가된 줄)의 응답 텍스트에 중국어(한자 연속)나 일본어(가나)가 있으면
# 중단(block)하고 한국어로 다시 쓰게 한다. 규칙: 00-profile.md "모든 응답, 설명, 주석은 한국어".
# 검사 대상은 assistant의 text 블록과 도구 호출 설명(description)이다.
# thinking, 도구 입력 본문, 도구 결과는 보지 않는다.
# 사용자가 "중국어 허용", "일본어 허용", "한자 허용"을 쓴 턴은 검사하지 않는다.

set -u

# 히라가나, 가타카나(가운데점 U+30FB 제외), 가타카나 확장, 반각 가타카나
KANA_RE='[\x{3040}-\x{309F}\x{30A0}-\x{30FA}\x{30FC}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]'
STATE_DIR="${TMPDIR:-/tmp}/claude-korean-only"
ALLOW_MARKS="중국어 허용|일본어 허용|한자 허용"

count_kana() {
  perl -CSD -e 'my $n = 0; while (<STDIN>) { $n += () = /'"$KANA_RE"'/g } print $n'
}

# 한글 2글자 이상 연속은 한국어 문장에 나오지 않는다. 중국어·일본어의 한자 단어를 뜻한다.
count_han_runs() {
  perl -CSD -e 'my $n = 0; while (<STDIN>) { $n += () = /\p{Han}{2,}/g } print $n'
}

payload="$(cat)"
transcript="$(printf '%s' "$payload" | jq -r '.transcript_path // empty' 2>/dev/null)"
[ -n "$transcript" ] && [ -f "$transcript" ] || exit 0

session="$(printf '%s' "$payload" | jq -r '.session_id // "default"' 2>/dev/null)"
[ -n "$session" ] || session="default"
session="$(printf '%s' "$session" | tr -c 'A-Za-z0-9._-' '_')"
stop_active="$(printf '%s' "$payload" | jq -r 'if .stop_hook_active then "true" else "false" end' 2>/dev/null)"
[ -n "$stop_active" ] || stop_active="false"

# 어디까지 검사했는지 줄 번호로 기록한다. 파일이 짧아지면(교체되면) 처음부터 다시 본다.
mkdir -p "$STATE_DIR" 2>/dev/null
state_file="$STATE_DIR/${session}.pos"
start="0"
if [ -f "$state_file" ]; then
  saved="$(tr -dc '0-9' < "$state_file" 2>/dev/null)"
  [ -n "$saved" ] && start="$saved"
fi
total="$(wc -l < "$transcript" | tr -dc '0-9')"
[ -n "$total" ] || exit 0
if [ "$total" -lt "$start" ]; then start="0"; fi
if [ "$total" -le "$start" ]; then exit 0; fi

new_lines="$(tail -n +"$((start + 1))" "$transcript" 2>/dev/null)"
printf '%s\n' "$total" > "$state_file" 2>/dev/null

assistant_text="$(printf '%s\n' "$new_lines" \
  | jq -rn '[ inputs | select(.type == "assistant") | .message.content[]?
             | if .type == "text" then .text elif .type == "tool_use" then (.input.description // empty) else empty end ] | join("\n")' 2>/dev/null)"
user_text="$(printf '%s\n' "$new_lines" \
  | jq -rn '[ inputs | select(.type == "user") | .message.content | if type == "string" then . else [ .[]? | select(.type == "text") | .text ] | join("\n") end ] | join("\n")' 2>/dev/null)"

kana="$(printf '%s' "$assistant_text" | count_kana)"
han="$(printf '%s' "$assistant_text" | count_han_runs)"
[ -n "$kana" ] || kana="0"
[ -n "$han" ] || han="0"

if printf '%s' "$user_text" | grep -qE "$ALLOW_MARKS"; then
  exit 0
fi
if [ "$kana" -eq 0 ] && [ "$han" -eq 0 ]; then
  exit 0
fi

found="중국어(한자 단어) ${han}곳"
[ "$kana" -eq 0 ] || found="${found}, 일본어(가나) ${kana}글자"

if [ "$stop_active" = "true" ]; then
  # 이미 한 번 재시도한 뒤다. 무한 반복을 막기 위해 통과시키고 경고만 남긴다.
  printf '{"decision":"approve","systemMessage":"응답에 %s이(가) 남아 있습니다. 수동 확인이 필요합니다."}\n' "$found"
  exit 0
fi

printf '{"decision":"block","reason":"언어 규칙 위반: 이번 응답에 %s이(가) 감지됐습니다. 같은 내용을 한국어로만 다시 작성하세요. IT 용어만 영어로 두고, 나머지는 모두 한국어로 씁니다."}\n' "$found"
exit 0

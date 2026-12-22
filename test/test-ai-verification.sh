#!/usr/bin/env bash
# N-11 인수 테스트 — 경험 카드의 ai_usage.verification(AI 출력을 어떻게 검증·수정했나).
# 구현 전에 사용자가 검토한 완료 기준이다. 구현이 맞추기 어렵다고 이 파일을 고치지 않는다.
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
E="$REPO/bin/jobstack-exp.mjs"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  [PASS] $1"; }
bad() { FAIL=$((FAIL+1)); echo "  [FAIL] $1: ${2:-}"; }
has() { if grep -qF -- "$2" <<<"$3"; then ok "$1"; else bad "$1" "$3"; fi; }   # has 이름 문자열 본문

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export JOBSTACK_STATE_DIR="$WORK/state"
F="$JOBSTACK_STATE_DIR/profiles/experiences.yaml"
mkdir -p "$(dirname "$F")"
base=(--problem p --role r --action a --change c)
ai=(--ai-usage-tool "Claude Code" --ai-usage-task "리팩터링 검토" --ai-usage-effect "2h -> 40m")
V="회귀 테스트를 돌리고 제안 3건 중 1건은 직접 고침"

# 거부되어야 하고 파일은 그대로여야 한다: rejects 이름 명령...
rejects() {
  local name="$1"; shift
  local before after out rc
  before=$(cat "$F"); out=$("$@" 2>&1); rc=$?; after=$(cat "$F")
  if [ $rc -eq 1 ] && [ "$before" = "$after" ]; then ok "$name"; else bad "$name" "rc=$rc out=$out"; fi
}

echo "## 1. 옛 카드 호환"
cat > "$F" <<'YAML'
# 손으로 적은 메모
- id: exp-20260901-01
  title: 옛 AI 카드
  problem: p
  role: r
  action: a
  change: c
  numbers: ""
  job_link_tags: []
  ai_usage:
    tool: Claude Code
    task: 리팩터링 검토
    effect: 2h -> 40m
  created_at: 2026-09-01T02:00:00Z
- id: exp-20260901-02
  title: AI 안 쓴 카드
  problem: p
  role: r
  action: a
  change: c
  numbers: ""
  job_link_tags: []
  ai_usage: null
  created_at: 2026-09-01T02:00:00Z
YAML
OUT=$("$E" validate 2>&1); RC=$?
[ $RC -eq 0 ] && ok "verification 없는 옛 카드도 validate 통과" || bad "옛 카드 validate" "$OUT"
"$E" update exp-20260901-01 --title "제목만 바꿈" >/dev/null 2>&1; RC=$?
[ $RC -eq 0 ] && ! grep -q 'verification' "$F" && ok "다른 필드를 고쳐도 verification 을 멋대로 넣지 않음" || bad "옛 카드 update" "rc=$RC"
has "list 가 보강할 카드 수를 알림" "AI 검증 보강 필요 1장" "$("$E" list 2>&1)"
"$E" update exp-20260901-01 --ai-usage-verification "$V" >/dev/null 2>&1; RC=$?
[ $RC -eq 0 ] && has "옛 카드에 verification 만 더할 수 있음" "verification: $V" "$(cat "$F")" || bad "verification 만 update" "rc=$RC"
has "나머지 AI 값은 그대로" "effect: 2h -> 40m" "$(cat "$F")"
has "파일의 주석은 그대로" "# 손으로 적은 메모" "$(cat "$F")"

echo "## 2. 저장"
OUT=$("$E" add --title "새 카드" "${base[@]}" "${ai[@]}" --ai-usage-verification "$V 둘" 2>&1); RC=$?
[ $RC -eq 0 ] && has "add 로 저장" "verification: $V 둘" "$(cat "$F")" || bad "add" "rc=$RC out=$OUT"
OUT=$("$E" add --json '{"title":"JSON 카드","problem":"p","role":"r","action":"a","change":"c","ai_usage":{"tool":"t","task":"k","effect":"e","verification":"원문과 대조"}}' 2>&1); RC=$?
[ $RC -eq 0 ] && has "--json 으로 저장" "verification: 원문과 대조" "$(cat "$F")" || bad "add --json" "rc=$RC out=$OUT"
"$E" add --title "검증 없는 AI 카드" "${base[@]}" "${ai[@]}" >/dev/null 2>&1; RC=$?
[ $RC -eq 0 ] && ok "verification 없이도 add 가능(기존 사용법 유지)" || bad "verification 없는 add" "rc=$RC"
"$E" update exp-20260901-01 --ai-usage-tool "Cursor" >/dev/null 2>&1
has "도구만 바꿔도 verification 은 남음" "verification: $V" "$("$E" show exp-20260901-01 2>&1)"
OUT=$("$E" validate 2>&1); RC=$?
[ $RC -eq 0 ] && ok "저장한 카드가 validate 통과" || bad "validate" "$OUT"

echo "## 3. 거부 (파일 미변경)"
rejects "add: 공백만 있는 verification" "$E" add --title t "${base[@]}" "${ai[@]}" --ai-usage-verification "  "
rejects "add: 도구·과업·효과 없이 verification 만" "$E" add --title t "${base[@]}" --ai-usage-verification "$V"
rejects "add --json: 문자열이 아닌 verification" "$E" add --json '{"title":"t","problem":"p","role":"r","action":"a","change":"c","ai_usage":{"tool":"t","task":"k","effect":"e","verification":["x"]}}'
rejects "update: 공백으로 덮어쓰기" "$E" update exp-20260901-01 --ai-usage-verification "  "
rejects "update: ai_usage 없는 카드에 verification 만" "$E" update exp-20260901-02 --ai-usage-verification "$V"
sed 's/^\( *verification:\).*/\1 "   "/' "$F" > "$WORK/bad.yaml"
OUT=$("$E" validate "$WORK/bad.yaml" 2>&1); RC=$?
[ $RC -eq 1 ] && has "validate: 공백 verification 검출" "verification" "$OUT" || bad "validate 공백 verification" "rc=$RC"

echo "## 4. list"
has "보강 필요 집계(5장 중 1장)" "AI 검증 보강 필요 1장" "$("$E" list 2>&1)"
CHECK=$("$E" list --json 2>/dev/null | node -e '
const d = JSON.parse(require("fs").readFileSync(0, "utf8"));
const got = d.cards.map((c) => c.ai_verification_present).join();
const old = d.cards.every((c) => "ai_usage_present" in c && "numbers_verdict" in c);
console.log(d.needs_ai_verification === 1 && got === "true,false,true,true,false" && old ? "OK" : `needs=${d.needs_ai_verification} present=${got}`);
' 2>&1)
[ "$CHECK" = OK ] && ok "list --json 에 ai_verification_present·needs_ai_verification 추가, 기존 키 유지" || bad "list --json" "$CHECK"

echo "## 5. 스킬이 값을 읽는다 (문구 검사)"
G="$REPO/templates/ai-usage-guide.md"
[ -f "$G" ] && ok "templates/ai-usage-guide.md 있음" || bad "ai-usage-guide.md" "없음"
for w in "문제" "도구 선택 이유" "검증" "결과" "단순 질의응답" "과장"; do
  grep -qF "$w" "$G" 2>/dev/null && ok "가이드가 다룸: $w" || bad "가이드가 다룸" "$w"
done
for s in resume career-history portfolio cover-letter; do
  grep -qF 'references/ai-usage-guide.md' "$REPO/$s/SKILL.md" && grep -qF 'ai_usage' "$REPO/$s/SKILL.md" \
    && ok "$s 본문이 ai_usage 와 가이드를 가리킴" || bad "$s 본문" "ai_usage 또는 가이드 참조 없음"
  cmp -s "$G" "$REPO/$s/references/ai-usage-guide.md" && ok "$s 의 가이드 복제본이 원본과 같음" || bad "$s 복제본" "없거나 다름"
done
grep -F '| 검증 방법 |' "$REPO/templates/structured-modes.md" | grep -qF 'ai_usage.verification' \
  && ok "구조화 모드의 '검증 방법'을 카드 값으로 채움" || bad "structured-modes.md" "검증 방법 행에 ai_usage.verification 없음"
grep -qF 'ai_usage.verification' "$REPO/docs/experience-card-schema.md" && ok "스키마 문서에 필드 설명" || bad "스키마 문서" "ai_usage.verification 없음"
grep -qF -- '--ai-usage-verification' "$REPO/experience-bank/SKILL.md" && ok "experience-bank 가 이 값을 물어 저장" || bad "experience-bank" "--ai-usage-verification 없음"

echo ""
echo "PASS: $PASS / FAIL: $FAIL"
[ "$FAIL" -eq 0 ]

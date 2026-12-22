#!/usr/bin/env bash
# 끝내기 전에 도는 빠른 검사. 새 복제본에서도 그대로 돈다: bash scripts/check.sh
#
# - test/ 의 테스트를 이름으로 찾아 동시에 돌린다. 새 test-*.sh·test-*.mjs 는 자동으로 포함된다.
# - 테스트마다 빈 HOME 을 줘서 실제 ~/.claude·~/.jobstack 을 건드리지 않는다.
# - 하나라도 실패하면 1 로 끝나고, 실패한 항목과 출력 끝부분을 마지막에 보여 준다.
# - run-integration-test.sh 는 같은 테스트를 하나씩 다시 돌려 느리므로 CI 에 맡긴다.
#   run-evals.sh 는 API 비용이 들어 넣지 않는다.
# 동시 실행 수는 CHECK_JOBS 로 바꾼다.
set -u
cd "$(dirname "$0")/.." || exit 1

for tool in node npm python3 git; do
  command -v "$tool" >/dev/null 2>&1 || { echo "[FAIL] $tool 이 없습니다"; exit 1; }
done

WORK="$(mktemp -d "${TMPDIR:-/tmp}/jobstack-check.XXXXXX")" || exit 1
trap 'rm -rf "$WORK"' EXIT

if [ ! -d bin/node_modules ]; then
  echo "bin/ 의존성 설치 (브라우저 제외)"
  (cd bin && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --no-audit --no-fund) >"$WORK/npm.log" 2>&1 \
    || { tail -n 20 "$WORK/npm.log"; echo "[FAIL] npm install"; exit 1; }
fi

# 가장 오래 걸리는 것을 먼저 시작한다
{
  echo lint-conventions.sh
  echo run-golden.sh
  (cd test && ls test-*.sh test-*.mjs)
} >"$WORK/list"

run_one() {
  name="$1"
  home="$WORK/home-$name"
  mkdir -p "$home"
  case "$name" in
    test-skill-size.sh) set -- bash "test/$name" --frontmatter ;;
    *.mjs) set -- node "test/$name" ;;
    *) set -- bash "test/$name" ;;
  esac
  if HOME="$home" JOBSTACK_STATE_DIR="$home/.jobstack" JOBSTACK_NPM_AUTO_INSTALL=0 \
    "$@" >"$WORK/$name.log" 2>&1 </dev/null; then
    echo "ok    $name"; : >"$WORK/$name.ok"
  else
    echo "FAIL  $name"
  fi
}
export -f run_one
export WORK

JOBS="${CHECK_JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
xargs -n 1 -P "$JOBS" bash -c 'run_one "$1"' _ <"$WORK/list"

# 결과 파일로 판정한다. 중간에 죽어서 결과가 없는 테스트도 실패로 센다
total=0; failed=""
while read -r name; do
  total=$((total + 1))
  [ -f "$WORK/$name.ok" ] || failed="$failed $name"
done <"$WORK/list"

if [ -n "$failed" ]; then
  for name in $failed; do
    echo; echo "--- $name"
    # 실패한 항목이 출력 중간에 묻히지 않게 먼저 보여 준다
    grep -F '[FAIL]' "$WORK/$name.log" 2>/dev/null | head -n 10
    echo "  (출력 끝부분)"; tail -n 8 "$WORK/$name.log" 2>/dev/null
  done
  echo; echo "[FAIL] 실패:${failed}"
  exit 1
fi
echo "[PASS] ${total}개 통과"

---
name: verify
description: jobstack 을 임시 HOME 에 설치하고 스크립트를 실제로 돌려 변경이 동작하는지 확인한다. bin/, 스킬 본문, install.sh, 카드·트래커 형식을 바꾼 뒤 끝내기 전에 사용한다.
---

# 실제로 돌려 확인하기

테스트 통과와 별개로, 사용자가 하는 순서대로 돌려 보고 출력을 눈으로 읽는다.

`install.sh` 는 HOME 의 스킬 폴더를 지우고 심링크로 바꾸며, 상태 파일에는 실제 이력이 들어 있다. 그래서 언제나 임시 HOME 에서 돌린다. `jobstack-cron install` 은 HOME 을 바꿔도 실제 crontab·launchd 를 고치므로 여기서 부르지 않는다.

## 기본 흐름

셸 변수는 다음 명령으로 이어지지 않으니 한 번에 돌린다.

```bash
cd "$(git rev-parse --show-toplevel)"
[ -d bin/node_modules ] || (cd bin && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install --no-audit --no-fund)
export HOME="$(mktemp -d)"
export JOBSTACK_STATE_DIR="$HOME/.jobstack" JOBSTACK_NPM_AUTO_INSTALL=0

./install.sh
bash "$HOME/.claude/skills/auto/scripts/preamble.sh" auto verify

bin/jobstack-exp.mjs add --title "결제 지연 개선" --problem "응답 350ms" --role "캐싱 설계" \
  --action "Redis 도입" --change "350ms -> 15ms" --numbers "350ms -> 15ms" \
  --ai-usage-tool "Claude Code" --ai-usage-task "리팩터링 검토" --ai-usage-effect "2h -> 40m"
bin/jobstack-exp.mjs list
bin/jobstack-exp.mjs validate
cat "$JOBSTACK_STATE_DIR/profiles/experiences.yaml"

bin/jobstack-tracker add --company 테스트회사 --position 백엔드
bin/jobstack-tracker list
```

## 볼 것

- 설치된 스킬이 16개이고 프리앰블이 오류 없이 변수를 내는가
- 방금 넣은 값이 `list` 와 YAML 에 그대로 보이고 `validate` 가 PASS 인가
- 바꾼 기능을 위 흐름에 한 단계 더해 직접 돌렸는가. 잘못된 입력도 하나 넣어 거부되고 파일이 그대로인지 본다
- 저장 형식을 바꿨다면 `main` 의 스크립트로 만든 파일을 새 스크립트가 읽고 고칠 수 있는가

## 보고

돌린 명령과 핵심 출력을 붙인다. 못 돌린 것은 이유와 함께 적는다. 스킬 문구가 대화에서 잘 따라지는지는 `test/run-evals.sh` 로만 알 수 있고 API 비용이 드니, 돌리지 말고 필요하다고만 적는다.

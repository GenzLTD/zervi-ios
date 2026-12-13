#!/usr/bin/env bash
# iOS 全链路探针：按 App 调用面打 CN（主）+ SG（接线/免测内容）
# 能通记 PASS，堵点记 BLOCK + 状态码/摘要。不改现网。
set -u
CN="${CN_BASE:-http://106.52.73.17}"
SG="${SG_BASE:-https://api.genz.ltd}"
CN_EMAIL="${CN_EMAIL:-ios.dualtrack.1794742142@looma.test}"
CN_PASS="${CN_PASS:-looma1234}"
SG_EMAIL="${SG_EMAIL:-beta_free@looma.test}"
SG_PASS="${SG_PASS:-looma123}"
OUT="${E2E_OUT:-$HOME/Desktop/ios-dual-track-fullchain-$(date +%Y%m%d-%H%M).md}"

login() {
  local base="$1" email="$2" pass="$3"
  curl -sS --max-time 25 -X POST "$base/v1/auth/login" \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"$email\",\"password\":\"$pass\"}"
}

# probe METHOD URL TOKEN [json_body]
# prints: STATUS|BODY_PREFIX
probe() {
  local method="$1" url="$2" tok="${3:-}" body="${4:-}"
  local args=(-sS --max-time 45 -o /tmp/fc-body.json -w '%{http_code}' -X "$method" "$url"
    -H 'Accept: application/json')
  [ -n "$tok" ] && args+=(-H "Authorization: Bearer $tok")
  if [ -n "$body" ]; then
    args+=(-H 'Content-Type: application/json' -d "$body")
  fi
  local code
  code=$(curl "${args[@]}" 2>/dev/null || echo 000)
  local summary
  summary=$(python3 - <<'PY' 2>/dev/null
import json
try:
  d=json.load(open("/tmp/fc-body.json"))
  if isinstance(d, dict):
    keys=("error","message","status","answer","count","resumes","jobs","matches","user_id","tier","level","xp")
    bits=[]
    for k in keys:
      if k in d:
        v=d[k]
        if isinstance(v,str) and len(v)>60: v=v[:60]+"…"
        if isinstance(v,list): v=f"list({len(v)})"
        bits.append(f"{k}={v}")
    print("; ".join(bits)[:180] or str(d)[:120])
  else:
    print(str(d)[:120])
except Exception as e:
  raw=open("/tmp/fc-body.json","rb").read()[:120]
  print(raw.decode("utf-8","replace"))
PY
)
  echo "$code|$summary"
}

row() {
  local track="$1" name="$2" expect="$3" result="$4"
  local code="${result%%|*}"
  local sum="${result#*|}"
  local verdict=BLOCK
  if [[ "$expect" == "2xx" && "$code" =~ ^2 ]]; then verdict=PASS
  elif [[ "$expect" == "2xx|403" ]] && { [[ "$code" =~ ^2 ]] || [ "$code" = "403" ]; }; then verdict=PASS
  elif [[ "$expect" == "2xx|404" ]] && { [[ "$code" =~ ^2 ]] || [ "$code" = "404" ]; }; then verdict=PASS
  elif [[ "$expect" == "401|403" ]] && { [ "$code" = "401" ] || [ "$code" = "403" ]; }; then verdict=PASS
  elif [ "$code" = "$expect" ]; then verdict=PASS
  fi
  # soft: consent_required / region_not_supported = 门禁半通
  if [ "$verdict" = BLOCK ] && [[ "$sum" == *consent_required* || "$sum" == *region_not_supported* ]]; then
    verdict=GATE
  fi
  echo "| $track | $name | $expect | $code | $verdict | ${sum//|/¦} |"
}

{
  echo "# iOS 全链路探针（能跑多少算多少）"
  echo
  echo "- 时间：$(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "- CN 账号：\`$CN_EMAIL\`"
  echo "- SG 账号：\`$SG_EMAIL\`（内容层免测）"
  echo "- 口径：PASS=业务通；GATE=授权门禁（客户端可走）；BLOCK=堵点；SKIP=本轮免测"
  echo

  echo "### 登录取 token"
  CN_BODY=$(login "$CN" "$CN_EMAIL" "$CN_PASS")
  SG_BODY=$(login "$SG" "$SG_EMAIL" "$SG_PASS")
  CN_TOK=$(python3 -c "import json,sys;print(json.load(sys.stdin).get('access_token',''))" <<<"$CN_BODY" 2>/dev/null || true)
  SG_TOK=$(python3 -c "import json,sys;print(json.load(sys.stdin).get('access_token',''))" <<<"$SG_BODY" 2>/dev/null || true)
  echo "- CN token: ${CN_TOK:+OK}${CN_TOK:-FAIL}"
  echo "- SG token: ${SG_TOK:+OK}${SG_TOK:-FAIL}"
  echo

  # try grant common consents on CN so jobs/ask don't stick on GATE
  if [ -n "$CN_TOK" ]; then
    for sc in ask_rag jobseeker credit_check; do
      curl -sS --max-time 20 -X POST "$CN/v1/compliance/consent/grant" \
        -H "Authorization: Bearer $CN_TOK" -H 'Content-Type: application/json' \
        -d "{\"scope\":\"$sc\"}" >/dev/null 2>&1 || true
    done
  fi

  echo "| 轨 | 能力（对齐 iOS UI） | 期望 | HTTP | 判定 | 摘要 |"
  echo "|---|---|---|---|---|---|"

  # --- CN matrix ---
  if [ -n "$CN_TOK" ]; then
    row CN "health" 2xx "$(probe GET "$CN/health")"
    row CN "auth/profile" 2xx "$(probe GET "$CN/v1/auth/profile" "$CN_TOK")"
    row CN "consent/status" "2xx|404" "$(probe GET "$CN/v1/compliance/consent/status" "$CN_TOK")"
    row CN "ask（问答）" 2xx "$(probe POST "$CN/v1/ask" "$CN_TOK" '{"query":"全链路探针：一句话介绍自己","session_history":[]}')"
    row CN "game/profile（母舰）" 2xx "$(probe GET "$CN/v1/game/profile" "$CN_TOK")"
    row CN "game/profile-sync" 2xx "$(probe POST "$CN/v1/game/profile-sync" "$CN_TOK" '{"personality_type":"探索者","personality_detail":"fullchain-probe"}')"
    row CN "game/mission-complete" 2xx "$(probe POST "$CN/v1/game/mission-complete" "$CN_TOK" '{"mission_id":"personality","xp_reward":50}')"
    row CN "game/fleet/create" 2xx "$(probe POST "$CN/v1/game/fleet/create" "$CN_TOK" "{\"name\":\"probe-$(date +%s)\"}")"
    row CN "jobs/list（求职列表）" 2xx "$(probe GET "$CN/v1/jobs/list" "$CN_TOK")"
    row CN "jobs/match（匹配）" 2xx "$(probe POST "$CN/v1/jobs/match" "$CN_TOK" '{"resume_text":"计算机大四 求职后端","top_k":3}')"
    row CN "resume/list（我的简历）" 2xx "$(probe GET "$CN/v1/resume/list" "$CN_TOK")"
    row CN "job-posts（合伙人看板）" "2xx|403" "$(probe GET "$CN/v1/job-posts" "$CN_TOK")"
    row CN "credit/check-company（企查）" 2xx "$(probe POST "$CN/v1/credit/check-company" "$CN_TOK" '{"company_name":"腾讯科技"}')"
    row CN "quota" 2xx "$(probe GET "$CN/v1/quota" "$CN_TOK")"
    row CN "referral/my-codes" 2xx "$(probe GET "$CN/v1/referral/my-codes" "$CN_TOK")"
  else
    echo "| CN | login | 2xx | - | BLOCK | 无 token |"
  fi

  # --- SG matrix (wiring; ask content SKIP) ---
  if [ -n "$SG_TOK" ]; then
    row SG "health" 2xx "$(probe GET "$SG/health")"
    row SG "auth/profile" 2xx "$(probe GET "$SG/v1/auth/profile" "$SG_TOK")"
    row SG "ask（内容免测，只看接线）" 2xx "$(probe POST "$SG/v1/ask" "$SG_TOK" '{"query":"ping","session_history":[]}')"
    row SG "game/profile" 2xx "$(probe GET "$SG/v1/game/profile" "$SG_TOK")"
    row SG "jobs/list" 2xx "$(probe GET "$SG/v1/jobs/list" "$SG_TOK")"
    row SG "resume/list" 2xx "$(probe GET "$SG/v1/resume/list" "$SG_TOK")"
    row SG "job-posts" "2xx|403" "$(probe GET "$SG/v1/job-posts" "$SG_TOK")"
    row SG "credit/check-company" 2xx "$(probe POST "$SG/v1/credit/check-company" "$SG_TOK" '{"company_name":"Tencent"}')"
  else
    echo "| SG | login | 2xx | - | BLOCK | 无 token |"
  fi

  echo
  echo "## 堵点清单（自动抽取 BLOCK）"
} | tee "$OUT"

# second pass to list BLOCKs from the table we just wrote — simpler: re-run summary via python on OUT
python3 - <<PY
from pathlib import Path
p=Path("$OUT")
lines=p.read_text(encoding="utf-8").splitlines()
blocks=[l for l in lines if "| BLOCK |" in l or "|GATE|" in l.replace(" ","") and "GATE" in l]
# fix: match GATE and BLOCK
blocks=[l for l in lines if "| BLOCK |" in l or "| GATE |" in l]
print()
if not blocks:
  print("- （无 BLOCK/GATE 行，或表格式未命中）")
else:
  for l in blocks:
    print("-", l)
open("$OUT","a",encoding="utf-8").write("\n".join(["","## 堵点清单（自动）"]+[("- "+l if not l.startswith("-") else l) for l in blocks]+[
"",
"## UI 仍须点按（API 代替不了）",
"- 母舰：人格测评 sheet 选特质 → 完成任务动画",
"- 母舰：组建/加入舰队 UI",
"- 求职：点「匹配」并走 consent 弹窗",
"- 我的：简历上传（需选文件）",
"- 支付/升级：仅展示静态档，不打 SG CN plans",
"",
"## 说明",
"- GATE=consent_required 等门禁：客户端有弹窗路径，算半通，记堵点便于补点按。",
"- SG ask 即使 200 若为 DeepSeek 失败模板，内容仍免测。",
""
]))
print("wrote", "$OUT")
PY

#!/usr/bin/env bash
# iOS 双轨 E2E 前置冒烟（不经 UI）：同一名册账号打 SG + CN。
# 用法: bash scripts/dual-track-e2e-smoke.sh
set -euo pipefail
EMAIL="${E2E_EMAIL:-beta_free@looma.test}"
PASS="${E2E_PASSWORD:-looma123}"
OUT="${E2E_OUT:-$HOME/Desktop/ios-dual-track-e2e-$(date +%Y%m%d-%H%M).md}"

probe() {
  local name="$1" base="$2"
  echo "## $name — \`$base\`"
  local h st body
  h=$(curl -sS --max-time 20 "$base/health" || true)
  echo "### /health"
  echo '```json'
  echo "$h" | python3 -m json.tool 2>/dev/null || echo "$h"
  echo '```'
  body=$(curl -sS --max-time 25 -X POST "$base/v1/auth/login" \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"$EMAIL\",\"password\":\"$PASS\"}" || true)
  echo "### POST /v1/auth/login ($EMAIL)"
  echo '```json'
  echo "$body" | python3 -m json.tool 2>/dev/null || echo "$body"
  echo '```'
  local tok
  tok=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('access_token',''))" <<<"$body" 2>/dev/null || true)
  if [ -n "$tok" ]; then
    st=$(curl -sS --max-time 20 -o /tmp/ios-e2e-profile.json -w '%{http_code}' \
      -H "Authorization: Bearer $tok" "$base/v1/auth/profile" || echo 000)
    echo "### GET /v1/auth/profile → HTTP $st"
    echo '```json'
    python3 -m json.tool </tmp/ios-e2e-profile.json 2>/dev/null || cat /tmp/ios-e2e-profile.json
    echo '```'
    # ask：未授权 consent 时 403 信封也算契约通
    st=$(curl -sS --max-time 45 -o /tmp/ios-e2e-ask.json -w '%{http_code}' \
      -X POST "$base/v1/ask" \
      -H "Authorization: Bearer $tok" -H 'Content-Type: application/json' \
      -d '{"query":"职业锚是什么","session_history":[]}' || echo 000)
    echo "### POST /v1/ask → HTTP $st"
    echo '```json'
    python3 -m json.tool </tmp/ios-e2e-ask.json 2>/dev/null | head -40 || cat /tmp/ios-e2e-ask.json | head -c 400
    echo '```'
  else
    echo "> ⚠ 未拿到 token，后续跳过"
  fi
  echo
}

{
  echo "# iOS 双轨 E2E 冒烟（API 层）"
  echo
  echo "- 时间：$(date '+%Y-%m-%d %H:%M:%S %Z')"
  echo "- 账号：\`$EMAIL\`（名册 …0001）"
  echo "- 说明：本脚本验双轨可达与登录；Xcode UI 点按另记。"
  echo
  probe "SG / overseas" "https://api.genz.ltd"
  probe "CN / looma" "http://106.52.73.17"
} | tee "$OUT"

echo "wrote $OUT"

#!/bin/zsh
# run-backend.sh — 一键启动 Zervi 本地后端
#
# 2026-10-21 更新：登录功能上线后，前端需要三个进程同时在线：
#   api-gateway    :3333  路由 + 本地账号体系（/v1/auth/register|login|me）
#   resume-service :3003  简历上传 / AI 解析 / 我的简历列表
#   job-service    :3004  职位库 / AI 岗位匹配
#
# 依赖：本机 PostgreSQL（ServBay，5432，库 genzltd）——网关要靠它读写 users 表。
# 若 PG 未启动，网关仍能转发请求，但注册/登录会返回 503。
set -e

REPO="${ZERVI_RUST_HOME:-$HOME/Projects/zervi-rust}"
LOG_DIR="$REPO/.local-logs"
mkdir -p "$LOG_DIR"

# 端口已占用就直接复用，不重复启动
start_if_free() {
    local name="$1" port="$2" bin="$3"
    if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
        echo "==> $name 已在 :$port 运行，跳过"
        return
    fi
    echo "==> 启动 $name (:$port)..."
    (cd "$REPO" && "./target/debug/$bin" >"$LOG_DIR/$name.log" 2>&1 &)
}

echo "==> 编译三个服务..."
(cd "$REPO" && cargo build -p api-gateway -p resume-service -p job-service --quiet)

start_if_free api-gateway    3333 api-gateway
start_if_free resume-service 3003 resume-service
start_if_free job-service    3004 job-service

echo "----"
echo "等待就绪..."
sleep 3

echo "健康检查（⚠️ 本机有代理时，curl 必须 --noproxy '*'）:"
echo "  curl --noproxy '*' http://127.0.0.1:3333/health"
echo "  curl --noproxy '*' http://127.0.0.1:3333/v1/resume/list -H 'Authorization: Bearer <token>'"
echo ""
echo "日志目录: $LOG_DIR"
echo "停止全部: pkill -f 'target/debug/(api-gateway|resume-service|job-service)'"

# 只有本脚本亲手启动网关时才前台等待（否则直接退出，避免抢占终端）
if lsof -nP -iTCP:3333 -sTCP:LISTEN >/dev/null 2>&1; then
    echo ""
    echo "全部就绪 ✅ 如需停掉全部服务，执行上面那条 pkill。"
fi

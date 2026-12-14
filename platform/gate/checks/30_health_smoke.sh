#!/usr/bin/env bash
# Gate 3: 一時起動し30秒以内に /healthz が HTTP 200 を返すことを確認。trapで必ず後始末。
# agyレビュー採用: setsidでプロセスグループ起動し kill -- -PGID、空きポート再試行最大3回、プロセス生存確認。
set -uo pipefail
SLUG="${1:?}"; APP="${2:?}/apps/$SLUG"
cd "$APP"
PORT=""; PID=""
cleanup(){
  [[ -n "${PID:-}" ]] && kill -- -"$PID" 2>/dev/null || true
  [[ -n "${SMOKE_CID:-}" ]] && docker rm -f "$SMOKE_CID" >/dev/null 2>&1 || true
  [[ -n "${SMOKE_NET:-}" ]] && docker network rm "$SMOKE_NET" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

try_local(){
  local attempt port
  for attempt in 1 2 3; do
    port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
    PORT="$port"
    if [[ -f .next/standalone/server.js ]]; then
      (cd .next/standalone && setsid env PORT="$port" HOSTNAME=127.0.0.1 node server.js > /tmp/smoke-$SLUG.log 2>&1 & echo $! > /tmp/smoke-$SLUG.pid)
    else
      setsid env PORT="$port" npm run start > /tmp/smoke-$SLUG.log 2>&1 & echo $! > /tmp/smoke-$SLUG.pid
    fi
    sleep 1; PID="$(cat /tmp/smoke-$SLUG.pid)"
    local i code
    for i in $(seq 1 30); do
      kill -0 "$PID" 2>/dev/null || { echo "FAIL: server process exited early"; tail -n 20 /tmp/smoke-$SLUG.log; return 1; }
      code="$(curl -s -o /tmp/smoke-$SLUG.json -w '%{http_code}' "http://127.0.0.1:$port/healthz" || true)"
      if [[ "$code" == "200" ]]; then echo "PASS: /healthz returned HTTP 200 on port $port: $(cat /tmp/smoke-$SLUG.json)"; return 0; fi
      sleep 1
    done
    kill -- -"$PID" 2>/dev/null || true; PID=""
  done
  echo "FAIL: /healthz did not return 200 within 30s"; tail -n 20 /tmp/smoke-$SLUG.log; return 1
}

if command -v docker >/dev/null 2>&1; then
  SMOKE_NET="smoke-$SLUG-$$"; SMOKE_CID="smoke-$SLUG-$$"
  docker network create "$SMOKE_NET" >/dev/null
  PORT="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')"
  docker run -d --name "$SMOKE_CID" --network "$SMOKE_NET" -p "127.0.0.1:$PORT:3000" -e DATABASE_URL= "factory-$SLUG:gate" >/dev/null || { echo "FAIL: docker run failed"; exit 1; }
  for i in $(seq 1 30); do
    code="$(curl -s -o /tmp/smoke-$SLUG.json -w '%{http_code}' "http://127.0.0.1:$PORT/healthz" || true)"
    [[ "$code" == "200" ]] && { echo "PASS: /healthz HTTP 200 via docker: $(cat /tmp/smoke-$SLUG.json)"; exit 0; }
    sleep 1
  done
  echo "FAIL: /healthz did not return 200 within 30s (docker)"; docker logs "$SMOKE_CID" 2>&1 | tail -n 20; exit 1
else
  try_local
fi

#!/usr/bin/env bash
# 対象 apps/{slug} の DB初期化 → ビルド → マイグレーション → compose up → 起動確認
set -euo pipefail
SLUG="${1:?usage: deploy.sh <slug>}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
APP="$REPO_ROOT/apps/$SLUG"
[[ -d "$APP" ]] || { echo "app not found: $SLUG" >&2; exit 1; }

# HOOK: Iter3 disk-quota — ここでディスク使用率と governance/deploy.freeze を確認する
# HOOK: Iter2 removal — 削除slugの場合はここで compose down + 撤去を行う (現行は deploy.sh の対象外)

echo "[deploy] $SLUG: init db"
PGHOST="${PGHOST:-factory-postgres}" bash "$REPO_ROOT/platform/db/init-app-db.sh" "$SLUG" || echo "[deploy] WARN: db init skipped/failed (DB未起動の工場外環境では想定内)"

echo "[deploy] $SLUG: build"
docker compose -f "$APP/compose.yaml" build

echo "[deploy] $SLUG: migrate"
if [[ -f "$APP/package.json" ]] && grep -q '"db:migrate"' "$APP/package.json"; then
  (cd "$APP" && DATABASE_URL="${DATABASE_URL:-}" npm run db:migrate) || echo "[deploy] WARN: migration skipped"
fi

echo "[deploy] $SLUG: up"
docker compose -f "$APP/compose.yaml" up -d

echo "[deploy] $SLUG: health"
for i in $(seq 1 30); do
  code="$(curl -s -o /dev/null -w '%{http_code}' "https://$SLUG.${BASE_DOMAIN:-factory.example.duckdns.org}/healthz" || true)"
  [[ "$code" == "200" ]] && { echo "[deploy] $SLUG: OK https://$SLUG.${BASE_DOMAIN:-factory.example.duckdns.org}"; exit 0; }
  sleep 2
done
echo "[deploy] $SLUG: health check timed out" >&2; exit 1

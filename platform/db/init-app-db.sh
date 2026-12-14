#!/usr/bin/env bash
# アプリ別DB/ユーザーを冪等に作成する。agyレビュー採用: 3段階分離 + format('%I') + パスワード収束。
# 使い方: init-app-db.sh <slug>   / 接続は PGHOST 等の libpq 環境変数、adminは factory_admin を想定。
set -euo pipefail
SLUG="${1:?usage: init-app-db.sh <slug>}"
[[ "$SLUG" =~ ^[a-z][a-z0-9-]{0,46}[a-z0-9]$|^[a-z]$ && "$SLUG" != *--* ]] || { echo "invalid slug: $SLUG" >&2; exit 1; }
DB="app_${SLUG//-/_}"
SECRET_FILE="/srv/factory-secrets/$SLUG.env"
APP_PW=""
if [[ -f "$SECRET_FILE" ]]; then APP_PW="$(grep -E '^APP_DB_PASSWORD=' "$SECRET_FILE" | head -1 | cut -d= -f2- || true)"; fi
APP_PW="${APP_PW:-$(openssl rand -hex 24)}"
PSQL_ADMIN=(psql -v ON_ERROR_STOP=1 -U "${PGADMINUSER:-factory_admin}" -d postgres -At)

# 段階1: ロール作成/パスワード収束
"${PSQL_ADMIN[@]}" -v db="$DB" -v pw="$APP_PW" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'db', :'pw')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'db') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'db', :'pw') \gexec
SQL
# 段階2: DB存在確認 + 作成 (CREATE DATABASE はトランザクション不可のため分離)
"${PSQL_ADMIN[@]}" -v db="$DB" <<'SQL'
SELECT format('CREATE DATABASE %I OWNER %I', :'db', :'db')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'db') \gexec
SELECT format('ALTER DATABASE %I OWNER TO %I', :'db', :'db') \gexec
SQL
# 段階3: DB接続後の権限収束
psql -v ON_ERROR_STOP=1 -U "${PGADMINUSER:-factory_admin}" -d "$DB" -v db="$DB" <<'SQL'
SELECT format('ALTER SCHEMA public OWNER TO %I', :'db') \gexec
SELECT format('GRANT ALL ON SCHEMA public TO %I', :'db') \gexec
CREATE EXTENSION IF NOT EXISTS vector;
SQL
echo "init-app-db: $DB ready"

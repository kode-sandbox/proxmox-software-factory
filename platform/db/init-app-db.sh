#!/usr/bin/env bash
# 分離方式 (確定仕様): スキーマ分割ではなく「1アプリ = 1専用DB + 1専用ロール」のDB分割。
# init-app-db.sh <slug> が冪等に以下へ収束させる:
#   - 専用ロール app_{slug}: LOGIN のみ (NOSUPERUSER/NOCREATEDB/NOCREATEROLE/NOINHERIT)、所属ロールなし、パスワード収束
#   - 専用DB app_{slug}: 所有者は管理ロール (専用ロールが PUBLIC へ再GRANTできないようにするため)
#     DB権限は PUBLIC から全剥奪し、他ロールの明示GRANTも剥奪、専用ロールに CONNECT/TEMPORARY のみ付与
#     => 専用ロールは他アプリのDBへ接続できない
#   - 専用DB上で CREATE EXTENSION IF NOT EXISTS vector (publicスキーマ、冪等)
#   - publicスキーマ: PUBLIC権限を剥奪し、専用ロールに ALL を付与 (アプリは Drizzle 標準の public 前提)
# 使い方: init-app-db.sh <slug>
# psql は factory-postgres コンテナ内で実行する (docker exec)。ホストに psql は不要で、
# コンテナ名がホストから解決できない問題や 5432 のホスト公開も不要になる。
# 管理ロールは PGADMINUSER (既定 factory_admin)、コンテナ名は PG_CONTAINER で上書き可。
set -euo pipefail
SLUG="${1:?usage: init-app-db.sh <slug>}"
[[ "$SLUG" =~ ^[a-z][a-z0-9-]{0,46}[a-z0-9]$|^[a-z]$ && "$SLUG" != *--* ]] || { echo "invalid slug: $SLUG" >&2; exit 1; }
DB="app_${SLUG//-/_}"
ADMIN="${PGADMINUSER:-factory_admin}"
SECRET_FILE="/srv/factory-secrets/$SLUG.env"
APP_PW=""
if [[ -f "$SECRET_FILE" ]]; then APP_PW="$(grep -E '^APP_DB_PASSWORD=' "$SECRET_FILE" | head -1 | cut -d= -f2- || true)"; fi
APP_PW="${APP_PW:-$(openssl rand -hex 24)}"
PG_CONTAINER="${PG_CONTAINER:-factory-postgres}"
docker inspect "$PG_CONTAINER" >/dev/null 2>&1 || { echo "postgres container not running: $PG_CONTAINER" >&2; exit 1; }
PSQL_ADMIN=(docker exec -i "$PG_CONTAINER" psql -v ON_ERROR_STOP=1 -U "$ADMIN" -d postgres -At)

# 段階1: 専用ロールの作成/属性・パスワード収束 + ロール所属の剥奪
"${PSQL_ADMIN[@]}" -v db="$DB" -v pw="$APP_PW" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'db', :'pw')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'db') \gexec
SELECT format('ALTER ROLE %I WITH LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOINHERIT NOBYPASSRLS CONNECTION LIMIT 20 PASSWORD %L', :'db', :'pw') \gexec
SELECT format('REVOKE %I FROM %I', r.rolname, :'db')
FROM pg_auth_members m JOIN pg_roles r ON r.oid = m.roleid
WHERE m.member = (SELECT oid FROM pg_roles WHERE rolname = :'db') \gexec
SQL

# 段階2: 専用DBの作成/所有者収束 + 接続権限の分離収束 (CREATE DATABASEはトランザクション不可のため分離)
"${PSQL_ADMIN[@]}" -v db="$DB" -v admin="$ADMIN" <<'SQL'
SELECT format('CREATE DATABASE %I OWNER %I', :'db', :'admin')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'db') \gexec
SELECT format('ALTER DATABASE %I OWNER TO %I', :'db', :'admin') \gexec
SELECT format('REVOKE ALL ON DATABASE %I FROM PUBLIC', :'db') \gexec
SELECT format('REVOKE ALL ON DATABASE %I FROM %I', :'db', r.rolname)
FROM pg_database d, LATERAL aclexplode(d.datacl) a JOIN pg_roles r ON r.oid = a.grantee
WHERE d.datname = :'db' AND r.rolname NOT IN (:'db', :'admin') \gexec
SELECT format('GRANT CONNECT, TEMPORARY ON DATABASE %I TO %I', :'db', :'db') \gexec
SQL

# 段階3: 専用DB内: publicスキーマ分離 + pgvector 冪等有効化
docker exec -i "$PG_CONTAINER" psql -v ON_ERROR_STOP=1 -U "$ADMIN" -d "$DB" -At -v db="$DB" -v admin="$ADMIN" <<'SQL'
SELECT format('ALTER SCHEMA public OWNER TO %I', :'admin') \gexec
SELECT format('REVOKE ALL ON SCHEMA public FROM PUBLIC') \gexec
SELECT format('GRANT ALL ON SCHEMA public TO %I', :'db') \gexec
CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;
SQL
echo "init-app-db: dedicated DB/role ready: db=$DB role=$DB (isolated: no CONNECT to other DBs)"

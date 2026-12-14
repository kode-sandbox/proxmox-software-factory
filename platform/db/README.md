# 共有PostgreSQL (pgvector)

## 分離方式（確定仕様）: DB分割 — スキーマ分割は採用しない
- **1アプリ = 1専用データベース + 1専用ロール**。命名はどちらも `app_{slug の - を _ に変換}`（識別子63文字制限のため slug は48文字以内）。
- イメージ: `pgvector/pgvector:pg17`、外部ネットワーク `factory-db` 経由で各アプリが自分の専用DBにのみ接続する。

## 権限分離（init-app-db.sh が冪等に収束）
- 専用ロール: `LOGIN` のみ（NOSUPERUSER / NOCREATEDB / NOCREATEROLE / NOINHERIT / 接続上限20）、ロール所属なし、パスワードは `/srv/factory-secrets/{slug}.env` の `APP_DB_PASSWORD` へ収束。
- 専用DB: 所有者は管理ロール（専用ロール自身が PUBLIC へ再GRANTできないようにするため）。`REVOKE ALL ON DATABASE ... FROM PUBLIC` と他ロールの明示GRANT剥奪を毎回再適用し、専用ロールには `CONNECT, TEMPORARY` のみ付与する。**よって専用ロールは他アプリのDBへ接続できない。**
- 専用DB上で `CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;` を冪等に実行する。
- `public` スキーマ: PUBLIC権限を剥奪し、専用ロールに ALL を付与。アプリ側コードは **標準の public スキーマ前提（Drizzleデフォルト構成）** で実装する。`search_path` やスキーマ修飾の独自設定はしない。
- 各アプリの `DATABASE_URL` は必ず自分の専用DB・専用ロールを指す（Template の compose.yaml 参照）。
- 残存事項: メンテナンス用DB（`postgres` 等）のデフォルトPUBLIC接続までは剥奪していない。工場VMでは pg_hba.conf をDB単位・ユーザー単位に絞ることを推奨（Iter 3 の platform/security で扱う）。

## 初期化
`init-app-db.sh {slug}` は「ロール収束 → DB作成/権限分離（CREATE DATABASEはトランザクション不可のため分離）→ DB内 public/vector 収束」の3段階を冪等に実行する。

## Iter 2 予定
日次バックアップ `backup.sh`（pg_dumpall、保持7日、`/srv/factory-data/backups/`）、復元手順の明記。バックアップはDB単位で取得し、リストアもDB単位で行う。

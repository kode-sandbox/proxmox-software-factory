# 共有PostgreSQL (pgvector)

- イメージ: `pgvector/pgvector:pg17`、外部ネットワーク `factory-db` に公開し、各アプリはDBを分離する。
- アプリ別命名: DB名・ユーザー名ともに `app_{slug の - を _ に変換}`（PostgreSQL識別子63文字制限のため slug は48文字以内）。
- 初期化: `init-app-db.sh {slug}` が冪等にロール作成/パスワード収束、DB作成（存在確認→作成の3段階分離）、所有者・publicスキーマ権限の再適用を行う。アプリパスワードは `/srv/factory-secrets/{slug}.env` の `APP_DB_PASSWORD` から読む。
- **Iter 2 予定**: 日次バックアップ `backup.sh`（pg_dumpall、保持7日、`/srv/factory-data/backups/`）、復元手順の明記。

# 差分デプロイ (platform/sync)

- `deploy.yml`（main push）が `before..after` の2点ドットdiffで変更 slug を抽出し、Self-hosted Runner (labels: self-hosted, factory) で `deploy.sh {slug}` を実行する。
- `before` が all-zero / 到達不能な場合は全展開せずエラー停止し、明示slug指定でのみ実行する（誤爆防止）。
- `deploy.sh` の流れ: 事前チェック → DB初期化 (`init-app-db.sh`) → ビルド → Drizzleマイグレーション → `docker compose up -d` → 起動確認。
- **予約フック**: `# HOOK: Iter2 removal`（削除slugの自動撤去）、`# HOOK: Iter3 disk-quota`（事前ディスククォータ確認）、ドリフト検知は Iter 3 で `platform/governance/` から呼び出す。

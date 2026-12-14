# Roadmap — Iter 1〜4

## Iter 1 (MVP) — 実装済み
- リポジトリ骨格、AGENTS.md信頼境界、CODEOWNERS
- Golden Gate v1: `00_path_guard` / `01_manifest_guard` / `02_migration_guard` / `10_contract_check` / `20_build_lint` / `30_health_smoke`、`run.sh` プラグイン実行＋Markdown検品レポート、PRコメント自動投稿（既存コメント更新方式）
- Golden Template (`templates/web-app-standard/`) と基準アプリ `apps/hello-factory/`
- 共有PostgreSQL (pgvector/pg17)、アプリ別DB冪等作成 `platform/db/init-app-db.sh`
- caddy-docker-proxy、`platform/sync/deploy.sh`、Self-hosted Runner差分デプロイ `deploy.yml`

## Iter 2 — 予約（差し込み先を明記）
- `worker` サービス + `pg-boss`: 各アプリ `compose.yaml` の `# === Iter 2: worker ===` コメント位置に同一イメージの worker サービスを追加。ジョブ雛形は `src/worker/` に新設。
- `approval_queue`（HITL承認UI共通部品）: `templates/web-app-standard/src/components/approval/` に新設し全アプリへ配布。
- Playwright E2E: Gate に `35_e2e_smoke.sh` を置くだけで自動組み込み（run.shは番号昇順プラグイン）。
- Gitleaks: Gate に `25_secrets_scan.sh` を追加。
- Git削除連動の自動撤去: `platform/sync/deploy.sh` の `# HOOK: Iter2 removal` 位置で、削除slugの `compose down` + コンテナ/ネットワーク撤去。
- PostgreSQL日次バックアップ: `platform/db/` に `backup.sh` + cron/systemd timer を追加（保持7日、復元手順を同READMEへ）。

## Iter 3 — 予約
- Proxmoxファイアウォールで家庭内LAN・管理画面隔離、Tailscale ACL（`platform/security/README.md`）
- Semgrep / Trivy: Gate に `26_security_scan.sh` を追加
- CPU/RAM上限・non-root強制: Gate に `27_resource_limit.sh` を追加し、Template composeへ `deploy.resources.limits` と `user:` を標準化（`platform/governance/README.md`）
- ディスク80%停止・週次prune・休眠アプリ検知: `platform/governance/` に監視スクリプト
- `platform/ai-gateway/`（LiteLLM等、アプリ別トークン上限・コスト監視）、`platform/browser/`（共有Headless Browser）

## Iter 4 — 予約
- 工場VM日次脆弱性スキャン → 重複排除付き構造化Issue起票 → 修正PR自動生成
- 低リスクPR（依存patch更新等、Gate全PASS＋差分種別一致）の条件付き自動マージ。人間承認原則の例外はこの条件を満たす場合のみ。

## バックログ
- アプリ別コスト可視化ダッシュボード、休眠アプリの自動アーカイブ提案、Gate結果の時系列保存

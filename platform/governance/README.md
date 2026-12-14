# Governance — [Future: Iter 3]

- **MVPの現在地**: 予約のみ。MVPではリソース上限は強制しない。
- **Iter 3で追加するものと差し込み先**:
  - CPU/RAM上限・non-root強制: Gate に `27_resource_limit.sh` を追加し、Template `compose.yaml` の `deploy.resources.limits` / `user: "1001:1001"` を検証対象にする。
  - ディスク80%停止: 本フォルダに `disk-watch.sh`（使用率80%で新規デプロイ停止フラグ `/srv/factory-data/governance/deploy.freeze` を作成、deploy.sh の事前チェックで参照）。
  - 週次prune: `prune.sh`（未使用イメージ/ボリュームの週次整理、稼働中コンテナは対象外）。
  - 休眠アプリ検知: 30日アクセスなしのアプリを一覧化し Issue 起票（自動停止はしない）。

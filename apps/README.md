# apps/ — アプリ配置ルール

- 1アプリ = `apps/{kebab-case-slug}/`（slug: 小文字英数字と単一ハイフン、48文字以内、予約語 admin/platform/shared/postgres/default は使用不可）
- 各アプリ必須ファイル: `spec.md`, `compose.yaml`, `Dockerfile`, `package.json`, `/healthz` エンドポイント
- **シークレット規約（2層注入）**: 共通値は `/srv/factory-secrets/common.env`、アプリ個別値は `/srv/factory-secrets/{slug}.env`。どちらもリポジトリにコミットしない。compose の `env_file` で `required: false` 読み込みとする。
- データ永続化は `/srv/factory-data/{slug}/` のみマウント可。
- **ライフサイクル**: 作成（Template複製→Gate→人間マージ→自動デプロイ）→ 運用（変更は単一アプリPRのみ）→ 廃止（Iter 1では手動撤去、Iter 2でGit削除連動の自動撤去）。

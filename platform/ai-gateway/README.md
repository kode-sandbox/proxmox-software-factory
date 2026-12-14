# AI Gateway — [Future: Iter 3]

- **MVPの現在地**: 予約のみ。各アプリは Vercel AI SDK から直接LLM APIを呼ぶ。
- **Iter 3設計**: LiteLLM等を `compose.yaml` で本フォルダに配置し、外部ネットワーク `factory-db` / 専用ネット経由でアプリ別APIキーを発行。アプリ別トークン上限（月次バジェット）、コスト監視ダッシュボード、モデル切替の一元化を行う。
- 差し込み先: Template の `src/lib/ai.ts` の `baseURL` を Gateway エンドポイントへ向けるだけで移行できるよう、MVP時点でもクライアント生成を1ファイルに集約してある。

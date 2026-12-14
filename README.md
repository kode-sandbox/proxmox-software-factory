# Software Factory — 自律型ソフトウェアファクトリー

Issue起票 → AI実装PR → Golden Gate検品 → 人間承認マージ → 変更アプリのみ自動デプロイ、の一気通貫基盤。
中規模Webアプリ（外部データ収集・LLM評価・DB永続化・リッチUI）を 5〜15本、継続開発するための工場です。

- **ベースドメイン**: `arasaka-sys.duckdns.org`（DuckDNS、2026-12-14決定。アプリは `https://{slug}.arasaka-sys.duckdns.org` で公開）
- **対象リポジトリ**: ローカル `~/workspace/software-factory`（GitHubへpushする際はリモートを追加）

## MVPの動かし方
```bash
# 1. 基準アプリで Golden Gate を回す（正常系）
bash platform/gate/run.sh hello-factory

# 2. 工場VMでのみ: 共有基盤を起動
docker compose -f platform/proxy/compose.yaml up -d
docker compose -f platform/db/compose.yaml up -d

# 3. 工場VMでのみ: 1アプリをデプロイ
bash platform/sync/deploy.sh hello-factory
# 公開URL: https://hello-factory.arasaka-sys.duckdns.org
```

## 構成
- `templates/web-app-standard/` — Golden Template（Next.js + TS + Tailwind + shadcn/ui + Drizzle + AI SDK + Zod）
- `apps/{slug}/` — アプリ本体。AIのアプリ開発PRは単一アプリ配下のみ変更可（Gate 0で強制）
- `platform/gate/` — Golden Gate v1（プラグイン式CI関門）
- `platform/db/` — 共有PostgreSQL (pgvector/pg17)、DB分割（1アプリ＝1専用DB＋1専用ロール、スキーマ分割はしない）
- `platform/proxy/` — caddy-docker-proxy（ラベル駆動HTTPS公開）
- `platform/sync/` — 差分デプロイ

## イテレーション現在地
- **Iter 1 (MVP): 本リポジトリで実装済み** — 骨格、Gate 0〜3、Template、基準アプリ、差分デプロイ
- Iter 2〜4 は予約フォルダ＋詳細READMEのみ。詳細は `docs/roadmap.md`

# こうちゃんがやることリスト — Software Factory MVP 稼働まで

対象リポジトリ: `~/workspace/software-factory`（ローカル、git初期化済み）
前提: ノア側の実装・自己検証は完了済み。以下は権限・実機・実アカウントが必要でノアにはできない作業のみ。
所要時間の目安: A〜C で半日、D は工場VMの準備状況次第。

## A. 決める・用意する（最初に）
- [x] **ベースドメインを決める** → `arasaka-sys.duckdns.org`（DuckDNS）に決定（2026-12-14）。全ファイルのプレースホルダ置換済み。アプリURLは `https://{slug}.arasaka-sys.duckdns.org`
      ※ `*.ts.net` は不採用: Tailscale証明書がマシン名分しか発行されず `{slug}.` サブドメインに使えないため
- [x] **GitHubリポジトリを作成する** → `kode-sandbox/proxmox-software-factory` 作成済み、2026-12-14 push完了（注: このリポジトリは SHA-256 形式。ローカルも SHA-256 で運用すること）

## B. GitHub側の設定
- [x] リポジトリを push する → 2026-12-14 完了 (main, 6コミット)
- [ ] **Branch Protection / Rulesets を設定**（Settings → Rules → Rulesets、対象: main）
  - [ ] Pull Request 経由のマージを必須にする
  - [ ] ステータスチェック **Golden Gate** を必須にする
  - [ ] Bypass（管理者例外）は **こうちゃん本人のみ** に許可する（基盤変更＝人間メンテPRはこのBypassで通す運用）
  - [ ] CODEOWNERS の `@owner` を自分のGitHubユーザー名に書き換える

## C. 工場VM（Proxmox）側の基盤起動

具体手順は **`docs/factory-vm-setup.md`（工場VM構築ランブック）** にコマンド付きでまとめてある。以下はその要約チェックリスト。
- [ ] 工場VMを用意し Docker / Docker Compose をインストールする
- [ ] 外部ネットワークを作成: `docker network create factory-proxy` / `docker network create factory-db`
- [ ] ディレクトリを作成: `sudo mkdir -p /srv/factory-data/{postgres,caddy} /srv/factory-secrets`
- [ ] **シークレットを配置**（値はリポジトリに絶対コミットしない）
  - [ ] `/srv/factory-secrets/db-admin-password.txt` — PostgreSQL管理者パスワード
  - [ ] `/srv/factory-secrets/common.env` — 全アプリ共通の環境変数（LLM APIキー等、必要なものだけ）
  - [ ] `/srv/factory-secrets/hello-factory.env` — `APP_DB_PASSWORD=<任意の強いパスワード>`（hello-factory用。他アプリは `{slug}.env` を同様に）
- [ ] 共有基盤を起動:
  - [ ] `docker compose -f platform/db/compose.yaml up -d`（PostgreSQL/pgvector）
  - [ ] `docker compose -f platform/proxy/compose.yaml up -d`（caddy-docker-proxy）
  - [ ] DuckDNSの `arasaka-sys` が工場VMのグローバルIPを指していることを維持する（IPが変わる場合はDuckDNS更新トークンで追随。サブドメインは自動で同じIPに解決される）。ルーター側で 80/443 ポートを工場VMへ転送し、**NPMは停止する**（入口はCaddyに一本化する決定済み 2026-12-14。NPMのワイルドカード証明書は引き継がない — Caddyが自動発行する）
- [ ] **Self-hosted Runner を登録**: リポジトリ Settings → Actions → Runners → New self-hosted runner（工場VM上で実行、ラベル `self-hosted, factory`）

## D. 初回疎通確認（Cの後）
- [ ] DB分離の実機確認: 工場VMで `PGHOST=<DBホスト> bash platform/db/init-app-db.sh hello-factory` を実行し、エラーなく完了すること
  - [ ] 確認ポイント: DB `app_hello_factory` と同名ロールが作成され、`CREATE EXTENSION vector` が有効なこと
- [ ] `bash platform/sync/deploy.sh hello-factory` を実行（または main へマージして自動デプロイ）
- [ ] ブラウザで `https://hello-factory.{BASE_DOMAIN}` が開き、ダッシュボードと DB接続ステータスが表示されること
- [ ] テストPRを1本作り、Golden Gate の検品レポートがPRコメントに付くこと＆マージ後に変更アプリだけデプロイされることを確認

## E. 運用ルールとして覚えておくこと（作業ではない）
- マージは常時こうちゃん本人（自動マージなし）。基盤（platform/・templates/・.github/）の変更PRは Gate が弾くので Bypass で通す
- アプリを増やすときは Issue テンプレート「アプリ発注」から起票する

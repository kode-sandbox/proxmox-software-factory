# 工場VM構築ランブック（Proxmox）

Proxmox上に工場VMを1台作り、Software Factory を稼働させるまでの具体手順。
前提: ベースドメイン `arasaka-sys.duckdns.org`、リポジトリ `kode-sandbox/proxmox-software-factory`、入口は Caddy 一本化（NPMは停止）。

## 0. VMスペック目安
- OS: Debian 12（Bookworm）
- 4 vCPU / RAM 8GB（アプリ5〜15本想定。最小構成なら 2 vCPU / 4GB でも可）
- ディスク 100GB（イメージ・DB・アプリデータ用。`/srv/factory-data` に余裕を）
- NIC: 内部ネットワーク用ブリッジに接続し、固定IPを振る（例: 内部 `10.10.10.20`。実際の帯域は自宅環境に合わせる）
- Proxmox側で自動起動 ON（ホスト再起動時に工場が勝手に復帰するように）

## 1. OS初期設定とDocker
```bash
apt update && apt -y upgrade
apt -y install ca-certificates curl git jq openssl
# Docker公式リポジトリからインストール
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" > /etc/apt/sources.list.d/docker.list
apt update && apt -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
docker run --rm hello-world   # 疎通確認
```

## 2. リポジトリ配置
```bash
mkdir -p /srv && cd /srv
git clone git@github.com:kode-sandbox/proxmox-software-factory.git factory
# ※このリポジトリは SHA-256 形式。Debian 12 の git で clone できる。
#   SSH鍵は工場VM用に新規発行し、GitHubに Deploy key (read) として登録する。
cd /srv/factory && git log --oneline | head -3
```

## 3. 基盤の器を用意
```bash
docker network create factory-proxy
docker network create factory-db
mkdir -p /srv/factory-data/{postgres,caddy} /srv/factory-secrets
```

## 4. シークレット配置（値はVM上でのみ作る。gitに絶対入れない）
```bash
openssl rand -hex 32 > /srv/factory-secrets/db-admin-password.txt
cat > /srv/factory-secrets/common.env <<'ENV'
# 全アプリ共通の値（必要なものだけ。例: LLM APIキー）
ENV
cat > /srv/factory-secrets/hello-factory.env <<ENV
APP_DB_PASSWORD=$(openssl rand -hex 24)
ENV
chmod 600 /srv/factory-secrets/*
```
あわせて、アプリの compose.yaml の `DATABASE_URL` のパスワード部分を、各 `{slug}.env` の `APP_DB_PASSWORD` と一致させること（hello-factory は `/srv/factory/apps/hello-factory` 配置時に確認）。

## 5. 共有基盤を起動
```bash
cd /srv/factory
docker compose -f platform/db/compose.yaml up -d
docker compose -f platform/proxy/compose.yaml up -d
docker ps   # factory-postgres (healthy) と factory-caddy が上がっていること
```

## 6. DuckDNSの追随（グローバルIPが変わる環境なら）
```bash
# DuckDNS管理画面でトークンを取得し、30分おきに現在IPを通知する
echo '*/30 * * * * root curl -s "https://www.duckdns.org/update?domains=arasaka-sys&token=<TOKEN>&ip=" >/dev/null' > /etc/cron.d/duckdns
```

## 7. Self-hosted Runner登録
1. GitHub: リポジトリ Settings → Actions → Runners → **New self-hosted runner**（Linux）を開く
2. 表示されるダウンロード〜config手順を工場VMで実行する。その際ラベルを付ける:
```bash
./config.sh --url https://github.com/kode-sandbox/proxmox-software-factory --token <画面のトークン> --labels self-hosted,factory
sudo ./svc.sh install && sudo ./svc.sh start
```
3. GitHubの Runners 一覧で **Idle** になればOK

## 8. 入口の切り替え（ここで初めて外向きが変わる）
- ルーターのポート転送 80/443 の宛先を、NPM から工場VMへ切り替える
- NPMを停止する（Caddyと80/443が競合するため）
- 確認: 外部から `https://arasaka-sys.duckdns.org` 系へアクセスし、Caddyが応答すること

## 9. 初回アプリ疎通（hello-factory）
```bash
cd /srv/factory
export PGHOST=factory-postgres   # platform/db と同一Dockerネットワークから実行する場合はコンテナ名
bash platform/db/init-app-db.sh hello-factory
bash platform/sync/deploy.sh hello-factory
curl -s https://hello-factory.arasaka-sys.duckdns.org/healthz
# => {"status":"ok", ...} が返れば工場稼働
```
最後にテストPRを1本作り、Golden Gateの検品レポートがPRコメントに付き、マージで hello-factory だけ再デプロイされることを確認する（`docs/human-todo.md` の D 節）。

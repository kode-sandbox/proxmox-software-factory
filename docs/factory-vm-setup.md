# 工場VM構築ランブック（Proxmox）

Proxmox上に工場VMを1台作り、Software Factory を稼働させるまでの具体手順。
前提: ベースドメイン `arasaka-sys.duckdns.org`、リポジトリ `kode-sandbox/proxmox-software-factory`、入口は Caddy 一本化（NPMは別ホストで稼働中、最終的に停止）。

> **実行ユーザーの原則（重要）**: OS設定（1節・6節・ファイアウォール・Runnerの `svc.sh`）は `root`、それ以外（リポジトリ配置・シークレット生成・Runnerの `config.sh`・基盤起動・初回疎通）は運用ユーザー **`factory`** で実行する。GitHub Actions Runner は root では起動できない（`Must not run with sudo`）。

> **セキュリティ前提**: このリポジトリは **Public で運用する**（こうちゃんの決定 2026-12-14、ポートフォリオとして公開）。Public前提のため以下を厳守すること:
> - **Self-hosted Runner は `main` への push（デプロイ）専用**。`pull_request` / `pull_request_target` トリガーのワークフローで Self-hosted Runner を**絶対に使わない**（外部PRのコードが工場VMで実行されると即乗っ取りになる）。PR検品の Golden Gate は GitHub-hosted runner で実行される現行設計を維持する。
> - GitHub設定で **Fork pull request workflows は承認必須** にする（7節）。
> - リポジトリの Secrets に機密を登録しない。工場のシークレットはVM上の `/srv/factory-secrets/` のみ（現行設計通り）。
> - Runner実行ユーザー `factory` は docker グループ所属＝ホストroot同等の権限を持つ。各アプリコンテナに `/var/run/docker.sock` を絶対にマウントしない（Gateでも禁止済み）。

## 0. VMスペック
- OS: Debian 12（Bookworm）
- **6 vCPU / RAM 16GB**（Proxmoxホストは32GB。ホストと他VM用に残り約16GBを残す）
- ディスク 100GB（イメージ・DB・アプリデータ用）
- NIC: 内部ネットワーク用ブリッジに接続し、固定IPを振る（例: 内部 `10.10.10.20`。実際の帯域は自宅環境に合わせる）
- Proxmox側: 自動起動 ON、**スケジュールバックアップ（vzdump / PBS）の対象に追加**（`/srv/factory-secrets` と Postgres データの唯一の保全先になる）

## 1. OS初期設定とDocker（rootで実行）
```bash
apt update && apt -y upgrade
apt -y install ca-certificates curl git jq openssl sudo cron qemu-guest-agent unattended-upgrades
dpkg-reconfigure -f noninteractive unattended-upgrades   # セキュリティパッチ自動適用

# 時刻同期（ズレるとRunner認証と証明書発行が失敗する）
timedatectl set-timezone Asia/Tokyo
timedatectl status   # System clock synchronized: yes を確認

# Dockerログ肥大化防止（1コンテナ最大30MB）
mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'JSON'
{ "log-driver": "json-file", "log-opts": { "max-size": "10m", "max-file": "3" } }
JSON

# Docker公式リポジトリからインストール
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo $VERSION_CODENAME) stable" > /etc/apt/sources.list.d/docker.list
apt update && apt -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
docker run --rm hello-world   # 疎通確認

# 運用ユーザー factory（Runner・デプロイ実行者）
adduser --disabled-password --gecos "" factory
usermod -aG docker factory
mkdir -p /srv/factory /srv/factory-data/{postgres,caddy} /srv/factory-secrets
chown -R factory:factory /srv/factory /srv/factory-data /srv/factory-secrets
chmod 700 /srv/factory-secrets
```

### 1-1. SSHハードニングとファイアウォール（root）
```bash
# 管理用SSH公開鍵を登録し、別ターミナルで鍵ログインできることを確認してから実行
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<'SSH'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
PubkeyAuthentication yes
SSH
sshd -t && systemctl reload ssh

apt -y install ufw
ufw default deny incoming
ufw default allow outgoing
ufw allow from 10.10.10.0/24 to any port 22 proto tcp comment 'SSH from LAN'  # 帯域は自宅環境に合わせる
ufw allow 80/tcp comment 'Caddy HTTP'
ufw allow 443/tcp comment 'Caddy HTTPS'
ufw allow 443/udp comment 'Caddy HTTP/3'
ufw --force enable
```
> **DockerのUFWバイパス注意**: Dockerはiptablesを直接操作するため、Caddy以外のコンテナは `compose.yaml` で `ports:` をホスト公開しないこと（Postgres・各アプリは内部ネットワーク経由のみ。Gateでも検証対象）。やむを得ず公開する場合は `127.0.0.1:<port>:<port>` に限定する。

## 2. リポジトリ配置（factoryで実行）
```bash
su - factory
mkdir -p ~/.ssh && chmod 700 ~/.ssh
ssh-keygen -t ed25519 -N "" -f ~/.ssh/github_factory -C "factory-vm"
cat ~/.ssh/github_factory.pub
# ↑ を GitHub: リポジトリ Settings → Deploy keys → Add deploy key に登録（Allow write access は OFF = read-only）
#   Deploy keyは /srv/factory の git pull 専用。PRコメント等の書き込みはワークフローの GITHUB_TOKEN が行う。

cat > ~/.ssh/config <<'SSH'
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/github_factory
  IdentitiesOnly yes
SSH
chmod 600 ~/.ssh/config
ssh-keyscan -t ed25519 github.com >> ~/.ssh/known_hosts   # フィンガープリントはGitHub公式値と照合すること
ssh -T git@github.com   # "Hi kode-sandbox/proxmox-software-factory! ..." を確認

git clone git@github.com:kode-sandbox/proxmox-software-factory.git /srv/factory
cd /srv/factory && git rev-parse --show-object-format && git log --oneline -n 3
```
> ※このリポジトリは **SHA-256形式**。Debian 12標準の Git 2.39系でも「コミットのあるリポの clone」は可能（空のSHA-256リポのcloneには2.41+が必要だが本リポは該当しない）。`--show-object-format` が `sha256` になることを必ず確認する。

## 3. 基盤の器（factoryで実行）
```bash
docker network create factory-proxy
docker network create factory-db
# ディレクトリは1節で作成・所有権設定済み
```

## 4. シークレット配置（factoryで実行。値はVM上でのみ作る）
```bash
umask 077
# 既存ファイルがあれば上書きしない（再実行で初期化済みPostgresと食い違う事故防止）。末尾改行なしで作る
[ -f /srv/factory-secrets/db-admin-password.txt ] || \
  openssl rand -hex 32 | tr -d '\n' > /srv/factory-secrets/db-admin-password.txt

cat > /srv/factory-secrets/common.env <<'ENV'
# 全アプリ共通の値（必要なものだけ。例: LLM APIキー）
ENV

# DATABASE_URL はここで APP_DB_PASSWORD と単一ソースで同時生成する。
# compose.yaml (Git管理下) には絶対にパスワード/DATABASE_URLを直書きしないこと。
# DB名・ロール名は init-app-db.sh の規約: app_{slugの-を_に変換}
if [ ! -f /srv/factory-secrets/hello-factory.env ]; then
  APP_PASS=$(openssl rand -hex 24)
  cat > /srv/factory-secrets/hello-factory.env <<ENV
APP_DB_PASSWORD=${APP_PASS}
DATABASE_URL=postgresql://app_hello_factory:${APP_PASS}@factory-postgres:5432/app_hello_factory
ENV
fi
chmod 600 /srv/factory-secrets/*
```

## 5. 共有基盤を起動（factoryで実行）
```bash
cd /srv/factory
docker compose -f platform/db/compose.yaml up -d
docker compose -f platform/proxy/compose.yaml up -d
docker ps   # factory-postgres (healthy) と factory-caddy が上がっていること
```
> この時点では80/443はまだNPM向きのため、Caddyの証明書発行は失敗してバックオフに入ることがある（正常。8節で切替後に再確認する）。

## 6. DuckDNSの追随（root。グローバルIPが変わる環境なら）
```bash
# まず手動テスト: "OK" が返ること
curl -fsS --max-time 15 "https://www.duckdns.org/update?domains=arasaka-sys&token=<TOKEN>&ip="; echo
cat > /etc/cron.d/duckdns <<'CRON'
*/30 * * * * root /usr/bin/curl -fsS --max-time 15 "https://www.duckdns.org/update?domains=arasaka-sys&token=<TOKEN>&ip=" | /usr/bin/logger -t duckdns
CRON
chmod 600 /etc/cron.d/duckdns   # トークンを他ユーザーに読ませない
```

## 7. Self-hosted Runner登録
GitHub側の事前設定: Settings → Actions → General で **Workflow permissions = Read repository contents and packages permissions**、**Fork pull request workflows は承認必須** にする。

```bash
id factory   # docker グループ所属を先に確認（svc.sh install の後にグループ追加すると反映されない）

# factoryで実行。配置はリポジトリ外
mkdir -p /home/factory/actions-runner && cd /home/factory/actions-runner
# GitHub画面 (Settings → Actions → Runners → New self-hosted runner) の手順で tar.gz を展開
sudo ./bin/installdependencies.sh   # 初回のみ
./config.sh --url https://github.com/kode-sandbox/proxmox-software-factory \
  --token <画面のトークン（有効期限1時間）> --labels factory --unattended
sudo ./svc.sh install factory
sudo ./svc.sh start && sudo ./svc.sh status
```
GitHubの Runners 一覧で **Idle** になればOK（`self-hosted` ラベルは自動付与されるため指定不要）。

## 8. 入口の切り替え（ここで初めて外向きが変わる）
前提: NPMは**別ホスト/別VM**で稼働しているものとする（同一ホストの場合は5節より前にNPMを停止すること）。
1. 既存NPMで公開中のものがあれば、移行先を確認しておく
2. ルーターのポート転送 **80/tcp と 443/tcp**（HTTP/3用に 443/udp も）の宛先を、NPMホストから工場VMの固定IPへ切り替える
3. DuckDNSの向きを確認: `dig +short arasaka-sys.duckdns.org` が自宅グローバルIPと一致すること（CaddyはアプリごとにHTTP-01で証明書を自動発行するため、80/443両方の外部到達性が必須）
4. Caddyの証明書発行を確認する（5節時点の失敗でバックオフ中なら再起動して即再試行）:
```bash
docker compose -f /srv/factory/platform/proxy/compose.yaml restart
docker logs -f --tail 50 factory-caddy
```
5. 外部回線（スマホ回線等）から `https://arasaka-sys.duckdns.org` 系へアクセスして応答を確認する（問題があれば転送先をNPMに戻して切り戻し）
6. 疎通確認後、不要になったNPMを停止し、自動起動も無効化する

## 9. 初回アプリ疎通（hello-factory、factoryで実行）
```bash
cd /srv/factory
# init-app-db.sh は factory-postgres コンテナ内で psql を実行する方式のため、ホストに psql 不要・PGHOST 不要
bash platform/db/init-app-db.sh hello-factory
bash platform/sync/deploy.sh hello-factory
# NAT Loopback非対応ルーターだとVM内からの公開名curlは失敗する。まずローカル到達を確認:
curl -fsS --resolve hello-factory.arasaka-sys.duckdns.org:443:127.0.0.1 \
  https://hello-factory.arasaka-sys.duckdns.org/healthz
# => {"status":"ok", ...} を確認し、最終確認はスマホ回線等の外部から行う
```
最後にテストPRを1本作り、Golden Gateの検品レポートがPRコメントに付き、マージで hello-factory だけ再デプロイされることを確認する（`docs/human-todo.md` の D 節）。

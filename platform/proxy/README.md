# caddy-docker-proxy

- `lucaslorentz/caddy-docker-proxy` が Dockerラベルを監視し、`caddy` ラベルを持つコンテナを自動でHTTPS公開する。
- 外部ネットワーク `factory-proxy` を事前に作成: `docker network create factory-proxy`
- ワイルドカードドメイン手順: DNSで `*.{BASE_DOMAIN}` を工場VMへ向け、CaddyのDNSチャレンジ or ワイルドカード証明書設定を `compose.yaml` の環境変数（`CADDY_INGRESS_NETWORKS` 等）で行う。アプリ側は `caddy={slug}.{BASE_DOMAIN}` と `caddy.reverse_proxy={{upstreams 3000}}` ラベルのみで公開される。
- アプリがホストポートを直接公開することは Gate 0/1 で禁止（`ports:` / `container_name:` 拒否）。

## 確定事項（2026-12-14）
- BASE_DOMAIN は `arasaka-sys.duckdns.org`（DuckDNS）。`{slug}.arasaka-sys.duckdns.org` が自動で同じIPに解決されるためワイルドカードDNS設定は不要。
- `*.ts.net`（Tailscale）は不採用。証明書がマシン名分しか発行されず、アプリ用サブドメインに使えないため。

## 入口の決定（2026-12-14）: NPMは残さず Caddy に一本化
- こうちゃんが NPM と Caddy を比較検討し、Caddy（caddy-docker-proxy）採用を決定。NPMは引き継がない。
- NPMで発行済みのワイルドカード証明書 (`*.arasaka-sys.duckdns.org`) は工場では使わない。証明書の移行作業は不要で、Caddyがアプリごとに自動発行・更新する。
- 移行時に必要な実作業は2つだけ: (1) ルーターの 80/443 ポート転送先を NPM から工場VMへ切り替える、(2) NPMを停止する（80/443の競合回避）。

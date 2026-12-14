# caddy-docker-proxy

- `lucaslorentz/caddy-docker-proxy` が Dockerラベルを監視し、`caddy` ラベルを持つコンテナを自動でHTTPS公開する。
- 外部ネットワーク `factory-proxy` を事前に作成: `docker network create factory-proxy`
- ワイルドカードドメイン手順: DNSで `*.{BASE_DOMAIN}` を工場VMへ向け、CaddyのDNSチャレンジ or ワイルドカード証明書設定を `compose.yaml` の環境変数（`CADDY_INGRESS_NETWORKS` 等）で行う。アプリ側は `caddy={slug}.{BASE_DOMAIN}` と `caddy.reverse_proxy={{upstreams 3000}}` ラベルのみで公開される。
- アプリがホストポートを直接公開することは Gate 0/1 で禁止（`ports:` / `container_name:` 拒否）。

## 確定事項（2026-12-14）
- BASE_DOMAIN は `arasaka-sys.duckdns.org`（DuckDNS）。`{slug}.arasaka-sys.duckdns.org` が自動で同じIPに解決されるためワイルドカードDNS設定は不要。
- `*.ts.net`（Tailscale）は不採用。証明書がマシン名分しか発行されず、アプリ用サブドメインに使えないため。

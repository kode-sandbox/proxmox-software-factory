# Security — [Future: Iter 3-4]

- **MVPの現在地**: Gate 0（path/manifest/migration guard）とAGENTS.md信頼境界まで実装済み。本フォルダは予約。
- **Iter 3で追加**: Proxmoxファイアウォールによる家庭内LAN・管理画面の隔離ルールセット（本フォルダに `proxmox-fw.md` と適用スクリプト）、Tailscale ACL定義（`tailscale-acl.json`）、Semgrep/Trivy は Gate `26_security_scan.sh` へ差し込む。
- **Iter 4で追加**: 工場VMの日次Trivyスキャン → 重複排除（CVE+イメージ名で dedup）付き構造化Issue起票 → 修正PR自動生成フロー。本フォルダに `daily-scan.sh` を配置し cron から呼ぶ。
- ノア（運用AI）は家庭内ネットワーク/Tailscaleに加入しない。設定はファイルと手順のみで提供する。

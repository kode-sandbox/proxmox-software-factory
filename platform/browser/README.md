# Shared Browser — [Future: Iter 2-3]

- **MVPの現在地**: 予約のみ。外部データ収集は各アプリがHTTPクライアントで実施。
- **Iter 2-3設計**: Browserless / Playwright Server を共有Headless Browserとして本フォルダの `compose.yaml` で提供し、`factory-db` とは分離した専用ネットワークに置く。同時実行数上限、ドメイン許可リスト、セッション使い捨てを標準とする。
- **Iter 2**: Playwright E2E は Gate `35_e2e_smoke.sh` からこの基盤（またはCI内蔵ブラウザ）を利用する。

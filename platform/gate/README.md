# Golden Gate v1

## 番号体系（Gate番号 = 実行順レンジ）
- `00–09` Gate 0: セキュリティ境界（path / manifest / migration guard）
- `10–19` Gate 1: 契約チェック（必須ファイル・slug・Caddyラベル）
- `20–29` Gate 2: ビルド・Lint・型チェック（Iter2: `25_secrets_scan.sh` Gitleaks、Iter3: `26_security_scan.sh` Semgrep/Trivy、`27_resource_limit.sh`）
- `30–39` Gate 3: 起動スモーク（Iter2: `35_e2e_smoke.sh` Playwright）
- Gate 4: `run.sh` が生成する Markdown 検品レポート（PRコメント投稿は `.github/workflows/golden-gate.yml`）

## プラグイン追加手順
1. `checks/NN_name.sh` を置く（NNは上記レンジ内、ファイル名昇順に自動実行される）
2. 契約: 引数 `$1=slug $2=repo_root`、環境変数 `GATE_BASE_REF` / `GATE_HEAD_REF` / `GATE_APP_DIR` / `GATE_REPORT_PATH`、終了コード `0=PASS / 1=FAIL / 2=SKIP / その他=FAIL`、理由は stdout に1行以上出す
3. `run.sh` は `GATE_CHECK_TIMEOUT`（既定300秒）で各チェックを独立実行し、結果を集計してレポートを生成する

## CI実行時の注意
GitHub Actions では **baseブランチ側の `platform/gate/`** をチェックアウトして実行すること（PR側スクリプトを実行すると Gate 自体を書き換えて突破されるため）。`golden-gate.yml` はこの方式で実装済み。

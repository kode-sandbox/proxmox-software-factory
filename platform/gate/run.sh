#!/usr/bin/env bash
# Golden Gate runner: checks/[0-9][0-9]_*.sh を昇順実行し Markdown レポートを生成する。
# 契約: $1=slug / 各check: $1=slug $2=repo_root, env GATE_BASE_REF GATE_HEAD_REF GATE_APP_DIR GATE_REPORT_PATH
# 終了コード: 0=全PASS(SKIP含む) 1=FAILあり
set -uo pipefail
SLUG="${1:?usage: run.sh <slug>}"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export GATE_APP_DIR="$REPO_ROOT/apps/$SLUG"
export GATE_BASE_REF="${GATE_BASE_REF:-}"
export GATE_HEAD_REF="${GATE_HEAD_REF:-HEAD}"
export GATE_REPORT_PATH="${GATE_REPORT_PATH:-/tmp/gate-report-$SLUG.md}"
TIMEOUT_SEC="${GATE_CHECK_TIMEOUT:-300}"
WORK_DIR="$(mktemp -d)"; trap 'rm -rf "$WORK_DIR"' EXIT

rows=(); fail=0; changed="n/a"
if [[ -n "$GATE_BASE_REF" ]] && git -C "$REPO_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  changed="$(git -C "$REPO_ROOT" diff --name-only "$GATE_BASE_REF...$GATE_HEAD_REF" 2>/dev/null | wc -l | tr -d ' ')"
fi
shopt -s nullglob
for check in "$REPO_ROOT"/platform/gate/checks/[0-9][0-9]_*.sh; do
  name="$(basename "$check")"; log="$WORK_DIR/$name.log"
  timeout "$TIMEOUT_SEC" bash "$check" "$SLUG" "$REPO_ROOT" >"$log" 2>&1; rc=$?
  case $rc in
    0) status="PASS" ;;
    2) status="SKIP" ;;
    124) status="FAIL"; fail=1 ;;
    *) status="FAIL"; fail=1 ;;
  esac
  reason="$(head -n 1 "$log" | cut -c1-200)"
  [[ "$status" == "FAIL" ]] && reason="$reason $(tail -n 3 "$log" | tr '\n' ' ' | cut -c1-300)"
  rows+=("| $name | $status | $reason |")
  echo "[$status] $name - $reason"
done

{
  echo "## Golden Gate 検品レポート: \`$SLUG\`"
  echo ""
  echo "- 変更ファイル数: $changed"
  echo "- 予定URL: https://$SLUG.${BASE_DOMAIN:-factory.example.duckdns.org}"
  echo ""
  echo "| Check | Result | Detail |"
  echo "|---|---|---|"
  printf '%s\n' "${rows[@]}"
  echo "| 25_secrets_scan.sh (Iter 2予定) | SKIP | Gitleaks 未導入 |"
  echo "| 26_security_scan.sh (Iter 3予定) | SKIP | Semgrep/Trivy 未導入 |"
  echo "| 27_resource_limit.sh (Iter 3予定) | SKIP | リソース上限 未導入 |"
  echo "| 35_e2e_smoke.sh (Iter 2予定) | SKIP | Playwright E2E 未導入 |"
} > "$GATE_REPORT_PATH"
echo "Report: $GATE_REPORT_PATH"
exit $fail

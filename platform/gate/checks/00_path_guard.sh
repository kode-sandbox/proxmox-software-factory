#!/usr/bin/env bash
# Gate 0: 変更は単一 apps/{slug}/ 配下のみ。人間メンテPRにも例外を作らない (Admin Bypass運用)。
# agyレビュー採用: --raw -z --no-renames で rename/symlink(120000)/submodule(160000) を遮断し、HEADツリーも検査。
set -uo pipefail
SLUG="${1:?}"; REPO_ROOT="${2:?}"
fail(){ echo "FAIL: $*"; exit 1; }
[[ "$SLUG" =~ ^[a-z][a-z0-9-]{0,46}[a-z0-9]$|^[a-z]$ ]] || fail "slug not kebab-case or too long: $SLUG"
[[ "$SLUG" != *--* ]] || fail "slug has consecutive hyphens"
case " admin platform shared postgres default www api " in *" $SLUG "*) fail "reserved slug: $SLUG";; esac

cd "$REPO_ROOT"
if [[ -n "${GATE_BASE_REF:-}" ]] && git rev-parse --git-dir >/dev/null 2>&1; then
  git merge-base "$GATE_BASE_REF" "$GATE_HEAD_REF" >/dev/null 2>&1 || fail "no merge-base"
  count=0; declare -A slugs=()
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    count=$((count+1))
    read -r _old new_mode _ _ status <<< "${meta#:}"
    [[ "$path" =~ ^apps/([a-z0-9-]+)/.+ ]] || fail "path outside apps/{slug}/: $path"
    s="${BASH_REMATCH[1]}"; slugs["$s"]=1
    if [[ "$new_mode" != "000000" && "$new_mode" != "100644" && "$new_mode" != "100755" ]]; then
      fail "disallowed git mode $new_mode (symlink/submodule?): $path"
    fi
  done < <(git -c diff.renames=false diff --no-renames --raw -z "$GATE_BASE_REF...$GATE_HEAD_REF")
  (( count > 0 )) || fail "empty diff"
  (( ${#slugs[@]} == 1 )) || fail "multiple apps changed: ${!slugs[*]}"
  [[ -n "${slugs[$SLUG]:-}" ]] || fail "changed slug does not match target slug $SLUG"
  # HEADツリー検査: 残留 symlink/submodule と compose.yaml 消失を防ぐ
  compose_seen=0
  while IFS= read -r -d '' entry; do
    mode="${entry%% *}"
    p="${entry##*$'\t'}"
    [[ "$mode" == "100644" || "$mode" == "100755" ]] || fail "non-regular file in HEAD tree (mode $mode): $p"
    [[ "$p" == "apps/$SLUG/compose.yaml" ]] && compose_seen=1
  done < <(git ls-tree -r -z "$GATE_HEAD_REF" -- "apps/$SLUG")
  (( compose_seen == 1 )) || fail "apps/$SLUG/compose.yaml missing in HEAD (app deleted?)"
  echo "PASS: all changes confined to apps/$SLUG/ ($count files)"
else
  # ローカルモード (git差分なし): アプリ実ツリーの symlink と配置を検査
  [[ -d "apps/$SLUG" ]] || fail "apps/$SLUG not found"
  link="$(find "apps/$SLUG" -path "*/node_modules" -prune -o -path "*/.next" -prune -o -type l -print | head -1)"
  [[ -z "$link" ]] || fail "symlink found: $link"
  [[ -f "apps/$SLUG/compose.yaml" ]] || fail "compose.yaml missing"
  echo "PASS: local mode - apps/$SLUG tree is regular files only"
fi

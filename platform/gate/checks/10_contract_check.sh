#!/usr/bin/env bash
# Gate 1: 必須ファイル・kebab-case・Caddyラベル規約
set -uo pipefail
SLUG="${1:?}"; APP="${2:?}/apps/$SLUG"
fail(){ echo "FAIL: $*"; exit 1; }
[[ "$SLUG" =~ ^[a-z][a-z0-9-]{0,46}[a-z0-9]$|^[a-z]$ && "$SLUG" != *--* ]] || fail "slug not kebab-case: $SLUG"
for f in spec.md compose.yaml Dockerfile package.json; do [[ -f "$APP/$f" ]] || fail "required file missing: $f"; done
grep -Eq "caddy:[[:space:]]*$SLUG\." "$APP/compose.yaml" || fail "caddy label does not start with {slug}."
grep -q "caddy.reverse_proxy" "$APP/compose.yaml" || fail "caddy.reverse_proxy label missing"
grep -q "factory-proxy" "$APP/compose.yaml" || fail "factory-proxy network missing"
grep -q "factory-db" "$APP/compose.yaml" || fail "factory-db network missing"
grep -q "/srv/factory-secrets/common.env" "$APP/compose.yaml" || fail "common.env env_file missing"
grep -q "/srv/factory-secrets/$SLUG.env" "$APP/compose.yaml" || fail "{slug}.env env_file missing"
grep -q "output: 'standalone'" "$APP/next.config."* 2>/dev/null || grep -q 'output: "standalone"' "$APP/next.config."* 2>/dev/null || fail "next.config standalone output missing"
[[ -f "$APP/src/app/healthz/route.ts" ]] || fail "/healthz endpoint missing"
echo "PASS: contract files, slug and Caddy labels conform"

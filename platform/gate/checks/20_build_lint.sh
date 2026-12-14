#!/usr/bin/env bash
# Gate 2: Typecheck・Lint・ビルド検証 (DockerがあればDockerビルド、無ければ npm build をフォールバックとする)
set -uo pipefail
SLUG="${1:?}"; APP="${2:?}/apps/$SLUG"
fail(){ echo "FAIL: $*"; exit 1; }
cd "$APP"
if [[ ! -d node_modules ]]; then
  if [[ -f package-lock.json ]]; then npm ci --no-audit --no-fund >/dev/null 2>&1 || npm install --no-audit --no-fund >/dev/null 2>&1 || fail "npm install failed"
  else npm install --no-audit --no-fund >/dev/null 2>&1 || fail "npm install failed"; fi
fi
npx tsc --noEmit || fail "typecheck failed"
npm run lint --silent || fail "lint failed"
if command -v docker >/dev/null 2>&1; then
  docker build -t "factory-$SLUG:gate" . >/dev/null || fail "docker build failed"
  echo "PASS: typecheck, lint and docker build succeeded"
else
  npm run build >/dev/null 2>&1 || fail "next build failed (docker unavailable, npm fallback)"
  echo "PASS: typecheck, lint and next build succeeded (docker unavailable: npm build fallback)"
fi

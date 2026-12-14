#!/usr/bin/env bash
# Gate 0: DrizzleマイグレーションSQLの破壊的DDL/DMLをブロックする。
# agyレビュー採用: コメント/文字列/dollar-quote除去 + 引用識別子プレースホルダ化の字句解析、明示許可コメントでのみ例外。
set -uo pipefail
SLUG="${1:?}"; REPO_ROOT="${2:?}"; APP="$REPO_ROOT/apps/$SLUG"
python3 - "$APP" <<'PY'
import sys, os, re, glob
app = sys.argv[1]
files = [f for f in glob.glob(os.path.join(app, "**", "*.sql"), recursive=True)
         if "migrations" in f.replace(os.sep, "/")]
def strip_sql(s):
    out, i, n = [], 0, len(s)
    while i < n:
        if s.startswith("--", i):
            j = s.find("\n", i); i = n if j < 0 else j
        elif s.startswith("/*", i):
            j = s.find("*/", i+2); i = n if j < 0 else j+2
        elif s[i] == "'":
            j = i+1
            while j < n:
                if s[j] == "'":
                    if j+1 < n and s[j+1] == "'": j += 2; continue
                    break
                j += 1
            i = j+1; out.append(" '' ")
        elif s[i] == "$":
            m = re.match(r"\$[A-Za-z_][A-Za-z0-9_]*\$|\$\$", s[i:])
            if m:
                tag = m.group(0); j = s.find(tag, i+len(tag)); i = n if j < 0 else j+len(tag); out.append(" '' ")
            else: out.append(s[i]); i += 1
        elif s[i] == '"':
            j = s.find('"', i+1); i = n if j < 0 else j+1; out.append(" ID ")
        else:
            out.append(s[i]); i += 1
    return "".join(out)
bad = []
PATTERNS = [
    (r"\bDROP\s+(TABLE|COLUMN|SCHEMA|DATABASE|TYPE)\b", "DROP"),
    (r"\bTRUNCATE\b", "TRUNCATE"),
    (r"\bALTER\s+TABLE\b[^;]*\bDROP\b", "ALTER TABLE ... DROP"),
]
for f in files:
    text = open(f, encoding="utf-8", errors="ignore").read()
    if re.search(r"--\s*gate-allow:\s*destructive-ddl\s+\S+", text[:500]):
        continue
    cleaned = strip_sql(text).upper()
    for pat, label in PATTERNS:
        if re.search(pat, cleaned): bad.append(f"{label} in {os.path.relpath(f, app)}")
if bad:
    for b in bad: print(f"FAIL: destructive SQL detected: {b}")
    sys.exit(1)
print(f"PASS: no destructive DDL/DML in migration SQL ({len(files)} files checked)")
PY

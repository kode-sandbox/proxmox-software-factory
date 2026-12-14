#!/usr/bin/env bash
# Gate 0: compose.yaml / Dockerfile の危険記述を Python(PyYAML) でブロックする。
# agyレビュー採用: 危険キーの存在自体を拒否するホワイトリスト寄り検査、volumes正規化、secretsパス限定、Dockerfile論理行検査。
set -uo pipefail
SLUG="${1:?}"; REPO_ROOT="${2:?}"; APP="$REPO_ROOT/apps/$SLUG"
python3 - "$APP" "$SLUG" <<'PY'
import sys, os, re, posixpath
try:
    import yaml
except ImportError:
    print("FAIL: PyYAML not available"); sys.exit(1)
app, slug = sys.argv[1], sys.argv[2]
errors = []
def err(m): errors.append(m)

compose_path = os.path.join(app, "compose.yaml")
if not os.path.exists(compose_path):
    print("FAIL: compose.yaml missing"); sys.exit(1)
raw = open(compose_path, encoding="utf-8").read()

class UniqueLoader(yaml.SafeLoader): pass
def no_dup(loader, node, deep=False):
    keys = []
    for k, _ in node.value:
        if k.value in keys: raise ValueError(f"duplicate key: {k.value}")
        keys.append(k.value)
    return yaml.SafeLoader.construct_mapping(loader, node, deep=deep)
UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, no_dup)
try:
    docs = list(yaml.load_all(raw, Loader=UniqueLoader))
except Exception as e:
    print(f"FAIL: compose.yaml parse error: {e}"); sys.exit(1)
if len(docs) != 1 or not isinstance(docs[0], dict):
    print("FAIL: compose.yaml must be a single mapping document"); sys.exit(1)
doc = docs[0]

ALLOWED_TOP = {"services", "networks"}
for k in doc: 
    if k not in ALLOWED_TOP: err(f"top-level key not allowed: {k}")
for net, cfg in (doc.get("networks") or {}).items():
    if net not in ("factory-proxy", "factory-db"): err(f"network not allowed: {net}")
    if isinstance(cfg, dict) and cfg.get("external") is not True and "name" not in cfg: err(f"network {net} must be external")

ALLOWED_SVC = {"build","image","restart","env_file","environment","volumes","networks","labels","expose","healthcheck","command","depends_on","user","read_only","tmpfs","deploy","profiles"}
DANGER_KEYS = {"privileged","cap_add","cap_drop","devices","security_opt","sysctls","cgroup_parent","cgroup","uts","userns_mode","volumes_from","device_cgroup_rules","runtime","isolation","oom_kill_disable","network_mode","pid","ipc","ports","container_name","extends","secrets","configs"}
ALLOWED_ENV_FILES = {"/srv/factory-secrets/common.env", f"/srv/factory-secrets/{slug}.env"}

def check_volume(v):
    if isinstance(v, str):
        parts = v.split(":")
        if len(parts) < 2: return  # named volume/tmpfs handled below by name check
        src = parts[0]; opts = parts[2] if len(parts) > 2 else (parts[1] if False else "")
        ro = "ro" in v.split(":")[2:] if len(parts) > 2 else False
    elif isinstance(v, dict):
        if v.get("type") not in (None, "bind", "tmpfs"): err(f"volume type not allowed: {v.get('type')}"); return
        if v.get("type") == "tmpfs": return
        src = v.get("source") or v.get("src") or ""; ro = bool(v.get("read_only"))
        if "bind" in v: err("volume bind options not allowed")
    else:
        err(f"unsupported volume entry: {v!r}"); return
    if not src.startswith("/"):
        err(f"relative volume source not allowed: {src}"); return
    norm = posixpath.normpath(src)
    allowed_data = f"/srv/factory-data/{slug}"
    allowed_secret = f"/srv/factory-secrets/{slug}"
    if norm == allowed_data or norm.startswith(allowed_data + "/"): return
    if norm == allowed_secret or norm.startswith(allowed_secret + "/"):
        if not ro: err(f"secrets volume must be read-only: {src}")
        return
    err(f"host path mount not allowed: {src}")

for name, svc in (doc.get("services") or {}).items():
    if not isinstance(svc, dict): err(f"service {name} is not a mapping"); continue
    for k in svc:
        if k in DANGER_KEYS: err(f"service {name}: dangerous key present: {k}")
        elif k not in ALLOWED_SVC: err(f"service {name}: key not in allowlist: {k}")
    b = svc.get("build")
    if isinstance(b, dict):
        for k in b:
            if k not in ("context","dockerfile","target","args"): err(f"service {name}: build key not allowed: {k}")
        for kk in ("context","dockerfile"):
            v = b.get(kk)
            if isinstance(v, str) and (v.startswith("/") or ".." in v.split("/")): err(f"service {name}: build {kk} escapes app dir: {v}")
    for v in (svc.get("volumes") or []): check_volume(v)
    ef = svc.get("env_file")
    entries = ef if isinstance(ef, list) else ([ef] if ef else [])
    for e in entries:
        p = e.get("path") if isinstance(e, dict) else e
        if p not in ALLOWED_ENV_FILES: err(f"service {name}: env_file not allowed: {p}")
    labels = svc.get("labels") or {}
    if isinstance(labels, list):
        labels = dict(x.split("=",1) for x in labels if "=" in x)
    for lk, lv in labels.items():
        if lk not in ("caddy","caddy.reverse_proxy"): err(f"service {name}: label not allowed: {lk}")
        if isinstance(lv, str) and "$" in lv and not re.fullmatch(r"[a-z0-9-]+\.\$\{BASE_DOMAIN[^}]*\}", lv) and lk == "caddy":
            err(f"service {name}: caddy label has unexpected variable expansion: {lv}")

# Dockerfile 論理行検査 (バックスラッシュ継続を結合)
df = os.path.join(app, "Dockerfile")
if os.path.exists(df):
    text = open(df, encoding="utf-8").read()
    if re.search(r"(?m)^\s*#\s*(syntax|check)\s*=", text): err("Dockerfile parser directive (# syntax=) not allowed")
    logical = re.sub(r"\\\n", " ", text)
    for line in logical.splitlines():
        s = line.strip()
        if re.match(r"(?i)ADD\s+https?://", s): err("Dockerfile: ADD of remote URL not allowed")
        if re.search(r"(?i)\b(curl|wget|fetch)\b[^|]*\|\s*(sudo\s+)?(sh|bash|ash|dash|zsh|python3?|node|perl)\b", s): err(f"Dockerfile: download piped to interpreter: {s[:80]}")
        if re.search(r"(?i)(eval\s+\"?\$\(|<\s*\(\s*(curl|wget)|\$\(\s*(curl|wget))", s): err(f"Dockerfile: eval/process-substitution download: {s[:80]}")
        if re.search(r"--security=|--network=host|--mount=type=(secret|ssh|bind)", s): err(f"Dockerfile: dangerous RUN flag: {s[:80]}")

if errors:
    for e in errors: print(f"FAIL: {e}")
    sys.exit(1)
print("PASS: compose.yaml and Dockerfile contain no dangerous constructs")
PY

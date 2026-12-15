#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -m)" != arm64 ]]; then echo "Local Dexter requires Apple silicon."; exit 1; fi
if ! command -v uv >/dev/null; then
    export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
fi
command -v uv >/dev/null || { echo "Install uv from https://docs.astral.sh/uv/ first."; exit 1; }
home="$PWD/.runtime"
rev="959f53a545d23359ad28ee374ba9b7fcd1718692"
mkdir -p "$home"
if [ ! -f "$home/dexter/REVISION" ]; then
    fetch="$(mktemp -d "$home/fetch.XXXXXX")"
    git init -q "$fetch"
    git -C "$fetch" fetch --no-tags --depth=1 https://github.com/Steelman-Labs/dexter.git "$rev"
    test "$(git -C "$fetch" rev-parse FETCH_HEAD)" = "$rev"
    mkdir -p "$home/dexter"
    git -C "$fetch" archive "$rev" server interfaces LICENSE README.md | tar -xf - -C "$home/dexter"
    echo "$rev" > "$home/dexter/REVISION"
fi
test "$(cat "$home/dexter/REVISION")" = "$rev"
cd "$home/dexter/server"
uv sync --frozen --no-dev --no-editable
export HF_HOME="$home" HF_HUB_DISABLE_TELEMETRY=1
.venv/bin/python -I - <<'PY'
from huggingface_hub import snapshot_download
snapshot_download("SteelmanLabs/Dexter-1-0.8B", revision="145b45ae6225c1623f0da38c93705b7cb0a6a4c6",
                  allow_patterns=["processor/*","pretrained_model/*","LICENSE*","README.md"])
PY
echo "Ready. Enable Dexter in OpenSkydive → Settings → Model."

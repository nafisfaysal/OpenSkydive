#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "$(uname -m)" != arm64 ]]; then echo "Local Qwen requires Apple silicon."; exit 1; fi
if ! command -v uv >/dev/null; then export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"; fi
command -v uv >/dev/null || { echo "Install uv from https://docs.astral.sh/uv/ first."; exit 1; }
home="$PWD/.runtime"
mkdir -p "$home"
if [ ! -x "$home/qwen/bin/python" ]; then uv venv --python 3.13 "$home/qwen"; fi
uv pip install --python "$home/qwen/bin/python" -r scripts/qwen-requirements.txt
export HF_HOME="$home" HF_HUB_DISABLE_TELEMETRY=1
"$home/qwen/bin/python" -I - <<'PY'
from huggingface_hub import snapshot_download
snapshot_download("mlx-community/Qwen3-4B-Instruct-2507-4bit", revision="50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b",
                  allow_patterns=["*.json","*.safetensors","*.txt","*.jinja","LICENSE*","README.md"])
PY
echo "Ready. Choose Qwen in OpenSkydive → Settings → Model."

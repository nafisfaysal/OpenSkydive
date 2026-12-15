#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/OpenSkydive.app/Contents/MacOS/OpenSkydive"
[[ -x "$app" ]] || ./scripts/build.sh
mkdir -p .build/ui-check
cd .build/ui-check
"$app" --practice-test "$@"

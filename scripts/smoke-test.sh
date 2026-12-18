#!/bin/bash
# Use a fresh desktop in CI, so no copy of Dot is already running.
set -euo pipefail
cd "$(dirname "$0")/.."
binary=.build/Build/Products/Release/Dot.app/Contents/MacOS/Dot
"$binary" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true' EXIT
sleep 5
if ! kill -0 "$pid" 2>/dev/null; then
    echo 'Dot exited during startup.' >&2
    exit 1
fi
echo 'Dot stayed running through startup.'

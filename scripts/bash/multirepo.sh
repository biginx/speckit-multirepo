#!/usr/bin/env bash
# Thin bash wrapper for the multirepo extension. All logic lives in the
# cross-platform Python engine so behaviour is identical on every platform.
# Usage: multirepo.sh <init|branch|status|commit|sync-constitution> [args...]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENGINE="$SCRIPT_DIR/../python/multirepo.py"

if [ ! -f "$ENGINE" ]; then
    echo "[multirepo] engine not found at $ENGINE" >&2
    exit 2
fi

PY="python3"
command -v python3 >/dev/null 2>&1 || PY="python"

exec "$PY" "$ENGINE" "$@"

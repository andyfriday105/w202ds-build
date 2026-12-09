#!/usr/bin/env bash
# Thin wrapper: fetch PUBLIC W202DS firmware from w202ds-linux and verify (needs python3).
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$DIR/fetch_public_firmware.py" "$@"

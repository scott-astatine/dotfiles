#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

bash "$SCRIPT_DIR/../run-python.sh" "$SCRIPT_DIR/least_busy_region.py" "$@"

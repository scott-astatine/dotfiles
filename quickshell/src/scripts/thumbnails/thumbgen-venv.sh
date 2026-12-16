#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GIO_USE_VFS=local bash "$SCRIPT_DIR/../run-python.sh" "$SCRIPT_DIR/thumbgen.py" "$@"

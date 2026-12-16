#!/usr/bin/env bash
set -euo pipefail

script_path="${1:?Python script path is required}"
shift

venv_dir="${QUICKSHELL_VIRTUAL_ENV:-${VIRTUAL_ENV:-}}"
if [[ -n "$venv_dir" ]]; then
    if [[ ! -f "$venv_dir/bin/activate" ]]; then
        printf 'Configured Python environment is missing: %s\n' "$venv_dir" >&2
        exit 1
    fi
    source "$venv_dir/bin/activate"
fi

exec python3 -E "$script_path" "$@"

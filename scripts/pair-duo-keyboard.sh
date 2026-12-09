#!/usr/bin/env bash
# Pair the detached Zenbook Duo keyboard over Bluetooth. No sudo, no typing.
# Thin wrapper; see scripts/auto-pair-duo-keyboard.py for options (--name, --timeout).
exec python3 "$(dirname -- "${BASH_SOURCE[0]}")/auto-pair-duo-keyboard.py" "$@"

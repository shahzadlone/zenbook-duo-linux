#!/usr/bin/env bash
# Kept for older instructions: same as `bash scripts/duo-stage.sh apply input`.
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/duo-stage.sh" apply input

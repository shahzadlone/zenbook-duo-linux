#!/usr/bin/env bash
# Prepare the reviewed Burakgon checkout with the SRC-001 rollback fix applied.
# Clones the pinned upstream commit into .local/research/burakgon-fixed, applies
# evidence/research/burakgon-rollback-fix.patch and runs the rollback test matrix.
# Runs as an ordinary user; changes nothing outside this checkout's .local/.
set -euo pipefail
pinned=8030783aac5273da5f2aa0da217a6bc408ee0533
url=https://github.com/burakgon/zenbook-duo-2026-linux.git
if ((EUID == 0)); then echo 'Run as an ordinary user, not root.' >&2; exit 2; fi
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
dest=$repo_root/.local/research/burakgon-fixed
patch=$repo_root/evidence/research/burakgon-rollback-fix.patch

if [[ ! -d $dest/.git ]]; then
    mkdir -p -- "$(dirname -- "$dest")"
    git clone -q "$url" "$dest"
fi
if ! git -C "$dest" cat-file -e "$pinned^{commit}" 2>/dev/null; then
    git -C "$dest" fetch -q origin
fi
current=$(git -C "$dest" rev-parse HEAD)
if [[ $current != "$pinned" ]]; then
    if ! git -C "$dest" diff --quiet; then
        echo "Refusing: $dest has local changes on unexpected commit $current." >&2
        exit 2
    fi
    git -C "$dest" -c advice.detachedHead=false checkout -q "$pinned"
fi
if git -C "$dest" diff --quiet -- lib/actions.sh; then
    git -C "$dest" apply "$patch"
    echo "Applied SRC-001 fix to $dest"
elif git -C "$dest" apply --reverse --check "$patch" 2>/dev/null; then
    echo "SRC-001 fix already present in $dest"
else
    echo "Refusing: lib/actions.sh has unknown modifications in $dest." >&2
    exit 2
fi
bash "$repo_root/scripts/test-burakgon-rollback-fix.sh" "$dest" | tail -1

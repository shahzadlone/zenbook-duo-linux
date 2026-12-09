#!/usr/bin/env bash
# Agent helper: return as soon as the background pairing run prints something new
# or finishes, instead of blocking until it exits. Poll every second, max 45 s.
#   bash scripts/watch-pairing.sh            (reads .local/pairing/run.out)
# Exit 0 = finished (result printed), 1 = still running (call again), 2 = no run.
out=$(dirname -- "${BASH_SOURCE[0]}")/../.local/pairing/run.out
[[ -f $out ]] || { echo "no pairing run output at $out"; exit 2; }
start=$(wc -l <"$out")
for _ in $(seq 45); do
    if ! pgrep -f auto-pair-duo-keyboard >/dev/null; then cat "$out"; exit 0; fi
    (( $(wc -l <"$out") > start )) && { tail -n +"$((start + 1))" "$out"; exit 1; }
    sleep 1
done
echo "(no change in 45 s; still scanning)"
exit 1

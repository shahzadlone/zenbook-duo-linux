#!/usr/bin/env bash
set -eu
source "$(dirname "$0")/../config/ux8407aa-pogo"
base=$(mktemp -d); trap 'rm -rf "$base"' EXIT
root=$base/usb9; mkdir -p "$root"; echo 0002 >"$root/idProduct"; echo 9 >"$root/busnum"
kbd() { mkdir -p "$root/$1"; echo 0b05 >"$root/$1/idVendor"; echo 1cd7 >"$root/$1/idProduct"; }
reject() { if "$@"; then echo 'unexpected dock match' >&2; exit 1; fi; }
reject pogo "$base"; kbd 9-1; reject pogo "$base"; kbd 9-6.1; reject pogo "$base"
kbd 9-6; pogo "$base"; echo ffff >"$root/9-6/idVendor"; reject pogo "$base"
record() { printf '[ %s] host kernel: usb %s: New USB device found, idVendor=0b05, idProduct=1cd7, bcdDevice=3.08\n' "$1" "$2"; }
record 1.23 9-1 | reject pogo "$base" boot; record 1.23 9-6.1 | reject pogo "$base" boot
record 25.00 9-6 | reject pogo "$base" boot; record 1.23 9-6 | pogo "$base" boot
printf 'PASS: direct pogo only, external cable, hub child, absent/wrong device, dynamic bus and boot timestamps\n'

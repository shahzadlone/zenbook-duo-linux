#!/usr/bin/env bash
# Re-initialise the top touchscreen (RAYD0001) without a reboot: unbind and rebind it
# from i2c_hid_acpi, then watch for touch interrupts while the user touches the screen.
# Diagnostic for a top touchscreen that stopped reporting (no interrupts) mid-session.
# Log: .local/trials/<UTC>-reset-top-touch.txt
set -uo pipefail
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
dev=i2c-RAYD0001:00
drv=/sys/bus/i2c/drivers/i2c_hid_acpi
log=$repo_root/.local/trials/$(date -u +%Y%m%dT%H%M%SZ)-reset-top-touch.txt
mkdir -p "$(dirname "$log")"
irqs() { awk '/RAYD0001/{s=0; for(i=2;i<=NF;i++) if($i ~ /^[0-9]+$/) s+=$i; print s}' /proc/interrupts; }
watch_touch() { # watch_touch SECONDS -> prints new interrupts; returns 0 if any
	local a b i; a=$(irqs)
	for ((i = 1; i <= $1; i++)); do
		sleep 1; b=$(irqs)
		if ((b > a)); then echo "  touch seen after ${i}s (+$((b - a)) interrupts)"; return 0; fi
	done
	echo "  no touch interrupts in $1 s"; return 1
}
{
	echo "boot $(cat /proc/sys/kernel/random/boot_id) kernel $(uname -r) at $(date -Is)"
	echo "driver: $(basename "$(readlink /sys/bus/i2c/devices/$dev/driver 2>/dev/null)")  interrupts: $(irqs)"
	echo
	echo ">> Touch and drag on the TOP screen now (10 s), before the reset:"
	watch_touch 10; before=$?
	echo
	echo ">> Resetting the top touchscreen driver (sudo)"
	sudo sh -c "echo $dev > $drv/unbind; sleep 1; echo $dev > $drv/bind" && echo "  rebound"
	sleep 2
	echo "driver: $(basename "$(readlink /sys/bus/i2c/devices/$dev/driver 2>/dev/null)")  interrupts: $(irqs)"
	sudo journalctl -k --since "-15s" --no-pager 2>/dev/null | grep -iE 'RAYD0001|8C05' | sed 's/^/  kernel: /'
	echo
	echo ">> Touch and drag on the TOP screen again now (20 s):"
	watch_touch 20; after=$?
	echo
	if ((after == 0)); then echo "RESULT: the reset brought the top touch back (before: $([[ $before == 0 ]] && echo working || echo dead))"
	else echo "RESULT: still no touch after the reset"; fi
} 2>&1 | tee "$log"
echo "(saved to $log)"

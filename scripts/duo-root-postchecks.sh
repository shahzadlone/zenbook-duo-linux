#!/usr/bin/env bash
# Root-side checks after `duo apply`, called by scripts/duo-stage.sh:
#   sudo bash scripts/duo-root-postchecks.sh START_EPOCH MODULE...
# Read-only. Prints PASS/FAIL lines. Checks what the duo tool only warns about:
# DKMS builds, the initramfs carrying the patched xe and disk unlocking, boot config.
set -uo pipefail
start=$1; shift
k=$(uname -r)
for m in "$@"; do
	case $m in
	keyboard-hid-asus) dkms status zenbook-duo-hid-asus -k "$k" | grep -q installed && echo "PASS  dkms hid-asus installed for $k" || echo "FAIL  dkms hid-asus not installed for $k" ;;
	display-edp2-tcss)
		dkms status zenbook-duo-xe -k "$k" | grep -q installed && echo "PASS  dkms xe installed for $k" || echo "FAIL  dkms xe not installed for $k"
		n=0
		# Limine keeps old initramfs copies in limine_history (for snapshot boots): never rebuilt, skip.
		# Other kernels (e.g. the LTS fallback) keep stock xe by design: only check that they still unlock.
		while IFS= read -r img; do
			l=$(lsinitcpio -l "$img" 2>/dev/null)
			[[ $l == *systemd-cryptsetup* ]] && echo "PASS  $img still has disk unlocking (systemd-cryptsetup)" || echo "FAIL  $img: systemd-cryptsetup missing (encrypted root would not unlock)"
			[[ $img == *lts* || $img == *fallback* ]] && { echo "INFO  $img: other kernel, keeps stock xe (fallback)"; continue; }
			n=$((n + 1))
			[[ $l == *updates/dkms/xe.ko* ]] && echo "PASS  $img carries the patched xe" || echo "FAIL  $img lacks updates/dkms/xe.ko (stock xe would load at boot)"
			[[ $(find "$img" -newermt "@$start") ]] && echo "PASS  $img rebuilt now" || echo "FAIL  $img not rebuilt by this apply"
		done < <(find /boot -maxdepth 4 -type f -name 'initramfs*' -not -path '*limine_history*' 2>/dev/null | sort -u)
		((n)) || echo "FAIL  no initramfs found under /boot to check" ;;
	display-dpcd-backlight)
		grep -rqs 'xe.enable_dpcd_backlight=1' /etc/default/limine /boot/limine.conf /boot/*/limine.conf && echo "PASS  xe.enable_dpcd_backlight=1 in boot config" || echo "FAIL  xe.enable_dpcd_backlight=1 not found in boot config" ;;
	esac
done


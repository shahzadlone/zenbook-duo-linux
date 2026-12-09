#!/usr/bin/env python3
"""Save, check and apply the user's power-management configuration as a named profile.

A profile lives in config/power/<name>/ and holds:
  powerdevilrc     KDE power management per state: [AC], [Battery], [LowBattery]
                   (display dim/off, sleep, power profile) plus battery levels
  kscreenlockerrc  screen locking (auto-lock, grace period)
  system.json      battery charge limit, sleep mode, logind/sleep overrides (read-only facts)

  python3 scripts/power-config.py capture [NAME]   save this machine's settings (no sudo)
  python3 scripts/power-config.py check   [NAME]   compare; exit 0 = same, 1 = differs
  python3 scripts/power-config.py apply   [NAME]   write the KDE files (backup first) and
                                                   reload PowerDevil; prints any sudo steps
Default NAME: default. Optional final stage after scripts/duo-stage.sh (docs/ux8407aa-stages.md).
"""
import configparser, glob, json, os, shutil, subprocess, sys, time

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
KDE_FILES = ["powerdevilrc", "kscreenlockerrc"]


def read_ini(path):
	p = configparser.RawConfigParser(strict=False, interpolation=None)
	p.optionxform = str  # keep key case
	if os.path.exists(path):
		p.read(path)
	return {s: dict(p[s]) for s in p.sections()}


def first(pattern):
	for f in sorted(glob.glob(pattern)):
		try:
			return open(f).read().strip()
		except OSError:
			pass
	return None


def system_facts():
	def overrides(d):
		return sorted(os.path.basename(f) for f in glob.glob(f"/etc/systemd/{d}/*.conf"))

	def active(path):
		try:
			return [l.strip() for l in open(path) if l.strip() and not l.startswith(("#", "["))]
		except OSError:
			return []
	return {
		"charge_control_end_threshold": first("/sys/class/power_supply/BAT*/charge_control_end_threshold"),
		"charge_control_start_threshold": first("/sys/class/power_supply/BAT*/charge_control_start_threshold"),
		"mem_sleep": first("/sys/power/mem_sleep"),
		"logind_conf": active("/etc/systemd/logind.conf"),
		"logind_conf_d": overrides("logind.conf.d"),
		"sleep_conf": active("/etc/systemd/sleep.conf"),
		"sleep_conf_d": overrides("sleep.conf.d"),
	}


def profile_dir(name):
	return os.path.join(root, "config", "power", name)


def capture(name):
	d = profile_dir(name)
	os.makedirs(d, exist_ok=True)
	for f in KDE_FILES:
		src = os.path.join(cfg, f)
		if os.path.exists(src):
			shutil.copyfile(src, os.path.join(d, f))
	facts = system_facts()
	facts["captured"] = time.strftime("%Y-%m-%dT%H:%M:%S%z")
	facts["machine"] = first("/sys/class/dmi/id/product_name")
	json.dump(facts, open(os.path.join(d, "system.json"), "w"), indent=2)
	open(os.path.join(d, "system.json"), "a").write("\n")
	print(f"saved profile '{name}' to config/power/{name}/")
	show(name)


def show(name):
	pd = read_ini(os.path.join(profile_dir(name), "powerdevilrc"))
	print(f"{'':28}{'AC':>14}{'Battery':>14}{'LowBattery':>14}")
	rows = [("Power profile", "Performance", "PowerProfile"),
		("Dim screen after (s)", "Display", "DimDisplayIdleTimeoutSec"),
		("Screen off after (s)", "Display", "TurnOffDisplayIdleTimeoutSec"),
		("Screen off when locked (s)", "Display", "TurnOffDisplayIdleTimeoutWhenLockedSec"),
		("Auto-suspend action", "SuspendAndShutdown", "AutoSuspendAction"),
		("Auto-suspend after (s)", "SuspendAndShutdown", "AutoSuspendIdleTimeoutSec")]
	for label, grp, key in rows:
		vals = [pd.get(f"{st}][{grp}", {}).get(key, "default") for st in ("AC", "Battery", "LowBattery")]
		print(f"{label:28}" + "".join(f"{v:>14}" for v in vals))
	bm = pd.get("BatteryManagement", {})
	print(f"battery low {bm.get('BatteryLowLevel', 'default')}%, critical {bm.get('BatteryCriticalLevel', 'default')}%")


def diff(name):
	d = profile_dir(name)
	if not os.path.isdir(d):
		sys.exit(f"no profile config/power/{name}/ (run: capture {name})")
	out = []
	for f in KDE_FILES:
		want, have = read_ini(os.path.join(d, f)), read_ini(os.path.join(cfg, f))
		for sec in sorted(set(want) | set(have)):
			if sec.startswith("Migration") or sec == "$Version":
				continue
			w, h = want.get(sec, {}), have.get(sec, {})
			for k in sorted(set(w) | set(h)):
				if w.get(k) != h.get(k):
					out.append(("kde", f"{f} [{sec}] {k}: want {w.get(k, '(unset)')}, have {h.get(k, '(unset)')}"))
	want = json.load(open(os.path.join(d, "system.json")))
	have = system_facts()
	for k, v in have.items():
		if k in want and want[k] != v:
			out.append(("sys", f"system {k}: want {want[k]}, have {v}"))
	return out


def check(name):
	out = diff(name)
	for _, line in out:
		print("DIFF  " + line)
	print(f"power profile '{name}': " + ("matches" if not out else f"{len(out)} difference(s)"))
	if out:
		print(f"NEXT: python3 scripts/power-config.py apply {name}")
	return 1 if out else 0


def apply(name):
	d = profile_dir(name)
	out = diff(name)
	if not out:
		print(f"power profile '{name}' already matches")
		return 0
	stamp = time.strftime("%Y%m%dT%H%M%S")
	bdir = os.path.join(root, ".local", "power-backup", stamp)
	os.makedirs(bdir, exist_ok=True)
	for f in KDE_FILES:
		src, cur = os.path.join(d, f), os.path.join(cfg, f)
		if os.path.exists(cur):
			shutil.copy2(cur, os.path.join(bdir, f))
		if os.path.exists(src):
			shutil.copyfile(src, cur)
			os.chmod(cur, 0o600)
	print(f"wrote KDE power settings (previous files backed up in .local/power-backup/{stamp}/)")
	# PowerDevil and the screen locker re-read their files on restart / reconfigure
	if not os.environ.get("DUO_POWER_NO_RELOAD"):
		subprocess.run(["systemctl", "--user", "restart", "plasma-powerdevil.service"], check=False)
	subprocess.run(["qdbus6", "org.freedesktop.ScreenSaver", "/ScreenSaver", "configure"],
		check=False, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
	want = json.load(open(os.path.join(d, "system.json")))
	sysdiff = [l for t, l in diff(name) if t == "sys"]
	if sysdiff:
		print("System settings differ (need root; not changed automatically):")
		for l in sysdiff:
			print("  " + l)
		t = want.get("charge_control_end_threshold")
		if t and t != system_facts()["charge_control_end_threshold"]:
			print(f"  charge limit: echo {t} | sudo tee /sys/class/power_supply/BAT0/charge_control_end_threshold")
	return check(name)


if __name__ == "__main__":
	cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
	name = sys.argv[2] if len(sys.argv) > 2 else "default"
	if cmd == "capture":
		capture(name)
	elif cmd == "check":
		sys.exit(check(name))
	elif cmd == "apply":
		sys.exit(apply(name))
	elif cmd == "show":
		show(name)
	else:
		sys.exit(__doc__)

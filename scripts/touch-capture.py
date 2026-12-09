#!/usr/bin/env python3
"""Capture raw evdev events from the Zenbook Duo touchscreens (needs root).

Usage: sudo python3 scripts/touch-capture.py [SECONDS] [NAME|NAME...]
Name substrings are matched case-insensitively; '|' separates alternatives
(hid-asus names the Zenbook key device "Asus Keyboard", its touchpad keeps the long name).
Devices that disappear or appear while capturing (Bluetooth reconnects) are reported.
Prints each device's axis ranges, then a summary of touches seen per device:
counts of BTN_TOUCH, first/last/min/max positions. Read-only diagnostic.
"""
import fcntl, glob, os, select, struct, sys, time

secs = float(sys.argv[1]) if len(sys.argv) > 1 else 15
want = [w.lower() for w in (sys.argv[2] if len(sys.argv) > 2 else "RAYD").split("|")]
EV = {0: "SYN", 1: "KEY", 3: "ABS", 4: "MSC"}
ABS = {0: "X", 1: "Y", 0x2F: "MT_SLOT", 0x30: "MT_MAJOR", 0x35: "MT_X", 0x36: "MT_Y", 0x39: "MT_TRACKING_ID", 0x18: "PRESSURE", 0x1A: "TILT_X"}
KEY = {0x14A: "BTN_TOUCH", 0x140: "BTN_TOOL_PEN", 0x145: "BTN_TOOL_FINGER", 0x110: "BTN_LEFT", 0x14D: "BTN_TOOL_DOUBLETAP"}
fmt = "llHHi"
size = struct.calcsize(fmt)

def eviocgabs(code):
	return (2 << 30) | (24 << 16) | (ord("E") << 8) | (0x40 + code)

devs = {}
for ev in sorted(glob.glob("/sys/class/input/event*")):
	name = open(ev + "/device/name").read().strip()
	if not any(w in name.lower() for w in want):
		continue
	path = "/dev/input/" + os.path.basename(ev)
	fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
	devs[fd] = {"path": path, "name": name, "n": 0, "touch": 0, "codes": {}, "pos": {}}
	ranges = []
	for code, label in ABS.items():
		buf = bytearray(24)
		try:
			fcntl.ioctl(fd, eviocgabs(code), buf)
			val, mn, mx = struct.unpack("6i", buf)[:3]
			if mn != mx:
				ranges.append(f"{label}[{mn}..{mx}]")
		except OSError:
			pass
	print(f"{path:20} {name:35} {' '.join(ranges) or '(no abs axes)'}")

print(f"\n>> NOW: touch / type on the device for {secs:.0f} seconds\n", flush=True)
end = time.time() + secs
gone = []
while time.time() < end:
	if not devs:
		print("  all devices gone"); break
	r, _, _ = select.select(list(devs), [], [], max(0, end - time.time()))
	for fd in r:
		d = devs[fd]
		try:
			data = os.read(fd, size * 64)
		except BlockingIOError:
			continue
		except OSError:
			print(f"  {d['path']} {d['name']}: disappeared at +{secs - (end - time.time()):.1f}s", flush=True)
			devs.pop(fd); os.close(fd); d["gone"] = True; gone.append(d)
			continue
		for i in range(0, len(data), size):
			_, _, t, c, v = struct.unpack(fmt, data[i:i + size])
			if t == 0:
				continue
			d["n"] += 1
			label = f"{EV.get(t, t)}:{(ABS if t == 3 else KEY if t == 1 else {}).get(c, hex(c))}"
			d["codes"][label] = d["codes"].get(label, 0) + 1
			if t == 1 and c == 0x14A and v == 1:
				d["touch"] += 1
			if t == 3 and c in (0, 1, 0x35, 0x36):
				p = d["pos"].setdefault(ABS[c], [v, v, v, v])
				p[1] = min(p[1], v); p[2] = max(p[2], v); p[3] = v

print("== results")
for d in list(devs.values()) + gone:
	print(f"{d['path']:20} {d['name']:35} events={d['n']} touch-downs={d['touch']}")
	for k, (first, mn, mx, last) in sorted(d["pos"].items()):
		print(f"    {k:5} first={first} min={mn} max={mx} last={last}")
	if d["codes"]:
		print("    codes: " + ", ".join(f"{k}x{v}" for k, v in sorted(d["codes"].items())))

#!/usr/bin/env python3
"""Pair a detached ASUS Bluetooth keyboard (Zenbook Duo and similar) automatically.

No sudo and no terminal input are needed. The user only detaches the keyboard
and presses its Bluetooth/pairing key (F11 on the Zenbook Duo).

Strategy:
  1. "Just Works" pairing (bluetoothctl --agent NoInputNoOutput): no passkey.
  2. If the keyboard rejects it, passkey entry (--agent KeyboardDisplay). The
     passkey is shown in a popup and a notification. The user types it on the
     detached keyboard; the keystrokes go to the keyboard's pairing, not the
     screen, so nothing appears while typing.
Then trust and connect, so the keyboard reconnects on its own later.

    python3 scripts/auto-pair-duo-keyboard.py [--name REGEX] [--timeout SECONDS]
Log: .local/pairing/<UTC>.log. Exit 0 = paired and connected.
"""
import argparse, os, re, subprocess, sys, threading, time
from datetime import datetime, timezone

ap = argparse.ArgumentParser()
ap.add_argument("--name", default=r"zenbook duo keyboard", help="device name regex (keep it specific: a broad pattern can catch another paired keyboard)")
ap.add_argument("--timeout", type=int, default=300)
ap.add_argument("--secure", action="store_true",
	help="passkey pairing only (authenticated link); use if the keyboard shows up as 0000:0000")
args = ap.parse_args()
NAME_RE = re.compile(args.name, re.I)
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|\x01|\x02")
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.makedirs(os.path.join(root, ".local", "pairing"), exist_ok=True)
log = open(os.path.join(root, ".local", "pairing", datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ") + ".log"), "w")


def say(msg, popup=False):
	print(msg, flush=True)
	log.write("### " + msg + "\n"); log.flush()
	subprocess.Popen(["notify-send", "-u", "critical", "-a", "Keyboard pairing", "Keyboard pairing", msg], stderr=subprocess.DEVNULL)
	if popup:
		subprocess.Popen(["kdialog", "--title", "Keyboard pairing", "--msgbox", msg], stderr=subprocess.DEVNULL)


def btctl(*cmd):
	return subprocess.run(["bluetoothctl", *cmd], capture_output=True, text=True, timeout=15).stdout


class Session:
	"""One bluetoothctl process with a fixed pairing agent."""

	def __init__(self, agent):
		self.p = subprocess.Popen(["bluetoothctl", "--agent", agent], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
			stderr=subprocess.STDOUT, text=True, bufsize=1)
		self.lines = []
		threading.Thread(target=lambda: [self.lines.append(ANSI.sub("", l).strip()) for l in self.p.stdout], daemon=True).start()
		self.seen = 0
		log.write(f"--- session agent={agent}\n")

	def send(self, cmd):
		log.write(f">>> {cmd}\n"); log.flush()
		self.p.stdin.write(cmd + "\n"); self.p.stdin.flush()

	def new_lines(self):
		while self.seen < len(self.lines):
			l = self.lines[self.seen]; self.seen += 1
			log.write(l + "\n")
			yield l
		log.flush()

	def close(self):
		try:
			self.send("scan off"); self.send("quit"); self.p.wait(5)
		except Exception:
			self.p.kill()


cached = re.findall(r"Device (\S+) (.+)", btctl("devices"))
known = {m for m, n in cached if not NAME_RE.search(n)}
# A bonded keyboard may advertise only RSSI/Connected changes, never its name.
# Match those updates by the exact address previously resolved by name.
matching = {m for m, n in cached if NAME_RE.search(n)}
if len(matching) > 1:
	sys.exit("Multiple cached devices match; narrow --name before pairing.")
for m, n in re.findall(r"Device (\S+) (.+)", btctl("devices")):
	if NAME_RE.search(n) and "Paired: yes" not in btctl("info", m):
		btctl("remove", m)  # stale unpaired entry from an earlier attempt

say("Detach the keyboard and press its Bluetooth pairing key (F11 on Zenbook Duo).\n"
	"You do not need to type anything unless a code appears.", popup=True)

deadline = time.time() + args.timeout
agents = ["KeyboardDisplay"] if args.secure else ["NoInputNoOutput", "KeyboardDisplay"]
attempt = 0
ok = False
while time.time() < deadline and not ok:
	agent = agents[min(attempt, len(agents) - 1)]
	s = Session(agent)
	for c in ("power on", "pairable on", "scan le"):
		s.send(c); time.sleep(0.3)
	state, mac, failed = "scan", None, False
	while time.time() < deadline and not (ok or failed):
		time.sleep(0.2)
		if s.p.poll() is not None:
			failed = True
		for l in s.new_lines():
			if state == "scan":
				m = re.search(r"(?:\[NEW\]|\[CHG\])? ?Device (\S+) (?:Name: )?(.+)", l)
				if m and m.group(1) not in known and (m.group(1) in matching or NAME_RE.search(m.group(2))):
					mac = m.group(1)
					say(f"Found {m.group(2)} ({mac}); pairing (method {agent})...")
					s.send("scan off"); s.send(f"pair {mac}"); state = "pair"
			elif state == "pair":
				pk = re.search(r"[Pp]asskey:?\s*(\d{6})", l)
				if pk:
					say(f"Type these digits on the DETACHED keyboard, then press Enter on it.\n"
						f"Nothing appears on screen while typing; that is normal.\n\n        {pk.group(1)}", popup=True)
				if "(yes/no)" in l:
					s.send("yes")
				if "Pairing successful" in l:
					s.send(f"trust {mac}"); s.send(f"connect {mac}"); state = "connect"
				elif re.search(r"Failed to pair", l):
					failed = True
			elif state == "connect":
				if "Connection successful" in l or re.search(r"Connected: yes", l):
					ok = True
	s.close()
	if not ok and time.time() < deadline:
		attempt += 1
		if mac:
			btctl("remove", mac)
		say(f"Attempt {attempt} failed; retrying with method {agents[min(attempt, len(agents) - 1)]}. "
			"If the keyboard light stopped blinking, press F11 again.")

def hid_ids():
	import glob
	return [os.path.basename(d) for d in glob.glob("/sys/bus/hid/devices/0005:*")]


if ok and "Paired: yes" in btctl("info", mac):
	# BlueZ names the HID device after the keyboard's PnP ID. If that read fails,
	# the device is 0005:0000:0000 and hid-asus (backlight, Fn keys) cannot bind.
	ids = []
	for _ in range(10):
		ids = hid_ids()
		if any(":0B05:1CD8." in i for i in ids):
			break
		time.sleep(0.5)
	log.write(f"bluetooth HID devices: {ids}\n")
	if any(":0B05:1CD8." in i for i in ids):
		say("Keyboard paired and connected with its ASUS ID (asus driver over Bluetooth). Test typing detached.\n"
			"Note DUO-013: with the ASUS ID, the link was seen to be rebuilt every ~30 s (keys lost).")
	else:
		say("Keyboard paired and connected (generic driver: no ASUS ID, device 0000:0000). Test typing detached.\n"
			"Backlight/Fn keys over Bluetooth need the ASUS ID; on 2026-12-09 that state had an unstable link\n"
			"(DUO-013), while this one was stable, so it is left like this.")
	sys.exit(0)
say("Pairing did not finish. Run again and press the pairing key on the detached keyboard.", popup=True)
sys.exit(1)

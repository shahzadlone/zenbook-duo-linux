#!/usr/bin/env python3
"""Isolated launcher/authorization smoke tests. No desktop or real sudo."""
import os, pathlib, pty, shutil, subprocess, tempfile
from unittest import TestCase, main

ROOT = pathlib.Path(__file__).resolve().parents[1]

class Prompt(TestCase):
	def setUp(self):
		self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
		self.root = pathlib.Path(self.tmp.name); self.bin = self.root / 'bin'; self.bin.mkdir()
		self.scripts = self.root / 'scripts'; self.scripts.mkdir()
		for name in ('agent-sudo.sh', 'agent-sudo-terminal.sh'):
			shutil.copy(ROOT / 'scripts' / name, self.scripts)
		(self.scripts / 'duo-ask.sh').write_text('echo "${ANSWER:-yes}"\n')
		self.env = dict(PATH=str(self.bin)+':/usr/bin:/bin', HOME=str(self.root), MARK=str(self.root/'marker'))
		self.fake('hc','exit 0')
		self.fake('herdr-app', '''python3 -c 'import json,os,sys; a=json.loads(sys.argv[-1]); os.execvp(a[0],a)' "$@" <"$TEST_TTY" >"$TEST_TTY" 2>&1''')
		self.fake('sudo', 'test "$1" = -v || exit 99; exit "${AUTH_RC:-0}"')
		self.fake('konsole', 'test "$1 $2" = "--separate -e" || exit 99; shift 2; exec "$@"')
		self.fake('rex', 'test "$1 $2 $3 $4 $5" = "run -b block --split=right --" || exit 99; shift 5; exec "$@"')
		self.fake('tmux', 'if [ "$1" = display-message ]; then echo "${MOCK_VISIBILITY:-1:1}"; exit; fi; test "$1 $2 $3 $4 $5" = "split-window -v -t %5 --" || exit 99; shift 5; exec "$@"')
	def fake(self,name,body):
		p=self.bin/name; p.write_text('#!/bin/sh\n'+body.replace('exec "$@"', 'exec "$@" <"$TEST_TTY" >"$TEST_TTY" 2>&1')+'\n'); p.chmod(0o700)
	def trial(self,**env):
		a,b=pty.openpty()
		try:
			return subprocess.run(['bash',str(self.scripts/'agent-sudo.sh'),'reason "$(false)"','touch',self.env['MARK']],env=self.env|env|{'TEST_TTY':os.ttyname(b)},stdin=b,stdout=b,stderr=b,timeout=12).returncode
		finally: os.close(b); os.close(a)
	def test_decline(self):
		self.assertEqual(self.trial(DISPLAY=':1',ANSWER='no'),4); self.assertFalse((self.root/'.local').exists())
	def test_headless(self):
		self.assertEqual(self.trial(),3); self.assertFalse((self.root/'marker').exists())
	def test_gui(self): self.assertEqual(self.trial(DISPLAY=':1'),0); self.assertTrue((self.root/'marker').exists())
	def test_rex(self): self.assertEqual(self.trial(REX_BLOCK='block'),0)
	def test_tmux(self): self.assertEqual(self.trial(TMUX='mock',TMUX_PANE='%5'),0)
	def test_herdr(self): self.assertEqual(self.trial(HC_TERMINAL_ID='t1'),0)
	def test_detached_tmux(self): self.assertEqual(self.trial(TMUX='mock',TMUX_PANE='%5',MOCK_VISIBILITY='0:1'),3)
	def test_ignored_notification(self): self.assertEqual(self.trial(DISPLAY=':1',ANSWER='timeout'),4)
	def test_manual_without_tty(self):
		p=subprocess.run(['bash',str(self.scripts/'agent-sudo.sh'),'--manual','reason','true'],stdin=subprocess.DEVNULL,capture_output=True,env=self.env)
		self.assertEqual(p.returncode,2)
	def test_failed_auth(self):
		self.assertEqual(self.trial(DISPLAY=':1',AUTH_RC='1'),4); self.assertFalse((self.root/'marker').exists())

if __name__ == '__main__': main()

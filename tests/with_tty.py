"""Runs a command with a terminal as stdin, and types the first argument into it.

The command gets its own process group and the default Ctrl-C handling, which a
test runner started in the background would otherwise have switched off.
"""
import os
import pty
import signal
import subprocess
import sys
import termios

master, slave = pty.openpty()
# Nobody reads the master side, and macOS blocks on exit while echo is unread.
mode = termios.tcgetattr(slave)
mode[3] &= ~termios.ECHO
termios.tcsetattr(slave, termios.TCSANOW, mode)
os.write(master, sys.argv[1].encode())
signal.signal(signal.SIGINT, signal.SIG_DFL)
sys.exit(subprocess.run(sys.argv[2:], stdin=slave, start_new_session=True, timeout=50).returncode)

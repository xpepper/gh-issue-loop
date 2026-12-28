"""Runs a command at a terminal, and types the first argument into it.

It types one line each time a cue appears: the end of the approval prompt, or
"type now: ", which a fake prints to have a line typed at that moment.

Standard input and standard error of the command are the terminal. What the
command writes there is copied to standard error, bells included. To close the
terminal, the command can kill $TERMINAL_PID.

The command gets its own process group and the default Ctrl-C handling, which a
test runner started in the background would otherwise have switched off.
"""
import os
import pty
import re
import signal
import subprocess
import sys
import termios
import threading

CUE = re.compile(rb"\[q\]uit: |type now: ")


def copy_and_type(master, lines):
    # A cue can arrive in two parts, so keep what follows the last one.
    seen = b""
    # At the end, macOS returns no data and Linux raises an error.
    try:
        while data := os.read(master, 1024):
            os.write(2, data)
            seen += data
            while cue := CUE.search(seen):
                seen = seen[cue.end():]
                if lines:
                    os.write(master, lines.pop(0))
    except OSError:
        pass


master, slave = pty.openpty()
# Leave out the typed keys, and do not turn \n into \r\n.
mode = termios.tcgetattr(slave)
mode[1] &= ~termios.OPOST
mode[3] &= ~termios.ECHO
termios.tcsetattr(slave, termios.TCSANOW, mode)
lines = sys.argv[1].encode().splitlines(keepends=True)
# Copy while the command runs: it would block once the terminal's buffer is full.
copier = threading.Thread(target=copy_and_type, args=(master, lines), daemon=True)
copier.start()
signal.signal(signal.SIGINT, signal.SIG_DFL)
os.environ["TERMINAL_PID"] = str(os.getpid())
status = subprocess.run(
    sys.argv[2:], stdin=slave, stderr=slave, start_new_session=True, timeout=50
).returncode
os.close(slave)
# A process that the command left behind can keep the terminal open.
copier.join(timeout=5)
sys.exit(status)

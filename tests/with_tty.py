"""Runs a command at a terminal, and types the first argument into it.

Standard input and standard error of the command are the terminal. What the
command writes there is copied to standard error, bells included. To close the
terminal, the command can kill $TERMINAL_PID.

The command gets its own process group and the default Ctrl-C handling, which a
test runner started in the background would otherwise have switched off.
"""
import os
import pty
import signal
import subprocess
import sys
import termios
import threading


def copy_to_stderr(master):
    # At the end, macOS returns no data and Linux raises an error.
    try:
        while data := os.read(master, 1024):
            os.write(2, data)
    except OSError:
        pass


master, slave = pty.openpty()
# Leave out the typed keys, and do not turn \n into \r\n.
mode = termios.tcgetattr(slave)
mode[1] &= ~termios.OPOST
mode[3] &= ~termios.ECHO
termios.tcsetattr(slave, termios.TCSANOW, mode)
os.write(master, sys.argv[1].encode())
# Copy while the command runs: it would block once the terminal's buffer is full.
copier = threading.Thread(target=copy_to_stderr, args=(master,), daemon=True)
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

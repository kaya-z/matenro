#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""uart.py version 1.0 (2026-12-04) - send commands to the OS-9 shell of the board and wait for the prompt (not for a fixed time).
    uart.py [-t SECONDS] COMMAND...       each command is typed, the output up to the next "OS9:" is printed
Port /dev/ttyUSB2, 115200 8N1 (raw).  The prompt is waited for by name, so a long command is not cut and a short one does not wait."""
import os, sys, termios, time, select
dev = "/dev/ttyUSB2"
tmo = 600
args = sys.argv[1:]
if args and args[0] == "-t":
    tmo = float(args[1]); args = args[2:]
fd = os.open(dev, os.O_RDWR | os.O_NOCTTY)
a = termios.tcgetattr(fd)
a[0] = 0; a[1] = 0; a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL; a[3] = 0
a[4] = a[5] = termios.B115200
a[6][termios.VMIN] = 0; a[6][termios.VTIME] = 0
termios.tcsetattr(fd, termios.TCSANOW, a)
def readall(until=None, t=1.0):
    buf = b""; end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if r:
            buf += os.read(fd, 4096); end = time.time() + (t if until is None else tmo)
            if until and until in buf.split(b"\n")[-1] and buf.count(until) >= 1 and buf.rstrip().endswith(until): break
    return buf
readall(t=0.5)
os.write(fd, b"\r"); readall(b"OS9:", 3)
for c in args:
    os.write(fd, c.encode() + b"\r")
    out = readall(b"OS9:", tmo)
    print(out.decode("latin1").replace("\r", "").strip("\n"))

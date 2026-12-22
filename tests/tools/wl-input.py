#!/usr/bin/env python3
"""Hold a virtual keyboard and pointer open and play commands from stdin.

For checks inside a nested session (scripts/shot.sh --exec). wlrctl creates its
device, sends and exits, so a headless seat drops the keyboard before clients
bind it; this one stays on the seat until stdin closes.

  type hello | move <dx> <dy> | click
`type` takes a-z only. No dependency: it speaks the wire protocol.
"""
import array
import os
import socket
import struct
import sys
import time

KEYMAP = (b'xkb_keymap { xkb_keycodes { include "evdev+aliases(qwerty)" };'
          b' xkb_types { include "complete" }; xkb_compat { include "complete" };'
          b' xkb_symbols { include "pc+us" }; };\0')
ROWS = {16: "qwertyuiop", 30: "asdfghjkl", 44: "zxcvbnm"}
CODES = {c: start + i for start, row in ROWS.items() for i, c in enumerate(row)}
BTN_LEFT = 0x110
DISPLAY, REGISTRY, SYNC, SEAT, KBD_MGR, PTR_MGR, KBD, PTR = range(1, 9)

sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"]))


def text(s):
    raw = s.encode() + b"\0"
    return struct.pack("=I", len(raw)) + raw.ljust((len(raw) + 3) & ~3, b"\0")


def send(obj, op, body=b"", fd=None):
    msg = struct.pack("=II", obj, ((8 + len(body)) << 16) | op) + body
    anc = [] if fd is None else [(socket.SOL_SOCKET, socket.SCM_RIGHTS, array.array("i", [fd]))]
    sock.sendmsg([msg], anc)


def u(*v):
    return struct.pack("=%dI" % len(v), *v)


def now():
    return int(time.monotonic() * 1000) & 0xFFFFFFFF


def read_globals():
    """Registry globals as {interface: name}, up to the sync callback."""
    found, buf = {}, b""
    while True:
        buf += sock.recv(65536)
        while len(buf) >= 8:
            obj, word = struct.unpack_from("=II", buf)
            size, op = word >> 16, word & 0xFFFF
            if len(buf) < size:
                break
            body, buf = buf[8:size], buf[size:]
            if obj == REGISTRY and op == 0:
                name, n = struct.unpack_from("=II", body)
                found.setdefault(body[8:8 + n - 1].decode(), name)
            elif obj == SYNC:
                return found
            elif obj == DISPLAY and op == 0:
                sys.exit("wayland error: %r" % body)


def bind(found, iface, new_id):
    if iface not in found:
        sys.exit("compositor lacks " + iface)
    send(REGISTRY, 0, u(found[iface]) + text(iface) + u(1, new_id))


send(DISPLAY, 1, u(REGISTRY))
send(DISPLAY, 0, u(SYNC))
names = read_globals()
bind(names, "wl_seat", SEAT)
bind(names, "zwp_virtual_keyboard_manager_v1", KBD_MGR)
bind(names, "zwlr_virtual_pointer_manager_v1", PTR_MGR)
send(KBD_MGR, 0, u(SEAT, KBD))
send(PTR_MGR, 0, u(SEAT, PTR))
fd = os.memfd_create("keymap")
os.write(fd, KEYMAP)
send(KBD, 0, u(1, len(KEYMAP)), fd)


def fixed(v):
    return struct.pack("=i", int(float(v) * 256))


for line in sys.stdin:
    cmd, *args = line.split() or [""]
    if cmd == "type":
        for c in args[0]:
            for state in (1, 0):
                send(KBD, 1, u(now(), CODES[c], state))
                time.sleep(0.01)
    elif cmd == "move":
        send(PTR, 0, u(now()) + fixed(args[0]) + fixed(args[1]))
        send(PTR, 4)
    elif cmd == "click":
        for state in (1, 0):
            send(PTR, 2, u(now(), BTN_LEFT, state))
            send(PTR, 4)
            time.sleep(0.02)

#!/usr/bin/env python3
"""Exit hotkey that works whatever the game thinks the buttons are.

Watches every joystick (/dev/input/js*). Holding the two buttons given in
EXIT_BUTTONS (raw joystick indices, default 8,9 = Start + Coin on RGB-Pi
JAMMA) for HOLD seconds kills the game PID. Also logs each button press
so mappings can be worked out from last_run.log.

usage: exit_watch.py <game-pid>
"""
import glob, os, select, signal, struct, sys, time

pid = int(sys.argv[1])
combo = {int(b) for b in os.environ.get("EXIT_BUTTONS", "8,9").split(",")}
HOLD = float(os.environ.get("EXIT_HOLD", "2"))
JS_EVENT_BUTTON, JS_EVENT_INIT = 0x01, 0x80

fds = {}
for path in sorted(glob.glob("/dev/input/js*")):
    try:
        fds[os.open(path, os.O_RDONLY | os.O_NONBLOCK)] = path
    except OSError:
        pass
held = {fd: set() for fd in fds}
since = None
print("exit_watch: watching %s for buttons %s" % (list(fds.values()), sorted(combo)), flush=True)

while True:
    try:
        os.kill(pid, 0)
    except OSError:
        break
    r, _, _ = select.select(list(fds), [], [], 0.2)
    for fd in r:
        try:
            data = os.read(fd, 8 * 64)
        except BlockingIOError:
            continue
        for i in range(0, len(data) - 7, 8):
            _, value, etype, num = struct.unpack("IhBB", data[i:i + 8])
            if etype & JS_EVENT_BUTTON:
                if value:
                    held[fd].add(num)
                    if not etype & JS_EVENT_INIT:
                        print("exit_watch: %s button %d" % (fds[fd], num), flush=True)
                else:
                    held[fd].discard(num)
    if any(combo <= h for h in held.values()):
        since = since or time.monotonic()
        if time.monotonic() - since >= HOLD:
            print("exit_watch: exit combo held, stopping game", flush=True)
            os.kill(pid, signal.SIGTERM)
            time.sleep(2)
            try:
                os.kill(pid, signal.SIGKILL)
            except OSError:
                pass
            break
    else:
        since = None

#!/usr/bin/env python3
"""Build an EDID whose preferred mode is the mode ReplayOS is currently
driving (e.g. 2560x240p 15kHz for SCART), so SDL/Godot pick it.
usage: crt_edid.py <current-edid-file> <dri-state-file> <out-file>"""
import re, sys
edid = bytearray(open(sys.argv[1], "rb").read())
state = open(sys.argv[2]).read()
m = None
for blk in re.split(r"\ncrtc\[", state):
    if "enable=1" in blk:
        m = re.search(r"mode: \"[^\"]*\": (\d+) (\d+) " + " ".join([r"(\d+)"] * 8) + r" (0x[0-9a-f]+) (0x[0-9a-f]+)", blk)
        if m: break
if not m: sys.exit("no active CRTC mode found")
_, clk, hd, hss, hse, ht, vd, vss, vse, vt = (int(x) for x in m.groups()[:10])
flags = int(m.group(12), 16)
if len(edid) < 128 or edid[:8] != bytes([0,255,255,255,255,255,255,0]):
    edid = bytearray([0,255,255,255,255,255,255,0, 0x4a,0x50,1,0,0,0,0,0,1,30,1,3,0x80,40,30,0x78,0x0a] + [0]*103)
hbl, vbl, hfp, hsw, vfp, vsw = ht-hd, vt-vd, hss-hd, hse-hss, vss-vd, vse-vss
interlace = bool(flags & 0x10)
if interlace:
    vd, vbl, vfp, vsw = vd//2, vbl//2, vfp//2, vsw//2
pc = round(clk / 10)
dtd = bytes([pc & 255, pc >> 8, hd & 255, hbl & 255, ((hd >> 8) << 4) | (hbl >> 8),
             vd & 255, vbl & 255, ((vd >> 8) << 4) | (vbl >> 8), hfp & 255, hsw & 255,
             ((vfp & 15) << 4) | (vsw & 15),
             ((hfp >> 8) << 6) | ((hsw >> 8) << 4) | ((vfp >> 4) << 2) | (vsw >> 4),
             0x40, 0x2c, 0x10, 0, 0, 0])
# DRM flags: PHSYNC=1 NHSYNC=2 PVSYNC=4 NVSYNC=8
dtd = bytearray(dtd)
dtd[17] = (0x80 if interlace else 0) | 0x18 | (0x04 if flags & 4 else 0) | (0x02 if flags & 1 else 0)
edid[54:72] = dtd
edid[35:38] = b"\0\0\0"            # no established timings
edid[38:54] = b"\x01" * 16         # no standard timings
edid[127] = (-sum(edid[:127])) & 255
open(sys.argv[3], "wb").write(edid)
print("preferred mode %dx%d%s clk=%dkHz" % (hd, vd*(2 if interlace else 1), "i" if interlace else "p", clk))

#!/bin/bash
# Donut Dodo launcher for ReplayOS (runs as a transient systemd unit).
# Everything lives on the USB drive so ReplayOS updates leave it intact.
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MNT=/run/donutdodo-rt
LOG=$D/last_run.log
CONN=HDMI-A-1
OVR=$(ls -d /sys/kernel/debug/dri/*/$CONN 2>/dev/null | head -1)/edid_override

cleanup() {
    [[ -n "$EDID_SET" ]] && echo reset > "$OVR" 2>/dev/null
    umount "$MNT" 2>/dev/null
    systemctl start replay.service
}
trap cleanup EXIT
exec > "$LOG" 2>&1

# Capture the video mode ReplayOS is driving (15kHz for SCART) before stopping it,
# and make it the connector's preferred mode so the game opens in it.
mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug
STATE=$(mktemp); cat "$(dirname "$(dirname "$OVR")")/state" > "$STATE"
EDID=$(mktemp)
if python3 -I "$D/crt_edid.py" /sys/class/drm/card*-$CONN/edid "$STATE" "$EDID"; then
    GEN=1
fi

systemctl stop replay.service
if [[ -n "$GEN" ]] && cat "$EDID" > "$OVR"; then EDID_SET=1; fi
rm -f "$STATE" "$EDID"

mkdir -p "$MNT"
mountpoint -q "$MNT" || mount -o loop,ro "$D/runtime-armhf.img" "$MNT" || exit 1

L=$MNT/usr/lib/arm-linux-gnueabihf
export HOME=$D/saves
export XDG_DATA_HOME=$D/saves
export XDG_CACHE_HOME=/run/donutdodo-cache
export LIBGL_DRIVERS_PATH=$L/dri
export GBM_BACKENDS_PATH=$L/gbm
export __EGL_VENDOR_LIBRARY_DIRS=$MNT/usr/share/glvnd/egl_vendor.d
export ALSA_CONFIG_PATH=$MNT/usr/share/alsa/alsa.conf
export SDL_VIDEODRIVER=kmsdrm
export SDL_AUDIODRIVER=alsa
export GODOT_SILENCE_ROOT_WARNING=1

cd "$D"
"$L/ld-linux-armhf.so.3" --library-path "$L:$L/pulseaudio:$MNT/lib/arm-linux-gnueabihf" \
    "$D/DonutDodo.pi" --main-pack "$D/DonutDodo.pck"

#!/bin/bash
# Donut Dodo launcher: runs the 32-bit Godot game with a bundled armhf runtime.
# Supports ReplayOS (Pi 5) and RGB-Pi OS (Pi 4). Must run as root.
# Everything lives on the USB drive so OS updates leave it intact.
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MNT=/run/donutdodo-rt
LOG=$D/last_run.log

if [[ -d /opt/replay ]]; then PLATFORM=replayos
elif [[ -d /opt/rgbpi ]]; then PLATFORM=rgbpi
else PLATFORM=other; fi

[[ -f $LOG ]] && mv -f "$LOG" "$D/prev_run.log"
exec > "$LOG" 2>&1
echo "platform: $PLATFORM"

cleanup() {
    # The kernel only accepts exactly "reset" (no trailing newline).
    [[ -n "$EDID_SET" ]] && printf reset > "$OVR" 2>/dev/null
    umount "$MNT" 2>/dev/null
    [[ $PLATFORM == replayos ]] && systemctl start replay.service
}
trap cleanup EXIT

mountpoint -q /sys/kernel/debug || mount -t debugfs none /sys/kernel/debug 2>/dev/null

if [[ $PLATFORM == replayos ]]; then
    # ReplayOS holds the display, so stop it (this script runs in its own
    # systemd unit). First capture the mode it is driving (15kHz for SCART)
    # and make it the connector's preferred mode so the game opens in it.
    CONN=HDMI-A-1
    OVR=$(ls -d /sys/kernel/debug/dri/*/$CONN 2>/dev/null | head -1)/edid_override
    STATE=$(mktemp); cat "$(dirname "$(dirname "$OVR")")/state" > "$STATE"
    EDID=$(mktemp)
    python3 -I "$D/crt_edid.py" /sys/class/drm/card*-$CONN/edid "$STATE" "$EDID" && GEN=1
    systemctl stop replay.service
    if [[ -n "$GEN" ]] && cat "$EDID" > "$OVR"; then EDID_SET=1; fi
    rm -f "$STATE" "$EDID"
else
    # RGB-Pi releases the display itself before running a port.
    for c in /sys/class/drm/card*-*; do
        [[ $(cat "$c/status") == connected ]] && echo "$(basename "$c") modes: $(tr '\n' ' ' < "$c/modes")"
    done
    grep -A3 "enable=1" /sys/kernel/debug/dri/*/state 2>/dev/null | grep -E "crtc|mode:"
fi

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
# Extra SDL controller mappings (one per line), e.g. RGB-Pi JAMMA: coin = Select.
[[ -f $D/controllers.txt ]] && export SDL_GAMECONTROLLERCONFIG="$(grep -v '^#' "$D/controllers.txt")"
# RGB-Pi's default ALSA device uses a 64-bit equaliser plugin the 32-bit
# game can't load; go straight to the analogue (JAMMA) output instead.
[[ $PLATFORM == rgbpi ]] && export AUDIODEV=sysdefault:Headphones

# Godot reads override.cfg next to the pack: stretch to fill super-resolution
# modes, and autoloads that need absolute paths (so it's written per install).
{
    printf '[display]\n\nwindow/stretch/aspect="ignore"\n\n[autoload]\n\n'
    printf 'StickToDpad="*%s/stick_to_dpad.gd"\n' "$D"
    # touch DEBUG_INPUT to log joypad events/state (output appears on exit)
    [[ -f $D/DEBUG_INPUT ]] && printf 'DebugInput="*%s/debug_input.gd"\n' "$D"
} > "$D/override.cfg"

# Loader lives in /usr/lib on Debian 13 (ReplayOS), /lib on Debian 11 (RGB-Pi).
for LD in "$L/ld-linux-armhf.so.3" "$MNT/lib/arm-linux-gnueabihf/ld-linux-armhf.so.3"; do
    [[ -e $LD ]] && break
done

cd "$D"
"$LD" --library-path "$L:$L/pulseaudio:$MNT/lib/arm-linux-gnueabihf" \
    "$D/DonutDodo.pi" --main-pack "$D/DonutDodo.pck" &
GAME=$!
# Hold-to-quit hotkey read straight from the joystick (RGB-Pi JAMMA has no
# Select button the game recognises reliably). EXIT_BUTTONS = raw indices.
if [[ $PLATFORM == rgbpi ]]; then
    EXIT_BUTTONS=${EXIT_BUTTONS:-8,9} python3 -I "$D/exit_watch.py" "$GAME" &
fi
wait "$GAME"
echo "exit code: $?"

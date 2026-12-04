#!/bin/bash
# Install Donut Dodo (RetroPie edition) on ReplayOS (Pi 5) or RGB-Pi OS (Pi 4).
#
# Run on the Pi:
#   ./install.sh /path/to/DonutDodo_1_39.zip [ROOT]
#
# ROOT is the USB drive (survives OS updates): /media/usb on ReplayOS,
# /media/usb1 on RGB-Pi. Installs to:
#   $ROOT/ports/DonutDodo/   game + runtime + saves
#   ReplayOS: $ROOT/roms/_extra/Donut Dodo (replay_control_installer).sh
#   RGB-Pi:   $ROOT/roms/ports/Donut Dodo.sh
# Root is needed on ReplayOS only; RGB-Pi's USB drive is writable by pi.
set -euo pipefail

ZIP=${1:?usage: $0 DonutDodo_x_yy.zip [ROOT]}
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -d /opt/replay ]]; then
    PLATFORM=replayos; ROOT=${2:-/media/usb}
    # ReplayOS only runs _extra scripts whose path contains this text.
    LAUNCHER="$ROOT/roms/_extra/Donut Dodo (replay_control_installer).sh"
elif [[ -d /opt/rgbpi ]]; then
    PLATFORM=rgbpi; ROOT=${2:-/media/usb1}
    LAUNCHER="$ROOT/roms/ports/Donut Dodo.sh"
else
    echo "Unknown OS (expected ReplayOS or RGB-Pi OS)" >&2; exit 1
fi
DEST=$ROOT/ports/DonutDodo
W=$(mktemp -d /tmp/ddbuild.XXXXXX)
trap 'rm -rf "$W"' EXIT
ZIP=$(realpath "$ZIP")
echo "==> Platform: $PLATFORM, installing under $ROOT"

echo "==> Downloading 32-bit (armhf) SDL2/Mesa packages"
# Private apt state: leaves the system's dpkg database untouched.
mkdir -p "$W/apt/state/lists/partial" "$W/apt/cache/archives/partial" \
         "$W/apt/sources" "$W/apt/prefs" "$W/apt/conf"
for f in /etc/apt/sources.list /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
    [[ -f $f ]] || continue
    grep -q "replayos" "$f" && continue
    # Debian 11's security archive is retired; main has what we need.
    grep -v "security.debian.org" "$f" > "$W/apt/sources/$(basename "$f" | sed 's/^sources\.list$/main.list/')"
done
touch "$W/apt/state/status"
cat > "$W/apt.conf" <<EOF
APT::Architecture "armhf";
APT::Architectures { "armhf"; };
Dir::State "$W/apt/state";
Dir::State::status "$W/apt/state/status";
Dir::Cache "$W/apt/cache";
Dir::Etc::SourceList "/dev/null";
Dir::Etc::SourceParts "$W/apt/sources";
Dir::Etc::Preferences "/dev/null";
Dir::Etc::PreferencesParts "$W/apt/prefs";
Dir::Etc::Parts "$W/apt/conf";
APT::Install-Recommends "false";
APT::Sandbox::User "$(id -un)";
Debug::NoLocking "true";
EOF
export APT_CONFIG=$W/apt.conf
apt-get update -qq
ASOUND=libasound2t64
apt-cache show $ASOUND >/dev/null 2>&1 || ASOUND=libasound2
apt-get install -y -qq --download-only libsdl2-2.0-0 libgl1-mesa-dri libegl1 \
    libegl-mesa0 libgles2 libgbm1 libudev1 $ASOUND libstdc++6 >/dev/null
unset APT_CONFIG

echo "==> Building runtime image"
mkdir -p "$W/rootfs"
for d in "$W"/apt/cache/archives/*.deb; do dpkg-deb -x "$d" "$W/rootfs"; done
rm -rf "$W"/rootfs/usr/share/{doc,man,locale,info,lintian}
# FAT32 cannot hold the library symlinks, so ship them inside an ext4 image.
PATH=$PATH:/sbin:/usr/sbin
mkfs.ext4 -q -F -L ddrt -m 0 -d "$W/rootfs" "$W/runtime-armhf.img" 240M

echo "==> Installing to $DEST"
mkdir -p "$DEST/saves" "$(dirname "$LAUNCHER")"
python3 -I - "$ZIP" "$DEST" <<'EOF'
import sys, zipfile, os, shutil
z = zipfile.ZipFile(sys.argv[1])
for n in z.namelist():
    if "/gamedata/" in n and not n.endswith("/"):
        with z.open(n) as s, open(os.path.join(sys.argv[2], os.path.basename(n)), "wb") as d:
            shutil.copyfileobj(s, d)
EOF
cp "$W/runtime-armhf.img" "$DEST/"
cp "$HERE"/files/{run.sh,crt_edid.py,controllers.txt,exit_watch.py,stick_to_dpad.gd,debug_input.gd} "$DEST/"
cp "$HERE/README.md" "$DEST/README.md"
if [[ $PLATFORM == replayos ]]; then
    cat > "$LAUNCHER" <<EOF
#!/bin/bash
# Hands off to a systemd unit so the game survives ReplayOS being stopped.
systemctl reset-failed donutdodo.service 2>/dev/null
exec systemd-run --unit=donutdodo --collect --no-block /bin/bash "$DEST/run.sh"
EOF
else
    cat > "$LAUNCHER" <<EOF
#!/bin/bash
# RGB-Pi runs ports as root and waits for them to exit.
exec /bin/bash "$DEST/run.sh"
EOF
fi
chmod +x "$LAUNCHER" "$DEST/run.sh" 2>/dev/null || true
sync
echo "==> Done."

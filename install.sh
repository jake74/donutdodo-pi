#!/bin/bash
# Install Donut Dodo (RetroPie edition) on ReplayOS, Raspberry Pi 5.
#
# Run on the Pi as root:
#   ./install.sh /path/to/DonutDodo_1_39.zip [ROOT]
#
# ROOT defaults to /media/usb (the USB drive survives ReplayOS updates; the SD
# card system partition does not). Installs to:
#   $ROOT/ports/DonutDodo/                                    game + runtime
#   $ROOT/roms/_extra/Donut Dodo (replay_control_installer).sh menu entry
set -euo pipefail

ZIP=${1:?usage: $0 DonutDodo_x_yy.zip [ROOT]}
ROOT=${2:-/media/usb}
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST=$ROOT/ports/DonutDodo
# ReplayOS only runs _extra scripts whose path contains this text.
LAUNCHER="$ROOT/roms/_extra/Donut Dodo (replay_control_installer).sh"
W=$(mktemp -d /tmp/ddbuild.XXXXXX)
trap 'rm -rf "$W"' EXIT

[[ $EUID -eq 0 ]] || { echo "run as root" >&2; exit 1; }
ZIP=$(realpath "$ZIP")

echo "==> Downloading 32-bit (armhf) SDL2/Mesa packages"
# Private apt state: leaves the system's dpkg database untouched.
mkdir -p "$W/apt/state/lists/partial" "$W/apt/cache/archives/partial" \
         "$W/apt/sources" "$W/apt/prefs" "$W/apt/conf"
for f in /etc/apt/sources.list.d/*.sources; do
    grep -q "replayos" "$f" || cp "$f" "$W/apt/sources/"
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
APT::Sandbox::User "root";
EOF
export APT_CONFIG=$W/apt.conf
apt-get update -qq
apt-get install -y -qq --download-only libsdl2-2.0-0 libgl1-mesa-dri libegl1 \
    libegl-mesa0 libgles2 libgbm1 libudev1 libasound2t64 libstdc++6 >/dev/null
unset APT_CONFIG

echo "==> Building runtime image"
mkdir -p "$W/rootfs"
for d in "$W"/apt/cache/archives/*.deb; do dpkg-deb -x "$d" "$W/rootfs"; done
rm -rf "$W"/rootfs/usr/share/{doc,man,locale,info,lintian}
# FAT32 cannot hold the library symlinks, so ship them inside an ext4 image.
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
cp "$HERE"/files/{run.sh,crt_edid.py,override.cfg} "$DEST/"
cp "$HERE/README.md" "$DEST/README.md"
cat > "$LAUNCHER" <<EOF
#!/bin/bash
# Hands off to a systemd unit so the game survives ReplayOS being stopped.
systemctl reset-failed donutdodo.service 2>/dev/null
exec systemd-run --unit=donutdodo --collect --no-block /bin/bash "$DEST/run.sh"
EOF
chmod +x "$LAUNCHER" "$DEST/run.sh"
sync
echo "==> Done. Launch from the ReplayOS Extra menu."

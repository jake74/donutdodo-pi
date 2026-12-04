#!/bin/bash
# Remove Donut Dodo from ReplayOS. Usage: ./uninstall.sh [ROOT]  (default /media/usb)
# Deletes saves/hi-scores too.
set -euo pipefail
ROOT=${1:-/media/usb}
rm -rf "$ROOT/ports/DonutDodo"
rm -f "$ROOT/roms/_extra/Donut Dodo (replay_control_installer).sh"
rmdir "$ROOT/ports" 2>/dev/null || true
echo "Removed."

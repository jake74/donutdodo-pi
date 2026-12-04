# Donut Dodo on ReplayOS (Raspberry Pi 5, SCART / 15 kHz)

Runs the RetroPie build of [Donut Dodo](https://pixelgames.itch.io/donut-dodo)
(a 32-bit ARM Godot 3.5 game) on ReplayOS, a 64-bit libretro frontend with no
RetroPie-Setup, launched from the ReplayOS **Extra** menu. Tested with v1.39 on
a Pi 5 driving a CRT over HDMI-to-SCART.

The game files are not included. Buy and download the RetroPie edition
(`DonutDodo_1_39.zip`) yourself.

## Install

Copy this repo and the zip to the Pi, then as root:

```sh
./install.sh DonutDodo_1_39.zip          # installs to /media/usb
```

Everything goes on the USB drive, so ReplayOS updates (which can rewrite the
SD card) leave it alone. The installer needs internet access to fetch
packages. `./uninstall.sh` removes it, including saves.

## Use

- **Launch:** Extra menu → "Donut Dodo (replay_control_installer)"
- **Exit:** Select + Start (controller) or Esc (keyboard) on the start screen.
  ReplayOS comes back automatically.
- **Options / control remapping:** hold Select + Y on the start screen.

## How it works

| Problem | Fix |
|---|---|
| Game is 32-bit armhf, ReplayOS is 64-bit and has no armhf libraries | `install.sh` downloads Debian/Raspberry Pi armhf SDL2 + Mesa with a private apt config (system dpkg untouched) and runs the game through that loader with `--library-path` |
| USB drive is FAT32, which can't store library symlinks | The runtime is packed into `runtime-armhf.img` (ext4), loop-mounted read-only at `/run/donutdodo-rt` while the game runs |
| ReplayOS holds the display (KMS/DRM master) | The launcher hands off to a transient systemd unit (`systemd-run`) that stops `replay.service`, runs the game, then restarts it |
| Game picked the EDID's preferred 1024x768 mode, and the picture rolled on the CRT | `crt_edid.py` reads the mode ReplayOS is driving (e.g. 2560x240p super-resolution) from DRM debugfs and writes a temporary `edid_override` making it the preferred mode. It is reset on exit |
| Game is 320x240 with aspect "keep", which would be a thin strip on 2560x240 | `override.cfg` sets `window/stretch/aspect="ignore"` so it fills the super-resolution mode, which shows as correct 4:3 on the CRT |
| ReplayOS shows "Forbidden" for scripts in `_extra` | The frontend only runs scripts whose path contains `replay_control_installer`, hence the launcher's name. A future ReplayOS update may change this |
| Saves would land on the SD card | `HOME`/`XDG_DATA_HOME` point at `ports/DonutDodo/saves` |

## Layout after install

```
/media/usb/ports/DonutDodo/
  DonutDodo.pi, DonutDodo.pck   game (from your zip)
  runtime-armhf.img             32-bit SDL2/Mesa runtime
  run.sh                        stop ReplayOS, set video mode, run, restore
  crt_edid.py                   current mode -> temporary EDID override
  override.cfg                  Godot stretch override
  saves/                        settings, hi-scores, control mappings
  last_run.log                  output of the last launch
/media/usb/roms/_extra/Donut Dodo (replay_control_installer).sh
```

The video-mode trick assumes output on `HDMI-A-1` (edit `CONN` in `run.sh`
otherwise). On a normal HDMI TV it is harmless: the game opens in whatever mode
ReplayOS was using.

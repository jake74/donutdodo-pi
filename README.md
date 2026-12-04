# Donut Dodo on ReplayOS and RGB-Pi OS (Raspberry Pi, 15 kHz CRT)

Runs the RetroPie build of [Donut Dodo](https://pixelgames.itch.io/donut-dodo)
(a 32-bit ARM Godot 3.5 game) on two retro frontends that have no RetroPie-Setup:

| | ReplayOS | RGB-Pi OS 4 |
|---|---|---|
| Tested on | Pi 5, HDMI to SCART CRT | Pi 4, JAMMA Pi in an arcade cabinet |
| Base OS | Debian 13, 64-bit | Debian 11, 64-bit |
| Menu entry | Extra → "Donut Dodo (replay_control_installer)" | Ports → "Donut Dodo" |
| Install root | `/media/usb` | `/media/usb1` |

Tested with v1.39. The game files are not included. Buy and download the
RetroPie edition (`DonutDodo_1_39.zip`) yourself.

## Install

Copy this repo and the zip to the Pi, then:

```sh
./install.sh DonutDodo_1_39.zip      # detects the OS and installs to its USB drive
```

Run it as root on ReplayOS. On RGB-Pi, user `pi` is enough. Everything goes on
the USB drive, so OS updates (which can rewrite the SD card) leave it alone. The
installer needs internet access to fetch packages. `./uninstall.sh [ROOT]`
removes it, including saves. On RGB-Pi, run a game scan if it doesn't show up
under Ports.

## Use

- **Exit:** Select + Start on the start screen (Esc on a keyboard).
  - On RGB-Pi JAMMA, Select is the **Coin** button.
  - On RGB-Pi, holding **Coin + Start for 2 s** also force-quits from anywhere.
- **Options / control remapping:** hold Select + Y on the start screen. On
  JAMMA, that's Coin + Button 2.
- The frontend comes back automatically when the game exits.

## How it works

| Problem | Fix |
|---|---|
| Game is 32-bit armhf, the OS is 64-bit with no armhf libraries | `install.sh` downloads the OS's own armhf SDL2 + Mesa with a private apt config (system dpkg untouched) and runs the game through that loader with `--library-path` |
| USB drives are FAT32, which can't store library symlinks | The runtime is packed into `runtime-armhf.img` (ext4), loop-mounted read-only at `/run/donutdodo-rt` while the game runs |
| ReplayOS holds the display (KMS/DRM master) | The launcher hands off to a transient systemd unit (`systemd-run`) that stops `replay.service`, runs the game, then restarts it. RGB-Pi releases the display itself before running a port |
| ReplayOS: game picked the EDID's preferred 1024x768 mode, and the picture rolled on the CRT | `crt_edid.py` reads the mode ReplayOS is driving (e.g. 2560x240p super-resolution) from DRM debugfs and writes a temporary `edid_override` making it the preferred mode. It is reset on exit. RGB-Pi's VGA666 connector already offers 320x240, the game's native size |
| Game is 320x240 with aspect "keep", which would be a thin strip on 2560x240 | `override.cfg` sets `window/stretch/aspect="ignore"` so it fills the super-resolution mode, which shows as correct 4:3 on the CRT |
| ReplayOS shows "Forbidden" for scripts in `_extra` | The frontend only runs scripts whose path contains `replay_control_installer`, hence the launcher's name. A future ReplayOS update may change this |
| RGB-Pi's default ALSA device uses a 64-bit equaliser plugin | `AUDIODEV=sysdefault:Headphones` sends sound straight to the analogue (JAMMA) output |
| RGB-Pi JAMMA joystick is unknown to the game, so there's no Select | `controllers.txt` is loaded as `SDL_GAMECONTROLLERCONFIG`: Coin (raw 9) = Select, Start (raw 8) = Start, buttons 1/2/3 = A/Y/B. Add lines for other pads |
| RGB-Pi: no way out if the mapping is wrong | `exit_watch.py` reads `/dev/input/js*` directly and kills the game when raw buttons `EXIT_BUTTONS` (default 8,9) are held for 2 s. It also logs every press to `last_run.log` |
| Saves would land on the SD card | `HOME`/`XDG_DATA_HOME` point at `ports/DonutDodo/saves` |

## Layout after install

```
<usb>/ports/DonutDodo/
  DonutDodo.pi, DonutDodo.pck   game (from your zip)
  runtime-armhf.img             32-bit SDL2/Mesa runtime
  run.sh                        set up video/audio/input, run, restore
  crt_edid.py                   ReplayOS: current mode -> temporary EDID override
  override.cfg                  Godot stretch override
  controllers.txt               extra SDL controller mappings
  exit_watch.py                 RGB-Pi hold-to-quit hotkey + button logger
  saves/                        settings, hi-scores, control mappings
  last_run.log                  output of the last launch
```

The ReplayOS video-mode trick assumes output on `HDMI-A-1` (edit `CONN` in
`run.sh` otherwise). On a normal HDMI TV it is harmless: the game opens in
whatever mode ReplayOS was using.

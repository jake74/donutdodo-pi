# Donut Dodo on ReplayOS and RGB-Pi OS (Raspberry Pi, 15 kHz CRT)

Runs the RetroPie build of [Donut Dodo](https://zapposh.itch.io/donut-dodo-retropie-edition)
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

Copy this repo and the zip to any temporary folder on the Pi, such as `/tmp`,
then run the installer. For example, from another machine (`<user>` is `root`
on ReplayOS, `pi` on RGB-Pi):

```sh
scp -r donutdodo-pi DonutDodo_1_39.zip <user>@<pi-address>:/tmp/
ssh <user>@<pi-address>
cd /tmp/donutdodo-pi
./install.sh ../DonutDodo_1_39.zip   # detects the OS and installs to its USB drive
```

The installer always installs the game to the USB drive, wherever you run it
from, so you can delete the copied repo and zip afterwards. It builds the
runtime in `/tmp`, which needs about 400 MB free.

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
  JAMMA, that's Coin + Button 2. In the remap screen, push the stick for the
  four directions and press buttons for the rest, then choose BACK to save.
- The frontend comes back automatically when the game exits.

## How it works

| Problem | Fix |
|---|---|
| Game is 32-bit armhf, the OS is 64-bit with no armhf libraries | `install.sh` downloads the OS's own armhf SDL2 + Mesa with a private apt config (system dpkg untouched) and runs the game through that loader with `--library-path` |
| USB drives are FAT32, which can't store library symlinks | The runtime is packed into `runtime-armhf.img` (ext4), loop-mounted read-only at `/run/donutdodo-rt` while the game runs |
| ReplayOS holds the display (KMS/DRM master) | The launcher hands off to a transient systemd unit (`systemd-run`) that stops `replay.service`, runs the game, then restarts it. RGB-Pi releases the display itself before running a port |
| ReplayOS: game picked the EDID's preferred 1024x768 mode, and the picture rolled on the CRT | `crt_edid.py` reads the mode ReplayOS is driving (e.g. 2560x240p super-resolution) from DRM debugfs and writes a temporary `edid_override` making it the preferred mode. It is reset on exit. RGB-Pi's VGA666 connector already offers 320x240, the game's native size |
| Game is 320x240 with aspect "keep", which would be a thin strip on 2560x240 | `run.sh` writes an `override.cfg` (Godot reads it next to the pack) setting `window/stretch/aspect="ignore"`, so it fills the super-resolution mode, which shows as correct 4:3 on the CRT |
| The game's controller remap screen only accepts joypad *buttons*, and its directions default to d-pad buttons 12-15, so a stick (or a pad whose d-pad reports as axes) could never be assigned | `stick_to_dpad.gd`, an autoload added through `override.cfg`, emits d-pad button 12-15 presses when the stick passes halfway. This Godot build ignores SDL's half-axis-to-button mappings, so it can't be done in `controllers.txt` |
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
  override.cfg                  Godot overrides, rewritten by run.sh each launch
  stick_to_dpad.gd              autoload: stick -> d-pad buttons (for remapping)
  controllers.txt               extra SDL controller mappings
  exit_watch.py                 RGB-Pi hold-to-quit hotkey + button logger
  debug_input.gd                optional autoload logging joypad input
  saves/                        settings, hi-scores, control mappings
  last_run.log, prev_run.log    output of the last two launches
```

To debug controller input, create an empty `DEBUG_INPUT` file in the game
folder. The next launch logs every joypad event and polled button state to
`last_run.log`. Godot buffers its output, so it appears when the game exits.
Delete the file to switch it off.

The ReplayOS video-mode trick assumes output on `HDMI-A-1` (edit `CONN` in
`run.sh` otherwise). On a normal HDMI TV it is harmless: the game opens in
whatever mode ReplayOS was using.

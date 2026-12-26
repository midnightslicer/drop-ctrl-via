# Drop CTRL: VIA firmware and Omarchy theme sync

VIA firmware for the **original** Drop (Massdrop) CTRL keyboard, plus a hook that
sets its lights to the accent color of the current [Omarchy](https://omarchy.org) theme.

> **Original CTRL only.** `lsusb` must show `04d8:eed2`. The CTRL v2 is a different
> board. Do not flash this firmware to it.

## How it works

    theme change -> Omarchy hook -> VIA message over raw HID -> keyboard

The factory firmware has no channel for receiving colors. This build turns on VIA,
which adds one, and which also lets the [VIA app](https://usevia.app) remap keys and
change lighting. VIA's keyboard list already includes this board.

The firmware is QMK 0.26.11, the last release that supports the original CTRL, with
the `via` keymap that QMK removed in 2024. The default layout is unchanged.

## Build

Needs `git`, `curl`, `make`, `gcc` and [`uv`](https://docs.astral.sh/uv/).

    ./build.sh

This downloads QMK, Arm's compiler and Drop's `mdloader` into `.build/` (about 1.3 GB)
and writes `out/drop-ctrl-via.bin`. It never touches the keyboard. Delete `.build/`
to get the space back.

## Install the Omarchy side

    ./install.sh --udev

The udev rule gives your user access to the raw HID interface only, not to the ones
that carry keystrokes. It also sets the color at login and when the keyboard is
plugged in.

## Flash

Have a second keyboard ready, and run `./install.sh --udev` first so `mdloader` can
reach the bootloader.

    ./flash.sh backup     # save the firmware that is on the keyboard now
    ./flash.sh flash      # asks before writing

Each command waits 60 seconds for you to press the reset button in the pinhole
underneath, or hold Fn+B. To go back:

    ./flash.sh restore backups/ctrl-<date>.bin

**Remapped keys and unplugging.** By default, changes made in the VIA app are lost
when the keyboard loses power. `./flash.sh flash --persist` keeps them by turning on
the chip's SmartEEPROM, which rewrites a configuration page on the chip. Drop's
`mdloader` does that by default, even when you only ask it to read, so `flash.sh`
turns it off unless you ask. Restoring a backup does not undo it. Theme sync works
either way. If the keyboard was ever flashed with a recent `mdloader`, SmartEEPROM may
already be on, and changes persist without the option.

## Use

    drop-ctrl-theme           # current theme color
    drop-ctrl-theme ff7a1a    # any color, sent as it is

Theme changes set only the color, more saturated than the theme's accent because LEDs
wash out soft colors. Change `BOLDNESS` in the script to taste. The animation, its
speed and the brightness are left alone, and lights you turned off with Fn+Z stay off.
Rainbow animations choose their own colors, so they ignore the theme.

To choose the color for one theme yourself, put it in that theme's folder and apply the
theme again:

    mkdir -p ~/.config/omarchy/themes/jade-horse
    echo '#00ff00' > ~/.config/omarchy/themes/jade-horse/keyboard.rgb

## Lighting keys

Fn is the key between right Alt and Menu.

| Keys | Action |
|---|---|
| Fn+D / Fn+A | Next / previous effect |
| Fn+W / Fn+S | Brightness up / down |
| Fn+R / Fn+F | Hue forward / back |
| Fn+T / Fn+G | Saturation up / down |
| Fn+E / Fn+Q | Effect speed up / down |
| Fn+Z | Cycle: all lights, keys only, edge only, off |

## Test

    python3 -m unittest discover tests

## License

GPL-2.0-or-later, like QMK. The keymap is by InonL and dsluo, from
[qmk_firmware](https://github.com/qmk/qmk_firmware). Compiled firmware is not
published here because QMK's maintainers raised licensing questions about the vendor
code it needs.

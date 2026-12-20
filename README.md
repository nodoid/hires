# Oric Mixed Mode

A 6502 assembler demo for the Oric-1 (48K) and Oric Atmos. It puts a
240 x 96 HIRES picture above a 40-column text panel on one 50 Hz screen.

The picture uses bold paper-colour bands, a blocky logo, a setting sun and a
perspective grid. The text panel uses double-height characters, colour
attributes and coloured badges. The aim is the feel of an Atari or Spectrum
graphics screen combined with the clear text rows of a BBC Micro, using only
what the Oric ULA can do.

![Oric Mixed Mode running in Oricutron](docs/screenshot.png)

## What it does

- **HIRES area:** scanlines 0 to 95, 240 x 96 pixels, read from `$A000`.
  It shows an original `ORIC` logo, rainbow sky bands, a small `MIXED MODE`
  pixel caption, a setting sun, twinkling stars and a wireframe floor.
- **Text area:** scanlines 96 to 223, 40 x 16 characters, read from `$BD60`.
  It has a double-height title bar, a Spectrum-style attribute bar, coloured
  `ATARI`, `SPECTRUM` and `BBC` tags, technical notes and a footer.
- **Animation:** the sun has eight pre-shifted frames and 26 stars twinkle.
  Only pixel bytes change, so the animation cannot create stray attributes.
  A hardware-blinking cursor in the bottom row is driven by the ULA itself.
- **Mixed mode:** two serial attributes in screen memory switch the ULA from
  HIRES to TEXT at the end of scanline 95, and back to HIRES at the bottom of
  the frame. No raster interrupt is used. The CPU only initialises the screen
  and then animates the HIRES area.

## Build

Requirements:

- cc65 (`ca65` and `ld65`)
- Python 3 (used by `tools/mktap.py`, `tools/check_build.py` and the optional
  asset generator)

On macOS: `brew install cc65`. On Debian or Ubuntu: `sudo apt install cc65`.

```sh
make            # assemble and wrap the program: build/mixedmode.tap
make check      # check the TAP header, addresses and length
make dist       # copy the TAP to dist/mixedmode.tap
make assets     # regenerate the artwork includes in src/
make clean      # remove build/
```

`make` does not need to regenerate the artwork: the generated include files
are tracked. Run `make assets` after editing `tools/make_assets.py`.

A ready-to-run tape is in [`dist/mixedmode.tap`](dist/mixedmode.tap).

## Run

### Oricutron

```sh
oricutron -m atmos -t build/mixedmode.tap
```

At the BASIC prompt type `CLOAD""` and press RETURN. With the default
turbo-tape option the file loads in a few seconds and starts by itself.
Use the same command with `-m oric1` for an Oric-1 (48K).

### Real Oric-1 or Atmos

Connect the tape output to the cassette input, type `CLOAD""`, press RETURN,
then start the tape. The file is a machine-code block with the autorun flag
set, so it runs as soon as it has loaded.

The program reads no keys. Press the Oric RESET button to return to BASIC
(F4 in Oricutron).

## Project layout

| Path | Purpose |
| --- | --- |
| `src/mixedmode.s` | All 6502 code: start-up, screen copies, split setup, animation loop. |
| `src/hires_data.inc` | Generated 96 x 40 HIRES banner, including paper attributes and the `$1A` split byte. |
| `src/text_panel.inc` | Generated 16 x 40 text panel template with serial attributes. |
| `src/anim_data.inc`, `src/anim_defs.inc` | Generated sun frames, frame pointers and star tables. |
| `tools/make_assets.py` | Creates the artwork and text panel as ca65 include files. |
| `tools/mktap.py` | Wraps the linked binary in an autorunning Oric TAP image. |
| `tools/check_build.py` | Checks the TAP header, load address and data length. |
| `oric.cfg` | ld65 configuration: one CODE segment loaded at `$0500`. |
| `Makefile` | Build, asset, check, dist and clean targets. |
| `docs/TECHNICAL.md` | How the mixed-mode split, memory map, animation and TAP format work. |
| `docs/screenshot.png` | Capture of the final TAP running in Oricutron. |

## Author and licence

Author: **Paul F. Johnson**

Licence: **DILLIGAF** (Do I Look Like I Give A F***). See [`LICENSE`](LICENSE).
Use it, change it, ship it; keep the notice. There is no warranty.

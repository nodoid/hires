# Oric Mixed Mode

A 6502 assembler demo for the Oric-1 (48K) and Oric Atmos. It puts a
240 x 96 HIRES picture above a 40-column text panel on one 50 Hz screen.

The picture has three switchable artwork themes: **SUNSET** (rainbow sky,
`ORIC` logo, setting sun and perspective grid), **ORBIT** (ringed planet,
rocket, flame and stars) and **TEST CARD** (colour bars with a large `TEST`
logo). The text panel has double-height characters, colour attributes,
coloured badges, a live theme name and a run/pause status. The aim is the feel
of an Atari or Spectrum graphics screen combined with the clear text rows of
a BBC Micro, using only what the Oric ULA can do.

![Oric Mixed Mode running in Oricutron](docs/screenshot.png)

## Keyboard controls

| Key | Action |
| --- | --- |
| `SPACE` or `RIGHT` | Next artwork theme |
| `LEFT` | Previous artwork theme |
| `P` | Pause or resume the animation |
| `Q` or `ESC` | Return to BASIC through the Oric reset vector |

The keys are read directly by scanning the Oric keyboard matrix through the
VIA and AY-3-8912. No ROM interrupt routine is used. The footer shows the
current theme name, and the bottom row shows `RUNNING` or `PAUSED`.

## What it does

- **HIRES area:** scanlines 0 to 95, 240 x 96 pixels, read from `$A000`.
  It can show three original themes:
  - `SUNSET`: rainbow paper bands, white `ORIC` logo with a black shadow, a
    setting sun with eight frames, twinkling stars and a wireframe floor.
  - `ORBIT`: blue, magenta and black space, a striped ringed planet, a white
    rocket, a four-frame exhaust flame and twinkling stars.
  - `TEST CARD`: vertical colour bars at the top and bottom, a black centre
    band, a large white `TEST` logo, a `TEST CARD` caption and twinkling
    indicator dots.
- **Text area:** scanlines 96 to 223, 40 x 16 characters, read from `$BD60`.
  It has a double-height title bar, a Spectrum-style attribute bar, coloured
  `ATARI`, `SPECTRUM` and `BBC` tags, technical notes, a controls line, a
  footer with the theme name and a run/pause status row.
- **Animation:** the sun has eight pre-shifted frames, the rocket flame has
  four, the Test Card has no block animation, and each theme has its own
  twinkling-star tables. Only pixel bytes change, so the animation cannot
  create stray attributes. `P` freezes the animation and swaps the status
  text to `PAUSED`. A hardware-blinking block in the bottom row is driven by
  the ULA itself.
- **Mixed mode:** two serial attributes in screen memory switch the ULA from
  HIRES to TEXT at the end of scanline 95, and back to HIRES at the bottom of
  the frame. No raster interrupt is used. The CPU initialises the screen,
  scans the keyboard and animates the HIRES area while the ULA does the split.
- **Return to BASIC:** `Q` or `ESC` jumps through the reset vector (`$FFFC`).
  The Oric cold-start routine then reinitialises the machine; this takes a few
  seconds on Oricutron before the BASIC prompt appears.

## More themes

| SUNSET | ORBIT | TEST CARD |
| --- | --- | --- |
| ![SUNSET theme](docs/screenshot-sunset.png) | ![ORBIT theme](docs/screenshot-orbit.png) | ![TEST CARD theme](docs/screenshot-testcard.png) |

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
make lib        # build the standalone library at $5000
make examples   # build the C and assembly examples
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

Use the keys in the table above. `Q` or `ESC` returns to BASIC; the machine
runs its normal cold-start memory test first.

## Project layout

| Path | Purpose |
| --- | --- |
| `src/mixedmode.s` | All 6502 code: start-up, screen copies, split setup, keyboard scan, theme switching and animation loop. |
| `src/theme_defs.inc` | Generated constants: number of themes and theme-name length. |
| `src/theme_data.inc` | Generated HIRES themes, animation frames, star tables, theme names and lookup tables. |
| `src/text_panel.inc` | Generated 16 x 40 text panel template with serial attributes. |
| `tools/make_assets.py` | Creates all three HIRES themes, animation data, star tables and the text panel as ca65 include files. |
| `tools/mktap.py` | Wraps the linked binary in an autorunning Oric TAP image. |
| `tools/check_build.py` | Checks the TAP header, load address and data length. |
| `oric.cfg` | ld65 configuration: one CODE segment loaded at `$0500`. |
| `lib/mixedmode_lib.s` | Standalone mixed-mode library at `$5000`; callable from BASIC, C and assembly. |
| `lib/mixedmode_lib.cfg` | ld65 configuration for the library. |
| `include/mixedmode_lib.inc` | ca65 fixed API addresses for the library. |
| `include/mixedmode_lib.h` | C fixed API addresses for the library. |
| `examples/basic_example.bas` | BASIC example that changes the two heights. |
| `examples/c_example.c` | C example that changes the two heights. |
| `examples/asm_example.s` | 6502 assembly example that changes the two heights. |
| `Makefile` | Build, asset, check, dist, lib, examples and clean targets. |
| `docs/TECHNICAL.md` | How the mixed-mode split, keyboard scan, memory map, animation and TAP format work. |
| `docs/LIBRARY.md` | Standalone library API and use from BASIC, C and assembly. |
| `docs/screenshot*.png` | Captures of the final TAP running in Oricutron. |

## Author and licence

Author: **Paul F. Johnson**

Licence: **DILLIGAF** (Do I Look Like I Give A F***). See [`LICENSE`](LICENSE).
Use it, change it, ship it; keep the notice. There is no warranty.

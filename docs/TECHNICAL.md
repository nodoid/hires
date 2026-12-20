# Technical notes

This document explains how the demo gets HIRES and TEXT on the same frame,
why each address and attribute is where it is, and how the build fits
together. It assumes the reader knows the 6502 and has a basic map of the
Oric-1/Atmos memory.

## Target

| Item | Value |
| --- | --- |
| Machines | Oric-1 (48K) and Oric Atmos |
| CPU | 6502A at 1 MHz, interrupts disabled by the demo |
| Video | PAL, 50 Hz, 312 lines per frame, 224 visible lines |
| Assembler | ca65 syntax, linked with ld65 at `$0500` |
| Output | `build/mixedmode.tap`, an autorunning machine-code tape |

## Oric screen rules used

The ULA reads 40 bytes per scanline. It treats a byte as a **serial attribute**
when bits 6 and 5 are both zero. All other bytes are displayed.

| Attribute | Meaning |
| --- | --- |
| `$10`-`$17` | Set paper (background) colour 0-7. The ULA resets ink to white, paper to black and style to standard at the start of every scanline. |
| `$1A` | Switch to TEXT mode, 50 Hz. The video pointer becomes `$BB80`; character glyphs come from `$B400`. |
| `$1E` | Switch to HIRES mode, 50 Hz. The video pointer becomes `$A000`; character glyphs come from `$9800`. |

In HIRES mode, scanlines 0-199 read `$A000 + y * 40`. Six pixel bits are used
per byte: bit 5 is the leftmost pixel, bit 0 the rightmost. A normal pixel
byte is `$40`-`$7F` (white on paper). An inverted pixel byte is `$C0`-`$FF`
(black on the complement of paper). Bytes `$80`-`$9F` have bits 6 and 5 clear
and are attributes, not pixels, so inverted pixels must keep bit 6 set.

In TEXT mode, scanline `y` reads text row `y / 8` at
`$BB80 + (y / 8) * 40`. From scanline 200 onward the ULA always reads text, at
`$BF68` for three rows (screen rows 25-27), even if the mode register says
HIRES. The mode register still affects which character set base is used
(`$9800` in HIRES mode, `$B400` in TEXT mode).

## The split

The split is static. There is no timer, raster interrupt or timed write during
the frame.

| Scanlines | Mode | Source | Notes |
| --- | --- | --- | --- |
| 0-94 | HIRES | `$A000`-`$AEC7` | 95 lines. Column 0 of each line is a paper attribute; columns 1-39 are pixels. |
| 95 | HIRES | `$AEC8`-`$AEFF` | Last HIRES line. Column 39 at `$AEFF` is `$1A` (TEXT, 50 Hz). |
| 96-199 | TEXT | `$BD60` onward | Text rows 12-24, using the `$B400` font. |
| 200-223 | TEXT (forced) | `$BF68`-`$BFDF` | Text rows 25-27. Row 27, column 39 at `$BFDF` is `$1E` (HIRES, 50 Hz). |

Sequence for each frame after start-up:

1. The mode register holds HIRES from the previous frame, so scanline 0 starts
   in HIRES at `$A000`.
2. Each HIRES line begins with a paper attribute at column 0. The ULA resets
   ink to white at the start of the line, so this gives four colours per line:
   white, paper, black and the complement of paper.
3. On scanline 95 the last byte read is `$AEFF` = `$1A`. The ULA switches to
   TEXT for the next line, and the video pointer moves to `$BB80`.
4. Scanline 96 is text row 12 at `$BD60`. Rows 12-27 fill the rest of the
   screen. At scanline 200 the ULA forces TEXT and reads `$BF68` onwards.
5. On scanline 216 the first scanline of text row 27 is read with the `$B400`
   font. Its last byte, at `$BFDF`, is `$1E`. The mode register becomes HIRES.
   Scanlines 217-223 of row 27 are still forced TEXT, but the ULA now takes
   the glyphs from `$9800`.
6. The frame ends. HIRES is still latched, so the next frame starts at step 1.

On the very first frame after the program writes `$BFDF`, the machine is still
in TEXT mode until the ULA reaches that cell near the bottom. The display is
stable from the following frame onward.

### Why the character sets are copied

Because of step 5, the bottom text row uses `$9800` for seven of its eight
scanlines. The start-up code copies all 2K from `$B400`-`$BBFF` (standard and
alternate sets) to `$9800`-`$9FFF` before changing anything else. The bottom
row then looks the same in both parts of the frame. Rows 12-26 use `$B400`
because the mode register is TEXT while they are drawn, and those glyphs are
untouched because the HIRES picture ends at `$AEFF`.

### Why the HIRES area is 96 lines

The character set for TEXT mode lives at `$B400`. HIRES scanline 128 starts at
`$A000 + 128 * 40 = $B400`, so a static HIRES area in a TEXT screen must stay
below 128 lines to avoid overwriting the font. This demo uses 96 lines (15
pages), which leaves 16 text rows at the bottom: 13 ordinary rows (12-24) and
the 3 forced bottom rows (25-27, the last one carrying the mode attribute).
The split also has to end on a multiple of 8 so that TEXT starts on a clean
character row. 96 is the chosen compromise between picture height and text
space.

## Memory map while the demo runs

| Address range | Contents |
| --- | --- |
| `$0500`-`$1FDE` | Program code, animation tables and copied templates (6879 bytes). |
| `$00F0`-`$00F7` | Private zero-page workspace: source, destination and table pointers, frame index, star phase. |
| `$9800`-`$9FFF` | Copy of both character sets, used when the mode register is HIRES. |
| `$A000`-`$AEFF` | HIRES banner and animation cells (96 lines x 40 bytes). |
| `$BD60`-`$BFDF` | Text panel (16 rows x 40 bytes). |
| `$BFDF` | Bottom-right cell: `$1E`, the TEXT to HIRES switch. |

The program disables interrupts with `SEI` at entry and makes no ROM calls.
That is why zero-page bytes `$F0`-`$F7` can be used without saving the BASIC
workspace.

## Text panel construction

`tools/make_assets.py` builds the panel as 16 rows of 40 cells. Attribute
bytes are inserted into the row explicitly:

- The first two rows are identical copies of a double-height title row. Oric
  double-height characters need the text in two consecutive rows: the first
  row draws glyph scanlines 0-3, each repeated twice, and the second row draws
  scanlines 4-7, each repeated twice. The title attributes are paper blue
  (`$14`), ink yellow (`$03`) and double-height standard style (`$0A`).
- The subtitle row sets paper red (`$11`) and ink white (`$07`).
- The colour bar row is eight blocks of five cells: paper attribute plus four
  spaces, using red, yellow, green, cyan, blue, magenta, red and yellow.
- The badges row switches paper and ink in place: white on red for `ATARI`,
  black on cyan for `SPECTRUM`, black on yellow for `BBC`, then paper black
  for the remainder of the row.
- The footer row uses blue paper, white ink for the status and yellow ink for
  `50 Hz PAL`.
- The last row starts with green ink and ` READY. `, then switches to
  blinking standard style (`$0C`) and prints `$A0` (inverse space), a solid
  block that the ULA blinks. Column 39 is left as zero in the template and is
  replaced with `$1E` by the code after the copy.

A row never exceeds 40 cells. Generator checks make a too-long row a build
error instead of silently corrupting the next row.

## HIRES artwork

The generator draws on a 234 x 96 pixel canvas: 39 six-pixel cells across, with
the first HIRES column reserved for the paper attribute. It works in three
cell layers:

- normal white pixels (bits 5-0 on a `$40` base);
- solid inverted cells (`$C0` plus pattern), used for the logo shadow;
- inverted cells with pattern zero (`$C0`), the complement of paper, used for
  the yellow floor reflections when paper is blue.

The sky uses eight 8-line bands with paper colours blue, magenta, red, yellow,
green, cyan, magenta and blue. The white `ORIC` logo is built from a 5 x 7
cell font, each cell font pixel expanded to 6 x 6 screen pixels, with a
one-cell black shadow offset right and down. The small `MIXED MODE` caption
uses a 3 x 5 font doubled to 2 x 2 pixels per font pixel.

The sun is a 16-pixel-radius disc centred at canvas `(201, 36)`. Three
scanlines out of every 13 are cut away, and the cut pattern is shifted by two
lines per animation frame. This gives eight frames covering 33 scanlines and
7 HIRES columns (231 bytes per frame). Only normal pixel bytes are generated.

Twinkling stars are 26 cells in the top 16 scanlines. Each table entry has an
absolute screen address and one six-pixel pattern. Phase B turns most stars
off and changes the rest to another single-pixel or two-pixel pattern.

## Animation loop

After initialisation the CPU repeats:

1. `wait_tick`: nested decrement loops, about 77,000 cycles, or four PAL
   frames. `TICK_COUNT` in `src/mixedmode.s` controls the speed.
2. `advance_sun`: increments the frame index modulo 8, loads the frame
   pointer from `sun_frame_ptrs`, and copies 33 rows of 7 bytes into
   `$A000 + 20 * 40 + 31`, advancing the source by 7 and the destination by 40
   each row.
3. `toggle_stars`: swaps between `star_phase_a` and `star_phase_b`, reads
   three-byte entries and writes one pixel byte per entry.

All bytes written by these two routines have bits 6 set (`$40`-`$7F`), so they
are always pixel data. None can be mistaken for an attribute, even if the
write lands while the ULA is scanning that line. The paper attributes at
column 0 and the two mode attributes are never changed after initialisation.
This is why the loop does not need to wait for vertical blank.

## TAP format

`tools/mktap.py` produces a TAP file with one block:

| Offset | Size | Value |
| --- | --- | --- |
| 0 | 4 | `$16` leader bytes |
| 4 | 1 | `$24` sync byte |
| 5 | 9 | Header: `00 00 80 C7`, end address big-endian, start address big-endian, `00` |
| 14 | n + 1 | Tape name in ASCII, NUL terminated |
| 14 + n + 1 | end - start + 1 | Raw linked binary |

Byte 2 of the header is `$80` (machine code); byte 3 is `$C7` (autorun). The
loader transfers control to the start address (`$0500`) after a successful
load. `tools/check_build.py` validates the leader, header, address range and
data length.

## Changing the screen

- **Split height:** change `HIRES_LINES`, `PANEL_ROW` and `PANEL_ROWS` in
  `src/mixedmode.s` and the corresponding dimensions in `tools/make_assets.py`,
  then run `make assets` and `make`. Keep `HIRES_LINES` at a multiple of 8
  between 8 and 128, keep the panel at 16 rows or fewer, and place the `$1A`
  attribute at row `HIRES_LINES - 1`, column 39 of the bitmap.
- **Colours:** edit `BANDS` in the generator for the scanline paper colours.
  In HIRES lines a paper change affects the whole line because ink is reset to
  white at the start of every scanline. Add extra attribute cells to a line
  only if you also account for the six pixels each attribute consumes.
- **Text:** edit the `rows.append(...)` calls in the generator. `ATTR_INK`,
  `ATTR_PAPER` and `ATTR_STYLE` emit one attribute cell each; `TEXT` emits one
  cell per character. Rows are padded with spaces to 40 cells.
- **Animation:** edit the sun size or frame count in the generator. If the
  frame count stops being a power of two, replace the `AND #(SUN_FRAMES - 1)`
  wrap in `advance_sun` with a compare and reset. `SUN_ROWS`, `SUN_COLS`,
  `SUN_TOP` and `SUN_LEFT` are exported through `src/anim_defs.inc`.

## Limits

- PAL 50 Hz only. The two mode bytes select 50 Hz, and the layout depends on
  the 312-line frame and the forced text rows at 200-223.
- The demo never returns to BASIC. A reset is required.
- No keyboard, joystick, sound or disk code is included.
- It needs 48K because the HIRES screen, font copy and templates use the upper
  RAM area. A 16K Oric-1 is not a target.
- The effect is a top HIRES window with a text panel below, not a HIRES window
  drawn between two separate text areas. A middle static HIRES window is
  limited by the shared HIRES address `$A000` and the `$B400` font area; see
  the split-height notes above.

## Build pipeline

```
src/mixedmode.s  --ca65-->  build/mixedmode.o
src/*.inc
oric.cfg         --ld65-->  build/mixedmode.bin  (+ .map)
tools/mktap.py   --------->  build/mixedmode.tap
```

`tools/make_assets.py` is deterministic (fixed random seed `$0C1C`) and writes
plain `.byte` and `.word` ca65 include files, so the assembler needs no binary
assets and the repository diffs stay readable. The `build/` directory and all
`.o` files are ignored by git.

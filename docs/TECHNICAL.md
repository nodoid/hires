# Technical notes

This document explains how the demo gets HIRES and TEXT on the same frame,
how the keyboard is scanned and the artwork themes are selected, why each
address and attribute is where it is, and how the build fits together. It
assumes the reader knows the 6502 and has a basic map of the Oric-1/Atmos
memory.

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
   white, paper, black and the complement of paper. (The Test Card theme also
   uses extra paper attributes inside the line to make its vertical bars.)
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
| `$0500`-`$412E` | Program code, theme data, animation and star tables, and copied templates (15407 bytes in the current build). |
| `$00E8`-`$00F7` | Private zero-page workspace: theme index, pause flag, key state, slice counter, key-scan temporaries, source/destination/table pointers, frame index, star phase. |
| `$9800`-`$9FFF` | Copy of both character sets, used when the mode register is HIRES. |
| `$A000`-`$AEFF` | HIRES artwork and animation cells (96 lines x 40 bytes). |
| `$BD60`-`$BFDF` | Text panel (16 rows x 40 bytes). |
| `$BF9F`-`$BFA7` | Theme name field in the footer (row 14, column 15). |
| `$BFB9`-`$BFC1` | Run/pause status field in the bottom row (row 15, column 1). |
| `$BFDF` | Bottom-right cell: `$1E`, the TEXT to HIRES switch. |

The program disables interrupts with `SEI` at entry and makes no ROM calls
until it returns to BASIC. That is why zero-page bytes `$E8`-`$F7` can be used
without saving the BASIC workspace.

## Keyboard scanning

The demo runs with interrupts disabled, so it does not use the Oric ROM
keyboard routine. It scans the keys directly through the VIA and the
AY-3-8912:

| Register | Address | Use |
| --- | --- | --- |
| `VIA_ORB` | `$0300` | Port B: bit 3 is the key-press input, bits 2-0 select the matrix row. |
| `VIA_DDRB` | `$0302` | `$F7`: PB3 is an input, the other bits are outputs. |
| `VIA_DDRA` | `$0303` | `$FF`: port A is all outputs. |
| `VIA_ACR` | `$030B` | `$40`: no latching on port A. |
| `VIA_PCR` | `$030C` | Handshake lines to the PSG; values `$FF`, `$FD` and `$DD` select and write PSG registers. |
| `PSG_DATA` | `$030F` | VIA port A data (no handshake), wired to the PSG data bus. |

At start-up the code sets `DDRA=$FF`, `DDRB=$F7`, `ACR=$40` and writes AY
register 7 with `$7F`. Register 7 disables the sound channels and sets bit 6
so that port A is a keyboard input; Oricutron (and the real AY) only updates
the key-press bit when that bit is set.

For each key in `key_table`, `key_test`:

1. selects AY register 14 (keyboard column select);
2. writes the key's active-low column mask to the PSG;
3. puts the key's row number in the low three bits of `VIA_ORB`;
4. waits a few cycles (`NOP`s) for the key matrix and reads `VIA_ORB`;
5. returns Z set if PB3 (`$08`) is clear, or non-zero if the key is down.

| Key | Row | Column | Column mask |
| --- | --- | --- | --- |
| `SPACE` | 4 | 0 | `$FE` |
| `RIGHT` | 4 | 7 | `$7F` |
| `LEFT` | 4 | 5 | `$DF` |
| `P` | 5 | 3 | `$F7` |
| `Q` | 1 | 6 | `$BF` |
| `ESC` | 1 | 5 | `$DF` |

`scan_keys` turns the six physical keys into four action bits:
`KEY_NEXT` (SPACE/RIGHT), `KEY_PREV` (LEFT), `KEY_PAUSE` (P) and `KEY_QUIT`
(Q/ESC). `handle_keys` computes `keys_edge = keys_now AND NOT keys_prev`, so
holding a key performs its action only once. The actions are:

- **Next / previous theme:** increment or decrement `theme_index` with wrap,
  then call `load_theme`. `load_theme` copies the selected theme's 3840-byte
  HIRES picture to `$A000`, copies its nine-character name to `$BF9F` and
  resets the animation frame, star phase and slice counter. The new picture's
  base frame already contains animation frame 0 and star phase A.
- **Pause / resume:** toggle `paused` and copy ` RUNNING ` or ` PAUSED  ` to
  `$BFB9`. While `paused` is non-zero, the main loop still scans keys and
  handles theme changes, but it does not count animation slices, so the sun,
  exhaust flame and stars stop. The blinking block in the bottom row is driven
  by the ULA and continues to blink.
- **Quit:** `SEI` followed by `JMP ($FFFC)`, the 6502 reset vector. The Oric
  cold-start routine reinitialises the VIA, PSG and ULA and removes the custom
  screen. On Oricutron the memory test takes a few seconds before the BASIC
  prompt appears.

There is no timed key debounce; edge detection is per scan slice. A very
bouncy mechanical key could repeat an action on real hardware.

## Text panel construction

`tools/make_assets.py` builds the panel as 16 rows of 40 cells. Attribute
bytes are inserted into the row explicitly:

- Rows 0-1 are identical copies of a double-height title row. Oric
  double-height characters need the text in two consecutive rows: the first
  row draws glyph scanlines 0-3, each repeated twice, and the second row draws
  scanlines 4-7, each repeated twice. The title attributes are paper blue
  (`$14`), ink yellow (`$03`) and double-height standard style (`$0A`).
- Row 2 is the subtitle: paper red (`$11`), ink white (`$07`).
- Row 3 is a colour bar row: eight blocks of five cells, each a paper attribute
  plus four spaces, using red, yellow, green, cyan, blue, magenta, red and
  yellow.
- Rows 5-6 give the HIRES window and text panel sizes; row 7 has the coloured
  badges: white on red for `ATARI`, black on cyan for `SPECTRUM`, black on
  yellow for `BBC`, then paper black for the rest of the row.
- Row 9 gives the split note; rows 10-11 give the HIRES, text and font
  addresses.
- Row 12 is the controls line: ` SPACE/RIGHT:NEXT`, ` LEFT:PREV`, ` P:PAUSE`.
- Row 13 is a green technical note.
- Row 14 is the footer: blue paper, white ` MIXED MODE `, yellow ink, a
  nine-character theme-name field at column 15 (`$BF9F`), white ink and
  ` 50 Hz PAL `.
- Row 15 is the bottom row: green ink, a nine-character status field
  ` RUNNING ` at column 1 (`$BFB9`), yellow ink and `Q/ESC: QUIT `, then
  blinking standard style (`$0C`) and `$A0` (inverse space), a solid block
  that the ULA blinks. Column 39 is left as zero in the template and is
  replaced with `$1E` by the code after the copy.

A row never exceeds 40 cells. Generator checks make a too-long row a build
error instead of silently corrupting the next row. The generator also prints
the computed theme-name and status field offsets; if the panel layout changes,
update `FOOTER_NAME` and `STATUS_FIELD` in `src/mixedmode.s` to match.

## HIRES artwork and themes

The generator draws on a 234 x 96 pixel canvas: 39 six-pixel cells across, with
the first HIRES column reserved for the paper attribute. The common canvas
works in three cell layers:

- normal white pixels (bits 5-0 on a `$40` base);
- solid inverted cells (`$C0` plus pattern), used for the logo shadow and
  floor reflections;
- inverted cells with pattern zero (`$C0`), the complement of paper, used for
  the yellow floor reflections when paper is blue.

Each theme is built by its own function in `tools/make_assets.py` and returns
its name, 96 rows, optional block-animation frames and star table:

- **SUNSET (theme 0):** eight 8-line sky bands with paper colours blue,
  magenta, red, yellow, green, cyan, magenta and blue. White `ORIC` logo in a
  5 x 7 cell font, each font pixel expanded to 6 x 6 screen pixels, with a
  one-cell black shadow offset right and down. `SUNSET` caption in the small
  3 x 5 doubled font. The sun is a 16-pixel-radius disc centred at canvas
  `(201, 36)`; three scanlines out of every 13 are cut away, and the cut
  pattern shifts by two lines per frame. Eight frames cover 33 scanlines and
  7 HIRES columns at `$A33F` (231 bytes per frame). A horizon, perspective
  floor and inverted reflections sit below it. 26 stars twinkle in the top
  16 scanlines.
- **ORBIT (theme 1):** four sky bands (blue, magenta, black, blue). `ORBIT`
  caption. A striped planet is centred at actual screen `(172, 48)` with
  radius 27; a tilted ellipse ring (major radius 46, minor radius 11, rotated
  -18 degrees) is drawn around it outside the disc. A white rocket at actual
  x = 42 has a nose cone, body, fins and a cleared porthole. Its exhaust is a
  12-row x 3-column block at top 65, left 6 (`$AA2E`), with four flickering
  frames (36 bytes per frame). 30 stars are placed in the top and bottom blue
  bands, outside the planet, rocket, caption and flame region.
- **TEST CARD (theme 2):** the only theme whose rows are mostly assembled
  directly instead of with the single-paper-per-line canvas. Rows 0-19 are
  eight vertical colour bars (five cells per bar: one paper attribute and four
  blank cells) with a two-line black divider. Rows 20-75 are a plain canvas
  with black paper: `TEST CARD` caption at the top, large white `TEST` logo
  (5 x 7 cell font) in the middle, and 12 twinkling dots in the margins.
  Rows 76-95 repeat the colour bars in reverse colour order with another black
  divider. The last cell of row 95 is still the `$1A` split attribute. This
  theme has no block animation (`anim_count_table` = 0), only twinkling stars.

Star entries are three bytes: `.word` absolute screen address, `.byte` pixel
pattern with bit 5 as the leftmost pixel. Only empty normal cells are chosen.
Phase B usually turns a star off (`$40`) and sometimes changes it to another
small pattern.

### Theme lookup tables

`src/theme_data.inc` ends with tables indexed by `theme_index`:

| Table | Use |
| --- | --- |
| `theme_hires_lo/hi` | Address of each 3840-byte HIRES picture. |
| `theme_name_lo/hi` | Address of each nine-character theme name. |
| `anim_count_table`, `anim_rows_table`, `anim_cols_table` | Animation frame count and block size; count 0 means no block animation. |
| `anim_dest_lo/hi` | Screen address of each block animation. |
| `anim_ptrs_lo/hi` | Address of each theme's table of frame pointers. |
| `star_count_table`, `star_a_lo/hi`, `star_b_lo/hi` | Star count and addresses of the two star tables. |

## Animation and main loop

After initialisation the CPU repeats:

1. `scan_keys`: scan the six control keys and build `keys_now`.
2. `handle_keys`: compute new presses, act on pause, theme change or quit.
3. `delay_slice`: nested decrement loops, about 9,000 cycles.
4. If `paused` is set, go back to step 1 without changing `slice_count`.
5. Decrement `slice_count`; when it reaches zero, reload it with
   `SLICES_PER_TICK` (8) and call:
   - `advance_animation`: for themes with `anim_count_table` non-zero, read
     the theme's metadata, increment `frame_index` modulo the frame count,
     fetch the frame pointer and copy `rows` rows of `cols` bytes to the
     theme's destination, advancing source by `cols` and destination by 40.
   - `toggle_stars`: swap between the theme's two star tables and write one
     pixel byte per entry.

Eight slices of about 10,000 cycles make one tick of roughly 80,000 cycles,
or four PAL frames. `SLICES_PER_TICK` in `src/mixedmode.s` controls the speed.

All bytes written by `advance_animation` and `toggle_stars` have bit 6 set
(`$40`-`$7F`), so they are always pixel data and can never be mistaken for an
attribute, even if the write lands while the ULA is scanning that line.
`load_theme` is the only routine that rewrites paper attributes: it copies a
complete theme picture, including column-0 attributes, while the screen is
active. This can cause a brief one-frame transition, but the new picture is
stable immediately afterward.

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
data length. The current build is `$0500`-`$412E` (15407 bytes), giving a
15431-byte TAP.

## Changing the screen

- **Themes:** add a `build_*` function in `tools/make_assets.py` that returns
  `{"name": 9-character name, "lines": 96 rows of 40 bytes, "anim": anim dict
  or None, "stars": star entries}` and add it to the `themes` list. Lookup
  tables and `THEME_COUNT` are generated automatically. Theme names must be
  exactly 9 ASCII characters. An animation region must not overlap existing
  artwork, and all its frame bytes must stay in `$40`-`$7F`.
- **Split height:** change `HIRES_LINES`, `PANEL_ROW` and `PANEL_ROWS` in
  `src/mixedmode.s` and the corresponding dimensions in `tools/make_assets.py`,
  then run `make assets` and `make`. Keep `HIRES_LINES` at a multiple of 8
  between 8 and 128, keep the panel at 16 rows or fewer, and place the `$1A`
  attribute at row `HIRES_LINES - 1`, column 39 of the bitmap.
- **Text:** edit the `rows.append(...)` calls in the generator. `ATTR_INK`,
  `ATTR_PAPER` and `ATTR_STYLE` emit one attribute cell each; `TEXT` emits one
  cell per character. Rows are padded with spaces to 40 cells (39 plus the
  runtime `$1E` cell on the bottom row). If the theme-name or status field
  moves, update `FOOTER_NAME` and `STATUS_FIELD` in `src/mixedmode.s`.
- **Animation speed:** change `SLICES_PER_TICK` in `src/mixedmode.s`, or the
  `delay_slice` loop count.
- **Keys:** edit `key_table` in `src/mixedmode.s` (column mask, row, action
  bit); the six scan entries are fixed by `KEY_COUNT`.

## Limits

- PAL 50 Hz only. The two mode bytes select 50 Hz, and the layout depends on
  the 312-line frame and the forced text rows at 200-223.
- Needs 48K because the HIRES screen, font copy, program data and templates use
  the upper RAM area. A 16K Oric-1 is not a target.
- `Q` / `ESC` returns through the Oric cold-start reset vector, not a warm
  return, so the machine runs its memory test first.
- Key handling is edge-detected per scan slice, with no timed debounce.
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

`tools/make_assets.py` is deterministic (fixed random seeds per theme) and
writes plain `.byte`, `.word` and `.define` ca65 include files, so the
assembler needs no binary assets and the repository diffs stay readable. The
`build/` directory and all `.o` files are ignored by git.

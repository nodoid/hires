#!/usr/bin/env python3
"""Generate the Oric HIRES banner, animation tables and text panel.

The generator writes plain ca65 include files under src/. All artwork is
created here so that the repository does not depend on external image files.

Oric HIRES facts used below:
  * 40 bytes per scanline, 200 scanlines; this demo uses the first 96 lines.
  * Byte 0 of each used scanline is a serial attribute that sets the paper
    colour. Bytes 1..39 are six-pixel bitmap bytes ($40-$7F normal,
    $C0-$FF inverted). Bytes with bits 6 and 5 both clear are attributes.
  * Row 95, column 39 is the TEXT 50 Hz attribute ($1A) that ends the split.
"""
from pathlib import Path
from random import Random

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"

W, H = 234, 96          # picture area: 39 cells of 6 pixels, 96 scanlines
HIRES_LINES = 96
SPLIT_ATTR = 0x1A       # 50 Hz TEXT, placed at row 95 column 39

# Paper colour for each scanline. The ULA resets ink to white on every line,
# so the normal palette is {white, paper, black, complement(paper)}.
BANDS = [
    (0, 16, 4),   # deep blue, stars and the small caption
    (16, 24, 5),  # magenta
    (24, 32, 1),  # red
    (32, 40, 3),  # yellow
    (40, 48, 2),  # green
    (48, 56, 6),  # cyan
    (56, 64, 5),  # magenta
    (64, 96, 4),  # blue ground
]
BG = [0] * H
for y0, y1, colour in BANDS:
    for y in range(y0, y1):
        BG[y] = colour

# Cell layers. pat[y][cx] holds the six pixel bits (bit 5 = leftmost pixel).
# inv[y][cx] selects an inverted byte: 1 bits are black, 0 bits are the
# complement of the paper colour.
pat = [[0] * 39 for _ in range(H)]
inv = [[False] * 39 for _ in range(H)]


def plot_white(x, y):
    """Set one pixel to white in the normal (white / paper) cell."""
    if 0 <= x < W and 0 <= y < H:
        cx, bit = divmod(x, 6)
        if not inv[y][cx]:
            pat[y][cx] |= 1 << (5 - bit)


def fill_cell_normal(x, y):
    if 0 <= x < W and 0 <= y < H:
        cx = x // 6
        inv[y][cx] = False
        pat[y][cx] = 0x3F


def fill_cell_inverse(x, y, pattern):
    """Make a whole cell inverted with the supplied 6-bit pattern."""
    if 0 <= x < W and 0 <= y < H:
        cx = x // 6
        inv[y][cx] = True
        pat[y][cx] = pattern & 0x3F


def hline(x0, x1, y):
    for x in range(max(0, x0), min(W - 1, x1) + 1):
        plot_white(x, y)


def line(x0, y0, x1, y1):
    """Bresenham line in the white layer."""
    dx, dy = abs(x1 - x0), abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx - dy
    while True:
        plot_white(x0, y0)
        if x0 == x1 and y0 == y1:
            break
        e2 = 2 * err
        if e2 > -dy:
            err -= dy
            x0 += sx
        if e2 < dx:
            err += dx
            y0 += sy


# ---------------------------------------------------------------------------
# Small pixel font for the HIRES caption (3x5, scaled 2x).
# ---------------------------------------------------------------------------
TINY = {
    "M": ("101", "111", "111", "101", "101"),
    "O": ("111", "101", "101", "101", "111"),
    "I": ("111", "010", "010", "010", "111"),
    "X": ("101", "101", "010", "101", "101"),
    "E": ("111", "100", "110", "100", "111"),
    "D": ("110", "101", "101", "101", "110"),
    " ": ("000", "000", "000", "000", "000"),
}
caption = "MIXED MODE"
capt_x0 = (W - (len(caption) * 8 - 2)) // 2
capt_y0 = 3
for i, ch in enumerate(caption):
    glyph = TINY[ch]
    for gy in range(5):
        for gx in range(3):
            if glyph[gy][gx] == "1":
                for oy in range(2):
                    for ox in range(2):
                        plot_white(capt_x0 + i * 8 + gx * 2 + ox,
                                   capt_y0 + gy * 2 + oy)
caption_rect = (capt_x0 - 2, capt_y0 - 1, capt_x0 + len(caption) * 8, capt_y0 + 11)

# ---------------------------------------------------------------------------
# Big ORIC logo: a 5x7 cell font scaled to 6x6 pixels per font pixel.
# Each letter is 30 px wide and 42 px tall. The logo starts at column 7.
# ---------------------------------------------------------------------------
LOGO = {
    "O": ("11111", "10001", "10001", "10001", "10001", "10001", "11111"),
    "R": ("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
    "I": ("11111", "00100", "00100", "00100", "00100", "00100", "11111"),
    "C": ("01111", "10000", "10000", "10000", "10000", "10000", "01111"),
}
logo_text = "ORIC"
logo_start_col = 7
logo_start_y = 18
logo_white_cells = set()
for i, ch in enumerate(logo_text):
    glyph = LOGO[ch]
    col0 = logo_start_col + i * 6
    for gy in range(7):
        for gx in range(5):
            if glyph[gy][gx] == "1":
                col = col0 + gx
                for dy in range(6):
                    y = logo_start_y + gy * 6 + dy
                    fill_cell_normal(col * 6, y)
                    logo_white_cells.add((y, col))
# One-cell black drop shadow, offset right and down.
for y, col in sorted(logo_white_cells):
    sy, scol = y + 6, col + 1
    if sy < H and scol < 39 and (sy, scol) not in logo_white_cells:
        fill_cell_inverse(scol * 6, sy, 0x3F)

# ---------------------------------------------------------------------------
# Sunset sun, drawn as a moving cut-out disc. The frames are also written to
# anim_data.inc so the 6502 code can animate the sun without touching attrs.
# ---------------------------------------------------------------------------
SUN_CX, SUN_CY, SUN_R = 201, 36, 16   # canvas coordinates (actual x + 6)
SUN_TOP, SUN_ROWS = 20, 33            # scanlines 20..52
SUN_LEFT, SUN_COLS = 31, 7            # HIRES columns 31..37
SUN_FRAMES = 8


def sun_patterns(frame):
    """Return SUN_ROWS*SUN_COLS normal cell patterns for one frame."""
    data = []
    for y in range(SUN_TOP, SUN_TOP + SUN_ROWS):
        for col in range(SUN_LEFT, SUN_LEFT + SUN_COLS):
            bits = 0
            for px in range(6):
                x = (col - 1) * 6 + px   # column 0 is the attribute cell
                dx, dy = x - SUN_CX, y - SUN_CY
                inside = dx * dx + dy * dy <= SUN_R * SUN_R
                cut = ((y + frame * 2) % 13) < 3
                if inside and not cut:
                    bits |= 1 << (5 - px)
            data.append(bits)
    return data


sun_frames = [sun_patterns(f) for f in range(SUN_FRAMES)]
# Put frame 0 into the base picture.
for ri in range(SUN_ROWS):
    y = SUN_TOP + ri
    for ci in range(SUN_COLS):
        col = SUN_LEFT + ci
        inv[y][col - 1] = False
        pat[y][col - 1] = sun_frames[0][ri * SUN_COLS + ci]

# ---------------------------------------------------------------------------
# Synthwave floor: white perspective grid on blue, plus yellow reflections.
# ---------------------------------------------------------------------------
hline(0, W - 1, 64)
hline(0, W - 1, 65)
for y in (68, 71, 75, 80, 86, 93):
    hline(0, W - 1, y)
vanish_x = 117
for k in range(-5, 6):
    xb = vanish_x + k * 35
    line(vanish_x, 70, xb, H - 1)

# Reflection of the sun on the floor, made of whole inverted cells so that
# the colour is the complement of blue (yellow).
reflection = [
    (69, 70, 34, 35),
    (76, 77, 35, 35),
    (83, 84, 34, 35),
    (90, 91, 35, 35),
]
for y0, y1, c0, c1 in reflection:
    for y in range(y0, y1 + 1):
        for col in range(c0, c1 + 1):
            fill_cell_inverse((col - 1) * 6, y, 0x00)

# ---------------------------------------------------------------------------
# Twinkling stars in the top blue band. Each entry is one HIRES cell.
# ---------------------------------------------------------------------------
rng = Random(0x0C1C)
stars = []
used_cells = set()
star_shapes = [0x04, 0x08, 0x10, 0x20, 0x0C, 0x18, 0x30, 0x06, 0x21, 0x03]
while len(stars) < 26:
    x = rng.randrange(0, W)
    y = rng.randrange(0, 16)
    if caption_rect[0] <= x <= caption_rect[2] and caption_rect[1] <= y <= caption_rect[3]:
        continue
    cx, bit = divmod(x, 6)
    if (y, cx) in used_cells or inv[y][cx] or pat[y][cx]:
        continue
    used_cells.add((y, cx))
    a = rng.choice(star_shapes)
    b = 0 if rng.random() < 0.65 else rng.choice(star_shapes)
    col = cx + 1                  # HIRES column (column 0 is the attribute)
    addr = 0xA000 + y * 40 + col
    stars.append((addr, a, b, y, cx))

# Put phase A into the picture.
for addr, a, b, y, cx in stars:
    pat[y][cx] |= a

# ---------------------------------------------------------------------------
# Emit the HIRES screen image: 96 lines x 40 bytes.
# ---------------------------------------------------------------------------
hires_lines = []
for y in range(H):
    line_bytes = [0x10 | BG[y]]          # column 0: paper colour attribute
    for cx in range(39):
        if inv[y][cx]:
            val = 0xC0 | (pat[y][cx] & 0x3F)
        else:
            val = 0x40 | (pat[y][cx] & 0x3F)
        line_bytes.append(val)
    hires_lines.append(line_bytes)
hires_lines[95][39] = SPLIT_ATTR           # LAST byte: switch to TEXT for line 96

with open(SRC / "hires_data.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write("; 96 HIRES scanlines, 40 bytes each. Row 95, column 39 = TEXT attribute.\n")
    f.write("hires_data:\n")
    for row in hires_lines:
        f.write("    .byte " + ",".join(f"${b:02X}" for b in row) + "\n")

# ---------------------------------------------------------------------------
# Animation data: sun frames and twinkling-star tables.
# ---------------------------------------------------------------------------
with open(SRC / "anim_defs.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write(f".define SUN_TOP    {SUN_TOP}\n")
    f.write(f".define SUN_LEFT   {SUN_LEFT}\n")
    f.write(f".define SUN_ROWS   {SUN_ROWS}\n")
    f.write(f".define SUN_COLS   {SUN_COLS}\n")
    f.write(f".define SUN_FRAMES {SUN_FRAMES}\n")
    f.write(f".define STAR_COUNT {len(stars)}\n")

with open(SRC / "anim_data.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    for i, fr in enumerate(sun_frames):
        assert len(fr) == SUN_ROWS * SUN_COLS
        f.write(f"sun_frame{i}:\n")
        f.write("    .byte " + ",".join(f"${0x40 | b:02X}" for b in fr) + "\n")
    f.write("\nsun_frame_ptrs:\n")
    f.write("    .word " + ",".join(f"sun_frame{i}" for i in range(SUN_FRAMES)) + "\n")
    f.write("\nstar_phase_a:\n")
    for addr, a, b, y, cx in stars:
        f.write(f"    .word ${addr:04X}, ${0x40 | a:02X}\n")
    f.write("\nstar_phase_b:\n")
    for addr, a, b, y, cx in stars:
        f.write(f"    .word ${addr:04X}, ${0x40 | b:02X}\n")

# ---------------------------------------------------------------------------
# Text panel: 16 rows of 40 bytes, loaded at $BD60 (text rows 12..27).
# Attribute bytes are inserted explicitly. Row 15 is the forced-text row at
# the bottom; its column 39 is left for the $1E HIRES attribute.
# ---------------------------------------------------------------------------
ATTR_INK = lambda n: ("attr", n & 7)
ATTR_PAPER = lambda n: ("attr", 0x10 | (n & 7))
ATTR_STYLE = lambda n: ("attr", 0x08 | (n & 7))
TEXT = lambda s: ("text", s.encode("ascii"))


def make_row(parts, width=40, bottom=False):
    out = bytearray()
    for kind, value in parts:
        if kind == "attr":
            out.append(value)
        else:
            out.extend(value)
    limit = 39 if bottom else width
    if len(out) > limit:
        raise SystemExit(f"text row is too long ({len(out)} > {limit}): {parts!r}")
    out.extend(b" " * (limit - len(out)))
    if bottom:
        out.append(0x00)       # patched to $1E at run time
    assert len(out) == 40, len(out)
    return bytes(out)


rows = []
title = [ATTR_PAPER(4), ATTR_INK(3), ATTR_STYLE(2),
         TEXT("  O R I C   M I X E D   M O D E")]
title_row = make_row(title)
rows += [title_row, title_row]
rows.append(make_row([ATTR_PAPER(1), ATTR_INK(7),
                      TEXT("  HIRES IN TEXT MODE - 8 COLOURS  ")]))
bar = []
for colour in (1, 3, 2, 6, 4, 5, 1, 3):
    bar += [ATTR_PAPER(colour), TEXT("    ")]
rows.append(make_row(bar))
rows.append(make_row([TEXT(" " * 40)]))
rows.append(make_row([ATTR_INK(6), TEXT("  HIRES WINDOW: "), ATTR_INK(7),
                      TEXT("240 x 96 PIXELS")]))
rows.append(make_row([ATTR_INK(2), TEXT("  TEXT PANEL: "), ATTR_INK(7),
                      TEXT("40 x 16 CHARACTERS")]))
rows.append(make_row([ATTR_PAPER(1), ATTR_INK(7), TEXT(" ATARI "),
                      ATTR_PAPER(6), ATTR_INK(0), TEXT(" SPECTRUM "),
                      ATTR_PAPER(3), ATTR_INK(0), TEXT(" BBC "),
                      ATTR_PAPER(0)]))
rows.append(make_row([TEXT(" " * 40)]))
rows.append(make_row([ATTR_INK(2), TEXT("  MODE SWITCHES AT THE END OF LINE 95.")]))
rows.append(make_row([ATTR_INK(6), TEXT("  HIRES AT $A000. TEXT AT $BB80.")]))
rows.append(make_row([ATTR_INK(7), TEXT("  FONT COPIED TO $9800 FOR ROW 27.")]))
rows.append(make_row([TEXT(" " * 40)]))
rows.append(make_row([ATTR_INK(3), TEXT("  MIXED MODE IN HARDWARE - NO FLICKER.")]))
rows.append(make_row([ATTR_PAPER(4), ATTR_INK(7), TEXT(" MIXED MODE ACTIVE "),
                      ATTR_INK(3), TEXT(" 50 Hz PAL ")]))
rows.append(make_row([ATTR_INK(2), TEXT(" READY. "), ATTR_STYLE(4),
                      ("text", b"\xA0")], bottom=True))
assert len(rows) == 16, len(rows)

with open(SRC / "text_panel.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write("; Text panel template for $BD60 (16 rows x 40 bytes).\n")
    f.write("text_panel:\n")
    for i, row in enumerate(rows):
        f.write("    ; panel row %d\n" % i)
        f.write("    .byte " + ",".join(f"${b:02X}" for b in row) + "\n")

# Optional preview PPM, useful when editing the artwork without an emulator.
if "--preview" in __import__("sys").argv:
    ORIC_RGB = [(0, 0, 0), (255, 0, 0), (0, 255, 0), (255, 255, 0),
                (0, 0, 255), (255, 0, 255), (0, 255, 255), (255, 255, 255)]
    out = []
    for y in range(H):
        bgc = ORIC_RGB[BG[y]]
        lineout = []
        for b in hires_lines[y]:
            if b < 0x20:
                lineout.append(bgc)
            else:
                invb = bool(b & 0x80)
                bits = b & 0x3F
                fg = 7
                for i in range(5, -1, -1):
                    on = (bits >> i) & 1
                    if invb:
                        col = ORIC_RGB[(fg ^ 7) if on else (BG[y] ^ 7)]
                    else:
                        col = ORIC_RGB[fg if on else BG[y]]
                    lineout.append(col)
        out.append(lineout)
    # Each Oric pixel is 2 screen pixels wide; pad 6 pixels for the attribute cell.
    with open("/tmp/oric_preview.ppm", "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (240, H * 2))
        for lineout in out:
            rowpix = [ORIC_RGB[BG[out.index(lineout)]]] * 6 + lineout
            raw = b"".join(bytes(p) for p in rowpix for _ in range(2))
            for _ in range(2):
                f.write(raw)

print(f"hires: {len(hires_lines)} lines, {len(stars)} stars, sun {SUN_ROWS}x{SUN_COLS} x {SUN_FRAMES} frames")
print(f"text:  {len(rows)} rows x 40 bytes")

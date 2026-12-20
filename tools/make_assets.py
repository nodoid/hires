#!/usr/bin/env python3
"""Generate the Oric HIRES artwork themes and the shared text panel.

Outputs (plain ca65 include files under src/):
  theme_defs.inc   constants shared by the program and the data
  theme_data.inc   three HIRES pictures, animation tables, star tables
  text_panel.inc   the 16 x 40 text panel template

Oric HIRES facts used here:
  * 40 bytes per scanline, 200 scanlines; the demo uses the first 96 lines.
  * Byte 0 of a scanline is normally a paper-colour serial attribute.
    Bytes $40-$7F are six normal pixels (white on paper); $C0-$FF are six
    inverted pixels (black on complement(paper)). Values with bits 6 and 5
    clear are attributes, not pixels.
  * Row 95, column 39 must hold $1A (TEXT, 50 Hz) to end the HIRES part.
The Test Card theme uses several paper attributes per line to make its
vertical colour bars, so its rows are assembled directly instead of using
the single-paper-per-line Canvas helper.
"""
from math import cos, sin, radians
from pathlib import Path
from random import Random

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"

W, H = 234, 96              # artwork area: 39 cells of 6 pixels x 96 lines
SPLIT_ATTR = 0x1A           # TEXT, 50 Hz
NAME_LEN = 9


# ---------------------------------------------------------------------------
# Canvas: one paper colour per scanline, white + inverted cell layers.
# ---------------------------------------------------------------------------
class Canvas:
    def __init__(self, bands):
        self.bg = [0] * H
        for y0, y1, colour in bands:
            for y in range(y0, y1):
                self.bg[y] = colour
        self.pat = [[0] * 39 for _ in range(H)]      # six pixel bits per cell
        self.inv = [[False] * 39 for _ in range(H)]  # inverted cell?

    # -- white layer (normal cells) ----------------------------------------
    def plot_white(self, x, y):
        if 0 <= x < W and 0 <= y < H:
            cx, bit = divmod(x, 6)
            if not self.inv[y][cx]:
                self.pat[y][cx] |= 1 << (5 - bit)

    def clear_white(self, x, y):
        if 0 <= x < W and 0 <= y < H:
            cx, bit = divmod(x, 6)
            if not self.inv[y][cx]:
                self.pat[y][cx] &= ~(1 << (5 - bit))

    def cell_white(self, col, y):
        """Full white cell at HIRES column col (1..39) and scanline y."""
        if 1 <= col <= 39 and 0 <= y < H:
            cx = col - 1
            self.inv[y][cx] = False
            self.pat[y][cx] = 0x3F

    def cell_inverse(self, col, y, pattern):
        """Whole cell at HIRES column col: inverted, six pattern bits."""
        if 1 <= col <= 39 and 0 <= y < H:
            cx = col - 1
            self.inv[y][cx] = True
            self.pat[y][cx] = pattern & 0x3F

    def hline(self, x0, x1, y):
        for x in range(max(0, x0), min(W - 1, x1) + 1):
            self.plot_white(x, y)

    def line(self, x0, y0, x1, y1):
        dx, dy = abs(x1 - x0), abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx - dy
        while True:
            self.plot_white(x0, y0)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 > -dy:
                err -= dy
                x0 += sx
            if e2 < dx:
                err += dx
                y0 += sy

    # -- text and block logos ----------------------------------------------
    def tiny_text(self, text, x0, y0, font, scale=2):
        for i, ch in enumerate(text):
            glyph = font[ch]
            for gy, row in enumerate(glyph):
                for gx, val in enumerate(row):
                    if val == "1":
                        for oy in range(scale):
                            for ox in range(scale):
                                self.plot_white(x0 + i * 8 + gx * scale + ox,
                                                y0 + gy * scale + oy)

    def big_word(self, text, start_col, y0, font, shadow=False):
        """5x7 cell font, each font pixel is 6x6 screen pixels (one cell)."""
        white = set()
        for i, ch in enumerate(text):
            glyph = font[ch]
            col0 = start_col + i * 6
            for gy in range(7):
                for gx in range(5):
                    if glyph[gy][gx] == "1":
                        col = col0 + gx
                        for dy in range(6):
                            y = y0 + gy * 6 + dy
                            self.cell_white(col, y)
                            white.add((y, col))
        if shadow:
            for y, col in sorted(white):
                sy, scol = y + 6, col + 1
                if sy < H and scol < 40 and (sy, scol) not in white:
                    self.cell_inverse(scol, sy, 0x3F)
        return white

    # -- serialise ----------------------------------------------------------
    def to_lines(self):
        lines = []
        for y in range(H):
            row = [0x10 | self.bg[y]]          # column 0: paper attribute
            for cx in range(39):
                if self.inv[y][cx]:
                    row.append(0xC0 | (self.pat[y][cx] & 0x3F))
                else:
                    row.append(0x40 | (self.pat[y][cx] & 0x3F))
            lines.append(row)
        lines[95][39] = SPLIT_ATTR             # end the HIRES part at line 96
        return lines


def tiny_width(text, scale=2):
    return len(text) * (3 * scale + 2) - 2


def col_box(left, right_excl, top, bottom_excl):
    """Canvas-coordinate box for HIRES columns left..right_excl-1."""
    return (6 * (left - 1), top, 6 * (right_excl - 1) - 1, bottom_excl - 1)


# ---------------------------------------------------------------------------
# Fonts.
# ---------------------------------------------------------------------------
TINY = {
    "A": ("010", "101", "111", "101", "101"),
    "B": ("110", "101", "110", "101", "110"),
    "C": ("011", "100", "100", "100", "011"),
    "D": ("110", "101", "101", "101", "110"),
    "E": ("111", "100", "110", "100", "111"),
    "I": ("111", "010", "010", "010", "111"),
    "N": ("101", "111", "111", "111", "101"),
    "O": ("111", "101", "101", "101", "111"),
    "R": ("110", "101", "110", "101", "101"),
    "S": ("011", "100", "010", "001", "110"),
    "T": ("111", "010", "010", "010", "010"),
    "U": ("101", "101", "101", "101", "111"),
    " ": ("000", "000", "000", "000", "000"),
}
BIG = {
    "C": ("01111", "10000", "10000", "10000", "10000", "10000", "01111"),
    "E": ("11111", "10000", "10000", "11110", "10000", "10000", "11111"),
    "I": ("11111", "00100", "00100", "00100", "00100", "00100", "11111"),
    "O": ("11111", "10001", "10001", "10001", "10001", "10001", "11111"),
    "R": ("11110", "10001", "10001", "11110", "10100", "10010", "10001"),
    "S": ("01111", "10000", "10000", "01110", "00001", "00001", "11110"),
    "T": ("11111", "00100", "00100", "00100", "00100", "00100", "00100"),
}

# ---------------------------------------------------------------------------
# Small helpers for captions, stars and block animations.
# ---------------------------------------------------------------------------
def add_caption(c, text, y=3):
    x0 = (W - tiny_width(text)) // 2
    c.tiny_text(text, x0, y, TINY)
    return (x0 - 2, y - 1, x0 + tiny_width(text) + 1, y + 11)


STAR_SHAPES = [0x04, 0x08, 0x10, 0x20, 0x0C, 0x18, 0x30, 0x06, 0x21, 0x03,
               0x28, 0x14]


def add_stars(c, count, y_values, forbidden, seed):
    """Place twinkling stars only in empty normal cells."""
    rng = Random(seed)
    entries = []
    used = set()
    attempts = 0
    while len(entries) < count and attempts < 50000:
        attempts += 1
        y = rng.choice(y_values)
        x = rng.randrange(W)
        cx = x // 6
        if (y, cx) in used or c.inv[y][cx] or c.pat[y][cx]:
            continue
        if any(x0 <= x <= x1 and y0 <= y <= y1 for x0, y0, x1, y1 in forbidden):
            continue
        used.add((y, cx))
        a = rng.choice(STAR_SHAPES)
        b = 0 if rng.random() < 0.65 else rng.choice(STAR_SHAPES)
        entries.append((0xA000 + y * 40 + cx + 1, a, b, y, cx))
    if len(entries) < count:
        raise SystemExit(f"could only place {len(entries)} of {count} stars")
    for addr, a, b, y, cx in entries:
        c.pat[y][cx] |= a
    return entries


def make_anim_frames(c, top, left, rows, cols, count, pixel_func):
    """Build rows*cols pixel-byte frames, and put frame 0 into the canvas."""
    for y in range(top, top + rows):
        for col in range(left, left + cols):
            cx = col - 1
            if c.inv[y][cx] or c.pat[y][cx]:
                raise SystemExit(f"animation region overlaps artwork at col {col}, y {y}")
    frames = []
    for f in range(count):
        data = []
        for y in range(top, top + rows):
            for col in range(left, left + cols):
                bits = 0
                for px in range(6):
                    x = (col - 1) * 6 + px
                    if pixel_func(x, y, f):
                        bits |= 1 << (5 - px)
                data.append(0x40 | bits)
        frames.append(data)
    for ri in range(rows):
        y = top + ri
        for ci in range(cols):
            col = left + ci
            c.inv[y][col - 1] = False
            c.pat[y][col - 1] = frames[0][ri * cols + ci] & 0x3F
    dest = 0xA000 + top * 40 + left
    return {"top": top, "left": left, "rows": rows, "cols": cols,
            "count": count, "frames": frames, "dest": dest}


# ---------------------------------------------------------------------------
# Theme 0: SUNSET - rainbow sky, ORIC logo, sun, synthwave floor.
# ---------------------------------------------------------------------------
def build_sunset():
    c = Canvas([
        (0, 16, 4), (16, 24, 5), (24, 32, 1), (32, 40, 3),
        (40, 48, 2), (48, 56, 6), (56, 64, 5), (64, 96, 4),
    ])
    cap_rect = add_caption(c, "SUNSET", 3)
    c.big_word("ORIC", 7, 18, BIG, shadow=True)

    def sun_px(x, y, f):
        dx, dy = x - 201, y - 36
        return dx * dx + dy * dy <= 16 * 16 and ((y + f * 2) % 13) >= 3

    anim = make_anim_frames(c, 20, 31, 33, 7, 8, sun_px)

    c.hline(0, W - 1, 64)
    c.hline(0, W - 1, 65)
    for y in (68, 71, 75, 80, 86, 93):
        c.hline(0, W - 1, y)
    for k in range(-5, 6):
        c.line(117, 70, 117 + k * 35, H - 1)
    for y0, y1, c0, c1 in [(69, 70, 34, 35), (76, 77, 35, 35),
                           (83, 84, 34, 35), (90, 91, 35, 35)]:
        for y in range(y0, y1 + 1):
            for col in range(c0, c1 + 1):
                c.cell_inverse(col, y, 0x00)

    stars = add_stars(c, 26, list(range(0, 16)),
                      [cap_rect, col_box(31, 38, 20, 53)], 0x0C1C)
    return {"name": "SUNSET   ", "lines": c.to_lines(), "anim": anim, "stars": stars}


# ---------------------------------------------------------------------------
# Theme 1: ORBIT - ringed planet, rocket, flickering exhaust, stars.
# ---------------------------------------------------------------------------
def build_orbit():
    c = Canvas([(0, 24, 4), (24, 40, 5), (40, 64, 0), (64, 96, 4)])
    cap_rect = add_caption(c, "ORBIT", 3)

    # Ringed planet, centred at actual screen x = 172, y = 48.
    pcx, pcy, pr = 172, 48, 27
    ca, sa = cos(radians(-18)), sin(radians(-18))
    for y in range(H):
        for xa in range(6, 240):
            x = xa - 6
            dx, dy = xa - pcx, y - pcy
            inside = dx * dx + dy * dy <= pr * pr
            if inside:
                if (y & 3) != 0:
                    c.plot_white(x, y)
            else:
                u = dx * ca + dy * sa
                v = -dx * sa + dy * ca
                q = (u / 46.0) ** 2 + (v / 11.0) ** 2
                if 0.70 <= q <= 1.0:
                    c.plot_white(x, y)

    # Rocket at actual x = 42: nose, body, fins, porthole.
    rcx = 42
    for y in range(32, 41):
        half = 1 + (y - 32) * 5 // 8
        for xa in range(rcx - half, rcx + half + 1):
            c.plot_white(xa - 6, y)
    for y in range(41, 63):
        for xa in range(rcx - 6, rcx + 7):
            c.plot_white(xa - 6, y)
    for y in range(56, 65):
        outer = 6 + (y - 56) * 5 // 8
        for xa in range(rcx - outer, rcx - 6):
            c.plot_white(xa - 6, y)
        for xa in range(rcx + 7, rcx + outer + 1):
            c.plot_white(xa - 6, y)
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            if dx * dx + dy * dy <= 9:
                c.clear_white(rcx + dx - 6, 48 + dy)

    def flame_px(x, y, f):
        rel = y - 65
        dx = x - (rcx - 6)
        half = max(0, 5 - (rel * 5) // 12)
        if abs(dx) > half:
            return False
        if abs(dx) <= 1:
            return True
        return ((rel + f) % 4 != 0) and ((dx * 3 + rel + f * 2) % 5 != 0)

    anim = make_anim_frames(c, 65, 6, 12, 3, 4, flame_px)

    forbidden = [cap_rect, (pcx - 6 - 52, pcy - 34, pcx - 6 + 52, pcy + 34),
                 col_box(6, 9, 65, 77), (20, 30, 54, 64)]
    stars = add_stars(c, 30, list(range(0, 24)) + list(range(64, 96)),
                      forbidden, 0x0B17)
    return {"name": "ORBIT    ", "lines": c.to_lines(), "anim": anim, "stars": stars}


# ---------------------------------------------------------------------------
# Theme 2: TEST CARD - colour bars top and bottom, TEST logo in a black band.
# ---------------------------------------------------------------------------
def bar_row(colors):
    row = []
    for colour in colors:
        row += [0x10 | colour, 0x40, 0x40, 0x40, 0x40]
    return row


def black_row():
    return [0x10] + [0x40] * 39


def build_testcard():
    c = Canvas([(0, 96, 0)])            # only the middle band uses the canvas
    cap_rect = add_caption(c, "TEST CARD", 22)
    c.big_word("TEST", 8, 33, BIG, shadow=False)
    stars = add_stars(c, 12, list(range(20, 76)),
                      [cap_rect, col_box(8, 31, 33, 75)], 0x7E57)
    middle = c.to_lines()

    top_colours = [7, 3, 6, 2, 5, 1, 4, 0]
    bottom_colours = [0, 4, 1, 5, 2, 6, 3, 7]
    top = ([bar_row(top_colours)] * 9 + [black_row()] * 2 +
           [bar_row(top_colours)] * 9)
    bottom = ([bar_row(bottom_colours)] * 9 + [black_row()] * 2 +
              [bar_row(bottom_colours)] * 9)
    lines = top + middle[20:76] + bottom
    if len(lines) != H:
        raise SystemExit(f"test card has {len(lines)} lines")
    lines[95][39] = SPLIT_ATTR
    return {"name": "TEST CARD", "lines": lines, "anim": None, "stars": stars}


# ---------------------------------------------------------------------------
# Build all themes and write the HIRES/theme data include.
# ---------------------------------------------------------------------------
themes = [build_sunset(), build_orbit(), build_testcard()]
for t in themes:
    assert len(t["name"]) == NAME_LEN, t["name"]
    assert len(t["lines"]) == H and all(len(r) == 40 for r in t["lines"])

with open(SRC / "theme_defs.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write(f".define THEME_COUNT    {len(themes)}\n")
    f.write(f".define THEME_NAME_LEN {NAME_LEN}\n")

with open(SRC / "theme_data.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write("; Three HIRES themes, their animation frames, star tables and lookup tables.\n\n")
    for ti, theme in enumerate(themes):
        f.write(f"; --- theme {ti}: {theme['name'].strip()} ---\n")
        f.write(f"theme{ti}_name:\n    .byte \"{theme['name']}\"\n")
        f.write(f"theme{ti}_hires:\n")
        for row in theme["lines"]:
            f.write("    .byte " + ",".join(f"${b:02X}" for b in row) + "\n")
        f.write("\n")
        anim = theme["anim"]
        if anim is not None:
            for fi, frame in enumerate(anim["frames"]):
                f.write(f"theme{ti}_anim{fi}:\n")
                f.write("    .byte " + ",".join(f"${b:02X}" for b in frame) + "\n")
            f.write(f"theme{ti}_frame_ptrs:\n    .word " +
                    ",".join(f"theme{ti}_anim{fi}" for fi in range(anim["count"])) + "\n\n")
        f.write(f"theme{ti}_stars_a:\n")
        for addr, a, b, y, cx in theme["stars"]:
            f.write(f"    .word ${addr:04X}\n    .byte ${0x40 | a:02X}\n")
        f.write(f"theme{ti}_stars_b:\n")
        for addr, a, b, y, cx in theme["stars"]:
            f.write(f"    .word ${addr:04X}\n    .byte ${0x40 | b:02X}\n")
        f.write("\n")

    f.write("; --- lookup tables indexed by theme number ---\n")
    def table(name, values):
        f.write(f"{name}:\n    .byte " + ",".join(values) + "\n")
    table("theme_hires_lo", [f"<theme{i}_hires" for i in range(len(themes))])
    table("theme_hires_hi", [f">theme{i}_hires" for i in range(len(themes))])
    table("theme_name_lo", [f"<theme{i}_name" for i in range(len(themes))])
    table("theme_name_hi", [f">theme{i}_name" for i in range(len(themes))])
    table("anim_count_table", [str(t["anim"]["count"]) if t["anim"] else "0" for t in themes])
    table("anim_rows_table", [str(t["anim"]["rows"]) if t["anim"] else "0" for t in themes])
    table("anim_cols_table", [str(t["anim"]["cols"]) if t["anim"] else "0" for t in themes])
    def dest(t):
        if not t["anim"]:
            return (0, 0)
        d = t["anim"]["dest"]
        return (d & 0xFF, d >> 8)
    table("anim_dest_lo_table", [f"${dest(t)[0]:02X}" for t in themes])
    table("anim_dest_hi_table", [f"${dest(t)[1]:02X}" for t in themes])
    table("anim_ptrs_lo_table", [f"<theme{i}_frame_ptrs" if t["anim"] else "0"
                                 for i, t in enumerate(themes)])
    table("anim_ptrs_hi_table", [f">theme{i}_frame_ptrs" if t["anim"] else "0"
                                 for i, t in enumerate(themes)])
    table("star_count_table", [str(len(t["stars"])) for t in themes])
    table("star_a_lo_table", [f"<theme{i}_stars_a" for i in range(len(themes))])
    table("star_a_hi_table", [f">theme{i}_stars_a" for i in range(len(themes))])
    table("star_b_lo_table", [f"<theme{i}_stars_b" for i in range(len(themes))])
    table("star_b_hi_table", [f">theme{i}_stars_b" for i in range(len(themes))])

# ---------------------------------------------------------------------------
# Shared text panel: 16 rows of 40 cells loaded at $BD60 (text rows 12..27).
# ---------------------------------------------------------------------------
ATTR_INK = lambda n: ("attr", n & 7)
ATTR_PAPER = lambda n: ("attr", 0x10 | (n & 7))
ATTR_STYLE = lambda n: ("attr", 0x08 | (n & 7))
TEXT = lambda s: ("text", s.encode("ascii"))


def make_row(parts, bottom=False):
    out = bytearray()
    for kind, value in parts:
        out.extend([value] if kind == "attr" else value)
    limit = 39 if bottom else 40
    if len(out) > limit:
        raise SystemExit(f"text row is too long ({len(out)} > {limit}): {parts!r}")
    out.extend(b" " * (limit - len(out)))
    if bottom:
        out.append(0x00)       # replaced at run time by $1E (HIRES 50 Hz)
    assert len(out) == 40, len(out)
    return bytes(out)


rows = []
title = make_row([ATTR_PAPER(4), ATTR_INK(3), ATTR_STYLE(2),
                  TEXT("  O R I C   M I X E D   M O D E")])
rows += [title, title]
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
rows.append(make_row([ATTR_INK(6), TEXT(" SPACE/RIGHT:NEXT"), ATTR_INK(3),
                      TEXT(" LEFT:PREV"), ATTR_INK(2), TEXT(" P:PAUSE")]))
rows.append(make_row([ATTR_INK(3), TEXT("  MIXED MODE IN HARDWARE - NO FLICKER.")]))
footer = [ATTR_PAPER(4), ATTR_INK(7), TEXT(" MIXED MODE "), ATTR_INK(3),
          TEXT(" " * NAME_LEN), ATTR_INK(7), TEXT(" 50 Hz PAL ")]
footer_row = make_row(footer)
rows.append(footer_row)
rows.append(make_row([ATTR_INK(2), TEXT(" RUNNING "), ATTR_INK(3),
                      TEXT("Q/ESC: QUIT "), ATTR_STYLE(4),
                      ("text", b"\xA0")], bottom=True))
assert len(rows) == 16, len(rows)

# The program writes the theme name and running/paused status at these offsets.
footer_field_offset = len(ATTR_PAPER(4)) + 0  # placeholder, computed exactly below
footer_off = 0
for kind, value in footer:
    if kind == "text" and value == b" " * NAME_LEN:
        break
    footer_off += 1 if kind == "attr" else len(value)
status_off = 1              # one ink attribute at column 0 of the bottom row
assert footer_row[footer_off:footer_off + NAME_LEN] == b" " * NAME_LEN

with open(SRC / "text_panel.inc", "w", encoding="ascii") as f:
    f.write("; Generated by tools/make_assets.py - do not edit by hand.\n")
    f.write("; Panel layout for $BD60 (16 rows x 40 bytes).\n")
    f.write(f"; theme-name field offset in row 14: {footer_off} (address ${0xBF90 + footer_off:04X})\n")
    f.write(f"; status field offset in row 15: {status_off} (address ${0xBFB8 + status_off:04X})\n")
    f.write("text_panel:\n")
    for i, row in enumerate(rows):
        f.write(f"    ; panel row {i}\n")
        f.write("    .byte " + ",".join(f"${b:02X}" for b in row) + "\n")

print(f"themes: {len(themes)}")
for ti, t in enumerate(themes):
    a = t["anim"]
    anim_txt = (f"anim {a['rows']}x{a['cols']}x{a['count']} at ${a['dest']:04X}"
                if a else "no block animation")
    print(f"  {ti}: {t['name'].strip():<9} stars={len(t['stars'])} {anim_txt}")
print(f"text: 16 rows x 40 bytes; name field row14+{footer_off} (${0xBF90+footer_off:04X}), "
      f"status row15+{status_off} (${0xBFB8+status_off:04X})")

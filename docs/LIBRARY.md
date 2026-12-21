# Mixed-mode library

`lib/mixedmode_lib.s` is a standalone version of the mixed-mode split code.
It is built at a fixed address, `$5000`, so BASIC, C and 6502 assembly
programs can call it through fixed entry points. It has no keyboard loop and
does not touch the VIA or PSG. Each call saves and restores the CPU
registers, the interrupt flag and the zero-page workspace `$E8-$F7`.

The library contains the three HIRES themes, the 16-row text panel template
and all animation and star tables from the demo.

## Public API

| Address | Name | Use |
| --- | --- | --- |
| `$5000` | `MM_INIT` | Copy the fonts, set up the screen, load the panel and theme. |
| `$5003` | `MM_SET_HEIGHTS` | Apply `MM_HIRES_ADDR` and `MM_PANEL_ADDR` at run time. |
| `$5006` | `MM_LOAD_THEME` | Reload the theme number in `MM_THEME_ADDR`. |
| `$5009` | `MM_NEXT_THEME` | Select the next theme and load it. |
| `$500C` | `MM_PREV_THEME` | Select the previous theme and load it. |
| `$500F` | `MM_TOGGLE_PAUSE` | Pause or resume animation. |
| `$5012` | `MM_TICK` | Advance the block animation and stars by one step. |
| `$5015` | `MM_RESTORE` | Return the ULA to plain TEXT mode and clear the screen. |
| `$5018` | `MM_HIRES_ADDR` | HIRES height in scanlines: 8 to 128, multiple of 8. |
| `$5019` | `MM_PANEL_ADDR` | Text panel height in rows: 1 to 16. |
| `$501A` | `MM_THEME_ADDR` | Theme number: 0 = SUNSET, 1 = ORBIT, 2 = TEST CARD. |
| `$501B` | `MM_PAUSED_ADDR` | 0 = running, 1 = paused. |

The two heights are bytes at fixed addresses:

- `MM_HIRES_ADDR` sets the HIRES window height in scanlines. The text area
  starts at text row `height / 8`.
- `MM_PANEL_ADDR` sets how many rows of the text panel are drawn, starting
  at the text row where the HIRES window ends.

The two values must satisfy `height / 8 + panel rows <= 28`. Out-of-range
values are clamped and the valid values are written back to the same bytes.
The HIRES value is also rounded down to a multiple of 8.

The theme artwork is 96 lines tall. If the HIRES height is above 96 lines,
lines 96 to height-1 are filled with blank black-paper rows. If it is below
96 lines, only the top part of the artwork is visible.

The theme-name field is only written when the panel has at least 15 rows.
The run/pause status field is only written when it has 16 rows.

## Build

```sh
make lib       # build/mixedmode_lib.bin and build/mixedmode_lib.tap
make examples  # build/asm_example.tap and build/c_example.tap
```

The library TAP has the autorun flag cleared. Load it from BASIC with
`CLOAD""`; it loads at `$5000` and returns to BASIC. Because the library sits
at `$5000`, reserve the memory above BASIC with `HIMEM #4FFF` before loading
it when a BASIC program is present.

The library occupies `$5000` up to the end address shown in
`build/mixedmode_lib.map` (below the `$9800` font copy area).

## BASIC

Use `POKE` for the parameter bytes and `CALL` for the entry points:

```basic
10 HIMEM #4FFF
20 REM CLOAD"" THE LIBRARY FIRST (NO AUTORUN)
30 POKE #5018,#40:REM 64 HIRES LINES
40 POKE #5019,#0C:REM 12 PANEL ROWS
50 POKE #501A,1:REM ORBIT THEME
60 CALL #5000:REM MM_INIT
70 POKE #5018,#60:REM 96 HIRES LINES
80 POKE #5019,#10:REM 16 PANEL ROWS
90 CALL #5003:REM MM_SET_HEIGHTS
100 CALL #5015:REM MM_RESTORE
```

See [`examples/basic_example.bas`](../examples/basic_example.bas).

## C (cc65)

`include/mixedmode_lib.h` gives fixed-address function macros and volatile
byte variables:

```c
#include "mixedmode_lib.h"

MM_HIRES_LINES = 64;
MM_PANEL_ROWS = 12;
mm_init();

MM_HIRES_LINES = 96;
MM_PANEL_ROWS = 16;
mm_set_heights();

mm_restore();
```

A C program built with `cl65 -t atmos` starts at `$0501`. Keep it below
`$5000`, or link it at a different address. Load the library TAP first, then
the C TAP, and type `RUN`. See [`examples/c_example.c`](../examples/c_example.c).

## Assembly

Include `include/mixedmode_lib.inc` and `JSR` the fixed entry points:

```asm
.include "mixedmode_lib.inc"

        lda #64
        sta MM_HIRES_ADDR
        lda #12
        sta MM_PANEL_ADDR
        lda #1
        sta MM_THEME_ADDR
        jsr MM_INIT

        lda #96
        sta MM_HIRES_ADDR
        lda #16
        sta MM_PANEL_ADDR
        jsr MM_SET_HEIGHTS

        jsr MM_RESTORE
        rts
```

See [`examples/asm_example.s`](../examples/asm_example.s). It is assembled
at `$0500`; load the library first, then the example TAP, and use
`CALL #0500` from BASIC.

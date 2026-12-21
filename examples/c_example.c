/* --------------------------------------------------------------------------
 * ORIC MIXED MODE LIBRARY - C example
 *
 * Build with cc65 (atmos target):
 *   cl65 -t atmos -o build/c_example.tap examples/c_example.c
 *
 * The library must be resident at $5000.  From BASIC:
 *   HIMEM #4FFF
 *   CLOAD""              (load build/mixedmode_lib.tap, no autorun)
 *   CLOAD""              (load build/c_example.tap)
 *   RUN
 * -------------------------------------------------------------------------- */
#include "mixedmode_lib.h"

static void delay(void)
{
    unsigned int i;

    for (i = 0; i < 20000u; ++i) {
    }
}

int main(void)
{
    /* Start with 64 HIRES lines and a 12-row text panel. */
    MM_HIRES_LINES = 64;
    MM_PANEL_ROWS = 12;
    MM_THEME = 1;               /* ORBIT */
    mm_init();
    delay();

    /* Change both heights at run time. */
    MM_HIRES_LINES = 96;
    MM_PANEL_ROWS = 16;
    mm_set_heights();
    delay();

    /* Theme change and one animation step. */
    mm_next_theme();
    mm_tick();
    delay();

    /* Return the ULA to plain TEXT mode. */
    mm_restore();
    return 0;
}

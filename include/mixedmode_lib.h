/* --------------------------------------------------------------------------
 * ORIC MIXED MODE LIBRARY - C header
 * The library is loaded at fixed address $5000 (for example with CLOAD"").
 * Call its entry points through the addresses below; no linker symbols are
 * needed.  The two height bytes can be written directly like POKE.
 * -------------------------------------------------------------------------- */
#ifndef MIXEDMODE_LIB_H
#define MIXEDMODE_LIB_H

#define MM_BASE         0x5000u

#define MM_INIT         0x5000u
#define MM_SET_HEIGHTS  0x5003u
#define MM_LOAD_THEME   0x5006u
#define MM_NEXT_THEME   0x5009u
#define MM_PREV_THEME   0x500Cu
#define MM_TOGGLE_PAUSE 0x500Fu
#define MM_TICK         0x5012u
#define MM_RESTORE      0x5015u

#define MM_HIRES_ADDR   0x5018u
#define MM_PANEL_ADDR   0x5019u
#define MM_THEME_ADDR   0x501Au
#define MM_PAUSED_ADDR  0x501Bu

/* HIRES height in scanlines: 8..128, multiple of 8. */
#define MM_HIRES_LINES  (*(volatile unsigned char *)MM_HIRES_ADDR)
/* Text panel height in rows: 1..16. */
#define MM_PANEL_ROWS   (*(volatile unsigned char *)MM_PANEL_ADDR)
/* Theme number: 0..THEME_COUNT-1. */
#define MM_THEME        (*(volatile unsigned char *)MM_THEME_ADDR)
/* Animation state: 0 = running, 1 = paused. */
#define MM_PAUSED       (*(volatile unsigned char *)MM_PAUSED_ADDR)

typedef void (*mm_function)(void);

#define MM_CALL(addr) (((mm_function)(addr))())

#define mm_init()         MM_CALL(MM_INIT)
#define mm_set_heights()  MM_CALL(MM_SET_HEIGHTS)
#define mm_load_theme()   MM_CALL(MM_LOAD_THEME)
#define mm_next_theme()   MM_CALL(MM_NEXT_THEME)
#define mm_prev_theme()   MM_CALL(MM_PREV_THEME)
#define mm_toggle_pause() MM_CALL(MM_TOGGLE_PAUSE)
#define mm_tick()         MM_CALL(MM_TICK)
#define mm_restore()      MM_CALL(MM_RESTORE)

#endif

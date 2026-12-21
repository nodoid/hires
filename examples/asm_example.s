; ---------------------------------------------------------------------------
; ORIC MIXED MODE LIBRARY - 6502 assembly example
;
; Assemble and link at $0500, load it after the library, then call it from
; BASIC with CALL #0500.  The routine changes the two heights, changes them
; again, swaps theme, and returns to plain TEXT mode before RTS.
;
; The library must be resident at $5000 (for example CLOAD"MMLIB").
; ---------------------------------------------------------------------------

.setcpu "6502"
.include "mixedmode_lib.inc"

.segment "CODE"
.org $0500

start:
        php
        sei
        cld

        ; HIRES height = 64 scanlines, text panel = 12 rows, theme = ORBIT.
        lda #64
        sta MM_HIRES_ADDR
        lda #12
        sta MM_PANEL_ADDR
        lda #1
        sta MM_THEME_ADDR
        jsr MM_INIT
        jsr delay

        ; Change both heights at run time: 96 HIRES lines, 16 panel rows.
        lda #96
        sta MM_HIRES_ADDR
        lda #16
        sta MM_PANEL_ADDR
        jsr MM_SET_HEIGHTS
        jsr delay

        ; Next theme, then one animation step.
        jsr MM_NEXT_THEME
        jsr MM_TICK
        jsr delay

        ; Return the ULA to plain TEXT mode.
        jsr MM_RESTORE

        plp
        rts

; Short busy-wait so each setting stays on screen for a moment.
delay:
        ldx #200
@outer:
        ldy #0
@inner:
        dey
        bne @inner
        dex
        bne @outer
        rts

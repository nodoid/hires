; ---------------------------------------------------------------------------
; ORIC MIXED MODE
; HIRES graphics at the top, a colourful text panel below, one 50 Hz screen.
;
; Target: Oric-1 (48K) and Oric Atmos, PAL, 6502A at 1 MHz.
; Assembler: ca65 (cc65 suite).  Load address and entry point: $0500.
; Author: Paul F. Johnson.  Licence: DILLIGAF.
;
; Screen split (the whole effect is static, so no raster interrupt is needed):
;   scanlines  0.. 94 : HIRES, 240 x 96 pixels from $A000
;   scanline      95 : last HIRES line; cell 39 holds $1A (TEXT, 50 Hz).
;                      The ULA switches to TEXT for the next line.
;   scanlines 96..223 : TEXT from $BD60 (text rows 12..27).
;   text row 27, cell 39 = $BFDF holds $1E (HIRES, 50 Hz).  The ULA reads it
;   near the bottom of the frame, so the next frame starts in HIRES mode.
;
; Why the font is copied: once the mode register says HIRES, the ULA takes
; text glyphs from $9800 instead of $B400.  The forced bottom text rows are
; scanned in HIRES mode after $BFDF has been read, so $9800 must hold the
; same font as $B400.  Both character sets (2K) are copied for that reason.
; ---------------------------------------------------------------------------

.setcpu "6502"

.include "anim_defs.inc"

; --- Oric memory map --------------------------------------------------------
HIRES_BASE      = $A000         ; 200 lines x 40 bytes, attr or six pixels
HIRES_LINES     = 96            ; HIRES part of this screen
HIRES_BYTES     = HIRES_LINES * 40
TEXT_BASE       = $BB80         ; 40 x 28 text screen
FONT_TXT        = $B400         ; standard + alternate charset in TEXT mode
FONT_HIRES      = $9800         ; standard + alternate charset in HIRES mode
FONT_BYTES      = $0800         ; 1K standard + 1K alternate (2K total)
PANEL_ROW       = 12            ; first visible text row (scanline 96)
PANEL_DEST      = TEXT_BASE + PANEL_ROW * 40   ; $BD60
PANEL_ROWS      = 16            ; rows 12..27
PANEL_BYTES     = PANEL_ROWS * 40              ; 640 bytes
BOTTOM_CELL     = $BFDF         ; text row 27, column 39
TEXT_BYTES      = 28 * 40       ; 1120 bytes in the text screen

; --- Serial attributes (bits 6 and 5 clear) ---------------------------------
ATTR_HIRES50    = $1E           ; mode 6: HIRES, 50 Hz
ATTR_TEXT50     = $1A           ; mode 2: TEXT,  50 Hz (used by the artwork)

; --- Private zero page workspace -------------------------------------------
; The program runs with interrupts disabled and makes no ROM calls after
; start-up, so these zero page bytes can be used freely.
ZP_SRC          = $F0           ; $F0/$F1 source pointer
ZP_DST          = $F2           ; $F2/$F3 destination pointer
ZP_TMP          = $F4           ; $F4/$F5 table pointer
frame_index     = $F6           ; sun animation frame, 0..SUN_FRAMES-1
star_phase      = $F7           ; 0 = star_phase_a, 1 = star_phase_b

; Animation speed: each tick is roughly four PAL frames (about 12 Hz).
TICK_COUNT      = 56

; ---------------------------------------------------------------------------
.segment "CODE"
.org $0500

start:
        sei                     ; no ROM IRQ while we own the screen
        cld

; --- 1. Copy both character sets from $B400 to $9800 ------------------------
        ldx #0
@copy_font:
        lda FONT_TXT+$000,x
        sta FONT_HIRES+$000,x
        lda FONT_TXT+$100,x
        sta FONT_HIRES+$100,x
        lda FONT_TXT+$200,x
        sta FONT_HIRES+$200,x
        lda FONT_TXT+$300,x
        sta FONT_HIRES+$300,x
        lda FONT_TXT+$400,x
        sta FONT_HIRES+$400,x
        lda FONT_TXT+$500,x
        sta FONT_HIRES+$500,x
        lda FONT_TXT+$600,x
        sta FONT_HIRES+$600,x
        lda FONT_TXT+$700,x
        sta FONT_HIRES+$700,x
        inx
        bne @copy_font

; --- 2. Clear the whole text screen to spaces -------------------------------
        lda #<TEXT_BASE
        sta ZP_DST
        lda #>TEXT_BASE
        sta ZP_DST+1
        lda #$20                ; space
        ldx #4                  ; four full pages = 1024 bytes
@clear_page:
        ldy #0
@clear_byte:
        sta (ZP_DST),y
        iny
        bne @clear_byte
        inc ZP_DST+1
        dex
        bne @clear_page
        ldy #0                  ; remaining 96 bytes up to $BFDF
        ldx #96
@clear_tail:
        sta (ZP_DST),y
        iny
        dex
        bne @clear_tail

; --- 3. Copy the HIRES banner to $A000 --------------------------------------
; The artwork already contains the paper attributes and the $1A split byte
; at row 95, column 39.  15 pages = 3840 bytes.
        lda #<hires_data
        sta ZP_SRC
        lda #>hires_data
        sta ZP_SRC+1
        lda #<HIRES_BASE
        sta ZP_DST
        lda #>HIRES_BASE
        sta ZP_DST+1
        ldx #(HIRES_BYTES / 256)
@copy_hires_page:
        ldy #0
@copy_hires_byte:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        bne @copy_hires_byte
        inc ZP_SRC+1
        inc ZP_DST+1
        dex
        bne @copy_hires_page

; --- 4. Copy the text panel template to $BD60 -------------------------------
; Two full pages plus 128 bytes = 640 bytes.
        lda #<text_panel
        sta ZP_SRC
        lda #>text_panel
        sta ZP_SRC+1
        lda #<PANEL_DEST
        sta ZP_DST
        lda #>PANEL_DEST
        sta ZP_DST+1
        ldx #2
@copy_panel_page:
        ldy #0
@copy_panel_byte:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        bne @copy_panel_byte
        inc ZP_SRC+1
        inc ZP_DST+1
        dex
        bne @copy_panel_page
        ldy #0
@copy_panel_tail:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy #(PANEL_BYTES - 2 * 256)
        bne @copy_panel_tail

; --- 5. Arm both ends of the split ------------------------------------------
; The HIRES -> TEXT switch is already in the bitmap (row 95, cell 39 = $1A).
; Put the TEXT -> HIRES switch in the bottom-right text cell.  The ULA reads
; this cell once per frame on row 27 and keeps the mode for the next frame.
        lda #ATTR_HIRES50
        sta BOTTOM_CELL

; --- 6. Animation state -----------------------------------------------------
        lda #0
        sta frame_index
        sta star_phase

; --- 7. Main loop -----------------------------------------------------------
main_loop:
        jsr wait_tick           ; pace the animation
        jsr advance_sun         ; next venetian-blind sun frame
        jsr toggle_stars        ; swap twinkling-star pattern
        jmp main_loop

; ---------------------------------------------------------------------------
; Wait about four PAL frames.  Only pixel data changes while this runs, so
; the loop does not need to be synchronised to the raster.
; ---------------------------------------------------------------------------
wait_tick:
        ldx #TICK_COUNT
@outer:
        ldy #0
@inner:
        dey
        bne @inner              ; 256 * 5 cycles minus one
        dex
        bne @outer
        rts

; ---------------------------------------------------------------------------
; Copy the next pre-shifted sun frame into HIRES rows 20..52, columns 31..37.
; Every byte is a normal six-pixel byte ($40..$7F), so writing it during the
; visible part of the frame can never create an accidental attribute.
; ---------------------------------------------------------------------------
advance_sun:
        ldx frame_index
        inx
        txa
        and #(SUN_FRAMES - 1)   ; SUN_FRAMES is a power of two
        sta frame_index
        asl a                   ; two bytes per pointer
        tax
        lda sun_frame_ptrs,x
        sta ZP_SRC
        lda sun_frame_ptrs+1,x
        sta ZP_SRC+1

        lda #<(HIRES_BASE + SUN_TOP * 40 + SUN_LEFT)
        sta ZP_DST
        lda #>(HIRES_BASE + SUN_TOP * 40 + SUN_LEFT)
        sta ZP_DST+1

        ldx #SUN_ROWS
@sun_row:
        ldy #0
@sun_col:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy #SUN_COLS
        bne @sun_col
        lda ZP_SRC              ; next row of the frame: + SUN_COLS
        clc
        adc #SUN_COLS
        sta ZP_SRC
        bcc @sun_src_ok
        inc ZP_SRC+1
@sun_src_ok:
        lda ZP_DST              ; next screen row: + 40
        clc
        adc #40
        sta ZP_DST
        bcc @sun_dst_ok
        inc ZP_DST+1
@sun_dst_ok:
        dex
        bne @sun_row
        rts

; ---------------------------------------------------------------------------
; Write one of the two star tables.  Each entry is three bytes:
;   .word screen address, .byte six-pixel pattern
; Only cells in the top blue band are touched, and only with pixel bytes.
; ---------------------------------------------------------------------------
toggle_stars:
        lda star_phase
        eor #$01
        sta star_phase
        bne @use_phase_b
        lda #<star_phase_a
        ldy #>star_phase_a
        jmp @set_table
@use_phase_b:
        lda #<star_phase_b
        ldy #>star_phase_b
@set_table:
        sta ZP_TMP
        sty ZP_TMP+1

        ldx #STAR_COUNT
@star_loop:
        ldy #0
        lda (ZP_TMP),y          ; address low
        sta ZP_DST
        iny
        lda (ZP_TMP),y          ; address high
        sta ZP_DST+1
        iny
        lda (ZP_TMP),y          ; pixel pattern
        ldy #0
        sta (ZP_DST),y

        lda ZP_TMP              ; next table entry: + 3
        clc
        adc #3
        sta ZP_TMP
        bcc @star_next
        inc ZP_TMP+1
@star_next:
        dex
        bne @star_loop
        rts

; ---------------------------------------------------------------------------
; Read-only data.  The include files are generated by tools/make_assets.py.
; ---------------------------------------------------------------------------
.include "hires_data.inc"       ; 3840 bytes: banner + animation frame 0
.include "anim_data.inc"        ; sun frames, pointer table, star tables
.include "text_panel.inc"       ; 640 bytes: styled text panel

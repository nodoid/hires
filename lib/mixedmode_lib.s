; ---------------------------------------------------------------------------
; ORIC MIXED MODE STANDALONE LIBRARY
;
; Static HIRES + TEXT split screen for Oric-1 (48K) and Oric Atmos.
; HIRES artwork at the top, a text panel below, one 50 Hz screen.
;
; Load address: $5000 (fixed, so BASIC and machine-code callers can use CALL).
; Public entry points and parameter bytes are at fixed addresses:
;
;   $5000  JMP mm_init          Initialise screen, fonts, panel and theme
;   $5003  JMP mm_set_heights   Apply mm_hires_lines and mm_panel_rows
;   $5006  JMP mm_load_theme    Reload mm_theme (and redraw panel fields)
;   $5009  JMP mm_next_theme    Select the next theme and load it
;   $500C  JMP mm_prev_theme    Select the previous theme and load it
;   $500F  JMP mm_toggle_pause  Pause or resume animation
;   $5012  JMP mm_tick          Advance animation and stars by one step
;   $5015  JMP mm_restore       Return the ULA to plain TEXT mode
;   $5018  byte mm_hires_lines  HIRES height in scanlines (8..128, step 8)
;   $5019  byte mm_panel_rows   Text panel height in rows (1..16)
;   $501A  byte mm_theme        Theme number (0..THEME_COUNT-1)
;   $501B  byte mm_paused       0 = running, 1 = paused
;
; The two heights are independent for the caller:
;   mm_hires_lines must be a multiple of 8 from 8 to 128.
;   mm_panel_rows  must be 1 to 16, and fit below the HIRES area
;                  (mm_hires_lines / 8 + mm_panel_rows <= 28).
; Out-of-range values are clamped to the nearest valid setting, and the
; clamped values are written back to mm_hires_lines / mm_panel_rows.
;
; If the HIRES height is above 96 lines, lines 96..height-1 are filled with
; blank black paper rows because the artwork themes are 96 lines tall.
; If the HIRES height is below 96 lines, only the top part of the artwork
; is visible; the animation and star tables still point at the same screen
; cells, which are harmless when they fall outside the visible window.
;
; The library runs with interrupts disabled only while inside a call.  It
; saves and restores the interrupt flag, CPU registers, and the zero-page
; workspace $E8-$F7, so it is safe to call from BASIC, C and assembly.
; It does not touch the VIA, PSG or keyboard.
;
; Author: Paul F. Johnson.  Licence: DILLIGAF.
; ---------------------------------------------------------------------------

.setcpu "6502"

.include "theme_defs.inc"

; --- Oric memory map --------------------------------------------------------
HIRES_BASE      = $A000
TEXT_BASE       = $BB80
FONT_TXT        = $B400
FONT_HIRES      = $9800
BOTTOM_CELL     = $BFDF
THEME_LINES     = 96
HIRES_BYTES     = THEME_LINES * 40       ; 3840 bytes
THEME_SPLIT_CELL = HIRES_BASE + HIRES_BYTES - 1  ; $AEFF, line 95 col 39
EXTRA_START     = HIRES_BASE + HIRES_BYTES       ; $AF00, line 96 col 0
TEXT_BYTES      = 28 * 40                ; 1120 bytes in the text screen

ATTR_HIRES50    = $1E
ATTR_TEXT50     = $1A

; Offsets inside the 16-row panel template.
FOOTER_OFFSET   = 14 * 40 + 15           ; row 14, col 15 (575)
STATUS_OFFSET   = 15 * 40 + 1            ; row 15, col  1 (601)
STATUS_LEN      = 9

; --- Zero-page scratch ------------------------------------------------------
; Saved and restored around every public call; nothing persistent lives here.
ZP_BASE         = $E8
ZP_SRC          = ZP_BASE + 0            ; $E8/$E9
ZP_DST          = ZP_BASE + 2            ; $EA/$EB
ZP_TMP          = ZP_BASE + 4            ; $EC/$ED
ZP_SAVE_COUNT   = 16                     ; $E8-$F7

; ---------------------------------------------------------------------------
.segment "LIBCODE"
.org $5000

lib_base:
        jmp mm_init              ; $5000
        jmp mm_set_heights       ; $5003
        jmp mm_load_theme        ; $5006
        jmp mm_next_theme        ; $5009
        jmp mm_prev_theme        ; $500C
        jmp mm_toggle_pause      ; $500F
        jmp mm_tick              ; $5012
        jmp mm_restore           ; $5015

; Public parameter bytes at fixed addresses ($5018-$501B).
mm_hires_lines:
        .byte 96                 ; $5018
mm_panel_rows:
        .byte 16                 ; $5019
mm_theme:
        .byte 0                  ; $501A
mm_paused:
        .byte 0                  ; $501B

; ---------------------------------------------------------------------------
; Public wrappers: preserve registers and interrupt state, save zero page.
; ---------------------------------------------------------------------------
.macro API_WRAPPER target
        php
        sei
        pha
        txa
        pha
        tya
        pha
        jsr save_zp
        jsr target
        jsr restore_zp
        pla
        tay
        pla
        tax
        pla
        plp
        rts
.endmacro

mm_init:
        API_WRAPPER init_core
mm_set_heights:
        API_WRAPPER set_heights_core
mm_load_theme:
        API_WRAPPER load_theme_core
mm_next_theme:
        API_WRAPPER next_theme_core
mm_prev_theme:
        API_WRAPPER prev_theme_core
mm_toggle_pause:
        API_WRAPPER toggle_pause_core
mm_tick:
        API_WRAPPER tick_core
mm_restore:
        API_WRAPPER restore_core

; ---------------------------------------------------------------------------
; Save and restore the zero-page workspace $E8-$F7.
; ---------------------------------------------------------------------------
save_zp:
        ldx #(ZP_SAVE_COUNT - 1)
@loop:
        lda ZP_BASE,x
        sta zp_save,x
        dex
        bpl @loop
        rts

restore_zp:
        ldx #(ZP_SAVE_COUNT - 1)
@loop:
        lda zp_save,x
        sta ZP_BASE,x
        dex
        bpl @loop
        rts

; ---------------------------------------------------------------------------
; Initialise: copy fonts, reset state, apply heights, load current theme.
; ---------------------------------------------------------------------------
init_core:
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

        lda #0
        sta cur_hires
        sta mm_paused
        sta frame_index
        sta star_phase

        jsr validate_theme
        jsr normalize_heights
        jsr apply_heights_core
        jsr load_theme_core
        rts

; ---------------------------------------------------------------------------
; Apply new heights only; keep the current theme and animation position.
; ---------------------------------------------------------------------------
set_heights_core:
        jsr normalize_heights
        jsr apply_heights_core
        rts

; ---------------------------------------------------------------------------
; Normalise mm_hires_lines and mm_panel_rows, and write the valid values back.
; ---------------------------------------------------------------------------
normalize_heights:
        lda mm_hires_lines
        cmp #8
        bcs @h_ok_lo
        lda #8
@h_ok_lo:
        cmp #129
        bcc @h_ok_hi
        lda #128
@h_ok_hi:
        and #$F8                ; make a multiple of 8 (8..128)
        sta mm_hires_lines
        lsr a
        lsr a
        lsr a
        sta ZP_TMP              ; text row where the HIRES part ends (1..16)

        lda mm_panel_rows
        bne @p_nonzero
        lda #1
@p_nonzero:
        cmp #17
        bcc @p_ok
        lda #16
@p_ok:
        sta ZP_TMP+1
        lda ZP_TMP
        clc
        adc ZP_TMP+1
        cmp #29                 ; row + panel rows must be <= 28
        bcc @sum_ok
        lda #28
        sec
        sbc ZP_TMP
        sta ZP_TMP+1
@sum_ok:
        lda ZP_TMP+1
        sta mm_panel_rows
        rts

; ---------------------------------------------------------------------------
; Keep mm_theme in the range 0..THEME_COUNT-1.
; ---------------------------------------------------------------------------
validate_theme:
        lda mm_theme
        cmp #THEME_COUNT
        bcc @ok
        lda #0
        sta mm_theme
@ok:
        rts

; ---------------------------------------------------------------------------
; Apply the current heights to the split, text panel and dynamic fields.
; ---------------------------------------------------------------------------
apply_heights_core:
        jsr validate_theme
        jsr clear_old_split
        jsr fill_extra_lines
        jsr place_split
        jsr clear_text_screen
        jsr copy_panel
        lda #ATTR_HIRES50
        sta BOTTOM_CELL
        jsr update_fields
        rts

; ---------------------------------------------------------------------------
; Split-cell address helper.
; Input:  A = HIRES height (8..128)
; Output: ZP_DST = HIRES_BASE + height * 40 - 1
; ---------------------------------------------------------------------------
calc_split_addr:
        sta ZP_TMP
        lda #<HIRES_BASE
        sta ZP_DST
        lda #>HIRES_BASE
        sta ZP_DST+1
        ldy ZP_TMP
        beq @done
@loop:
        lda ZP_DST
        clc
        adc #40
        sta ZP_DST
        bcc @no_carry
        inc ZP_DST+1
@no_carry:
        dey
        bne @loop
        lda ZP_DST
        bne @dec_low
        dec ZP_DST+1
@dec_low:
        dec ZP_DST
@done:
        rts

; Put $40 (a normal pixel byte) in the previous split cell.
clear_old_split:
        lda cur_hires
        beq @done
        jsr calc_split_addr
        ldy #0
        lda #$40
        sta (ZP_DST),y
@done:
        rts

; Put $1A (TEXT, 50 Hz) at the end of HIRES line height-1.
place_split:
        lda mm_hires_lines
        jsr calc_split_addr
        ldy #0
        lda #ATTR_TEXT50
        sta (ZP_DST),y
        lda mm_hires_lines
        sta cur_hires
        rts

; Fill HIRES lines 96..height-1 with blank black-paper rows when height > 96.
fill_extra_lines:
        lda mm_hires_lines
        sec
        sbc #THEME_LINES
        beq @done
        bcc @done
        sta ZP_TMP              ; number of extra lines
        lda #<EXTRA_START
        sta ZP_DST
        lda #>EXTRA_START
        sta ZP_DST+1
@line:
        ldy #0
        lda #$10                ; paper black attribute
        sta (ZP_DST),y
        iny
        lda #$40                ; six blank pixels
@col:
        sta (ZP_DST),y
        iny
        cpy #40
        bne @col
        lda ZP_DST
        clc
        adc #40
        sta ZP_DST
        bcc @no_carry
        inc ZP_DST+1
@no_carry:
        dec ZP_TMP
        bne @line
@done:
        rts

; Fill the whole text screen with spaces ($BB80-$BFDF).
clear_text_screen:
        lda #<TEXT_BASE
        sta ZP_DST
        lda #>TEXT_BASE
        sta ZP_DST+1
        lda #$20
        ldx #4
@page:
        ldy #0
@byte:
        sta (ZP_DST),y
        iny
        bne @byte
        inc ZP_DST+1
        dex
        bne @page
        ldy #0
        ldx #96
@tail:
        sta (ZP_DST),y
        iny
        dex
        bne @tail
        rts

; Compute ZP_DST = TEXT_BASE + (height / 8) * 40 (start of text panel).
calc_panel_start:
        lda #<TEXT_BASE
        sta ZP_DST
        lda #>TEXT_BASE
        sta ZP_DST+1
        lda mm_hires_lines
        lsr a
        lsr a
        lsr a
        tay
        beq @done
@loop:
        lda ZP_DST
        clc
        adc #40
        sta ZP_DST
        bcc @no_carry
        inc ZP_DST+1
@no_carry:
        dey
        bne @loop
@done:
        rts

; Copy mm_panel_rows rows from the 16-row panel template to the text screen.
copy_panel:
        jsr calc_panel_start
        lda #<text_panel
        sta ZP_SRC
        lda #>text_panel
        sta ZP_SRC+1
        ldx mm_panel_rows
@row:
        ldy #0
@col:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy #40
        bne @col
        lda ZP_SRC
        clc
        adc #40
        sta ZP_SRC
        bcc @src_ok
        inc ZP_SRC+1
@src_ok:
        lda ZP_DST
        clc
        adc #40
        sta ZP_DST
        bcc @dst_ok
        inc ZP_DST+1
@dst_ok:
        dex
        bne @row
        rts

; Write the current theme name and run/pause status when their rows exist.
update_fields:
        jsr validate_theme
        lda mm_panel_rows
        cmp #15
        bcc @done               ; no footer row

        jsr calc_panel_start
        lda ZP_DST
        clc
        adc #<FOOTER_OFFSET
        sta ZP_DST
        lda ZP_DST+1
        adc #>FOOTER_OFFSET
        sta ZP_DST+1

        ldx mm_theme
        lda theme_name_lo,x
        sta ZP_SRC
        lda theme_name_hi,x
        sta ZP_SRC+1
        ldy #0
@name:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy #THEME_NAME_LEN
        bne @name

        lda mm_panel_rows
        cmp #16
        bcc @done               ; no status row

        jsr calc_panel_start
        lda ZP_DST
        clc
        adc #<STATUS_OFFSET
        sta ZP_DST
        lda ZP_DST+1
        adc #>STATUS_OFFSET
        sta ZP_DST+1

        lda mm_paused
        bne @paused
        lda #<status_running
        sta ZP_SRC
        lda #>status_running
        sta ZP_SRC+1
        jmp @status_ready
@paused:
        lda #<status_paused
        sta ZP_SRC
        lda #>status_paused
        sta ZP_SRC+1
@status_ready:
        ldy #0
@status:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy #STATUS_LEN
        bne @status
@done:
        rts

; ---------------------------------------------------------------------------
; Copy the selected 96-line theme picture, clear the theme's own split
; attribute, fill any extra lines, and place the split for the current height.
; ---------------------------------------------------------------------------
load_theme_core:
        jsr validate_theme
        jsr clear_old_split

        ldx mm_theme
        lda theme_hires_lo,x
        sta ZP_SRC
        lda theme_hires_hi,x
        sta ZP_SRC+1
        lda #<HIRES_BASE
        sta ZP_DST
        lda #>HIRES_BASE
        sta ZP_DST+1
        ldx #(HIRES_BYTES / 256)        ; 15 pages = 3840 bytes
@page:
        ldy #0
@byte:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        bne @byte
        inc ZP_SRC+1
        inc ZP_DST+1
        dex
        bne @page

        lda #$40                ; remove the theme's fixed line-95 split byte
        sta THEME_SPLIT_CELL

        jsr fill_extra_lines
        jsr place_split
        jsr update_fields
        rts

; ---------------------------------------------------------------------------
; Theme selection and animation.
; ---------------------------------------------------------------------------
next_theme_core:
        ldx mm_theme
        inx
        cpx #THEME_COUNT
        bcc @store
        ldx #0
@store:
        stx mm_theme
        jsr load_theme_core
        rts

prev_theme_core:
        ldx mm_theme
        bne @dec
        ldx #THEME_COUNT
@dec:
        dex
        stx mm_theme
        jsr load_theme_core
        rts

toggle_pause_core:
        lda mm_paused
        eor #$01
        sta mm_paused
        jsr update_fields
        rts

tick_core:
        jsr validate_theme
        lda mm_paused
        bne @done
        jsr advance_animation
        jsr toggle_stars
@done:
        rts

; ---------------------------------------------------------------------------
; Copy the next pre-shifted animation frame for the current theme.
; ---------------------------------------------------------------------------
advance_animation:
        ldx mm_theme
        lda anim_count_table,x
        beq @done
        lda frame_index
        clc
        adc #1
        cmp anim_count_table,x
        bcc @store_frame
        lda #0
@store_frame:
        sta frame_index

        ldx mm_theme
        lda anim_ptrs_lo_table,x
        sta ZP_TMP
        lda anim_ptrs_hi_table,x
        sta ZP_TMP+1
        ldy frame_index
        tya
        asl a
        tay
        lda (ZP_TMP),y
        sta ZP_SRC
        iny
        lda (ZP_TMP),y
        sta ZP_SRC+1

        ldx mm_theme
        lda anim_cols_table,x
        sta ZP_TMP
        lda anim_dest_lo_table,x
        sta ZP_DST
        lda anim_dest_hi_table,x
        sta ZP_DST+1
        lda anim_rows_table,x
        tax
@row:
        ldy #0
@col:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy ZP_TMP
        bne @col
        lda ZP_SRC
        clc
        adc ZP_TMP
        sta ZP_SRC
        bcc @src_ok
        inc ZP_SRC+1
@src_ok:
        lda ZP_DST
        clc
        adc #40
        sta ZP_DST
        bcc @dst_ok
        inc ZP_DST+1
@dst_ok:
        dex
        bne @row
@done:
        rts

; ---------------------------------------------------------------------------
; Write one of the current theme's two star tables.
; ---------------------------------------------------------------------------
toggle_stars:
        ldx mm_theme
        lda star_count_table,x
        sta ZP_SRC              ; entry count
        beq @done
        lda star_phase
        eor #$01
        sta star_phase
        beq @phase_a
        lda star_b_lo_table,x
        sta ZP_TMP
        lda star_b_hi_table,x
        sta ZP_TMP+1
        jmp @table_ready
@phase_a:
        lda star_a_lo_table,x
        sta ZP_TMP
        lda star_a_hi_table,x
        sta ZP_TMP+1
@table_ready:
        ldx ZP_SRC
@star_loop:
        ldy #0
        lda (ZP_TMP),y
        sta ZP_DST
        iny
        lda (ZP_TMP),y
        sta ZP_DST+1
        iny
        lda (ZP_TMP),y
        ldy #0
        sta (ZP_DST),y

        lda ZP_TMP
        clc
        adc #3
        sta ZP_TMP
        bcc @star_next
        inc ZP_TMP+1
@star_next:
        dex
        bne @star_loop
@done:
        rts

; ---------------------------------------------------------------------------
; Return to plain TEXT mode: remove the bottom switch, switch HIRES to TEXT
; on line 0, and clear the split state and text screen.
; ---------------------------------------------------------------------------
restore_core:
        lda #$20                ; space: no TEXT->HIRES switch at end of frame
        sta BOTTOM_CELL
        lda #ATTR_TEXT50        ; switch to TEXT at the start of the frame
        sta HIRES_BASE
        lda #0
        sta cur_hires
        jsr clear_text_screen
        rts

; ---------------------------------------------------------------------------
; Persistent internal state.
; ---------------------------------------------------------------------------
cur_hires:
        .byte 0
frame_index:
        .byte 0
star_phase:
        .byte 0
zp_save:
        .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

status_running:
        .byte " RUNNING "
status_paused:
        .byte " PAUSED  "

.include "theme_data.inc"       ; HIRES themes, frames, star tables, lookups
.include "text_panel.inc"       ; 640 bytes: styled text panel

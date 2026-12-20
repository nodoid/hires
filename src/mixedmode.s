; ---------------------------------------------------------------------------
; ORIC MIXED MODE
; HIRES artwork at the top, a colourful text panel below, one 50 Hz screen.
; Keyboard: SPACE / RIGHT = next artwork, LEFT = previous artwork,
;           P = pause / resume animation, Q / ESC = return to BASIC.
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

.include "theme_defs.inc"

; --- Oric memory map --------------------------------------------------------
HIRES_BASE      = $A000         ; 200 lines x 40 bytes, attr or six pixels
HIRES_LINES     = 96            ; HIRES part of this screen
HIRES_BYTES     = HIRES_LINES * 40
TEXT_BASE       = $BB80         ; 40 x 28 text screen
FONT_TXT        = $B400         ; standard + alternate charset in TEXT mode
FONT_HIRES      = $9800         ; standard + alternate charset in HIRES mode
PANEL_ROW       = 12            ; first visible text row (scanline 96)
PANEL_DEST      = TEXT_BASE + PANEL_ROW * 40   ; $BD60
PANEL_ROWS      = 16            ; rows 12..27
PANEL_BYTES     = PANEL_ROWS * 40              ; 640 bytes
BOTTOM_CELL     = $BFDF         ; text row 27, column 39
TEXT_BYTES      = 28 * 40       ; 1120 bytes in the text screen

; Fields inside the text panel that the program rewrites at run time.
FOOTER_NAME     = $BF9F         ; row 14, column 15: nine-character theme name
STATUS_FIELD    = $BFB9         ; row 15, column 1: nine-character status
STATUS_LEN      = 9

; --- Oric VIA / AY-3-8912 registers used for the keyboard scan --------------
VIA_ORB         = $0300         ; port B: bit 3 is the key-press input
VIA_ORA         = $0301         ; port A: PSG data bus
VIA_DDRB        = $0302         ; data direction B ($F7: bit 3 is input)
VIA_DDRA        = $0303         ; data direction A ($FF: all outputs)
VIA_PCR         = $030C         ; port A control: PSG handshake
VIA_ACR         = $030B         ; auxiliary control
PSG_DATA        = $030F         ; AY-3-8912 data (address latch on PCR)

; --- Serial attributes (bits 6 and 5 clear) ---------------------------------
ATTR_HIRES50    = $1E           ; mode 6: HIRES, 50 Hz
ATTR_TEXT50     = $1A           ; mode 2: TEXT,  50 Hz (used by the artwork)

; --- Private zero page workspace -------------------------------------------
; The program runs with interrupts disabled and makes no ROM calls after
; start-up, so these zero page bytes can be used freely.
theme_index     = $E8           ; current artwork theme, 0..THEME_COUNT-1
paused          = $E9           ; 0 = running, 1 = animation paused
keys_now        = $EA           ; action bits seen in this scan
keys_prev       = $EB           ; action bits seen in the previous scan
keys_edge       = $EC           ; keys_now AND NOT keys_prev (new presses)
slice_count     = $ED           ; slices left until the next animation tick
key_mask        = $EE           ; keyboard column mask for key_test
key_row         = $EF           ; keyboard row number for key_test
ZP_SRC          = $F0           ; $F0/$F1 source pointer
ZP_DST          = $F2           ; $F2/$F3 destination pointer
ZP_TMP          = $F4           ; $F4/$F5 table pointer
frame_index     = $F6           ; animation frame for the current theme
star_phase      = $F7           ; 0 = star table A, 1 = star table B

; Surface-action bits produced by scan_keys.
KEY_NEXT        = $01           ; SPACE or RIGHT
KEY_PREV        = $02           ; LEFT
KEY_PAUSE       = $04           ; P
KEY_QUIT        = $08           ; Q or ESC

; Animation pacing: 8 slices per tick, one slice is about 10,000 cycles.
SLICES_PER_TICK = 8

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

; --- 3. Copy the text panel template to $BD60 -------------------------------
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

; --- 4. Arm both ends of the split ------------------------------------------
; The HIRES -> TEXT switch is already in the bitmap (row 95, cell 39 = $1A).
; Put the TEXT -> HIRES switch in the bottom-right text cell.  The ULA reads
; this cell once per frame on row 27 and keeps the mode for the next frame.
        lda #ATTR_HIRES50
        sta BOTTOM_CELL

; --- 5. Initialise the keyboard port ----------------------------------------
; Port A drives the PSG data bus; port B drives the keyboard row and reads
; the key-press bit on PB3.  The AY register and column writes are done in
; key_test for each key.
        lda #$FF
        sta VIA_DDRA
        lda #$F7
        sta VIA_DDRB
        lda #$40
        sta VIA_ACR

; AY register 7: disable tone/noise and make port A a keyboard input.
; Bit 6 must be set or the emulator/real AY will not update PB3 on scans.
        lda #$07
        sta PSG_DATA
        lda #$FF
        sta VIA_PCR
        lda #$DD
        sta VIA_PCR
        lda #$7F
        sta PSG_DATA
        lda #$FD
        sta VIA_PCR
        lda #$DD
        sta VIA_PCR

; --- 6. Initial state and first theme ---------------------------------------
        lda #0
        sta theme_index
        sta paused
        sta keys_prev
        jsr load_theme          ; copy theme 0, footer name and reset animation

; --- 7. Main loop -----------------------------------------------------------
main_loop:
        jsr scan_keys           ; read the six control keys
        jsr handle_keys         ; act on new key presses
        jsr delay_slice         ; share the frame between scanning and delays
        lda paused
        bne main_loop           ; paused: scan keys but freeze the animation
        lda slice_count
        sec
        sbc #1
        sta slice_count
        bne main_loop
        lda #SLICES_PER_TICK
        sta slice_count
        jsr advance_animation   ; next block frame (if the theme has one)
        jsr toggle_stars        ; swap twinkling-star pattern
        jmp main_loop

; ---------------------------------------------------------------------------
; Copy the selected theme's 3840-byte HIRES picture to $A000, put its name in
; the footer and reset the animation phase.  Theme 0 is loaded at start-up.
; ---------------------------------------------------------------------------
load_theme:
        ldx theme_index
        lda theme_hires_lo,x
        sta ZP_SRC
        lda theme_hires_hi,x
        sta ZP_SRC+1
        lda #<HIRES_BASE
        sta ZP_DST
        lda #>HIRES_BASE
        sta ZP_DST+1
        ldx #(HIRES_BYTES / 256)        ; 15 pages
@copy_page:
        ldy #0
@copy_byte:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        bne @copy_byte
        inc ZP_SRC+1
        inc ZP_DST+1
        dex
        bne @copy_page

        ldx theme_index
        lda theme_name_lo,x
        sta ZP_TMP
        lda theme_name_hi,x
        sta ZP_TMP+1
        ldy #0
@copy_name:
        lda (ZP_TMP),y
        sta FOOTER_NAME,y
        iny
        cpy #THEME_NAME_LEN
        bne @copy_name

        lda #0
        sta frame_index
        sta star_phase
        lda #SLICES_PER_TICK
        sta slice_count
        rts

; ---------------------------------------------------------------------------
; Scan the six control keys through the AY-3-8912 keyboard matrix.
; Each key_table entry is: column mask, row number, action bit.
; A pressed key returns PB3 high from VIA_ORB.
; ---------------------------------------------------------------------------
scan_keys:
        lda #0
        sta keys_now
        lda #<key_table
        sta ZP_TMP
        lda #>key_table
        sta ZP_TMP+1
        ldx #KEY_COUNT
@key_loop:
        ldy #0
        lda (ZP_TMP),y
        sta key_mask
        iny
        lda (ZP_TMP),y
        sta key_row
        iny
        lda (ZP_TMP),y
        sta keys_edge           ; temporary action bit for this key
        jsr key_test
        beq @no_hit
        lda keys_now
        ora keys_edge
        sta keys_now
@no_hit:
        lda ZP_TMP
        clc
        adc #3
        sta ZP_TMP
        bcc @next_key
        inc ZP_TMP+1
@next_key:
        dex
        bne @key_loop
        rts

; Select AY register 14, send the column mask to the PSG, select the row on
; port B and read the key-press bit.  Returns Z set when no key is pressed.
key_test:
        lda #$0E                ; AY register 14: keyboard column select
        sta PSG_DATA
        lda #$FF                ; latch the register address
        sta VIA_PCR
        lda #$DD                ; return PCR to inactive
        sta VIA_PCR
        lda key_mask            ; column mask into the PSG
        sta PSG_DATA
        lda #$FD                ; write the PSG data byte
        sta VIA_PCR
        lda #$DD
        sta VIA_PCR
        lda VIA_ORB             ; keep the upper port B bits, set the row
        and #%11111000
        ora key_row
        sta VIA_ORB
        nop                     ; short settle time for the key matrix
        nop
        nop
        nop
        lda VIA_ORB
        and #$08                ; PB3 high = a key in this column is down
        rts

; ---------------------------------------------------------------------------
; Turn new key presses into actions.  keys_edge is computed once per pass so
; holding a key does not repeat the action.
; ---------------------------------------------------------------------------
handle_keys:
        lda keys_prev
        eor #$FF
        and keys_now
        sta keys_edge
        lda keys_now
        sta keys_prev

        lda keys_edge
        and #KEY_QUIT
        bne quit_to_basic

        lda keys_edge
        and #KEY_PAUSE
        beq @no_pause
        lda paused
        eor #$01
        sta paused
        beq @resumed
        lda #<status_paused
        sta ZP_TMP
        lda #>status_paused
        sta ZP_TMP+1
        jsr set_status
        jmp @no_pause
@resumed:
        lda #<status_running
        sta ZP_TMP
        lda #>status_running
        sta ZP_TMP+1
        jsr set_status
@no_pause:
        lda keys_edge
        and #KEY_NEXT
        beq @check_prev
        ldx theme_index
        inx
        cpx #THEME_COUNT
        bcc @set_next
        ldx #0
@set_next:
        stx theme_index
        jsr load_theme
        rts
@check_prev:
        lda keys_edge
        and #KEY_PREV
        beq @done
        ldx theme_index
        bne @dec_theme
        ldx #THEME_COUNT
@dec_theme:
        dex
        stx theme_index
        jsr load_theme
@done:
        rts

; Write the nine-character run/pause status into the bottom text row.
set_status:
        ldy #0
@loop:
        lda (ZP_TMP),y
        sta STATUS_FIELD,y
        iny
        cpy #STATUS_LEN
        bne @loop
        rts

; Return to BASIC through the Oric reset vector.  The ROM reset routine
; reinitialises the VIA, PSG and ULA, so the custom screen is removed.
quit_to_basic:
        sei
        jmp ($FFFC)

; ---------------------------------------------------------------------------
; Delay about 9,000 cycles.  Called eight times per animation tick.
; ---------------------------------------------------------------------------
delay_slice:
        ldx #7
@outer:
        ldy #0
@inner:
        dey
        bne @inner              ; 256 * 5 cycles minus one
        dex
        bne @outer
        rts

; ---------------------------------------------------------------------------
; Copy the next pre-shifted animation frame for the current theme.
; Themes without a block animation have anim_count_table = 0 and are skipped.
; Every frame byte is a normal six-pixel byte ($40..$7F), so writing it during
; the visible part of the frame can never create an accidental attribute.
; ---------------------------------------------------------------------------
advance_animation:
        ldx theme_index
        lda anim_count_table,x
        beq @done               ; no block animation for this theme
        lda frame_index
        clc
        adc #1
        cmp anim_count_table,x
        bcc @store_frame
        lda #0
@store_frame:
        sta frame_index

        ldx theme_index
        lda anim_ptrs_lo_table,x
        sta ZP_TMP
        lda anim_ptrs_hi_table,x
        sta ZP_TMP+1
        ldy frame_index
        tya
        asl a                   ; two bytes per pointer
        tay
        lda (ZP_TMP),y          ; frame data low
        sta ZP_SRC
        iny
        lda (ZP_TMP),y          ; frame data high
        sta ZP_SRC+1

        ldx theme_index
        lda anim_cols_table,x
        sta ZP_TMP              ; columns per row (table pointer no longer needed)
        lda anim_dest_lo_table,x
        sta ZP_DST
        lda anim_dest_hi_table,x
        sta ZP_DST+1
        lda anim_rows_table,x
        tax                     ; row count in X
@row:
        ldy #0
@col:
        lda (ZP_SRC),y
        sta (ZP_DST),y
        iny
        cpy ZP_TMP
        bne @col
        lda ZP_SRC              ; next row of the frame: + columns
        clc
        adc ZP_TMP
        sta ZP_SRC
        bcc @src_ok
        inc ZP_SRC+1
@src_ok:
        lda ZP_DST              ; next screen row: + 40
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
; Write one of the current theme's two star tables.  Each entry is three
; bytes: .word screen address, .byte six-pixel pattern.  Only normal pixel
; cells are touched, and only with pixel bytes.
; ---------------------------------------------------------------------------
toggle_stars:
        ldx theme_index
        lda star_count_table,x
        sta ZP_SRC              ; entry count (ZP_SRC is free here)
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
; Read-only data.
; ---------------------------------------------------------------------------
key_table:
        .byte $FE, 4, KEY_NEXT  ; row 4, column 0: SPACE
        .byte $7F, 4, KEY_NEXT  ; row 4, column 7: RIGHT arrow
        .byte $DF, 4, KEY_PREV  ; row 4, column 5: LEFT arrow
        .byte $F7, 5, KEY_PAUSE ; row 5, column 3: P
        .byte $BF, 1, KEY_QUIT  ; row 1, column 6: Q
        .byte $DF, 1, KEY_QUIT  ; row 1, column 5: ESC
KEY_COUNT = 6

status_running:
        .byte " RUNNING "
status_paused:
        .byte " PAUSED  "

.include "theme_data.inc"       ; HIRES themes, frames, star tables, lookups
.include "text_panel.inc"       ; 640 bytes: styled text panel

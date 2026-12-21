; ---------------------------------------------------------------------------
; ORIC MIXED MODE LIBRARY - ca65 include
; Fixed API addresses for the library built at $5000.
; ---------------------------------------------------------------------------

MM_BASE         = $5000

MM_INIT         = $5000   ; JSR/CALL: initialise screen, panel and theme
MM_SET_HEIGHTS  = $5003   ; JSR/CALL: apply the two height bytes below
MM_LOAD_THEME   = $5006   ; JSR/CALL: reload the theme in MM_THEME_ADDR
MM_NEXT_THEME   = $5009   ; JSR/CALL: next theme
MM_PREV_THEME   = $500C   ; JSR/CALL: previous theme
MM_TOGGLE_PAUSE = $500F   ; JSR/CALL: pause/resume animation
MM_TICK         = $5012   ; JSR/CALL: advance animation and stars one step
MM_RESTORE      = $5015   ; JSR/CALL: return to plain TEXT mode

MM_HIRES_ADDR   = $5018   ; byte: HIRES height in scanlines (8..128, step 8)
MM_PANEL_ADDR   = $5019   ; byte: text panel height in rows (1..16)
MM_THEME_ADDR   = $501A   ; byte: theme number (0..THEME_COUNT-1)
MM_PAUSED_ADDR  = $501B   ; byte: 0 = running, 1 = paused

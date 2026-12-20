# Oric Mixed Mode - build a bootable TAP image with ca65/ld65.
# Requirements: cc65 (ca65, ld65) and Python 3.

CA65    ?= ca65
LD65    ?= ld65
PYTHON  ?= python3
NAME    ?= MIXEDMODE

BUILD   := build
SRC     := src
TARGET  := $(BUILD)/mixedmode
INCS    := $(SRC)/hires_data.inc $(SRC)/anim_data.inc $(SRC)/anim_defs.inc $(SRC)/text_panel.inc

.PHONY: all assets clean check dist

all: $(TARGET).tap

# Regenerate the artwork includes from tools/make_assets.py.
assets:
	$(PYTHON) tools/make_assets.py

$(TARGET).tap: $(TARGET).bin tools/mktap.py
	$(PYTHON) tools/mktap.py $(TARGET).bin $(TARGET).tap --name $(NAME) --start 0x0500

$(TARGET).bin: $(TARGET).o oric.cfg
	$(LD65) -C oric.cfg -m $(TARGET).map -Ln $(TARGET).lbl -o $@ $<

$(TARGET).o: $(SRC)/mixedmode.s $(INCS) oric.cfg
	@mkdir -p $(BUILD)
	$(CA65) -I $(SRC) -o $@ $(SRC)/mixedmode.s

# Quick sanity check of the generated binary and TAP.
check: $(TARGET).tap
	$(PYTHON) tools/check_build.py $(TARGET).tap

# Copy the ready-to-run tape to the tracked dist/ folder.
dist: $(TARGET).tap
	@mkdir -p dist
	cp $(TARGET).tap dist/mixedmode.tap

clean:
	rm -rf $(BUILD)

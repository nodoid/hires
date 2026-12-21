# Oric Mixed Mode - build a bootable TAP image with ca65/ld65.
# Requirements: cc65 (ca65, ld65) and Python 3.

CA65    ?= ca65
LD65    ?= ld65
PYTHON  ?= python3
NAME    ?= MIXEDMODE

BUILD   := build
SRC     := src
TARGET  := $(BUILD)/mixedmode
INCS    := $(SRC)/theme_defs.inc $(SRC)/theme_data.inc $(SRC)/text_panel.inc

LIB       := $(BUILD)/mixedmode_lib
LIB_SRC   := lib/mixedmode_lib.s
LIB_CFG   := lib/mixedmode_lib.cfg

ASM_EX    := $(BUILD)/asm_example
C_EX      := $(BUILD)/c_example

.PHONY: all assets clean check dist lib examples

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

# Standalone library at $5000, loaded from BASIC with CLOAD"" (no autorun).
lib: $(LIB).tap

$(LIB).tap: $(LIB).bin tools/mktap.py
	$(PYTHON) tools/mktap.py $(LIB).bin $(LIB).tap --name MMLIB --start 0x5000 --no-autorun

$(LIB).bin: $(LIB).o $(LIB_CFG)
	$(LD65) -C $(LIB_CFG) -m $(LIB).map -Ln $(LIB).lbl -o $@ $<

$(LIB).o: $(LIB_SRC) $(INCS)
	@mkdir -p $(BUILD)
	$(CA65) -I $(SRC) -I include -o $@ $(LIB_SRC)

# Source examples for assembly and C (the BASIC example is a .bas file).
examples: $(ASM_EX).tap $(C_EX).tap

$(ASM_EX).o: examples/asm_example.s include/mixedmode_lib.inc
	@mkdir -p $(BUILD)
	$(CA65) -I include -o $@ examples/asm_example.s

$(ASM_EX).bin: $(ASM_EX).o oric.cfg
	$(LD65) -C oric.cfg -m $(ASM_EX).map -Ln $(ASM_EX).lbl -o $@ $<

$(ASM_EX).tap: $(ASM_EX).bin tools/mktap.py
	$(PYTHON) tools/mktap.py $(ASM_EX).bin $(ASM_EX).tap --name MMASMEX --start 0x0500 --no-autorun

$(C_EX).tap: examples/c_example.c include/mixedmode_lib.h
	@mkdir -p $(BUILD)
	cl65 -t atmos -I include -o $@ examples/c_example.c

# Quick sanity check of the generated binary and TAP.
check: $(TARGET).tap
	$(PYTHON) tools/check_build.py $(TARGET).tap

# Copy the ready-to-run tape to the tracked dist/ folder.
dist: $(TARGET).tap
	@mkdir -p dist
	cp $(TARGET).tap dist/mixedmode.tap

clean:
	rm -rf $(BUILD)

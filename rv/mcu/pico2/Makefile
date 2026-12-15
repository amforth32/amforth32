# SPDX-License-Identifier: GPL-3.0-only
#
# Raspberry Pi Pico 2 W (RP2350), Hazard3 RISC-V core 0.
# Stage X: core in QSPI flash at 0x10000000 (XIP), written over SWD with
# the Raspberry Pi Debug Probe (make flash). See readme.md.

-include .env

AMFORTH ?= $(shell git rev-parse --show-toplevel)

TARGET = PICO2RV
TARGETS = PICO2RV
MCU_LD := ./pico2.ld
DIST_TARGET ?= rv-pico2

ASFLAGS += -march=rv32imac_zicsr_zifencei -mabi=ilp32

# FIRSTLIGHT=1 make all: startup sends 'U' forever (bring-up, config.inc)
ifdef FIRSTLIGHT
ASFLAGS += --defsym WANT_FIRSTLIGHT=1
endif

# NOPLL=1 make all: no PLLs, everything on the 12 MHz XOSC (rp2350.inc)
ifdef NOPLL
ASFLAGS += --defsym WANT_PLL=0
endif

# Board tools; override in .env
OPENOCD_DIR ?= $(AMFORTH)/toolchain/rpi-openocd-0.12.0+dev-2.3.1
OPENOCD ?= $(OPENOCD_DIR)/openocd
OPENOCD_SCRIPTS ?= $(OPENOCD_DIR)/scripts
PICOTOOL ?= picotool
GDB_PORT ?= 3333

# Included after various configuration bits are defined (importantly MCU_LD and TARGET)
include $(AMFORTH)/rv/dev/Makefile

.PRECIOUS: amforth.s

#? --- board ---
## Reboot the Pico (in BOOTSEL) into BOOTSEL on the RISC-V cores
riscv:
	$(PICOTOOL) reboot -u -c riscv

## Start OpenOCD on Hazard3 core 0 (gdb on :$(GDB_PORT)); run riscv first
ocd:
	$(OPENOCD) -s $(OPENOCD_SCRIPTS) -f interface/cmsis-dap.cfg \
		-c "adapter speed 5000" -c "set USE_CORE rv0" -f target/rp2350.cfg

# GDB load writes flash through OpenOCD's rp2xxx flash driver, whose work
# area is in RAM: reset afterwards (boot ROM -> IMAGE_DEF -> _start).
# The 4K sector after the first_boot page is erased too: warm's
# init.dp.flash looks at it and would try to erase it if old data were
# there (read-only flash: words/flash.s throws). newpico2.md RX2.
FB_NEXT = $(shell printf '0x%x' $$((0x$$($(NM) build/amforth.elf | awk '$$3=="first_boot"{print $$1}') + 4096)))
## Write build/amforth.elf (as built, no rebuild) to the QSPI flash and boot it (needs make ocd running)
flash:
	$(GDB) -batch build/amforth.elf \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' -ex 'load' \
		-ex 'monitor flash erase_address $(FB_NEXT) 0x1000' \
		-ex 'monitor reset run' -ex 'disconnect'

## Same as flash (the image is linked for the QSPI flash)
load: flash

## Connect GDB to the running core (needs make ocd running)
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target extended-remote :$(GDB_PORT)'

# Own copy of the core tests-mcu rule (core/dev/Makefile) for the RAM-only
# dictionary: tests/tests-mcu-ram.frt has no >flash. PYTHONUNBUFFERED=1:
# without it the shell output and log can stop at 8 KB (newpico2.md R5).
## Run tests-mcu-ram.frt (RAM dictionary, no >flash) through amforth-shell on hardware
tests-mcu-ram:
	$(SKIP) -I $(AMFORTH) $(AMFORTH)/tests/tests-mcu-ram.frt > ./build/tests-mcu-ram.frt
	PYTHONUNBUFFERED=1 $(AMSHELL) -I $(AMFORTH) --no-error-on-output --sym-file build/amforth.sym \
		--tee ./build/tests-mcu-ram.log ./build/tests-mcu-ram.frt
	awk -f $(AMFORTH)/tests/results-mcu.awk ./build/tests-mcu-ram.log

# --- file system area (newpico2.md stage F, filesys.md) ---
# The archive lives in the top 1M of the QSPI flash (FS_ORIGIN / FS_SIZE in
# pico2.ld) and is written from the host over SWD. FSFLASH_ADDR, not FS_ADDR:
# FS_ADDR would pull in core/dev/fs.mk, whose rules are for QEMU.
FSFLASH_ADDR := 0x10300000
FSFLASH_SIZE := 0x100000
FS_TAR ?= build/fs.tar
# Default contents (FS_FILES not given): the CYW43439 firmware files and their
# licence (from CYW_FW_DIR, git-ignored), lib/cyw.frt as cyw.frt,
# lib/pico2-gpio.frt as gpio.frt,
# lib/pico2-adc.frt as adc.frt, examples/pico2w-temp.frt as temp.frt,
# DEMO_SRC as demo.frt (what the board does at power-up; default
# lib/pico2w-demo.frt) and lib/pico2w-boot.frt as boot.frt (run at
# power-up), assembled in FS_ROOT by fs-root. First of all .pad and the
# block file blocks.fb (BLK_FB, 256 blocks; a blank one is made if there
# is none), so the blocks start on a flash page (common/blocks.md).
# make fs-flash replaces the blocks on the board with BLK_FB. Other
# contents: FS_FILES relative to FS_DIR, e.g.
#   make fs-tar FS_DIR=../../../examples FS_FILES="ascii.frt co.frt"
CYW_FW_DIR ?= $(AMFORTH)/toolchain/cyw43-firmware
CYW_FW_FILES := 43439A0.bin 43439A0_btfw.bin 43439A0_clm.bin nvram_rp2040.bin \
	LICENSE-permissive-binary-license-1.0.txt
FS_ROOT := build/fsroot
BLK_FB ?= build/blocks.fb
BLK_SIZE := 262144
# .pad: 4096 (flash page) - 2 x 512 (tar headers), so blocks.fb's data
# starts at fs.start + 0x1000
BLK_PAD := 3072
DEMO_SRC ?= $(AMFORTH)/lib/pico2w-demo.frt
ifeq ($(strip $(FS_FILES)),)
FS_DIR := $(FS_ROOT)
FS_FILES := .pad blocks.fb $(CYW_FW_FILES) cyw.frt gpio.frt adc.frt temp.frt demo.frt boot.frt
FS_PREP := fs-root
else
FS_DIR ?= .
endif
# Plain ustar, 512-byte records, no macOS metadata, neutral owner: as core/dev/fs.mk
FS_TAROPTS := --format ustar -b 1
ifeq ($(shell uname),Darwin)
FS_TARENV := COPYFILE_DISABLE=1
FS_TAROPTS += --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname root --gname root
else
FS_TAROPTS += --owner=0 --group=0
endif

## A blank block file $(BLK_FB) (256 blocks of spaces), if there is none
$(BLK_FB):
	mkdir -p $(dir $(BLK_FB))
	head -c $(BLK_SIZE) /dev/zero | LC_ALL=C tr '\0' ' ' > $(BLK_FB)

## Assemble the default file system contents in $(FS_ROOT)
fs-root: $(BLK_FB)
	@n=$$(wc -c < $(BLK_FB)); [ $$n -eq $(BLK_SIZE) ] || \
	  { echo "$(BLK_FB) is $$n bytes, not $(BLK_SIZE)"; exit 1; }
	rm -rf $(FS_ROOT)
	mkdir -p $(FS_ROOT)
	head -c $(BLK_PAD) /dev/zero | LC_ALL=C tr '\0' ' ' > $(FS_ROOT)/.pad
	cp $(BLK_FB) $(FS_ROOT)/blocks.fb
	cp $(addprefix $(CYW_FW_DIR)/,$(CYW_FW_FILES)) $(FS_ROOT)/
	cp $(AMFORTH)/lib/cyw.frt $(FS_ROOT)/cyw.frt
	cp $(AMFORTH)/lib/pico2-gpio.frt $(FS_ROOT)/gpio.frt
	cp $(AMFORTH)/lib/pico2-adc.frt $(FS_ROOT)/adc.frt
	cp $(AMFORTH)/examples/pico2w-temp.frt $(FS_ROOT)/temp.frt
	cp $(DEMO_SRC) $(FS_ROOT)/demo.frt
	cp $(AMFORTH)/lib/pico2w-boot.frt $(FS_ROOT)/boot.frt

## Build the file system archive $(FS_TAR) (default contents, or FS_FILES in FS_DIR)
fs-tar: $(FS_PREP)
	mkdir -p $(dir $(FS_TAR))
	$(FS_TARENV) tar $(FS_TAROPTS) -C $(FS_DIR) -cf $(FS_TAR) $(FS_FILES)
	tar -tvf $(FS_TAR)
	@n=$$(wc -c < $(FS_TAR)); [ $$n -le $$(($(FSFLASH_SIZE))) ] || \
	  { echo "$(FS_TAR) ($$n bytes) is larger than the area ($(FSFLASH_SIZE))"; exit 1; }

# Erases the whole area first (also old data the archive does not cover:
# the last 256 bytes of the chip held 0xEF, newpico2.md RF1), writes and
# verifies the archive, then resets. Run it from the target whose image is
# running, with that target's make ocd (GDB is only the transport).
## Erase the file system area and write $(FS_TAR) to it (needs make ocd running)
fs-flash:
	@test -f $(FS_TAR) || { echo "no $(FS_TAR): run make fs-tar first"; exit 1; }
	@s=$$($(NM) build/amforth.elf | awk '$$3=="fs.start"{print $$1}'); \
	  [ -n "$$s" ] && [ $$((0x$$s)) -eq $$(($(FSFLASH_ADDR))) ] || \
	  { echo "fs.start (0x$$s) in build/amforth.elf differs from FSFLASH_ADDR ($(FSFLASH_ADDR))"; exit 1; }
	@e=$$($(NM) build/amforth.elf | awk '$$3=="fs.end"{print $$1}'); \
	  [ -n "$$e" ] && [ $$((0x$$e)) -eq $$(($(FSFLASH_ADDR) + $(FSFLASH_SIZE))) ] || \
	  { echo "fs.end (0x$$e) in build/amforth.elf differs from FSFLASH_ADDR + FSFLASH_SIZE"; exit 1; }
	$(GDB) -batch \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' \
		-ex 'monitor flash erase_address $(FSFLASH_ADDR) $(FSFLASH_SIZE)' \
		-ex 'monitor flash write_image $(abspath $(FS_TAR)) $(FSFLASH_ADDR) bin' \
		-ex 'monitor verify_image $(abspath $(FS_TAR)) $(FSFLASH_ADDR) bin' \
		-ex 'monitor reset run' -ex 'disconnect'

# UF2 for drag and drop onto the BOOTSEL drive: the image, 0xFF over the page
# after first_boot (FB_NEXT, as make flash erases it) and the whole file system
# area (FS_TAR, then 0xFF), all with family UF2_rp2350-riscv, joined by picotool. No
# RP2350-E10 absolute block: its default address 0x10ffff00 wraps on the 4 MB
# flash to the last page of the file system area.
UF2 ?= build/pico2w-rv.uf2
UF2_rp2350-riscv := rp2350-riscv

# --- the block file alone (common/blocks.md) ---
# blocks.fb is the first file of the file system: its tar header at
# FSFLASH_ADDR + 0xE00, its data (256 blocks) at FSFLASH_ADDR + 0x1000.
# blk-get reads the data into BLK_FB; blk-flash writes BLK_FB there (the
# rest of the file system untouched). Both first check the board's header
# (name blocks.fb, size 262144), and reset the board. Run blk.flush on the
# board before them, or buffers it has not yet written overwrite the
# blocks later. Need make ocd running.
BLK_OFF := $(shell printf '0x%x' $$(($(FSFLASH_ADDR) - 0x10000000)))
BLK_HOFF := $(shell printf '0x%x' $$(($(BLK_OFF) + 0xE00)))
BLK_DOFF := $(shell printf '0x%x' $$(($(BLK_OFF) + 0x1000)))
BLK_ADDR := $(shell printf '0x%x' $$(($(FSFLASH_ADDR) + 0x1000)))
BLK_HDR := build/blk-hdr.bin
BLK_GDB = $(GDB) -batch -ex 'target extended-remote :$(GDB_PORT)'

define BLK_CHECK
	mkdir -p build
	$(BLK_GDB) -ex 'monitor reset halt' \
		-ex 'monitor flash read_bank 0 $(abspath $(BLK_HDR)) $(BLK_HOFF) 512' -ex 'disconnect'
	@[ "$$(head -c 10 $(BLK_HDR) | tr -d '\0')" = "blocks.fb" ] && \
	  [ "$$(dd if=$(BLK_HDR) bs=1 skip=124 count=11 2>/dev/null)" = "00001000000" ] || \
	  { echo "the board has no blocks.fb of 262144 bytes first in its file system"; \
	    $(BLK_GDB) -ex 'monitor reset run' -ex 'disconnect'; exit 1; }
endef

## Read the board's blocks.fb into $(BLK_FB) (needs make ocd running)
blk-get:
	$(BLK_CHECK)
	mkdir -p $(dir $(BLK_FB))
	$(BLK_GDB) -ex 'monitor flash read_bank 0 $(abspath $(BLK_FB)) $(BLK_DOFF) 0x40000' \
		-ex 'monitor reset run' -ex 'disconnect'
	@n=$$(wc -c < $(BLK_FB)); [ $$n -eq $(BLK_SIZE) ] || \
	  { echo "$(BLK_FB) is $$n bytes, not $(BLK_SIZE)"; exit 1; }

## Write $(BLK_FB) over the board's blocks.fb (needs make ocd running; blk.flush first)
blk-flash:
	@test -f $(BLK_FB) || { echo "no $(BLK_FB)"; exit 1; }
	@n=$$(wc -c < $(BLK_FB)); [ $$n -eq $(BLK_SIZE) ] || \
	  { echo "$(BLK_FB) is $$n bytes, not $(BLK_SIZE)"; exit 1; }
	$(BLK_CHECK)
	$(BLK_GDB) -ex 'monitor flash erase_address $(BLK_ADDR) 0x40000' \
		-ex 'monitor flash write_image $(abspath $(BLK_FB)) $(BLK_ADDR) bin' \
		-ex 'monitor verify_image $(abspath $(BLK_FB)) $(BLK_ADDR) bin' \
		-ex 'monitor reset run' -ex 'disconnect'

## Build $(UF2): image, first-boot page erased, file system (drag and drop)
uf2: fs-tar
	@test -f build/amforth.bin || { echo "no build/amforth.bin: run make all first"; exit 1; }
	@e=$$(( 0x10000000 + $$(wc -c < build/amforth.bin) )); [ $$e -le $$(($(FB_NEXT))) ] || \
	  { echo "image end ($$e) overlaps the page at $(FB_NEXT)"; exit 1; }
	head -c 4096 /dev/zero | LC_ALL=C tr '\000' '\377' > build/uf2-fb.bin
	{ cat $(FS_TAR); head -c $$(( $(FSFLASH_SIZE) - $$(wc -c < $(FS_TAR)) )) /dev/zero | \
	  LC_ALL=C tr '\000' '\377'; } > build/uf2-fs.bin
	$(PICOTOOL) uf2 convert build/amforth.bin -t bin build/uf2-core.uf2 -o 0x10000000 --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert build/uf2-fb.bin -t bin build/uf2-fb.uf2 -o $(FB_NEXT) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert build/uf2-fs.bin -t bin build/uf2-fs.uf2 -o $(FSFLASH_ADDR) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 combine build/uf2-core.uf2 build/uf2-fb.uf2 build/uf2-tmp.uf2
	$(PICOTOOL) uf2 combine build/uf2-tmp.uf2 build/uf2-fs.uf2 $(UF2)
	@ls -l $(UF2)

.PHONY: fs-root fs-tar fs-flash uf2

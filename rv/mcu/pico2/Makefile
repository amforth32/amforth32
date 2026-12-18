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

# --- file system (common/fat.md) ---
# The Pico 2 file system is the FAT, the top 1M of the QSPI flash (FAT_ORIGIN
# / FAT_SIZE in pico2.ld): make fs-img builds an image of the default
# contents, make fs-flash writes it over the probe, make uf2 carries it.
# No tar area (F9 step 5). FATFLASH_ADDR, not FS_ADDR: FS_ADDR would pull in
# core/dev/fs.mk, whose rules are for QEMU.
FATFLASH_ADDR := 0x10300000
FATFLASH_SIZE := 0x100000
# Default contents: the CYW43439 firmware files and their licence (from
# CYW_FW_DIR, git-ignored), lib/pico2/cyw.frt as cyw.frt, lib/pico2/pico2-gpio.frt as
# gpio.frt, lib/pico2/pico2-adc.frt as adc.frt, examples/pico2/pico2w-temp.frt as
# temp.frt, lib/pico2/pio.frt as pio.frt, lib/pico2/pico2-dma.frt as dma.frt,
# lib/pico2/cyw-pio.frt as cyw-pio.frt (the PIO libraries: not loaded at boot),
# lib/fe.frt as fe.frt (the file editor: not loaded at boot),
# DEMO_SRC as demo.frt (what the board does at power-up; default
# lib/pico2/pico2w-demo-lite.frt, the LED; with Bluetooth, temperature and Wi-Fi:
# lib/pico2/pico2w-demo-full.frt) and lib/pico2/pico2w-boot.frt as boot.frt (run at
# power-up), assembled in FS_ROOT by fs-root. Other contents: FAT_DIR, below.
CYW_FW_DIR ?= $(AMFORTH)/toolchain/cyw43-firmware
CYW_FW_FILES := 43439A0.bin 43439A0_btfw.bin 43439A0_clm.bin nvram_rp2040.bin \
	LICENSE-permissive-binary-license-1.0.txt
FS_ROOT := build/fsroot
DEMO_SRC ?= $(AMFORTH)/lib/pico2/pico2w-demo-lite.frt

## Assemble the default file system contents in $(FS_ROOT)
fs-root:
	rm -rf $(FS_ROOT)
	mkdir -p $(FS_ROOT)
	cp $(addprefix $(CYW_FW_DIR)/,$(CYW_FW_FILES)) $(FS_ROOT)/
	cp $(AMFORTH)/lib/pico2/cyw.frt $(FS_ROOT)/cyw.frt
	cp $(AMFORTH)/lib/pico2/pico2-gpio.frt $(FS_ROOT)/gpio.frt
	cp $(AMFORTH)/lib/pico2/pico2-adc.frt $(FS_ROOT)/adc.frt
	cp $(AMFORTH)/examples/pico2/pico2w-temp.frt $(FS_ROOT)/temp.frt
	cp $(AMFORTH)/lib/pico2/pio.frt $(FS_ROOT)/pio.frt
	cp $(AMFORTH)/lib/pico2/pico2-dma.frt $(FS_ROOT)/dma.frt
	cp $(AMFORTH)/lib/pico2/cyw-pio.frt $(FS_ROOT)/cyw-pio.frt
	cp $(AMFORTH)/lib/fe.frt $(FS_ROOT)/fe.frt
	cp $(DEMO_SRC) $(FS_ROOT)/demo.frt
	cp $(AMFORTH)/lib/pico2/pico2w-boot.frt $(FS_ROOT)/boot.frt

# --- the FAT area (common/fat.md) ---
# FAT12 in 4K sectors: boot sector, journal, journal flag (3 reserved), one
# FAT, the root directory (128 entries), then the data clusters (1M: 251). Images are made
# and read on the host with mtools (MTOOLS: the directory holding mformat,
# mcopy ...; empty: on PATH). fat-img (fs-img): an image of the files in
# FAT_DIR (not given: the default contents, fs-root; FAT_DIR= empty: an
# empty FAT); fat-flash (fs-flash) writes FAT_IMG to the board, fat-get reads the
# board's FAT area into FAT_GET. The FAT words find no valid FAT in an
# erased area until fat.format. All need make ocd running, and check
# fat.start / fat.end in build/amforth.elf first.
MTOOLS ?=
MT = $(if $(strip $(MTOOLS)),$(MTOOLS)/,)
FAT_IMG ?= build/fat.img
FAT_GET ?= build/fat-get.img
ifeq ($(origin FAT_DIR),undefined)
FAT_DIR := $(FS_ROOT)
FAT_PREP := fs-root
endif
# sectors of 4K (one flash page) in the area; the FAT words derive the
# same from fat.start .. fat.end
FAT_SECS := $(shell echo $$(($(FATFLASH_SIZE) / 4096)))
FAT_MFORMAT := -C -T $(FAT_SECS) -h 1 -s $(FAT_SECS) -M 4096 -c 1 -R 3 -d 1 -r 1
FAT_OFF := $(shell printf '0x%x' $$(($(FATFLASH_ADDR) - 0x10000000)))

define FAT_CHECK
	@s=$$($(NM) build/amforth.elf | awk '$$3=="fat.start"{print $$1}'); \
	  [ -n "$$s" ] && [ $$((0x$$s)) -eq $$(($(FATFLASH_ADDR))) ] || \
	  { echo "fat.start (0x$$s) in build/amforth.elf differs from FATFLASH_ADDR ($(FATFLASH_ADDR))"; exit 1; }
	@e=$$($(NM) build/amforth.elf | awk '$$3=="fat.end"{print $$1}'); \
	  [ -n "$$e" ] && [ $$((0x$$e)) -eq $$(($(FATFLASH_ADDR) + $(FATFLASH_SIZE))) ] || \
	  { echo "fat.end (0x$$e) in build/amforth.elf differs from FATFLASH_ADDR + FATFLASH_SIZE"; exit 1; }
endef

## Erase the FAT area (needs make ocd running)
fat-erase:
	$(FAT_CHECK)
	$(GDB) -batch \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' \
		-ex 'monitor flash erase_address $(FATFLASH_ADDR) $(FATFLASH_SIZE)' \
		-ex 'monitor reset run' -ex 'disconnect'

## Make $(FAT_IMG): an empty FAT, then the files in FAT_DIR (default contents; mtools)
fat-img: $(FAT_PREP)
	mkdir -p $(dir $(FAT_IMG))
	rm -f $(FAT_IMG)
	$(MT)mformat -i $(FAT_IMG) $(FAT_MFORMAT) ::
	$(if $(strip $(FAT_DIR)),$(MT)mcopy -i $(FAT_IMG) $(FAT_DIR)/* ::)
	$(MT)mdir -i $(FAT_IMG) ::
	@n=$$(wc -c < $(FAT_IMG)); [ $$n -eq $$(($(FATFLASH_SIZE))) ] || \
	  { echo "$(FAT_IMG) is $$n bytes, not $(FATFLASH_SIZE)"; exit 1; }

## Write $(FAT_IMG) over the board's FAT area (needs make ocd running)
fat-flash:
	@test -f $(FAT_IMG) || { echo "no $(FAT_IMG): run make fs-img first"; exit 1; }
	$(FAT_CHECK)
	$(GDB) -batch \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' \
		-ex 'monitor flash erase_address $(FATFLASH_ADDR) $(FATFLASH_SIZE)' \
		-ex 'monitor flash write_image $(abspath $(FAT_IMG)) $(FATFLASH_ADDR) bin' \
		-ex 'monitor verify_image $(abspath $(FAT_IMG)) $(FATFLASH_ADDR) bin' \
		-ex 'monitor reset run' -ex 'disconnect'

## Make the file system image $(FAT_IMG) (the FAT, default contents): fat-img
fs-img: fat-img

## Write $(FAT_IMG) to the board's FAT area (needs make ocd running): fat-flash
fs-flash: fat-flash

## Read the board's FAT area into $(FAT_GET) and list it (needs make ocd running)
fat-get:
	$(FAT_CHECK)
	mkdir -p $(dir $(FAT_GET))
	$(GDB) -batch \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' \
		-ex 'monitor flash read_bank 0 $(abspath $(FAT_GET)) $(FAT_OFF) $(FATFLASH_SIZE)' \
		-ex 'monitor reset run' -ex 'disconnect'
	-$(MT)minfo -i $(FAT_GET) :: | grep -E "sector size|reserved|fats|root dir|small size|disk type"
	-$(MT)mdir -i $(FAT_GET) ::

# UF2 for drag and drop onto the BOOTSEL drive: the image, 0xFF over the page
# after first_boot (FB_NEXT, as make flash erases it) and the FAT area
# (FAT_IMG, the default contents: a board boots from the FAT), all with family
# UF2_rp2350-riscv, joined by picotool. No RP2350-E10 absolute
# block: its default address 0x10ffff00 wraps on the 4 MB flash to the last
# page of the flash (the FAT area).
UF2 ?= build/pico2w-rv.uf2
UF2_rp2350-riscv := rp2350-riscv

## Build $(UF2): image, first-boot page erased, the FAT (drag and drop)
uf2: fat-img
	@test -f build/amforth.bin || { echo "no build/amforth.bin: run make all first"; exit 1; }
	@e=$$(( 0x10000000 + $$(wc -c < build/amforth.bin) )); [ $$e -le $$(($(FB_NEXT))) ] || \
	  { echo "image end ($$e) overlaps the page at $(FB_NEXT)"; exit 1; }
	head -c 4096 /dev/zero | LC_ALL=C tr '\000' '\377' > build/uf2-fb.bin
	$(PICOTOOL) uf2 convert build/amforth.bin -t bin build/uf2-core.uf2 -o 0x10000000 --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert build/uf2-fb.bin -t bin build/uf2-fb.uf2 -o $(FB_NEXT) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert $(FAT_IMG) -t bin build/uf2-fs.uf2 -o $(FATFLASH_ADDR) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 combine build/uf2-core.uf2 build/uf2-fb.uf2 build/uf2-tmp.uf2
	$(PICOTOOL) uf2 combine build/uf2-tmp.uf2 build/uf2-fs.uf2 $(UF2)
	@ls -l $(UF2)

# UF2 read back from a board (after boot>flash, say), so another board starts
# as this one does: the board's image, first-boot page and flash dictionary
# (to the last page in use, then one erased page), the pvalue arenas
# (PVFLASH_ORIGIN in build/amforth.elf, 8K) and the FAT area, each range
# whole (tools/uf2-board.py). The flash dictionary holds RAM addresses: the
# UF2 belongs to the image running on that board. Resets the board.
UF2_BOARD ?= build/pico2w-rv-board.uf2
PV_ADDR = $(shell printf '0x%x' 0x$$($(NM) build/amforth.elf | awk '$$3=="PVFLASH_ORIGIN"{print $$1}'))
BOARD_LEN = $(shell printf '0x%x' $$(($(FATFLASH_ADDR) + $(FATFLASH_SIZE) - 0x10000000)))

## Read the board back into $(UF2_BOARD): image, flash dictionary, pvalues, FAT (needs make ocd running)
uf2-board:
	$(FAT_CHECK)
	mkdir -p build/uf2-board
	$(GDB) -batch \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' \
		-ex 'monitor flash read_bank 0 $(abspath build/uf2-board/board.bin) 0 $(BOARD_LEN)' \
		-ex 'monitor reset run' -ex 'disconnect'
	python3 $(AMFORTH)/tools/uf2-board.py build/uf2-board/board.bin \
		$$(($(PV_ADDR) - 0x10000000)) $$(($(FATFLASH_ADDR) - 0x10000000)) build/uf2-board
	$(PICOTOOL) uf2 convert build/uf2-board/core.bin -t bin build/uf2-board/core.uf2 -o 0x10000000 --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert build/uf2-board/pv.bin -t bin build/uf2-board/pv.uf2 -o $(PV_ADDR) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 convert build/uf2-board/fat.bin -t bin build/uf2-board/fat.uf2 -o $(FATFLASH_ADDR) --family $(UF2_rp2350-riscv)
	$(PICOTOOL) uf2 combine build/uf2-board/core.uf2 build/uf2-board/pv.uf2 build/uf2-board/tmp.uf2
	$(PICOTOOL) uf2 combine build/uf2-board/tmp.uf2 build/uf2-board/fat.uf2 $(UF2_BOARD)
	@ls -l $(UF2_BOARD)

.PHONY: fs-root fat-erase fat-img fat-flash fat-get fs-img fs-flash uf2 uf2-board

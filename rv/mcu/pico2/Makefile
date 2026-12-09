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

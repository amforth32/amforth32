# SPDX-License-Identifier: GPL-3.0-only
#
# Raspberry Pi Pico 2 W (RP2350), Hazard3 RISC-V core 0.
# Stage 1: image in SRAM at 0x20000000, loaded over SWD with the
# Raspberry Pi Debug Probe. See readme.md.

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

## Load build/amforth.elf (as built, no rebuild) into SRAM and run it (needs make ocd running)
load:
	$(GDB) -batch build/amforth.elf \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor halt' -ex 'load' \
		-ex 'monitor resume' -ex 'disconnect'

## Connect GDB to the running core (needs make ocd running)
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target extended-remote :$(GDB_PORT)'

# SPDX-License-Identifier: GPL-3.0-only
#
# Raspberry Pi Pico 2 W (RP2350), Arm Cortex-M33 core 0.
# Stage 1: image in SRAM at 0x20000000, loaded over SWD with the
# Raspberry Pi Debug Probe. See readme.md.

-include .env

AMFORTH ?= $(shell git rev-parse --show-toplevel)

TARGET = PICO2ARM
TARGETS = PICO2ARM
MCU_LD := ./pico2.ld
DIST_TARGET ?= arm-pico2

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
include $(AMFORTH)/arm/dev/Makefile

#? --- board ---
## Reboot the Pico (in BOOTSEL) into BOOTSEL on the Arm cores
arm:
	$(PICOTOOL) reboot -u -c arm

## Start OpenOCD on Cortex-M33 core 0 (gdb on :$(GDB_PORT)); run arm first
ocd:
	$(OPENOCD) -s $(OPENOCD_SCRIPTS) -f interface/cmsis-dap.cfg \
		-c "adapter speed 5000" -f target/rp2350.cfg

## Load build/amforth.elf (as built, no rebuild) into SRAM and run it (needs make ocd running)
# reset halt first: loading over the halted BOOTSEL boot ROM and resuming
# never reaches _start (HardFault in the boot ROM).
load:
	$(GDB) -batch build/amforth.elf \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' -ex 'flushregs' -ex 'load' \
		-ex 'monitor resume' -ex 'disconnect'

## Connect GDB to the running core (needs make ocd running)
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target extended-remote :$(GDB_PORT)'

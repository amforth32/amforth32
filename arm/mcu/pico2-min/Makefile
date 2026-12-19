# Minimal Pico 2 (ARM) image: the base for transpile sessions (readme.md).
# The pico2 build without the USB console and boot.frt; console on the UART.
# Same memory layout as arm/mcu/pico2 (its pico2.ld): flashing this replaces
# the pico2 image; the FAT (FATFLASH) is kept.

-include .env

AMFORTH ?= $(shell git rev-parse --show-toplevel)

TARGET = PICO2ARM
TARGETS = PICO2ARM

MCU_LD := ../pico2/pico2.ld
DIST_TARGET ?= arm-pico2-min

OPENOCD_DIR ?= $(AMFORTH)/toolchain/rpi-openocd-0.12.0+dev-2.3.1
OPENOCD ?= $(OPENOCD_DIR)/openocd
OPENOCD_SCRIPTS ?= $(OPENOCD_DIR)/scripts
GDB_PORT ?= 3333

include $(AMFORTH)/arm/dev/Makefile

## Start OpenOCD for the debug probe (keep it running for flash and gdb)
ocd:
	$(OPENOCD) -s $(OPENOCD_SCRIPTS) -f interface/cmsis-dap.cfg \
		-c "adapter speed 5000" -f target/rp2350.cfg

FB_NEXT = $(shell printf '0x%x' $$((0x$$($(NM) build/amforth.elf | awk '$$3=="first_boot"{print $$1}') + 4096)))

## Write build/amforth.elf to the board over SWD (OpenOCD must be running)
flash:
	$(GDB) -batch build/amforth.elf \
		-ex 'target extended-remote :$(GDB_PORT)' \
		-ex 'monitor reset halt' -ex 'load' \
		-ex 'monitor flash erase_address $(FB_NEXT) 0x1000' \
		-ex 'monitor reset run' -ex 'disconnect'

## Connect gdb to OpenOCD
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target extended-remote :$(GDB_PORT)'

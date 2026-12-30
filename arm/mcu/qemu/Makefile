-include .env
# the image built (build/layout, written by make all): stdio, test ... run
# it; TARGET on the make line or in the environment still wins
-include build/layout
TARGET ?= $(or $(IMAGE_TARGET),MPS2)
TARGETS = VIRT MPS2 AN521

ifeq ($(strip $(TARGET)), VIRT)
DIST_TARGET ?= arm-qemu-virt
MCU_LD ?= virt.ld
QEMU := qemu-system-arm -M virt -cpu cortex-a15 -m 1M -kernel build/amforth.elf
else ifeq ($(strip $(TARGET)), MPS2)
DIST_TARGET ?= arm-qemu-mps2
MCU_LD ?= mps2.ld
# File system: QEMU loads build/fs.tar at FS_ADDR, equal to FS_ORIGIN in mps2.ld
# (make all checks it). Setting FS_ADDR includes the rules in core/dev/fs.mk
# (filesys.md section 5d); VIRT has no file system area.
FS_ADDR := 0x00040000
QEMU = qemu-system-arm -M mps2-an386 -kernel build/amforth.elf $(FS_LOADER)
else ifeq ($(strip $(TARGET)), AN521)
# two Cortex-M33, TrustZone, booting Secure (an521.ld); HARTN=2: both
DIST_TARGET ?= arm-qemu-an521
MCU_LD ?= an521.ld
# an image with both cores (build/layout, RUN_HARTN): one host thread
# each, as rv/mcu/qemu
comma := ,
QEMU_MT = $(if $(RUN_MULTI),-accel tcg$(comma)thread=multi)
QEMU = qemu-system-arm -M mps2-an521 $(QEMU_MT) -kernel build/amforth.elf
# the code runs from SSRAM behind the MPCs, I/O to QEMU: slower than the
# an386; the suite takes about 40 s (core default 30 s), with HARTN=2
# about 41 s
TIMEOUT ?= $(if $(RUN_MULTI),90s,60s)
else
$(error Unknown TARGET '$(TARGET)')
endif

LANG=C
AMFORTH ?= $(shell git rev-parse --show-toplevel)

# Included after various configuration bits are defined (importantly MCU_LD)
include $(AMFORTH)/arm/dev/Makefile
include $(AMFORTH)/core/dev/shell-socket.mk

#? --- builds: then stdio, test ... run the image built ---
## Build for one core: the mps2-an386, 4 tasks
single:
	$(MAKE) all TARGET=MPS2 HARTN= TASKNH=

## Build for two cores: the mps2-an521, 4 tasks each
multi:
	$(MAKE) all TARGET=AN521 HARTN=2 TASKNH=4

.PHONY: single multi

#? --- connections ---
# -nographic is incompatible with -serial stdio as the monitor takes over the serial device
## Start AmForth under QEMU with operator uart connected to stdio
stdio:
	$(QEMU) -display none -serial stdio $(ARGS)

# Use this when you want more powerful terminal emulator than the very basic stdio.
# The pty device is printed after start, connect to it with a terminal emulator,
# e.g.: tio --map=ODELBS /dev/ttys019	// ODELBS fixes backspace behavior
## Start AmForth under QEMU with operator uart connected to a pty
pty:
	$(QEMU) -nographic -serial pty $(ARGS)
#	Following was an attempt to predefine the device filename
#	Unsuccessful so far: Failed to create PTY symlink: Operation not permitted
#	$(QEMU) -chardev pty,path=/dev/stellaris,id=stellaris -serial chardev:stellaris

# Add -S if you want QEMU to not start the quest.
## Like pty but allows GDB to attach to it (-s).
debug:
	$(QEMU) -nographic -serial pty -s $(ARGS)

## Connect GDB to running amforth (must be running with -s, see debug)
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target remote :1234' \
		-ex "source tui-full.gdb"

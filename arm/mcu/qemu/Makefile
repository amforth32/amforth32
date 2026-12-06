-include .env
TARGET ?= MPS2
TARGETS = VIRT MPS2

ifeq ($(strip $(TARGET)), VIRT)
DIST_TARGET ?= arm-qemu-virt
MCU_LD ?= virt.ld
QEMU := qemu-system-arm -M virt -cpu cortex-a15 -m 1M -kernel build/amforth.elf
else ifeq ($(strip $(TARGET)), MPS2)
DIST_TARGET ?= arm-qemu-mps2
MCU_LD ?= mps2.ld
# File system area: RAM at FS_ADDR (FS_ORIGIN in mps2.ld, keep them equal)
FS_ADDR := 0x00040000
QEMU = qemu-system-arm -M mps2-an386 -kernel build/amforth.elf $(FS_LOADER)
else
$(error Unknown TARGET '$(TARGET)')
endif

LANG=C
AMFORTH ?= $(shell git rev-parse --show-toplevel)

# Included after various configuration bits are defined (importantly MCU_LD)
include $(AMFORTH)/arm/dev/Makefile

#? --- file system (filesys.md) ---
# Only MPS2 has a file system area (FS_ADDR above). If FS_TAR exists, QEMU
# copies it there at start; otherwise the area is empty (zeros).
FS_TAR ?= build/fs.tar
comma := ,
FS_LOADER = $(if $(FS_ADDR),$(if $(wildcard $(FS_TAR)),-device loader$(comma)file=$(FS_TAR)$(comma)addr=$(FS_ADDR)$(comma)force-raw=on))
FS_NEED_AREA = @test -n "$(FS_ADDR)" || { echo "TARGET=$(TARGET) has no file system area"; exit 1; }
# Files to archive with `make fs`, e.g. make fs FS_FILES="hello.txt lib/foo.frt"
FS_FILES ?=
# Plain ustar, 512-byte records, no macOS metadata, neutral owner (filesys.md section 2)
FS_TAROPTS := --format ustar -b 1
ifeq ($(shell uname),Darwin)
FS_TARENV := COPYFILE_DISABLE=1
FS_TAROPTS += --no-mac-metadata --no-xattrs --uid 0 --gid 0 --uname root --gname root
else
FS_TAROPTS += --owner=0 --group=0
endif

## Build the file system archive $(FS_TAR) from FS_FILES
fs:
	@test -n "$(FS_FILES)" || { echo "FS_FILES is empty"; exit 1; }
	mkdir -p $(dir $(FS_TAR))
	$(FS_TARENV) tar $(FS_TAROPTS) -cf $(FS_TAR) $(FS_FILES)
	tar -tvf $(FS_TAR)

## Remove the file system archive (QEMU then starts with an empty area)
fs-clean:
	rm -f $(FS_TAR)

## Run lib/fs.frt tests (MPS2): builds a test archive, loads lib/fs.frt, runs tests/fs.fr
fs-test: TIMEOUT ?= 5s
fs-test:
	$(FS_NEED_AREA)
	rm -rf build/fstest && mkdir -p build/fstest
	cd build/fstest && printf 'hello from flash\n' > hello.txt && : > empty.bin \
	  && head -c 511 /dev/zero | tr '\0' a > s511 && head -c 512 /dev/zero | tr '\0' b > s512 \
	  && head -c 513 /dev/zero | tr '\0' c > s513 && printf 'hidden' > .hidden
	cd build/fstest && $(FS_TARENV) tar $(FS_TAROPTS) -cf ../fstest.tar hello.txt empty.bin s511 s512 s513 .hidden
	rm -rf build/fstest
	$(MAKE) test FS_TAR=build/fstest.tar TEST=fs TIMEOUT=$(TIMEOUT) \
	  TESTER="$(AMFORTH)/tests/tester.frt $(AMFORTH)/lib/fs.frt"

# lib/fs.frt is sent first, then the terminal's input, through cat.
# The terminal is put in character mode without local echo (AmForth echoes
# and edits the line itself), keeping Ctrl-C to quit; its settings are
# restored on exit. QEMU's output goes through a pipe too: QEMU makes its
# stdio non-blocking, which on the shared terminal broke the input cat.
# macOS terminals show a key icon while echo is off (password indicator).
# With rlwrap installed it is used instead: line editing and history.
## Like stdio, with lib/fs.frt loaded first (MPS2; $(FS_TAR) in the area if present); uses rlwrap if installed
stdio-fs:
	$(FS_NEED_AREA)
ifneq ($(shell command -v rlwrap),)
	@rlwrap sh -c '{ cat $(AMFORTH)/lib/fs.frt; cat -u; } | $(QEMU) -display none -serial stdio $(ARGS) | cat -u'
else
	@old=$$(stty -g 2>/dev/null); \
	trap '[ -n "$$old" ] && stty "$$old"' EXIT INT TERM; \
	stty -icanon -echo 2>/dev/null; \
	{ cat $(AMFORTH)/lib/fs.frt; cat -u; } | $(QEMU) -display none -serial stdio $(ARGS) | cat -u
endif

.PHONY: fs fs-clean fs-test stdio-fs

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

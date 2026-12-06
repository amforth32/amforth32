# SPDX-License-Identifier: GPL-3.0-only

-include .env

AMFORTH ?= $(shell git rev-parse --show-toplevel)

QEMU_RV32 ?= qemu-system-riscv32 

# Default target to build
TARGET = RVQEMU
TARGETS = RVQEMU
MCU_LD := ./qemu.ld
DIST_TARGET ?= rv-qemu-virt

ASFLAGS += -march=rv32imac_zicsr_zifencei -mabi=ilp32

# Included after various configuration bits are defined (importantly MCU_LD and TARGET)
include $(AMFORTH)/rv/dev/Makefile

.PRECIOUS: amforth.s

#? --- QEM ---
# QEMU := $(QEMU_RV32) -M virt -bios none -kernel build/amforth.elf

# This is quite different from the -kernel option, which will for the RV 'virt' jump to
# 0x8000_0000 no matter what ENTRY() has in the linker file. The cpu-num=0 sets the PC
# to the value indicated by ENTRY(), which is much more suitable our needs.
# The alternative option line gives a hint as to how to set the PC to an absolute address at boot time.
QEMU = $(QEMU_RV32) -M virt -bios none -device loader,file=build/amforth.elf,cpu-num=0 $(FS_LOADER)
#        -device loader,addr=0x20000000,cpu-num=0

# The above is really slow when the memory regions are far apart, supposedly due to a slow generic ELF loader
# that is zeroing out a lot of empty memory in an inefficient way. The workaround is to load the bin file instead,
# which bypasses the ELF loading semantics. Note that it is important to set the loading address correctly,
# it needs to match the start of the FLASH memory region!
# QEMU := $(QEMU_RV32) -M virt -bios none -device loader,file=build/amforth.bin,addr=0x20010000,cpu-num=0

#? --- file system (filesys.md) ---
# The file system area is RAM at FS_ADDR (FS_ORIGIN in qemu.ld, keep them equal).
# If FS_TAR exists, QEMU copies it there at start; otherwise the area is empty (zeros).
FS_ADDR := 0x80080000
FS_TAR ?= build/fs.tar
comma := ,
FS_LOADER = $(if $(wildcard $(FS_TAR)),-device loader$(comma)file=$(FS_TAR)$(comma)addr=$(FS_ADDR)$(comma)force-raw=on)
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

## Run lib/fs.frt tests: builds a test archive, loads lib/fs.frt, runs tests/fs.fr
fs-test: TIMEOUT ?= 5s
fs-test:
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
# stdio non-blocking, which on the shared terminal broke the input cat
# ("Resource temporarily unavailable").
# macOS terminals show a key icon while echo is off (password indicator).
# With rlwrap installed it is used instead: line editing and history, the
# terminal is left to rlwrap (no stty), and a line is sent on Enter.
## Like stdio, with lib/fs.frt loaded first (and $(FS_TAR) in the area if present); uses rlwrap if installed
stdio-fs:
ifneq ($(shell command -v rlwrap),)
	@rlwrap sh -c '{ cat $(AMFORTH)/lib/fs.frt; cat -u; } | $(QEMU) -display none -serial stdio | cat -u'
else
	@old=$$(stty -g 2>/dev/null); \
	trap '[ -n "$$old" ] && stty "$$old"' EXIT INT TERM; \
	stty -icanon -echo 2>/dev/null; \
	{ cat $(AMFORTH)/lib/fs.frt; cat -u; } | $(QEMU) -display none -serial stdio | cat -u
endif

.PHONY: fs fs-clean fs-test stdio-fs

#? --- connections ---
## Start AmForth under QEMU with operator uart connected to stdio
stdio:
	$(QEMU) -display none -serial stdio

## Start AmForth under QEMU with operator uart connected to a pty
pty:
	$(QEMU) -nographic -serial pty

# Add -S if you want QEMU to not start the quest.
## Like pty but allows GDB to attach to it (-s).
debug:
	$(QEMU) -nographic -serial pty -s

## Connect GDB to amforth running on QEMU (must be running with -s, see debug)
gdb:
	$(GDBPY) build/amforth.elf --quiet \
		-ex 'target remote :1234' \
		-ex "source tui-full.gdb"

## Serve AmForth on :4444 (make nc|socshell for client) - logs to /tmp/serial.log
socket:
	$(QEMU) -display none \
    -chardev socket,id=sock0,host=127.0.0.1,port=4444,server=on,wait=on,logfile=/tmp/serial.log \
    -serial chardev:sock0        

## Serve AmForth on :4444 with debug on :1234 - logs to /tmp/serial.log
socbug:
	$(QEMU) -display none \
    -chardev socket,id=sock0,host=127.0.0.1,port=4444,server=on,wait=on,logfile=/tmp/serial.log \
    -serial chardev:sock0 -s

## rlwrap nc client connecting to :4444
nc:
	rlwrap nc localhost 4444

## socket-shell as client connecting to :4444
socshell:                                                                                                   
	$(AMFORTH)/tools/socket-shell.py --no-error-on-output -i --ignore-error

read-elf:                                                                                                     
	$(TC_DIR)/bin/$(CROSS)readelf -h build/amforth.elf

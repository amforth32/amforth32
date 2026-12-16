# core/dev/fs.mk: file system make rules (filesys.md section 5d).
# Included by core/dev/Makefile only when the target Makefile sets FS_ADDR,
# the address QEMU loads the archive at: equal to FS_ORIGIN in the target's
# linker script (fs-check enforces it). Without FS_ADDR none of this exists.

#? --- file system (filesys.md) ---
# If FS_TAR exists, QEMU copies it to FS_ADDR at start; otherwise the area
# is empty (zeros).
FS_TAR ?= build/fs.tar
FS_COMMA := ,
FS_LOADER = $(if $(wildcard $(FS_TAR)),-device loader$(FS_COMMA)file=$(FS_TAR)$(FS_COMMA)addr=$(FS_ADDR)$(FS_COMMA)force-raw=on)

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

# FS_ADDR must equal fs.start in the built image (the linker's value from
# FS_ORIGIN). Reads the ELF, compares as numbers (0x00040000 = 0x40000).
# A recipe macro, not only a prerequisite: build/amforth.elf is remade on
# every make run (buildinfo is .PHONY), so fs-test and stdio-fs check the
# existing image instead of depending on it.
FS_CHECK = @test -f build/amforth.elf || { echo "no build/amforth.elf: run make all first"; exit 1; }; \
	s=$$($(NM) build/amforth.elf | awk '$$3=="fs.start"{print $$1}'); \
	{ test -n "$$s" && [ $$((0x$$s)) -ne 0 ]; } || \
	  { echo "FS_ADDR is set but the linker script has no file system area"; exit 1; }; \
	[ $$(($(FS_ADDR))) -eq $$((0x$$s)) ] || \
	  { echo "FS_ADDR ($(FS_ADDR)) differs from fs.start (0x$$s) in the image"; exit 1; }

## Check FS_ADDR equals fs.start in the built image (part of every build)
fs-check: build/amforth.elf
	$(FS_CHECK)

all: fs-check

## Build the file system archive $(FS_TAR) from FS_FILES
fs:
	@test -n "$(FS_FILES)" || { echo "FS_FILES is empty"; exit 1; }
	mkdir -p $(dir $(FS_TAR))
	$(FS_TARENV) tar $(FS_TAROPTS) -cf $(FS_TAR) $(FS_FILES)
	tar -tvf $(FS_TAR)

## Remove the file system archive (QEMU then starts with an empty area)
fs-clean:
	rm -f $(FS_TAR)

# Time allowed for fs-test (QEMU never exits, so a run lasts this long).
# Independent of TIMEOUT for make tests / make test: make fs-test FS_TIMEOUT=20s
FS_TIMEOUT ?= 20s

## Run lib/fs.frt + lib/fs-tar.frt tests: builds a test archive, loads both, runs tests/fs.fr
fs-test:
	$(FS_CHECK)
	rm -rf build/fstest && mkdir -p build/fstest
	cd build/fstest && printf 'hello from flash\n' > hello.txt && : > empty.bin \
	  && head -c 511 /dev/zero | tr '\0' a > s511 && head -c 512 /dev/zero | tr '\0' b > s512 \
	  && head -c 513 /dev/zero | tr '\0' c > s513 && printf 'hidden' > .hidden
	cd build/fstest && $(FS_TARENV) tar $(FS_TAROPTS) -cf ../fstest.tar hello.txt empty.bin s511 s512 s513 .hidden
	rm -rf build/fstest
	$(MAKE) test FS_TAR=build/fstest.tar TEST=fs TIMEOUT=$(FS_TIMEOUT) \
	  TESTER="$(AMFORTH)/tests/tester.frt $(AMFORTH)/lib/fs.frt $(AMFORTH)/lib/fs-tar.frt"

# lib/fs.frt and lib/fs-tar.frt are sent first, then the terminal's input, through cat.
# The terminal is put in character mode without local echo (AmForth echoes
# and edits the line itself), keeping Ctrl-C to quit; its settings are
# restored on exit. QEMU's output goes through a pipe too: QEMU makes its
# stdio non-blocking, which on the shared terminal broke the input cat.
# macOS terminals show a key icon while echo is off (password indicator).
# With rlwrap installed it is used instead: line editing and history.
## Like stdio, with lib/fs.frt and lib/fs-tar.frt loaded first ($(FS_TAR) in the area if present); uses rlwrap if installed
stdio-fs:
	$(FS_CHECK)
ifneq ($(shell command -v rlwrap),)
	@rlwrap sh -c '{ cat $(AMFORTH)/lib/fs.frt $(AMFORTH)/lib/fs-tar.frt; cat -u; } | $(QEMU) -display none -serial stdio $(ARGS) | cat -u'
else
	@old=$$(stty -g 2>/dev/null); \
	trap '[ -n "$$old" ] && stty "$$old"' EXIT INT TERM; \
	stty -icanon -echo 2>/dev/null; \
	{ cat $(AMFORTH)/lib/fs.frt $(AMFORTH)/lib/fs-tar.frt; cat -u; } | $(QEMU) -display none -serial stdio $(ARGS) | cat -u
endif

.PHONY: fs fs-check fs-clean fs-test stdio-fs

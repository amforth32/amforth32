# AmForth32 on the Raspberry Pi Pico 2 W (RP2350, Arm Cortex-M33)

Work in progress. Runs on Cortex-M33 core 0, core in QSPI flash (XIP),
written over SWD; boots on its own.
The RISC-V version is in `rv/mcu/pico2`; both share the memory layout and
`rp2350.inc` (two identical copies: change both together).

## Hardware

- Pico 2 W, Raspberry Pi Debug Probe (firmware v2.3.1 or later).
- Probe D socket to the Pico SWD header. Probe U socket: probe TX -> GP1,
  probe RX -> GP0, GND. Console: PL011 UART0, 115200 8N1.

## Memory (stage X: core in flash)

| Region  | Address    | Size | Use |
|---------|------------|------|-----|
| FLASH   | 0x10000000 | 3.5M | vector table, IMAGE_DEF, core: QSPI flash, run in place (XIP) |
| FS area | 0x10380000 | 512K | file system: tar archive written from the host |
| RAM     | 0x20000000 | 504K | RAM dictionary, stacks, tasks |
| PVFLASH | 0x2007E000 | 8K   | pvalue arenas (SRAM: not persistent) |

New words go into RAM. The flash dictionary is read-only
(`words/flash.s`): `>flash` followed by a definition, `!i` and
`flash.erase` throw -21 (unsupported operation); the first-boot page
erase that `warm` does on every boot is a silent no-op. Nothing compiled
at the prompt survives a reset.

`_start` (reset vector; the boot ROM finds the vector table at the start
of flash) sets VTOR and MSP, turns SysTick and all NVIC IRQs off, clears
RAM and PVFLASH, then enters COLD. WARM starts SysTick (processor clock)
as on other Cortex-M targets.

## Clocks

The startup runs clk_sys at 150 MHz from PLL_SYS (12 MHz XOSC x 125 / 5 / 2)
and clk_peri at 48 MHz from PLL_USB (x 120 / 6 / 5), so the UART baud rate
does not depend on clk_sys. The TIMER0 tick generator gives 1 MHz from the
12 MHz clk_ref. `WANT_PLL` in `rp2350.inc` (1/0, default 1) selects this;

    NOPLL=1 make all    # no PLLs: clk_sys = clk_peri = 12 MHz XOSC

- SysTick: free running from the processor clock (CLKSOURCE=1, 150 MHz,
  12 MHz with NOPLL).
- `ms`, `1ms`, `tick@`, `ms.tickf`: TIMER0, 1 MHz with or without the PLLs.

## Tests

The standard MCU tests run on the board over `MODEM`, compiled into RAM
(`tests/tests-mcu-ram.frt`: as `tests-mcu.frt` without `>flash`):

    make tests-mcu-ram

Expected: `FINISHED: Y, PASS: 607, FAIL: 0, UNKNOWN: 0`, about 71-75 s
at 150 MHz (the shell waits for the echo of every character, so the
serial link sets most of the time). The rule sets `PYTHONUNBUFFERED=1`:
without it the shell's output and log can stop short (8 KB) and the
results report `FINISHED: N`. `make tests-mcu` (with `>flash`) fails on
this target by design.

## File system

The top 512K of the QSPI flash (0x10380000-0x10400000, `FSFLASH` in
`pico2.ld`) holds a plain ustar archive, read in place through XIP by the
`fs.` words (`lib/fs.frt`, built in as `core/words/fslib.s`). On the Pico
it is read-only: `fs.add` and `fs.format` throw -21. The archive is built
and written from the host:

    make fs-tar FS_DIR=<dir> FS_FILES="<files>"   # build/fs.tar (names relative to FS_DIR)
    make ocd                                      # in another terminal
    make fs-flash                                 # erase the area, write, verify, reset

`fs-flash` erases the whole area first, so it replaces the archive. Run it
from the target whose image is running, with that target's `make ocd`.
The archive survives `make flash`, power cycles and switching between
the RISC-V and Arm images; both read the same archive.

At the prompt:

    fs.dir                  \ list: size and name
    fs.cat hello.txt        \ print a file
    fs.include hello.frt    \ interpret a file
    s" hello.txt" fs.file?  \ ( -- addr len true | false ): data in place
    fs.check                \ entries, end of archive, free space erased?

`core/words/fslib.s` is transpiled from `lib/fs.frt`, then edited once by
hand: the transpiler writes `DEFER` without a default, so the tar words
(from `fs.use-tar`) were added as the defaults of its 10 DEFERs. Do it
again if `lib/fs.frt` is transpiled again.

## CYW43439 (Wi-Fi / Bluetooth)

The Pico 2 W's radio chip is driven over its gSPI bus, bit-banged
through SIO: WL_REG_ON GP23, WL_D GP24, WL_CS GP25, WL_CLK GP29. Only the
bit layer is assembler (`words/cyw-spi.s`: `cyw.wl.pins`, `cyw.wl.on`,
`cyw.wl.off`, `cyw.spi.tx`, `cyw.spi.rx`); everything above is one Forth
source for both targets, `lib/pico2/cyw.frt`, uploaded into the RAM dictionary
(about 2 minutes; again after every reset):

    ../../../tools/amforth-shell.py --port <MODEM> --speed 115200 -I ../../.. ../../../lib/pico2/cyw.frt

The chip firmware is read from the file system. The files come from
embassy-rs `cyw43-firmware` (Infineon permissive binary licence, not
GPL); keep them in `toolchain/cyw43-firmware/` (git-ignored) and write
them to the area once (`43439A0_clm.bin`, the Wi-Fi regulatory data, is
not used yet: Bluetooth does not need it):

    make fs-tar FS_DIR=../../../toolchain/cyw43-firmware \
        FS_FILES="43439A0.bin 43439A0_btfw.bin 43439A0_clm.bin nvram_rp2040.bin"
    make fs-flash

Words, one prefix per layer: `cyw.wl.` pins, `cyw.spi.` gSPI bus, `cyw.bp.` backplane,
`cyw.` the chip, `cyw.bt.` Bluetooth core, `cyw.hci.` HCI packets,
`cyw.le.` BLE advertising. The top words throw with the failing step:

    cyw.up          \ power-cycle the chip, Wi-Fi firmware + NVRAM, wait until running
    cyw.bt.up       \ BT firmware, ring buffers
    cyw.hci.reset drop 500 cyw.hci.recv drop      \ prints 0E 04 01 03 0C 00
    cyw.le.adv-on drop                            \ advertise "AmForth"
    cyw.le.adv-off drop

`cyw.up` takes about 1.9 s here (firmware download 1.5 s); `c4` runs
everything up to advertising in about 2.3 s. Other HCI commands:
`opcode plen cyw.hci.cmd`, parameters with `cyw.hci.b,` / `cyw.hci.w,`,
then `cyw.hci.send drop 500 cyw.hci.recv drop` (for example `$1009 0` =
Read BD_ADDR). `c0` ... `c4` are stage test words (gSPI, chip ID,
firmware, HCI Reset, advertising).

## Tools

Raspberry Pi's OpenOCD build (`toolchain/rpi-openocd-*`), picotool, an
arm-none-eabi toolchain. Local settings in `.env` (git-ignored): `TC_DIR`,
`MODEM` (probe UART), and optionally `OPENOCD_DIR`, `PICOTOOL`.

## Use

    make all
    make ocd        # in another terminal; GDB server on :3333
    make flash      # write build/amforth.elf to the QSPI flash and boot it
    make shell      # amforth-shell on MODEM

`make load` is the same as `make flash`. The Pico boots the image on its
own after a reset or power cycle; the boot ROM picks the architecture
from the image (IMAGE_DEF), so a RISC-V image boots on RISC-V even
after a power cycle. `make flash` also erases the 4K sector after the
first-boot page (`warm` looks at it).

First time, with a blank (or non-AmForth) flash, the Pico starts in
BOOTSEL: `make arm` selects the Arm cores, then `make ocd` and
`make flash`. With an AmForth image in flash, switch to the RISC-V image
through the OpenOCD of the architecture that is running: GDB
`monitor reset halt`, `monitor program <rv/mcu/pico2>/build/amforth.elf
verify`, `monitor flash erase_address <next> 0x1000`, `monitor
reset run`; then restart `make ocd` in the other target. `<next>` is
the sector after the new image's `first_boot` page, which differs
between the two images and moves as they grow: `make -n flash` in the
other target prints it.

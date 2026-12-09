# AmForth32 on the Raspberry Pi Pico 2 W (RP2350, Arm Cortex-M33)

Work in progress. Runs on Cortex-M33 core 0, from SRAM, loaded over SWD.
The RISC-V version is in `rv/mcu/pico2`; both share the memory layout and
`rp2350.inc` (two identical copies: change both together).

## Hardware

- Pico 2 W, Raspberry Pi Debug Probe (firmware v2.3.1 or later).
- Probe D socket to the Pico SWD header. Probe U socket: probe TX -> GP1,
  probe RX -> GP0, GND. Console: PL011 UART0, 115200 8N1.

## Memory (stage 1)

| Region  | Address    | Size | Use |
|---------|------------|------|-----|
| FLASH   | 0x20000000 | 256K | vector table, IMAGE_DEF, code, dictionary, Forth "flash" (RAM stores) |
| RAM     | 0x20040000 | 248K | AmForth RAM |
| PVFLASH | 0x2007E000 | 8K   | pvalue arenas (RAM) |

`_start` (the ELF entry, set by GDB `load`) sets VTOR and MSP, turns
SysTick and all NVIC IRQs off (the boot ROM leaves USB interrupts on),
clears RAM, PVFLASH and the free FLASH, then enters COLD. WARM starts
SysTick (processor clock) as on other Cortex-M targets.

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

The standard MCU suite runs on the board over `MODEM`, after `make load` of
an image built with `WANT_IGNORECASE=1`:

    WANT_IGNORECASE=1 make all
    make load
    PYTHONUNBUFFERED=1 WANT_IGNORECASE=1 make tests-mcu

Without `PYTHONUNBUFFERED=1` the shell's output and `build/tests-mcu.log`
can stop short (8 KB) and the results report `FINISHED: N`. Expected:
`FINISHED: Y, PASS: 607, FAIL: 0, UNKNOWN: 0`; about 66 s at 150 MHz,
about 2 minutes with NOPLL (the shell waits for the echo of every
character, so the serial link sets most of the time).

## Tools

Raspberry Pi's OpenOCD build (`toolchain/rpi-openocd-*`), picotool, an
arm-none-eabi toolchain. Local settings in `.env` (git-ignored): `TC_DIR`,
`MODEM` (probe UART), and optionally `OPENOCD_DIR`, `PICOTOOL`.

## Use

    make all
    make arm        # Pico in BOOTSEL: reboot into BOOTSEL on the Arm cores
    make ocd        # in another terminal; GDB server on :3333
    make load       # load build/amforth.elf into SRAM and run
    make shell      # amforth-shell on MODEM

A power cycle boots the Arm cores (the default).

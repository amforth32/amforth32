# Pico 2 (ARM) image: minimal core plus transpiled Forth

`arm/mcu/pico2-min` without the core's fs words (`fslib.s`, `fs-tar.s`,
`fs-fat.s`), plus five files transpiled from Forth, with no hand edits:

| words/      | from                    |
|-------------|-------------------------|
| fsx-base.s  | lib/fsx-base.frt        |
| fsx-fat.s   | lib/fsx-fat.frt         |
| fsx.s       | lib/fsx.frt             |
| pico2-usb.s | lib/pico2/pico2-usb.frt |
| cyw.s       | lib/pico2/cyw-tp.frt    |

They were made in one `amforth-shell.py` session on the board running the
pico2-min image, with its `build/amforth.sym` (`--transpile x.frt --to
words/x.s` five times). The turnkey is pico2-min's: UART console and banner
only; `usb.start` and `led.on` are typed by hand. Board name "Pico 2 tp".
The report is `common/way.md`.

Same memory layout (`../pico2/pico2.ld`): flashing this replaces the image
on the board; the FAT is kept. `make`, `make ocd`, `make flash` and
`make gdb` work as in `arm/mcu/pico2`.

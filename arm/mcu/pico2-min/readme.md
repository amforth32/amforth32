# Minimal Pico 2 (ARM) image for transpile sessions

The `arm/mcu/pico2` image without the USB console (`core/words/usb-rp2350.s`,
which runs as a task) and without `fs-boot.s` (no `boot.frt` at power-up).
No task is started. The console is PL011 UART0 through the debug probe,
115200 8N1. The multitasking words are still in the core.

Why: a transpile session wants nothing in RAM that is not from the session
(common/snag.md 61) and nothing running from RAM. Libraries are then loaded
and transpiled in order, in one shell session, with this image's
`build/amforth.sym`.

Built from the pico2 files (`mcu/pico2/...`). Own files here: `amforth.s`,
`dict_mcu.inc`, `words/appl-turnkey.s`, `words/env-board.s` ("Pico 2 min"),
and three one-line includes of pico2 files (`words/env-cpu.s`, `flash.s`,
`ms.s`, which the core's include lists name as `words/...`).

Same memory layout (`../pico2/pico2.ld`): flashing this replaces the pico2
image on the board; the FAT is kept. `make`, `make ocd`, `make flash` and
`make gdb` work as in `arm/mcu/pico2`.

# SPDX-License-Identifier: GPL-3.0-only

.include "words/uart.s"        # PL011 UART0 console
.include "words/cyw-spi.s"     # CYW43439 pins and gSPI bit layer (lib/pico2/cyw.frt)
.include "words/applturnkey.s"
.include "words/wordswap.s"
.include "words/fs.s"          # core: fs.start, fs.end (0: no tar area, F9 step 5)
.include "words/fat.s"         # fat.start, fat.end (FATFLASH in pico2.ld)
.include "words/fslib.s"       # core: fs. words, transpiled from lib/fs.frt
.include "words/fs-tar.s"      # core: tar. words (the ustar backend), from lib/fs-tar.frt
.include "words/fs-fat.s"      # the FAT: fs.use-fat fat. words, from lib/fs-fat.frt
.include "words/usb-rp2350.s"  # core: USB console (RP2350 only), from lib/pico2/pico2-usb.frt
.include "words/fs-boot.s"     # fs.boot: boot.frt at power-up (turnkey)
.include "words/flash-prims.s" # (n!i) (flash.erase) flash.id: RAM routine words/flash.k
.include "words/irq.s"         # irq.on irq.off irq.pending?: trap! slots (Hazard3 meiea, mie)

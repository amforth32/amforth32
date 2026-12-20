/* Pico 2 tp dictionary: pico2-min's dict_mcu.inc without the core's fs words
   (fslib.s fs-tar.s fs-fat.s), plus the fs, USB and CYW43 words transpiled
   from Forth (words/*.s, no hand edits; readme.md). Order as loaded. */
.include "words/appl-turnkey.s"            /* UART console and banner only */
.include "mcu/pico2/words/uart.s"          /* PL011 UART0 console */
.include "mcu/pico2/words/cyw-spi.s"       /* CYW43439 pins and gSPI bit layer */
.include "words/fs.s"                      /* core: fs.start, fs.end */
.include "mcu/pico2/words/fat.s"           /* fat.start, fat.end (FATFLASH in pico2.ld) */
.include "mcu/pico2/words/flash-prims.s"   /* (n!i) (flash.erase) flash.id */
.include "words/fsx-base.s"                /* from lib/fsx-base.frt */
.include "words/fsx-fat.s"                 /* from lib/fsx-fat.frt */
.include "words/fsx.s"                     /* from lib/fsx.frt */
.include "words/pico2-usb.s"               /* from lib/pico2/pico2-usb.frt */
.include "words/cyw.s"                     /* from lib/pico2/cyw-tp.frt */
/* last: its ldr = literal pool sits at the end of the section, and with the
   transpiled words before it the pool would be out of reach (irq.s has no
   .ltorg) */
.include "mcu/pico2/words/irq.s"           /* irq.on irq.off irq.pending? */

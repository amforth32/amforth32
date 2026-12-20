/* Minimal Pico 2 dictionary: pico2's dict_mcu.inc without the USB console
   (core/words/usb-rp2350.s, a task) and fs-boot.s (boot.frt at power-up).
   The console is the UART (debug probe); no task is started. */
.include "words/appl-turnkey.s"            /* UART console and banner only */
.include "mcu/pico2/words/uart.s"          /* PL011 UART0 console */
.include "mcu/pico2/words/cyw-spi.s"       /* CYW43439 pins and gSPI bit layer */
.include "words/fs.s"                      /* core: fs.start, fs.end */
.include "mcu/pico2/words/fat.s"           /* fat.start, fat.end (FATFLASH in pico2.ld) */
.include "words/fslib.s"                   /* core: fs. words */
.include "words/fs-tar.s"                  /* core: tar. words */
.include "words/fs-fat.s"                  /* the FAT: fs.use-fat fat. words */
.include "mcu/pico2/words/flash-prims.s"   /* (n!i) (flash.erase) flash.id */
.include "mcu/pico2/words/irq.s"           /* irq.on irq.off irq.pending? */

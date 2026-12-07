
.include "words/appl-turnkey.s"
.include "words/uart.s"
#.include "words/led.s"

# core/words/fs.s: fs.start, fs.end (0 when the linker script has no area)
.include "words/fs.s"

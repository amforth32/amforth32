
.include "words/appl-turnkey.s"
.include "words/uart.s"
#.include "words/led.s"

# core/words/fs.s: fs.start, fs.end (0 when the linker script has no area)
.include "words/fs.s"

# prompt line editing and history, transpiled from core/src/hist.tpf
.if WANT_HIST == YES
.include "words/hist.s"
.endif

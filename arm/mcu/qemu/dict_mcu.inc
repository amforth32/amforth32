
.include "words/appl-turnkey.s"
.include "words/uart.s"
#.include "words/led.s"

.if HARTN > 1
.include "words/hart-an521.s"  /* hart_launch hart.wake: SSE-200 sysctl, MHU0 */
.endif

.include "words/manhan.s"  /* core/src/manhan.f transpiled: manhan, Hanoi and a Mandelbrot */

# core/words/fs.s: fs.start, fs.end (0 when the linker script has no area)
.include "words/fs.s"

# prompt line editing and history, transpiled from core/src/hist.tpf
.if WANT_HIST == YES
.include "words/hist.s"
.endif

# SPDX-License-Identifier: GPL-3.0-only

.include "words/serial.qem"
.include "words/applturnkey.s"
.include "words/type0.s" # not sure 
.include "words/wordswap.s"
.include "words/irq.s"

.include "words/systick.s"   # faux SysTick (rv/words/systick.s), needs irq.s

.include "words/fs.s"        # core/words/fs.s: fs.start, fs.end (area in qemu.ld)

.if HARTN > 1
.include "words/hart-wake.s" # hart.wake, hart_unwake: CLINT msip
.endif

.include "words/manhan.s"    # core/src/manhan.f transpiled: manhan, Hanoi and a Mandelbrot
.include "words/hist.s"      # core/src/hist.f transpiled: +hist, line editing and history

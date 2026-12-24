# SPDX-License-Identifier: GPL-3.0-only

.include "words/serial.qem"
.include "words/applturnkey.s"
.include "words/type0.s" # not sure 
.include "words/wordswap.s"
.include "words/irq.s"

.include "words/systick.s"   # faux SysTick (rv/words/systick.s), needs irq.s

.include "words/fs.s"        # core/words/fs.s: fs.start, fs.end (area in qemu.ld)

# prompt line editing and history, transpiled from core/src/hist.tpf
.if WANT_HIST == YES
.include "words/hist.s"
.endif

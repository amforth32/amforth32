
.if CORTEXM == YES
.include "words/systick.s"
.endif
.if HARTN > 1
.include "words/hart-num.s"
.include "words/hart-lock.s"       /* hart.lock? hart.unlock (hart.fence) */
.include "words/hart-warm.s"       /* arm/src/hart-warm.tpf transpiled: hart.warm */
.include "words/hart-doze.s"       /* hart.doze: hart.receive sleeps */
.include "hart.s"                  /* arm_reset harts_init hart_entry hart_idle */
.endif

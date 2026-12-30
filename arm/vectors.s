.if CORTEXM == YES
.word RAM_upper_ISR_stack @ 00: initial MSP value
.else
.word RAM_upper_TASK0_returnstack @ 00: initial MSP value
.endif
.if HARTN > 1
.word arm_reset       @ 01: Reset Vector: by core, COLD or hart_entry (arm/hart.s)
.else
.word PFA_COLD        @ 01: Reset Vector
.endif
.word nullhandler     @ 02: NMI
.word faulthandler    @ 03: HARD fault; handler gates until WARM
.if CORTEXM == YES
.word faulthandler    @ 04: MPU fault
.word faulthandler    @ 05: bus fault
.word faulthandler    @ 06: usage fault
.else
.word nullhandler     @ 04: MPU fault
.word nullhandler     @ 05: bus fault
.word nullhandler     @ 06: usage fault
.endif
.word 0               @ 07: Reserved
.word 0               @ 08: Reserved
.word 0               @ 09: Reserved
.word 0               @ 10: Reserved
.word nullhandler     @ 11: SVCall handler
.word nullhandler     @ 12: Debug monitor handler
.word 0               @ 13: Reserved
.if CORTEXM == YES
.word isrstub         @ 14: PendSV handler
.word isrstub         @ 15: SysTick handler
.else
.word nullhandler     @ 14: PendSV handler
.word nullhandler     @ 15: SysTick handler
.endif

/* HARTN > 1: the target's wake interrupt (HART_WAKE_IRQ, an IRQ number),
   handled in isrstub (arm/isr.s); the IRQs below it are not used. */
.if HARTN > 1
.ifdef HART_WAKE_IRQ
.rept HART_WAKE_IRQ
.word nullhandler
.endr
.word isrstub         @ 16 + HART_WAKE_IRQ: the hart's wake
.endif
.endif

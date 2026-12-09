.include "core/config.inc"

/* SysTick counts the processor clock (CLKSOURCE = 1, set by systick.init) */
.equ SYSTICK_TICKS_PER_MS, CLK_SYS_HZ / 1000

.equ WANT_SEE , YES
.equ WANT_DEBUGGER, YES
.equ WANT_TRANSPILER, YES
.equ WANT_IGNORECASE , YES

/* Bring-up: the startup sends 'U' forever instead of starting Forth.
   FIRSTLIGHT=1 make all (Makefile) defines it. */
.ifndef WANT_FIRSTLIGHT
.equ WANT_FIRSTLIGHT , NO
.endif

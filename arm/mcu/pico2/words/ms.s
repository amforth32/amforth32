/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Millisecond delays from TIMER0 on the RP2350: a 1 MHz (1 us) counter fed
   by its tick generator from clk_ref (startup), so it does not change with
   clk_sys. Replaces arm/words/ms.s (SysTick) by include order; same words
   as rv/mcu/pico2/words/ms.s. Only the low 32 bits are used: deltas are
   wrap-safe. SysTick (arm/words/systick.s) still counts the processor clock.
*/

.equ MS_TICKS, TIMER_HZ / 1000      /* ticks per ms */

CODEWORD "1ms", N1MS /* ( -- ) busy-wait 1 millisecond */
    ldr     r0, =TIMER0_BASE + TIMER_TIMERAWL
    ldr     r1, [r0]                @ start
    ldr     r2, =MS_TICKS
1:  ldr     r3, [r0]                @ now
    subs    r3, r3, r1              @ elapsed (wrap-safe)
    cmp     r3, r2
    blo     1b
    NEXT
END N1MS

COLON "ms", MS /* ( n -- ) a non-busy n ms delay that executes PAUSE */
    .word XT_DOLITERAL, MS_TICKS, XT_STAR, XT_TO_R
    .word XT_TICKFETCH
MS_0001: /* begin */
    .word XT_PAUSE
    .word XT_TICKFETCH, XT_OVER, XT_MINUS
    .word XT_R_FETCH, XT_UGREATER
    .word XT_DOCONDBRANCH, MS_0001 /* until */
    .word XT_DROP, XT_RDROP
    .word XT_EXIT
END MS

CONSTANT "ms.tickf", MSDOTTICKF, TIMER_HZ /* ( -- n ) tick@ rate in Hz */
END MSDOTTICKF

CODEALIAS "ms.init", MSDOTINIT, NOP /* ( -- ) start free running counter that backs ms; the startup does it */
END MSDOTINIT

CODEWORD "tick@", TICKFETCH /* ( -- n ) value of free running 32 bit 1 MHz counter (TIMER0) */
    savetos
    ldr     r0, =TIMER0_BASE + TIMER_TIMERAWL
    ldr     TOS, [r0]
    NEXT
END TICKFETCH

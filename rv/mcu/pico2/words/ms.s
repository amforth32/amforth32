# SPDX-License-Identifier: GPL-3.0-only
#
# Millisecond delays from TIMER0 on the RP2350: a 1 MHz (1 us) counter fed
# by its tick generator from clk_ref (startup), so it does not change with
# clk_sys. Replaces rv/words/ms.s (QEMU mtime) by include order; same
# words and labels. Only the low 32 bits are used: deltas are wrap-safe.

.equ MS_TICKS, TIMER_HZ / 1000      /* ticks per ms */

CODEWORD "1ms", N1MS /* ( -- ) busy-wait 1 millisecond */
    li      t0, TIMER0_BASE + TIMER_TIMERAWL
    lw      t1, 0(t0)               /* start */
    li      t2, MS_TICKS
1:  lw      t3, 0(t0)               /* now */
    sub     t3, t3, t1              /* elapsed (wrap-safe) */
    bltu    t3, t2, 1b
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
    li      t0, TIMER0_BASE + TIMER_TIMERAWL
    lw      s3, 0(t0)
    NEXT
END TICKFETCH

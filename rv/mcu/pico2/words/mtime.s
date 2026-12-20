# SPDX-License-Identifier: GPL-3.0-only
#
# RISC-V machine timer on the RP2350: SIO MTIME / MTIMECMP.
# Replaces rv/words/mtime.s (QEMU CLINT, 10 MHz) by include order; same
# words and labels. The Forth parts follow rv/words/mtime.s (transpiled
# from lib/transpiled/mtime.f); only the addresses and the rate differ.
#
# MTIME counts clk_sys (FULLSPEED, set by the startup), so mtime.hz is
# CLK_SYS_HZ. At 150 MHz the low word wraps in about 28 s: use mtime2@
# for longer spans. ms and tick@ use TIMER0 (words/ms.s), not MTIME.

CONSTANT "mtime", MTIME, SIO_MTIME /* ( -- addr ) 64-bit machine counter, low word first */
END MTIME

CONSTANT "mtimecmp", MTIMECMP, SIO_MTIMECMP /* ( -- addr ) 64-bit machine counter alarm, low word first */
END MTIMECMP

CONSTANT "mtime.hz", MTIMEDOTHZ, MTIME_HZ /* ( -- n ) machine counter rate in Hz: clk_sys */
END MTIMEDOTHZ

CODEWORD "mtime@", MTIMEFETCH /* ( -- n ) read RV low 32 bits of 64 bit RV machine counter */
    savetos
    li t0, SIO_MTIME
    lw s3, 0(t0)
    NEXT
END MTIMEFETCH

COLON "mtime2@", MTIME2AT /* ( -- ud ) 64 bit RV machine counter as ud */
MTIME2AT_0001: /* begin  hi lo hi again until the high word is stable */
    .word XT_MTIME, XT_CELLPLUS, XT_FETCH
    .word XT_MTIME, XT_FETCH
    .word XT_MTIME, XT_CELLPLUS, XT_FETCH
    .word XT_ROT, XT_OVER, XT_EQUAL
    .word XT_DUP, XT_ZEROEQUAL
    .word XT_DOCONDBRANCH, MTIME2AT_0002 /* if */
    .word XT_TO_R, XT_2DROP, XT_R_FROM
MTIME2AT_0002: /* then */
    .word XT_DOCONDBRANCH, MTIME2AT_0001 /* until */
    .word XT_EXIT
END MTIME2AT

COLON "mtimecmp!", MTIMECMPBANG /* ( ud -- ) set 64 bit RV machine counter alarm */
    /* low word to -1 first, so no early match while the high word changes */
    .word XT_MINUSONE, XT_MTIMECMP, XT_STORE
    .word XT_MTIMECMP, XT_CELLPLUS, XT_STORE
    .word XT_MTIMECMP, XT_STORE
    .word XT_EXIT
END MTIMECMPBANG

COLON "mtimecmp@", MTIMECMPAT /* ( -- ud ) read 64 bit RV machine counter alarm */
    .word XT_MTIMECMP, XT_FETCH
    .word XT_MTIMECMP, XT_CELLPLUS, XT_FETCH
    .word XT_EXIT
END MTIMECMPAT

COLON "mtime-", MTIMEMINUS /* ( -- ) clear RV machine counter alarm */
    .word XT_MINUSONE, XT_MINUSONE, XT_MTIMECMPBANG
    .word XT_EXIT
END MTIMEMINUS

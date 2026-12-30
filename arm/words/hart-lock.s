/* SPDX-License-Identifier: GPL-3.0-only */
/* Locks between harts (multi-core.md stage 3), built with HARTN > 1: a
   cell, 0 = free. LDREX / STREX with DMB: the assembler is set for the
   Cortex-M4 (amforth.s), which has no LDAEX / STL; DMB after taking and
   before releasing gives the same order: what one hart wrote under the
   lock the next one sees. QEMU's multi-threaded TCG makes the exclusives
   atomic between cores. */

CODEWORD "hart.lock?", HARTLOCKQ /* ( a-lock -- f-taken ) take the lock if free */
    movs    r1, #1
1:  ldrex   r0, [TOS]
    cbnz    r0, 2f                  @ taken by another
    strex   r2, r1, [TOS]
    cmp     r2, #0
    bne     1b                      @ lost the reservation: again
    dmb
    mvn     TOS, #0
    NEXT
2:  clrex
    movs    TOS, #0
    NEXT
END HARTLOCKQ

CODEWORD "hart.unlock", HARTUNLOCK /* ( a-lock -- ) release the lock */
    dmb
    movs    r0, #0
    str     r0, [TOS]
    loadtos
    NEXT
END HARTUNLOCK

CODEWORD "(hart.fence)", HARTFENCE /* ( -- ) memory order for the inbox */
    dmb
    NEXT
END HARTFENCE

CONSTANT "(hart.test)", HARTTEST, RAM_lower_hart_test /* ( -- a ) lock test data */
END HARTTEST

CONSTANT "(hart.locktest)", HARTLOCKTEST, hart_locktest /* ( -- a ) lock test job */
END HARTLOCKTEST

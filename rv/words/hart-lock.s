# SPDX-License-Identifier: GPL-3.0-only
# Locks between harts (multi-core.md stage 3), built with HARTN > 1: a
# cell, 0 = free. Atomics (the A extension), not the RP2350 spinlocks
# (erratum RP2350-E2). Taking has acquire order, releasing release order,
# so what one hart wrote under the lock the next one sees.

CODEWORD "hart.lock?", HARTLOCKQ /* ( a-lock -- f-taken ) take the lock if free */
    li      t0, 1
    amoswap.w.aq t1, t0, (s3)
    seqz    s3, t1
    neg     s3, s3
    NEXT
END HARTLOCKQ

CODEWORD "hart.unlock", HARTUNLOCK /* ( a-lock -- ) release the lock */
    amoswap.w.rl zero, zero, (s3)
    loadtos
    NEXT
END HARTUNLOCK

CODEWORD "(hart.fence)", HARTFENCE /* ( -- ) memory order for the inbox */
    fence   rw, rw
    NEXT
END HARTFENCE

CONSTANT "(hart.test)", HARTTEST, RAM_lower_hart_test /* ( -- a ) lock test data */
END HARTTEST

CONSTANT "(hart.locktest)", HARTLOCKTEST, hart_locktest /* ( -- a ) lock test job */
END HARTLOCKTEST

/* SPDX-License-Identifier: GPL-3.0-only */

CODEWORD "hart#", HARTNUM /* ( -- h ) the number of the hart running this, as task# */
    savetos
    HART_BLOCK r0, r1               @ (block - HARTS) / hart_size: from the
    ldr     r1, =RAM_lower_HARTS    @ block, as rv/words/hart-num.s, so hart#
    sub     r0, r0, r1              @ means the same however the block is found
    lsr     TOS, r0, #7             @ hart_size 128 (arm/macros.inc checks it)
    NEXT
END HARTNUM

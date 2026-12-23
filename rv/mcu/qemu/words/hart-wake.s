# SPDX-License-Identifier: GPL-3.0-only
# Waking a hart on QEMU virt (multi-core.md stage 3), built with
# HARTN > 1: the CLINT msip of hart h, $02000000 + 4 * h. A hart that
# waits leaves mie.MSIE off, so the wake shows in mip.MSIP without a trap
# (hart_idle, rv/hart.s), and clears it with hart_unwake.

.equ CLINT_MSIP , 0x02000000

CODEWORD "hart.wake", HARTWAKE /* ( h -- ) wake hart h */
    fence   rw, rw                  # its mail before the wake
    slli    t0, s3, 2
    li      t1, CLINT_MSIP
    add     t0, t0, t1
    li      t1, 1
    sw      t1, 0(t0)
    loadtos
    NEXT
END HARTWAKE

# hart_unwake: clear this hart's wake. Uses t0, t1; keeps a0.
hart_unwake:
    csrr    t0, mhartid
    slli    t0, t0, 2
    li      t1, CLINT_MSIP
    add     t0, t0, t1
    sw      zero, 0(t0)
    ret

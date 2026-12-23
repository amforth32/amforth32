# SPDX-License-Identifier: GPL-3.0-only
# Starting the harts above 0 (multi-core.md stage 2b), built with
# HARTN > 1. harts_init fills every hart block; a launch (the target's: a
# spin on HART_GO under QEMU, the boot ROM's FIFO handshake on the RP2350)
# ends in hart_entry with a0 = the hart's block.

.option push
.option norvc
.option norelax

# harts_init: hart 0, at start-up, after mtvec is set and before
# interrupts are on. Fills each block and points mscratch at hart 0's.
# Uses t0-t2, a0-a2.
harts_init:
    la      a0, RAM_lower_HARTS     # hart h's block
    csrr    a1, mtvec
    li      a2, 0                   # h
1:  mv      t0, a0                  # clear the block
    addi    t1, a0, hart_size
2:  sw      zero, 0(t0)
    addi    t0, t0, cellsize
    bltu    t0, t1, 2b
    sw      a1, HART_MTVEC(a0)
    bnez    a2, 3f
    la      t0, RAM_upper_ISR_stack # hart 0: the stacks it always had
    sw      t0, HART_ISR_TOP(a0)
    la      t0, _eusrstack
    sw      t0, HART_SP_TOP(a0)
    la      t0, RAM_TASK0
    sw      t0, HART_UP0(a0)
    li      t0, -1                  # it runs already
    sw      t0, HART_STARTED(a0)
    j       4f
3:  li      t0, isr_stack_size      # hart h >= 1: its part of ISRH_stack
    mul     t0, t0, a2              # and CSTACKH, the top of each
    la      t1, RAM_lower_ISRH_stack
    add     t0, t0, t1
    sw      t0, HART_ISR_TOP(a0)
    li      t0, __stack_size
    mul     t0, t0, a2
    la      t1, RAM_lower_CSTACKH
    add     t0, t0, t1
    andi    t0, t0, -16             # the ABI's 16-byte aligned sp
    sw      t0, HART_SP_TOP(a0)
.if TASKNH > 0
    addi    t0, a2, -1              # its first task, TASKN + (h-1) * TASKNH
    li      t1, TASKNH
    mul     t0, t0, t1
    addi    t0, t0, TASKN
    la      t1, RAM_TASK1           # a task block's size: a label
    la      t2, RAM_TASK0           # difference, which li cannot take
    sub     t1, t1, t2
    mul     t0, t0, t1
    add     t0, t0, t2
    sw      t0, HART_UP0(a0)
.endif
4:  addi    a0, a0, hart_size
    addi    a2, a2, 1
    li      t0, HARTN
    bltu    a2, t0, 1b
    la      t0, RAM_lower_HARTS
    csrw    mscratch, t0
    ret

# hart_entry: a hart above 0 starts here, a0 = its block (harts_init).
hart_entry:
    csrci   mstatus, 0x8            # interrupts stay off
    csrw    mie, zero
    csrw    mscratch, a0            # HART_BLOCK works from here on
    la      gp, __global_pointer$
    lw      s11, HART_ISR_TOP(a0)
    lw      sp, HART_SP_TOP(a0)
    lw      t0, HART_MTVEC(a0)
    csrw    mtvec, t0
    li      t0, -1
    sw      t0, HART_STARTED(a0)    # hart? sees it

# hart_idle: a stand-in for the Forth VM (multi-core.md stage 5, which
# replaces only this): counts HART_ALIVE, so a running hart can be seen.
hart_idle:
    lw      t0, HART_ALIVE(a0)
    addi    t0, t0, 1
    sw      t0, HART_ALIVE(a0)
    j       hart_idle

.option pop

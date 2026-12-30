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
    sw      t0, HART_UP(a0)         # the task it runs: the operator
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
    csrci   mstatus, 0x8            # interrupts stay off (MIE)
    li      t0, 0x8                 # but the wake (MSIE) ends a wfi
    csrw    mie, t0
    csrw    mscratch, a0            # HART_BLOCK works from here on
    la      gp, __global_pointer$
    lw      s11, HART_ISR_TOP(a0)
    lw      sp, HART_SP_TOP(a0)
    lw      t0, HART_MTVEC(a0)
    csrw    mtvec, t0
    li      t0, -1
    sw      t0, HART_STARTED(a0)    # hart? sees it
    lw      t0, HART_GO(a0)         # the entry the launch gave
    jr      t0

# hart_idle: a0 = its block. The default entry and a stand-in for the
# Forth VM (stage 5 passes its own entry in HART_GO). It sleeps (wfi)
# between passes: whoever wants it wakes it (hart.wake: hart.send,
# hart.park, hart.start). Each pass:
# - counts HART_ALIVE, so a running hart can be seen;
# - a wake (mip.MSIP, hart.wake) counts HART_WAKES, cleared by
#   hart_unwake (the target's);
# - a park request (HART_PARK, hart.park) parks it in hart_park;
# - code in HART_RUN is called once (a0 = its block, ABI rules): a job
#   for a hart that runs no Forth, as the lock test below.
# In RAM (amres, copied at start-up), as hart_unwake: an idle hart fetches
# nothing from flash, so hart 0 may write flash meanwhile (the RP2350).
.pushsection amres, "ax"
.balign 4
hart_idle:
    lw      t0, HART_ALIVE(a0)
    addi    t0, t0, 1
    sw      t0, HART_ALIVE(a0)
    csrr    t0, mip
    andi    t0, t0, 0x8             # MSIP: woken (mie.MSIE off: no trap)
    beqz    t0, 1f
    lw      t0, HART_WAKES(a0)
    addi    t0, t0, 1
    sw      t0, HART_WAKES(a0)
    call    hart_unwake             # keeps a0
1:  lw      t0, HART_PARK(a0)
    beqz    t0, 2f
    la      t0, hart_park           # in RAM: hart 0 writes flash
    jalr    t0                      # keeps a0
2:  lw      t0, HART_RUN(a0)
    bnez    t0, 3f
    wfi                             # till a wake: MSIE on, MIE off, no trap;
    j       hart_idle               # a wake since the check is still pending
3:  sw      zero, HART_RUN(a0)
    fence   rw, rw                  # the job's data, as its sender left it
    jalr    t0
    csrr    a0, mscratch
    j       hart_idle
.popsection

# hart_park: a0 = its block; uses t0, t1, keeps a0. Parks this hart
# while hart 0 writes flash (multi-core.md stage 7): runs from RAM
# (amres, copied at start-up) with interrupts off, so it fetches nothing
# from flash. Sets HART_PARKED, spins while HART_PARK, clears HART_PARKED.
# Callers: hart_idle; at stage 5 also the wake interrupt.
.pushsection amres, "ax"
.balign 4
hart_park:
    csrrci  t1, mstatus, 0x8        # interrupts off, old MIE in t1
    fence   rw, rw
    li      t0, -1
    sw      t0, HART_PARKED(a0)     # hart.park sees it
1:  lw      t0, HART_PARK(a0)
    bnez    t0, 1b
    fence   rw, rw
    sw      zero, HART_PARKED(a0)   # hart.unpark sees it
    andi    t1, t1, 0x8
    csrs    mstatus, t1
    ret
.popsection

# hart_forth: a HART_RUN job that never returns (hart.start, multi-core.md
# stage 5): this hart runs Forth, in its first task (HART_UP0), a ring
# of one. As cold, for one hart: a0 = its block, interrupts off.
hart_forth:
    lw      s6, HART_UP0(a0)        # UP
    addi    t0, s6, cellsize        # a fresh user area: all 0 but the link
    li      t1, userarea_size
    add     t1, t1, s6
1:  sw      zero, 0(t0)
    addi    t0, t0, cellsize
    bltu    t0, t1, 1b
    sw      s6, USER_LINK(s6)       # a ring of one
    sw      s6, HART_UP(a0)         # the task it runs (show.tasks)
    li      t0, USER_SP0
    add     s4, s6, t0
    li      t0, USER_RP0
    add     s5, s6, t0
    li      s3, 0
.if WANT_DEBUGGER == YES
    mv      s7, zero
.endif
    csrsi   mie, 0x8                # its wake interrupt (MIE: hart.warm)
    li      t0, -1
    sw      t0, HART_FORTH(a0)
    la      s1, XT_HARTDOTWARM
    j       DO_EXECUTE

# hart_locktest: a HART_RUN job, the lock test (tests/hart.fr). In
# hart_test: the lock, the counter, n, done. Adds 1 to the counter n
# times, each under the lock, then sets done; hart 0 meanwhile does the
# same in Forth with hart.lock. Without the lock the total falls short.
RAMALLOT hart_test, 4 * cellsize
hart_locktest:
    la      t0, RAM_lower_hart_test
    lw      t1, 2 * cellsize(t0)    # n
    li      t3, 1
1:  beqz    t1, 3f
2:  amoswap.w.aq t2, t3, (t0)       # hart.lock?
    bnez    t2, 2b
    lw      t2, 1 * cellsize(t0)
    addi    t2, t2, 1
    sw      t2, 1 * cellsize(t0)
    amoswap.w.rl zero, zero, (t0)   # hart.unlock
    addi    t1, t1, -1
    j       1b
3:  fence   rw, rw
    li      t1, -1
    sw      t1, 3 * cellsize(t0)    # done
    ret

.option pop

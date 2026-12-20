# SPDX-License-Identifier: GPL-3.0-only

# Individual interrupt enable for the RP2350 Hazard3 core (Xh3irq).
#
# Slot numbers are the same as for trap!:
#    0-15   core interrupts, bit n of the mie CSR (3 = software,
#           7 = timer: SIO MTIMECMP)
#   16-67   RP2350 IRQ n-16 (TIMER0_IRQ_0 = 16, IO_IRQ_BANK0 = 37,
#           UART0_IRQ = 49), through meiea and mie.MEIE
#
# +int / -int remain the global switch (mstatus.MIE). The same slot is
# the same source on the Arm side (exception number 16 + IRQ).
# CSR_MEIEA, CSR_MEIPA, IRQ_SLOT_BASE and TRAP_SLOTS: pico2.startup.

CODEWORD "irq.on", IRQ_ON /* ( n -- ) enable interrupt slot n, see trap!, throws if slot n has no handler */
    mv      t0, s3
    li      t1, TRAP_SLOTS       /* slots past the last IRQ have no source */
    bgeu    t0, t1, 9f
    slli    t1, t0, 2            /* refuse a slot with no handler: */
    la      t2, RAM_lower_ram_vector
    add     t1, t1, t2           /* the source would trap forever */
    lw      t1, 0(t1)
    beqz    t1, 8f
    loadtos
    li      t1, IRQ_SLOT_BASE
    bgeu    t0, t1, 1f

    li      t1, 1                /* core: set bit n of mie */
    sll     t1, t1, t0
    csrs    mie, t1
    NEXT

1:  addi    t0, t0, -IRQ_SLOT_BASE   /* t0 = IRQ */
    srli    t1, t0, 4            /* window index */
    andi    t2, t0, 15
    li      t3, 0x10000          /* bit 16 + IRQ mod 16 */
    sll     t3, t3, t2
    or      t1, t1, t3
    csrs    CSR_MEIEA, t1        /* set the IRQ's enable bit */

    li      t1, 0x800            /* mie.MEIE: external interrupts through */
    csrs    mie, t1
    NEXT

8:  throw   ENOISR               /* no handler in the slot */
9:  throw   -24                  /* invalid numeric argument */
END IRQ_ON

CODEWORD "irq.off", IRQ_OFF /* ( n -- ) disable interrupt slot n, see trap! */
    mv      t0, s3
    li      t1, TRAP_SLOTS
    bgeu    t0, t1, 9f
    loadtos
    li      t1, IRQ_SLOT_BASE
    bgeu    t0, t1, 1f

    li      t1, 1                /* core: clear bit n of mie */
    sll     t1, t1, t0
    csrc    mie, t1
    NEXT

1:  addi    t0, t0, -IRQ_SLOT_BASE   /* clear the IRQ's enable bit; */
    srli    t1, t0, 4            /* mie.MEIE stays on for other IRQs */
    andi    t2, t0, 15
    li      t3, 0x10000
    sll     t3, t3, t2
    or      t1, t1, t3
    csrc    CSR_MEIEA, t1
    NEXT

9:  throw   -24                  /* invalid numeric argument */
END IRQ_OFF

CODEWORD "irq.pending?", IRQ_PENDINGQ /* ( n -- f ) interrupt slot n is asserted (mip bit, or the IRQ line) */
    mv      t0, s3
    li      t1, TRAP_SLOTS
    bgeu    t0, t1, 9f
    li      t1, IRQ_SLOT_BASE
    bgeu    t0, t1, 1f

    csrr    t1, mip              /* core: bit n of mip */
    srl     t1, t1, t0
    j       2f

1:  addi    t0, t0, -IRQ_SLOT_BASE
    srli    t1, t0, 4            /* select the window, read it: */
    csrrs   t1, CSR_MEIPA, t1    /* the pending bits are 31:16 */
    srli    t1, t1, 16
    andi    t2, t0, 15
    srl     t1, t1, t2

2:  andi    t1, t1, 1
    sub     s3, zero, t1         /* 0 or -1 */
    NEXT

9:  throw   -24                  /* invalid numeric argument */
END IRQ_PENDINGQ

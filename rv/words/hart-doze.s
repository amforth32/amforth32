# SPDX-License-Identifier: GPL-3.0-only
# hart.doze (multi-core.md: hart_idle sleeps instead of spinning, snag 110),
# built with HARTN > 1: hart.receive's wait, between pauses. A task alone in
# its ring (hart.serve, nothing to switch to) with an empty inbox sleeps in
# wfi till a wake. Interrupts are off from the check to the wfi, so a wake
# in between is not lost: it stays pending (mip.MSIP), ends the wfi, and is
# taken when the old MIE comes back (rv/isr.s counts and clears it).
CODEWORD "hart.doze", HARTDOZE /* ( -- ) sleep till woken, if alone in its ring and no mail */
    lw      t0, USER_LINK(s6)       # a ring of one: the link is itself
    bne     t0, s6, 9f
    csrrci  t3, mstatus, 0x8        # interrupts off, old MIE in t3
    csrr    t1, mscratch            # this hart's block
    lw      t0, HART_IN_HEAD(t1)
    lw      t2, HART_IN_TAIL(t1)
    bne     t0, t2, 8f              # mail: no sleep
    wfi                             # till a wake (mie.MSIE): no trap, MIE off
8:  andi    t3, t3, 0x8
    csrs    mstatus, t3             # the old MIE: a pending wake is taken now
9:  NEXT
END HARTDOZE

# SPDX-License-Identifier: GPL-3.0-only

NOCODE "(exiti)", EXITI /* return from interrupt handler; compiled by ;i. */

     # QEMU has no HPE: restore the whole frame saved by isrstub

     /* the handler may have run +int: mask before touching mepc,
        mret sets MIE again from the saved MPIE */

     csrci   mstatus, 0x8

     /* one less Forth handler running (in-isr? is a count) */

     HART_VAR t0, HART_INISR, IN_ISRQ_ram
     lw      t1, 0(t0)
     addi    t1, t1, -1
     sw      t1, 0(t0)

     /* restore interrupted exception handler (and debugger state) */

     lw      t0, TF_HANDLER(s11)
     sw      t0, USER_HANDLER(s6)

.if WANT_DEBUGGER == YES
     lw      t0, TF_DEBUG_BREAK(s11)
     sw      t0, USER_DEBUG_BREAK(s6)
.endif

     /*
        the flash handler, spurious and out-of-range paths did not
        count themselves in in-isr?, so they enter here (MIE is
        still 0 on those paths)
     */

_trap_restore:

     /* complete any claimed PLIC source */

     lw      t0, TF_CLAIM(s11)
     beqz    t0, 1f
     li      t1, PLIC_CLAIM
     sw      t0, 0(t1)
1:

     lw      t0, TF_MEPC(s11)      # return address and MPIE/MPP of
     csrw    mepc, t0              # this trap, not of a nested one
     lw      t0, TF_MSTATUS(s11)
     csrw    mstatus, t0

     lw ra,    0(s11)
     lw t0,    4(s11)
     lw t1,    8(s11)
     lw t2,   12(s11)
     lw t3,   16(s11)
     lw t4,   20(s11)
     lw t5,   24(s11)
     lw t6,   28(s11)
     lw a0,   32(s11)
     lw a1,   36(s11)
     lw a2,   40(s11)
     lw a3,   44(s11)
     lw a4,   48(s11)
     lw a5,   52(s11)
     lw a6,   56(s11)
     lw a7,   60(s11)
     lw s1,   64(s11)
     lw s2,   68(s11)
     lw s3,   TF_TOS(s11)
     lw s4,   76(s11)
     lw s5,   80(s11)
     lw s6,   84(s11)
     lw s7,   88(s11)
     lw s8,   92(s11)
     lw s9,   96(s11)
     lw s10, 100(s11)

     /* s5 is the interrupted RS again, with the old s11 on top
        (pushed by isrstub): pop it. This releases the frame. */

     pop s11                        # old s11, pushed by isrstub

     mret
END EXITI

CODEWORD "isr#", ISRNUM /* ( -- n ) current interrupt vector slot, or 0 if not in ISR */
     savetos
     HART_VAR t0, HART_INISR, IN_ISRQ_ram
     lw      t1, 0(t0)
     beqz    t1, 1f
     lw      s3, TF_SLOT(s11)
     j       2f
1:   mv      s3, zero
2:   NEXT
END ISRNUM

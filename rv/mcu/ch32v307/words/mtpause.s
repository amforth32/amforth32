NOCODE "task.save", TASK_SAVE /* ( -- ) save current task state into UA */
    sw s4, USER_SP(s6)
    sw s5, USER_RP(s6)
    sw s2, USER_IP(s6)
    sw s3, USER_TOS(s6)
    NEXT
END TASK_SAVE

NOCODE "task.load", TASK_LOAD /* ( taddr -- ) switch to task at taddr */
    csrr    t1, 0x800           /* save interrupt state */
    li      t0, 0x6000          /* disable...           */
    csrw    0x800, t0           /* ...                  */

    mv      s6, s3              /* UP = taddr (from TOS) */

    /* Load incoming state */
    lw      s4, USER_SP(s6)
    lw      s5, USER_RP(s6)
    lw      s2, USER_IP(s6)
    lw      s3, USER_TOS(s6)

    csrw    0x800, t1           /* restore interrupt state */

    NEXT
END TASK_LOAD

NOCODE "task.save.trace", TASK_SAVE_TRACE /* ( -- ) save current task return stack */
/*
    The stack is copied into shared trace_stack, so backtrace should be generated promptly
*/
    lw      t0, USER_RP(s6)             # t0 = current RP (top of return stack)
    addi    t1, s6, USER_RP0            # t1 = base of return stack
    la      t2, RAM_upper_trace_stack   # t2 = destination trace stack

1:  lw      t4, 0(t1)   # [t2] = [t1]
    sw      t4, 0(t2)
    addi    t1, t1, -4
    addi    t2, t2, -4
    bleu    t0, t1, 1b  # loop while t0 <= t1

    NEXT
END TASK_SAVE_TRACE

NOCODE "mtpause", MTPAUSE

    /* Skip if in interrupt (using software flag) */

    la      t0, IN_ISRQ_ram
    lw      t1, 0(t0)
    bnez    t1, MTPAUSE_done

    lw      t2, USER_LINK(s6)
    beq     t2, s6, MTPAUSE_done /* sole task in ring, no switch */

    csrr    t1, 0x800            /* save interrupt state */
    li      t0, 0x6000           /* disable...           */
    csrw    0x800, t0            /* ...                  */

    sw      s4, USER_SP(s6)
    sw      s5, USER_RP(s6)
    sw      s2, USER_IP(s6)
    sw      s3, USER_TOS(s6)

    /* switch to next task */
    mv      s6, t2

    /* Load incoming state */
    lw      s4, USER_SP(s6)
    lw      s5, USER_RP(s6)
    lw      s2, USER_IP(s6)
    lw      s3, USER_TOS(s6)

    csrw    0x800, t1           /* restore interrupt state */ 

MTPAUSE_done:
    NEXT
END MTPAUSE

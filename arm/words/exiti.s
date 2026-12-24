# SPDX-License-Identifier: GPL-3.0-only
# Helper word for 

NOCODE "(exiti)", EXITI /* return from interrupt handler; compiled by ;i. */

.if CORTEXM == YES
    /* Mask interrupts while updating in-isr?, DEBUG_BREAK, USER_HANDLER and PSP so a
       higher-priority interrupt cannot observe a half-restored state. */
    mrs     r3, primask
    cpsid   i

    HART_VAR r1, r2, HART_INISR, IN_ISRQ_ram  @ decrement in-isr?
    ldr     r0, [r1]
    sub     r0, 1
    str     r0, [r1]

    /* The `b DO_EXECUTE` in isrstub enters DO_COLON, which pushes FIP onto
       MSP before running the handler. Restoring SP from the inactive task's
       PSP compensates for that push (and any RS imbalance) so the pop below
       matches isrstub's push. */
    mrs r0, PSP
.if WANT_DEBUGGER == YES
    /* we also save DEBUG_BREAK on the task RS so restore it first */
    ldr r1, [r0], #4
    str r1, [UP, #USER_DEBUG_BREAK]
.endif
    ldr r1, [r0], #4
    str r1, [UP, #USER_HANDLER]
    ldr r1, [r0], #4
    mov sp, r1
    msr PSP, r0
    msr     primask, r3

    /* This must match the push in isrstub */
    pop {r4-r11, lr}
    bx lr
.else
    /* No isrstub on non-Cortex-M targets; behave like (exit). */
    pop {FIP}
    NEXT
.endif
END EXITI

CODEWORD "isr#", ISRNUM /* ( -- n ) current interrupt vector number, or 0 if not in ISR */
    savetos
.if CORTEXM == YES
    mrs TOS, ipsr
.else
    mov TOS, #0
.endif
    NEXT
END ISRNUM


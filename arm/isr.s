.thumb_func
nullhandler:
/*
   push {r1}
   ldr r1, =#48
   SEMIT r1
   mrs r1, ipsr
   add r1, #48 @ +"0"
   SEMIT r1
   pop {r1}
*/
   
.Lspin_null:
   b .Lspin_null

.thumb_func
faulthandler:
.if CORTEXM == YES
    /* The hardware vector table lives in flash, so its fault entries
       always point here. COLD starts RAM_arm_fault_ready at zero and
       WARM sets it only after VM initialization. Until then, take the
       early-boot spin path without touching Forth task state. */
    HART_VAR r0, r1, HART_FAULT_READY, RAM_arm_fault_ready
    ldr     r1, [r0]
    cmp     r1, #1
    bne     .Lspin_fault

    /* Set the one-shot guard before inspecting the exception context.
       A nested fault before fault_to_throw clears the guard must not try to
       inject a second THROW. Leave it set on every rejected path. */
    HART_VAR r0, r1, HART_FAULT_ACTIVE, RAM_arm_fault_active
    ldr     r1, [r0]
    cmp     r1, #0
    bne     .Lspin_fault
    movs    r1, #1
    str     r1, [r0]

    /* EXC_RETURN describes the context hardware will restore. We need a
       thread-mode return (bit 3), the task's PSP (bit 2), and the basic
       eight-word frame (bit 4). Handler-mode, MSP, or extended FP frames
       do not match the stack layout and state assumed by this handler. */
    mov     r0, lr
    tst     r0, #8                  @ EXC_RETURN: return to thread mode
    beq     .Lspin_fault
    tst     r0, #4                  @ exception frame is on PSP
    beq     .Lspin_fault
    tst     r0, #16                 @ basic frame, no FP extension
    beq     .Lspin_fault

    /* A fault while a Forth ISR is running cannot use the interrupted
       task's catch frame: isrstub has isolated USER_HANDLER and the ISR
       owns the live Forth context. Keep all such faults on the spin path. */
    HART_VAR r0, r1, HART_INISR, IN_ISRQ_ram
    ldr     r0, [r0]
    cmp     r0, #0
    bne     .Lspin_fault

    /* A catch frame can recover either the operator or a background task.
       Without one, only a background task can be abandoned: THROW marks it
       failed and switches to the next task. An unhandled operator THROW
       returns to its caller and would resume the faulting instruction.
       The operator is each hart's first task. */
    ldr     r0, [UP, #USER_HANDLER]
    cmp     r0, #0
    bne     .Lfault_allowed
    HART_OPERATOR r0, r1
    cmp     UP, r0
    beq     .Lspin_fault
.Lfault_allowed:
    /* Only throw faults with a supported cause and intact exception state.
       Reject HFSR vector-table/debug events and accept FORCED only when a
       supported configurable-fault cause is also present in CFSR. */
    ldr     r0, =ARM_HFSR
    ldr     r1, [r0]
    ldr     r3, =0xBFFFFFFF          @ every HFSR bit except FORCED
    tst     r1, r3
    bne     .Lspin_fault

    /* CFSR: accept only data MemManage violations, precise data BusFaults,
       and UsageFault unaligned/divide-by-zero causes. Instruction fetch,
       stacking/unstacking, imprecise bus, invalid-state/PC, and coprocessor
       faults can leave code, frame, or VM state unsafe, so they spin. */
    ldr     r0, =ARM_CFSR
    ldr     r1, [r0]
    movs    r2, #0
    uxtb    r3, r1                  @ MemManage status
    cmp     r3, #0
    beq     .Lcheck_bus_fault
    tst     r3, #2                  @ require DACCVIOL, not just MMARVALID
    beq     .Lspin_fault
    tst     r3, #0x7D               @ allow MMARVALID with DACCVIOL only
    bne     .Lspin_fault
    lsrs    r3, r1, #8
    cmp     r3, #0                  @ reject any simultaneous other cause
    bne     .Lspin_fault
    ldr     r2, =EMEM
    b       .Lfault_status_ready
.Lcheck_bus_fault:
    lsrs    r3, r1, #8
    uxtb    r3, r3                  @ BusFault status
    cmp     r3, #0
    beq     .Lcheck_usage_fault
    tst     r3, #2                  @ require PRECISERR, not just BFARVALID
    beq     .Lspin_fault
    tst     r3, #0x7D               @ allow BFARVALID with PRECISERR only
    bne     .Lspin_fault
    lsrs    r3, r1, #16
    cmp     r3, #0                  @ reject any simultaneous other cause
    bne     .Lspin_fault
    ldr     r2, =EBUS
    b       .Lfault_status_ready
.Lcheck_usage_fault:
    lsrs    r3, r1, #16
    uxtb    r3, r3                  @ reject UNDEFINSTR/INVSTATE/INVPC/NOCP
    cmp     r3, #0
    bne     .Lspin_fault
    lsrs    r3, r1, #24             @ UNALIGNED and DIVBYZERO only
    cmp     r3, #0
    beq     .Lspin_fault            @ no supported cause; includes generic HardFault
    tst     r3, #0xFC
    bne     .Lspin_fault
    ldr     r2, =EUSAGE
.Lfault_status_ready:
    /* Clear the latched cause before exception-return, so a successful
       THROW does not immediately re-enter on stale fault status. */
    str     r1, [r0]                @ CFSR is write-one-to-clear
    ldr     r0, =ARM_HFSR
    ldr     r1, [r0]
    str     r1, [r0]                @ HFSR is write-one-to-clear

    /* Hardware stacked r0-r3, r12, lr, pc, and xPSR on PSP. Replace only
       stacked PC with the Thumb stub. Callee-saved VM registers r4-r11
       were never stacked and still hold TOS/DSP/FW/FIP/UP; put the error
       in TOS before exception-return. bx lr restores the hardware frame
       and resumes at fault_to_throw in thread mode. */
    mrs     r0, psp
    ldr     r1, =fault_to_throw
    str     r1, [r0, #24]           @ stacked PC; preserve all other state
    mov     TOS, r2                 @ r7 is not in the hardware frame
    bx      lr
.endif
.Lspin_fault:
   b .Lspin_fault

.if CORTEXM == YES
    .thumb_func
fault_to_throw:
    HART_VAR r0, r2, HART_FAULT_ACTIVE, RAM_arm_fault_active
    movs    r1, #0
    str     r1, [r0]
    ldr     FW, =XT_THROW
    b       DO_EXECUTE

    /* Cell-sized flags outside task user areas. With HARTN > 1 each
       hart has its own, in its hart block. */
.if HARTN == 1
    .section amramlo,"aw",%nobits
    .balign 4
    .set RAM_arm_fault_active, .
    .space 4
    .set RAM_arm_fault_ready, .
    .space 4
    .balign 4
    .section amforth,"ax"
.endif

NOCODE "(arm-faults-ready)", ARMFAULTSREADY /* mark fault handler ready after WARM initialization */
    HART_VAR r0, r2, HART_FAULT_READY, RAM_arm_fault_ready
    movs    r1, #1
    str     r1, [r0]
    NEXT
END ARMFAULTSREADY

NOCODE "(arm-faults-not-ready)", ARMFAULTSNOTREADY /* gate fault handler during WARM initialization */
    HART_VAR r0, r2, HART_FAULT_READY, RAM_arm_fault_ready
    movs    r1, #0
    str     r1, [r0]
    NEXT
END ARMFAULTSNOTREADY
.endif

.if CORTEXM == YES

/* Offsets on the interrupted task's PSP for state stashed by isrstub */
.if WANT_DEBUGGER == YES
.equ PSP_OFF_DEBUG   , 0
.equ PSP_OFF_HANDLER , 4
.equ PSP_OFF_SP      , 8
.else
.equ PSP_OFF_HANDLER , 0
.equ PSP_OFF_SP      , 4
.endif

.ltorg

    .thumb_func
isrstub:
    push    {r4-r11, lr}

    /* get the handler from the forth vector table */
    mrs     r0, ipsr
.if HARTN > 1
.ifdef HART_WAKE_IRQ
    /* A hart above 0: its wake interrupt (hart.wake) is handled here,
       never in Forth: count it, clear it, park if asked (hart.park, the
       RAM routine hart_park). Hart 0 does not enable it. */
    cmp     r0, #16 + HART_WAKE_IRQ
    bne     1f
    HART_BLOCK r1, r2
    ldr     r2, =RAM_lower_HARTS
    cmp     r1, r2
    beq     1f
    mov     r0, r1                  @ r0 = its block
    ldr     r1, [r0, #HART_WAKES]
    adds    r1, r1, #1
    str     r1, [r0, #HART_WAKES]
    bl      hart_unwake             @ keeps r0
    ldr     r1, [r0, #HART_PARK]
    cbz     r1, 2f
    ldr     r1, =hart_park
    blx     r1                      @ keeps r0
2:  b       stub_exit
1:
.endif
.endif
    ldr     r1, =RAM_lower_ram_vector
    ldr     FW, [r1, r0, lsl #2]    @ FW = XT for this exception
    cmp     FW, #0                  @ null — no handler?
    beq     stub_exit

    /* Mask interrupts while updating PSP, USER_HANDLER, DEBUG_BREAK and in-isr? so a
       higher-priority interrupt cannot preempt mid-update and clobber them. */
    mrs     r3, primask
    cpsid   i

    /* save sp, USER_HANDLER (and DEBUG_BREAK) on the inactive task return stack (PSP)
       so (exiti) can restore them and trace.save can locate the ISR RS base */
    mrs r0, PSP
    str sp, [r0, #-4]!
    ldr r1, [UP, #USER_HANDLER]
    str r1, [r0, #-4]!
    mov r2, #0
    str r2, [UP, #USER_HANDLER]
.if WANT_DEBUGGER == YES
    /* make sure debugger is disabled;
      save DEBUG_BREAK on the interrupted task's return stack as well */
    ldr r1, [UP, #USER_DEBUG_BREAK]
    str r1, [r0, #-4]!
    str r2, [UP, #USER_DEBUG_BREAK]
    mov DEBUG, #0
.endif
    msr PSP, r0

    HART_VAR r1, r2, HART_INISR, IN_ISRQ_ram  @ increment in-isr?
    ldr     r0, [r1]
    add     r0, #1
    str     r0, [r1]

    msr     primask, r3

    b       DO_EXECUTE              @ enter word via inner interpreter

stub_exit:
    pop     {r4-r11, pc}
.if HARTN > 1
.ltorg
.endif
.endif

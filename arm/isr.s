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
/* 
   push {r1}
   ldr r1, =#70 @ F
   SEMIT r1
   mrs r1, ipsr
   adds r1, #48 @ +"0"
   SEMIT r1
   pop {r1}
*/
.Lspin_fault:
   b .Lspin_fault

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

    ldr     r1, =IN_ISRQ_ram        @ increment in-isr?
    ldr     r0, [r1]
    add     r0, #1
    str     r0, [r1]

    msr     primask, r3

    b       DO_EXECUTE              @ enter word via inner interpreter

stub_exit:
    pop     {r4-r11, pc}
.endif

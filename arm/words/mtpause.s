/*
CONSTANT "taskn" , TASKN , TASKN
END TASKN

CONSTANT "task-block" , TASK_BLOCK, TASK_BLOCK_SIZE
END TASK_BLOCK
*/

NOCODE "task.save", TASK_SAVE /* ( -- ) save current task state into UA */
    str DSP, [UP, #USER_SP]
    str sp,  [UP, #USER_RP]
    str FIP, [UP, #USER_IP]
    str TOS, [UP, #USER_TOS]
    NEXT
END TASK_SAVE

NOCODE "task.load", TASK_LOAD /* ( taddr -- ) switch to task at taddr */
.if CORTEXM == YES
    mrs r1 , primask
    cpsid i
.endif
    mov UP, TOS
    ldr DSP, [UP, #USER_SP]
    ldr sp,  [UP, #USER_RP]
    ldr FIP, [UP, #USER_IP]
    ldr TOS, [UP, #USER_TOS]
.if CORTEXM == YES
    msr primask , r1
.endif
    NEXT
END TASK_LOAD

.if WANT_THROWTXT == YES
NOCODE "trace.save", TRACE_SAVE /* ( n -- ) save return stack snapshot with throw code n */
/*
    Copies the active task or ISR return stack into the shared descending trace_stack
    buffer along with a 2-word header at the top of the buffer:

      RAM_upper_trace_stack - 4              : header = (isr_flag << 31) | (id << 16) | depth_cells
      RAM_upper_trace_stack - 8              : throw code n (signed 32-bit cell)
      RAM_upper_trace_stack - 12             : oldest saved RS frame ([rp_base - 4])
      ...
      RAM_upper_trace_stack - (depth + 2)*4  : newest saved RS frame ([rp_top], throw call site)

    Register roles across phases:
      r5  : throw code n (preserved until header write)
      r12 : saved PRIMASK (Cortex-M only, preserved until exit)
      r0  : rp_top (lowest address / newest frame on source RS), then copy scratch
      r1  : rp_base (one cell past oldest frame on source RS)
      r3  : upper 16 bits of header ((isr_flag << 15) | id), then full 32-bit header
      r4  : byte count, then remaining cell count in copy loop

    Interrupts are masked across the snapshot so an ISR cannot preempt mid-copy
    and tear trace_stack.
*/
    poptos  r5                          @ pop throw code n from data stack

.if CORTEXM == YES
    mrs     r12, primask                @ save interrupt mask
    cpsid   i                           @ mask interrupts for atomic snapshot
.endif

    @ Select task vs. ISR return stack based on in-isr? nesting count.
    HART_VAR r0, r1, HART_INISR, IN_ISRQ_ram
    ldr     r0, [r0]
    cmp     r0, #0
    bne     .Ltrace_isr

    @ --- Task context ---
    @ Use USER_RP (saved by task.save at the start of THROW) rather than live sp:
    @ when called from QUIT after CATCH unwinds, live sp is already back at QUIT's
    @ frame while USER_RP still points to the unwound throw call site.
    ldr     r0, [UP, #USER_RP]          @ r0 = rp_top (throw site RP)
    add     r1, UP, #USER_RP0           @ r1 = rp_base (one past bottom of task RS)

    @ Compute task id = (UP - RAM_TASK0) / TASK_BLOCK_SIZE by repeated subtraction.
    @ TASKN is small (default 4) and TASK_BLOCK_SIZE is not necessarily a power of 2.
    ldr     r2, =RAM_TASK0
    sub     r2, UP, r2                  @ r2 = byte offset from TASK0
    ldr     r4, =TASK_BLOCK_SIZE
    movs    r3, #0                      @ r3 = task id (bit 15 = 0 -> task)
.Ltrace_task_id:
    cmp     r2, r4                      @ offset < TASK_BLOCK_SIZE?
    blo     .Ltrace_copy                @ yes -> r3 holds task id
    sub     r2, r2, r4
    adds    r3, r3, #1
    b       .Ltrace_task_id

.Ltrace_isr:
.if CORTEXM == YES
    @ --- ISR context (Cortex-M) ---
    @ THROW skipped task.save (UP still points to the interrupted task), so use live MSP.
    @ isrstub saved the ISR's initial MSP onto the interrupted task's PSP before
    @ branching to DO_EXECUTE -> DO_COLON, which pushed the interrupted task's FIP as
    @ the bottom-most cell at [saved_MSP - 4]. Subtract one cellsize to skip that
    @ unrelated FIP so the snapshot contains only frames from the ISR itself.
    mov     r0, sp                      @ r0 = rp_top (live MSP inside THROW)
    mrs     r2, PSP                     @ r2 = interrupted task's PSP (stashed frame)
    ldr     r1, [r2, #PSP_OFF_SP]       @ r1 = initial MSP saved by isrstub
    sub     r1, r1, #cellsize           @ skip dummy interrupted FIP pushed by DO_COLON

    @ Encode active exception/IRQ vector number from IPSR with ISR flag (bit 15 -> bit 31).
    mrs     r3, ipsr
    ldr     r2, =0x7fff
    and     r3, r3, r2                  @ clamp id to 15 bits
    orr     r3, r3, #0x8000             @ set ISR flag (becomes bit 31 after << 16)
.else
    @ Non-Cortex-M targets (e.g. Linux) have no hardware ISRs; record an empty ISR trace.
    movs    r0, #0
    movs    r1, #0
    mov     r3, #0x8000
.endif

.Ltrace_copy:
    @ --- Compute depth and clamp to trace_stack capacity ---
    @ r0 = rp_top, r1 = rp_base, r3 = upper 16 bits of header.
    subs    r4, r1, r0                  @ r4 = bytes on RS (rp_base - rp_top)
    cmp     r4, #cellsize
    blt     .Ltrace_empty               @ empty or underflowed RS -> depth = 0

    ldr     r2, =returnstack_size
    cmp     r4, r2
    ble     .Ltrace_do_copy
    mov     r4, r2                      @ clamp bytes to buffer capacity
    add     r1, r0, r4                  @ advance rp_base so we keep the newest frames

.Ltrace_do_copy:
    lsrs    r4, r4, #2                  @ r4 = depth in cells (>= 1)
    lsls    r3, r3, #16
    orr     r3, r3, r4                  @ r3 = final 32-bit header: [I|id|depth]

    @ Copy frames downward from [rp_base - 4 .. rp_top] into trace_stack below the
    @ 2-word header: pre-decrementing from (RAM_upper_trace_stack - 8) writes the
    @ oldest frame at -12 and the newest frame at -(depth + 2)*4 without touching
    @ RAM_upper_trace_stack itself.
    ldr     r2, =RAM_upper_trace_stack - trace_header_size
.Ltrace_loop:
    ldr     r0, [r1, #-4]!              @ load next frame downward from source RS
    str     r0, [r2, #-4]!              @ store into trace_stack
    subs    r4, r4, #1
    bne     .Ltrace_loop
    b       .Ltrace_finish

.Ltrace_empty:
    lsls    r3, r3, #16                 @ header word with depth = 0

.Ltrace_finish:
    @ Store throw code and header word (common exit for both copy and empty paths).
    ldr     r2, =RAM_upper_trace_stack
    str     r5, [r2, #-8]               @ [RAM_upper_trace_stack - 8] = throw code n
    str     r3, [r2, #-4]               @ [RAM_upper_trace_stack - 4] = header [I|id|depth]

.if CORTEXM == YES
    msr     primask, r12                @ restore previous interrupt mask
.endif
    NEXT
END TRACE_SAVE
.endif
    

NOCODE "mtpause", MTPAUSE

.if CORTEXM == YES
    mrs     r0, ipsr
    cbnz    r0, MTPAUSE_done           @ in exception context, no yield
.endif

.if HARTN > 1
    /* -hart: this hart stops here, at a pause, until +hart; in whichever
       task of its ring gets here first, the others being at their own
       pauses. Not HART_PARKED: that says "in RAM, for a flash write", and
       this loop is not. Interrupts stay on, so hart.park still parks it. */
    HART_BLOCK r0, r1
    str     UP, [r0, #HART_UP]         @ the task here: -task, show.tasks
    ldr     r1, [r0, #HART_STOP]
    cbz     r1, MTPAUSE_go
    dmb
    mvn     r1, #0
    str     r1, [r0, #HART_STOPPED]
1:  ldr     r1, [r0, #HART_STOP]
    cmp     r1, #0
    bne     1b
    dmb
    movs    r1, #0
    str     r1, [r0, #HART_STOPPED]
MTPAUSE_go:
.endif

    ldr     r0, [UP, #USER_LINK]
    cmp     r0, UP
    beq     MTPAUSE_done               @ sole task in ring, no switch

.if CORTEXM == YES
    mrs r1 , primask
    cpsid i
.endif

    @ Save outgoing state
    str DSP, [UP, #USER_SP]
    str sp,  [UP, #USER_RP]
    str FIP, [UP, #USER_IP]
    str TOS, [UP, #USER_TOS]
    
    @ Switch to next task
    mov UP, r0
.if HARTN > 1
    HART_BLOCK r0, r2                  @ r1 holds PRIMASK
    str     UP, [r0, #HART_UP]         @ the task it runs now (show.tasks)
.endif
    
    @ Load incoming state
    ldr DSP, [UP, #USER_SP]
    ldr sp,  [UP, #USER_RP]
    ldr FIP, [UP, #USER_IP]
    ldr TOS, [UP, #USER_TOS]

.if CORTEXM == YES
    msr primask , r1 
.endif

MTPAUSE_done:
    NEXT
END MTPAUSE


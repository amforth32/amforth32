/* SPDX-License-Identifier: GPL-3.0-only */
/* The harts above 0 on Arm (multi-core.md step 2, as rv/hart.s), built
   with HARTN > 1. harts_init fills every hart block; harts_launch starts
   each hart through the target's hart_launch (the an521: INITSVTOR1 and
   CPUWAIT; the RP2350 later: the boot ROM's FIFO handshake). A started
   core resets through the same vector table: arm_reset sends hart 0 to
   COLD and the others, by HART_CPUID, to hart_entry with their block.

   Registers as arm/readme.md: r0-r3, r12 scratch; r4-r11 the VM's. The
   code labels here run outside the VM, r0 = a hart block where noted. */

/* arm_reset: the reset vector with HARTN > 1 (arm/vectors.s). Every core
   comes here with MSP = hart 0's ISR top, and pushes nothing on it. */
    .thumb_func
arm_reset:
    ldr     r0, =HART_CPUID
    ldr     r0, [r0]
    cbnz    r0, 1f
    b       PFA_COLD                @ hart 0: AmForth as before
1:  cmp     r0, #HARTN
    bhs     3f                      @ a core above HARTN: waits for ever
    ldr     r1, =RAM_lower_HARTS
    add     r0, r1, r0, lsl #7      @ its block (hart_size 128)
2:  ldr     r1, [r0, #HART_GO]      @ its entry, set before the launch
    cmp     r1, #0
    beq     2b
    dmb
    b       hart_entry
3:  wfi
    b       3b

/* harts_init: hart 0, in COLD, before any hart is launched. Clears each
   block and fills in its stacks and first task. */
    .thumb_func
harts_init:
    push    {r4, r5, lr}
    ldr     r0, =RAM_lower_HARTS    @ hart h's block
    movs    r4, #0                  @ h
1:  mov     r1, r0                  @ clear the block
    add     r2, r0, #hart_size
    movs    r3, #0
2:  str     r3, [r1], #4
    cmp     r1, r2
    blo     2b
    cbnz    r4, 3f
    ldr     r1, =RAM_upper_ISR_stack    @ hart 0: the stacks it always had
    str     r1, [r0, #HART_ISR_TOP]
    ldr     r1, =RAM_upper_TASK0_returnstack
    str     r1, [r0, #HART_SP_TOP]
    ldr     r1, =RAM_TASK0
    str     r1, [r0, #HART_UP0]
    str     r1, [r0, #HART_UP]      @ the task it runs: the operator
    mvn     r1, #0                  @ it runs already
    str     r1, [r0, #HART_STARTED]
    b       4f
3:  ldr     r1, =isr_stack_size     @ hart h >= 1: its part of ISRH_stack
    mul     r1, r1, r4              @ and CSTACKH, the top of each
    ldr     r2, =RAM_lower_ISRH_stack
    add     r1, r1, r2
    str     r1, [r0, #HART_ISR_TOP]
    ldr     r1, =__stack_size
    mul     r1, r1, r4
    ldr     r2, =RAM_lower_CSTACKH
    add     r1, r1, r2
    bic     r1, r1, #7              @ the AAPCS 8-byte aligned sp
    str     r1, [r0, #HART_SP_TOP]
.if TASKNH > 0
    subs    r1, r4, #1              @ its first task, TASKN + (h-1) * TASKNH
    ldr     r2, =TASKNH
    mul     r1, r1, r2
    adds    r1, r1, #TASKN
    ldr     r2, =TASK_BLOCK_SIZE
    mul     r1, r1, r2
    ldr     r2, =RAM_TASK0
    add     r1, r1, r2
    str     r1, [r0, #HART_UP0]
.endif
4:  add     r0, r0, #hart_size
    adds    r4, r4, #1
    cmp     r4, #HARTN
    blo     1b
    pop     {r4, r5, pc}

/* harts_launch: hart 0, in COLD, after the RAM routines are copied (a
   hart may park in hart_park at once). HART_GO = hart_idle, then the
   target's hart_launch (r0 = h). */
    .thumb_func
harts_launch:
    push    {r4, lr}
    movs    r4, #1
1:  cmp     r4, #HARTN
    bhs     2f
    ldr     r0, =RAM_lower_HARTS
    add     r0, r0, r4, lsl #7
    ldr     r1, =hart_idle_init
    str     r1, [r0, #HART_GO]
    dmb                             @ the block before the core starts
    mov     r0, r4
    bl      hart_launch
    adds    r4, r4, #1
    b       1b
2:  pop     {r4, pc}

/* hart_entry: a hart above 0 starts here, r0 = its block. Interrupts
   stay off (PRIMASK) until hart.warm. */
    .thumb_func
hart_entry:
    cpsid   i
    ldr     r1, =RAM_lower_HARTS    @ MSPLIM = h * 8: HART_BLOCK from here on
    sub     r1, r0, r1
    lsr     r1, r1, #4
    MSR_MSPLIM r1
    ldr     r1, [r0, #HART_ISR_TOP] @ handlers on MSP, its own
    msr     msp, r1
    ldr     r1, [r0, #HART_SP_TOP]  @ thread mode on PSP, as COLD does
    msr     psp, r1
    mrs     r1, control
    orr     r1, r1, #2              @ CONTROL.SPSEL
    msr     control, r1
    isb
    ldr     r1, =ARM_SHCSR          @ its own MemManage, BusFault and
    ldr     r2, [r1]                @ UsageFault vectors, as COLD
    orr     r2, r2, #0x00070000
    str     r2, [r1]
    mvn     r1, #0
    str     r1, [r0, #HART_STARTED] @ hart? sees it
    dmb
    ldr     r1, [r0, #HART_GO]
    bx      r1

/* hart_idle_init: HART_GO for a hart above 0, r0 = its block. It sleeps
   in hart_idle with interrupts masked (PRIMASK): a pending interrupt
   still ends a WFI. Two wake it: its doorbell (HART_WAKE_IRQ, hart.wake)
   and its own SysTick every ms, for requests written without a wake
   (HART_RUN). Neither handler runs; hart_idle clears what is pending. */
    .thumb_func
hart_idle_init:
    ldr     r1, =SYST_RVR           @ its SysTick: a tick a ms, no handler
    ldr     r2, =SYSTICK_TICKS_PER_MS - 1
    str     r2, [r1]
    ldr     r1, =SYST_CVR
    movs    r2, #0
    str     r2, [r1]
    ldr     r1, =SYST_CSR
    movs    r2, #7                  @ processor clock, TICKINT, ENABLE
    str     r2, [r1]
.ifdef HART_WAKE_IRQ
    ldr     r1, =ARM_NVIC_ISER      @ its doorbell may end a WFI
    ldr     r2, =1 << HART_WAKE_IRQ
    str     r2, [r1]
.endif
    @ falls into hart_idle

/* hart_idle: r0 = its block. The default entry and a stand-in for the
   Forth VM (hart.start passes hart_forth in HART_RUN). Each pass:
   - counts HART_ALIVE, so a running hart can be seen;
   - a wake (hart.wake), seen by the target's hart_woken, counts
     HART_WAKES, cleared by hart_unwake;
   - a park request (HART_PARK, hart.park) parks it in hart_park;
   - code in HART_RUN is called once (r0 = its block, AAPCS rules): a job
     for a hart that runs no Forth, as the lock test below;
   - then it sleeps (WFI) until the doorbell or the next SysTick: no
     polling, so no device reads in a loop (snag 99). */
    .thumb_func
hart_idle:
    ldr     r1, [r0, #HART_ALIVE]
    adds    r1, r1, #1
    str     r1, [r0, #HART_ALIVE]
    ldr     r1, =ARM_ICSR           @ the tick that woke it, if any
    ldr     r2, =1 << 25            @ PENDSTCLR
    str     r2, [r1]
    bl      hart_woken              @ r1: its doorbell; keeps r0
    cbz     r1, 1f
    ldr     r1, [r0, #HART_WAKES]
    adds    r1, r1, #1
    str     r1, [r0, #HART_WAKES]
    bl      hart_unwake             @ keeps r0
1:  ldr     r1, [r0, #HART_PARK]
    cbz     r1, 2f
    ldr     r1, =hart_park          @ in RAM: hart 0 writes flash
    blx     r1                      @ keeps r0
2:  ldr     r1, [r0, #HART_RUN]
    cbz     r1, 3f
    movs    r2, #0
    str     r2, [r0, #HART_RUN]
    dmb                             @ the job's data, as its sender left it
    blx     r1
    HART_BLOCK r0, r1
    b       hart_idle
3:  wfi                             @ until the doorbell or the tick
    b       hart_idle

/* hart_park: r0 = its block; uses r1, r2, keeps r0. Parks this hart
   while hart 0 writes flash (multi-core.md stage 7): runs from RAM
   (amres, copied at start-up) with interrupts off, so it fetches nothing
   from flash. Sets HART_PARKED, spins while HART_PARK, clears HART_PARKED.
   Callers: hart_idle; the wake interrupt (arm/isr.s isrstub). */
.pushsection amres, "ax"
.balign 4
    .thumb_func
hart_park:
    mrs     r2, primask             @ interrupts off, the old mask in r2
    cpsid   i
    dmb
    mvn     r1, #0
    str     r1, [r0, #HART_PARKED]  @ hart.park sees it
1:  ldr     r1, [r0, #HART_PARK]
    cmp     r1, #0
    bne     1b
    dmb
    movs    r1, #0
    str     r1, [r0, #HART_PARKED]  @ hart.unpark sees it
    msr     primask, r2
    bx      lr
.popsection

/* hart_forth: a HART_RUN job that never returns (hart.start, multi-core.md
   stage 5): this hart runs Forth, in its first task (HART_UP0), a ring
   of one. As COLD, for one hart: r0 = its block, interrupts off. */
    .thumb_func
hart_forth:
    ldr     UP, [r0, #HART_UP0]
    add     r1, UP, #cellsize       @ a fresh user area: all 0 but the link
    ldr     r2, =userarea_size
    add     r2, r2, UP
    movs    r3, #0
1:  str     r3, [r1], #4
    cmp     r1, r2
    blo     1b
    str     UP, [UP, #USER_LINK]    @ a ring of one
    str     UP, [r0, #HART_UP]      @ the task it runs (show.tasks)
    ldr     r1, =USER_SP0
    add     DSP, UP, r1
    ldr     r1, =USER_RP0
    add     r1, UP, r1
    mov     sp, r1
    movs    TOS, #0
.if WANT_DEBUGGER == YES
    movs    DEBUG, #0
.endif
    ldr     r1, =SYST_RVR           @ its SysTick for ms, as warm's
    ldr     r2, =0x00FFFFFF         @ systick.init on hart 0, but without
    str     r2, [r1]                @ its interrupt: hart_idle's tick off,
    ldr     r1, =SYST_CVR           @ the trap table is hart 0's (snag 103)
    movs    r2, #0
    str     r2, [r1]
    ldr     r1, =SYST_CSR
    movs    r2, #5                  @ processor clock, ENABLE, no TICKINT
    str     r2, [r1]
    ldr     r1, =ARM_ICSR
    ldr     r2, =1 << 25            @ PENDSTCLR
    str     r2, [r1]
.ifdef HART_WAKE_IRQ
    ldr     r1, =ARM_NVIC_ISER      @ its wake IRQ, in its own NVIC; taken
    ldr     r2, =1 << HART_WAKE_IRQ @ once hart.warm turns interrupts on
    str     r2, [r1]
.endif
    mvn     r1, #0
    str     r1, [r0, #HART_FORTH]
    ldr     FW, =XT_HARTDOTWARM
    b       DO_EXECUTE

/* hart_locktest: a HART_RUN job, the lock test (tests/hart.fr). In
   hart_test: the lock, the counter, n, done. Adds 1 to the counter n
   times, each under the lock, then sets done; hart 0 meanwhile does the
   same in Forth with hart.lock. Without the lock the total falls short. */
RAMALLOT hart_test, 4 * cellsize
    .thumb_func
hart_locktest:
    ldr     r0, =RAM_lower_hart_test
    ldr     r1, [r0, #2 * cellsize] @ n
    movs    r3, #1
1:  cbz     r1, 3f
2:  ldrex   r2, [r0]                @ hart.lock?
    cmp     r2, #0
    bne     2b
    strex   r2, r3, [r0]
    cmp     r2, #0
    bne     2b
    dmb
    ldr     r2, [r0, #1 * cellsize]
    adds    r2, r2, #1
    str     r2, [r0, #1 * cellsize]
    dmb                             @ hart.unlock
    movs    r2, #0
    str     r2, [r0]
    subs    r1, r1, #1
    b       1b
3:  dmb
    mvn     r2, #0
    str     r2, [r0, #3 * cellsize] @ done
    bx      lr

.ltorg

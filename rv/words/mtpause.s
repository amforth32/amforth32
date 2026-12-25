NOCODE "task.save", TASK_SAVE /* ( -- ) save current task state into UA */
    sw s4, USER_SP(s6)
    sw s5, USER_RP(s6)
    sw s2, USER_IP(s6)
    sw s3, USER_TOS(s6)
    NEXT
END TASK_SAVE

NOCODE "task.load", TASK_LOAD /* ( taddr -- ) switch to task at taddr */
    csrrci  t1, mstatus, 0x8    /* t1 = old mstatus, then clear MIE (atomic) */

    mv      s6, s3              /* UP = taddr (from TOS) */

    /* Load incoming state */
    lw      s4, USER_SP(s6)
    lw      s5, USER_RP(s6)
    lw      s2, USER_IP(s6)
    lw      s3, USER_TOS(s6)

    andi    t1, t1, 0x8         /* keep only the old MIE bit */
    csrs    mstatus, t1         /* set MIE again only if it was set before */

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
      t5 : throw code n (preserved until header write)
      t6 : saved mstatus (MIE bit preserved until exit)
      t0 : rp_top (lowest address / newest frame on source RS), then copy scratch
      t1 : rp_base (one cell past oldest frame on source RS)
      t3 : upper 16 bits of header ((isr_flag << 15) | id), then full 32-bit header
      t4 : byte count, then remaining cell count in copy loop

    Interrupts are masked across the snapshot so an ISR cannot preempt mid-copy
    and tear trace_stack.
*/
    popda   t5                          # pop throw code n from data stack
    csrrci  t6, mstatus, 0x8            # save mstatus and clear MIE for atomic snapshot

    # Select task vs. ISR return stack based on in-isr? nesting count.
    HART_VAR t0, HART_INISR, IN_ISRQ_ram
    lw      t0, 0(t0)
    bnez    t0, .Ltrace_isr

    # --- Task context ---
    # Use USER_RP (saved by task.save at the start of THROW) rather than live s5:
    # when called from QUIT after CATCH unwinds, live s5 is already back at QUIT's
    # frame while USER_RP still points to the unwound throw call site.
    lw      t0, USER_RP(s6)             # t0 = rp_top (throw site RP)
    addi    t1, s6, USER_RP0            # t1 = rp_base (one past bottom of task RS)

    # Compute task id = (UP - RAM_TASK0) / TASK_BLOCK_SIZE by repeated subtraction.
    # TASKN is small (default 4), TASK_BLOCK_SIZE is not necessarily a power of 2,
    # and RAM_TASK1 - RAM_TASK0 is computed at runtime since it is a symbol difference.
    la      t2, RAM_TASK0
    la      t4, RAM_TASK1
    sub     t4, t4, t2                  # t4 = TASK_BLOCK_SIZE
    sub     t2, s6, t2                  # t2 = byte offset from TASK0
    li      t3, 0                       # t3 = task id (bit 15 = 0 -> task)
.Ltrace_task_id:
    bltu    t2, t4, .Ltrace_copy        # offset < TASK_BLOCK_SIZE -> t3 holds task id
    sub     t2, t2, t4
    addi    t3, t3, 1
    j       .Ltrace_task_id

.Ltrace_isr:
    # --- ISR context ---
    # THROW skipped task.save (s6 still points to the interrupted task), so use live s5.
    # isrstub initialized s5 = s11 (bottom of the current trap frame on ISR_stack) and
    # entered the Forth handler via DO_EXECUTE -> DO_COLON, which pushed the interrupted
    # task's FIP at [s11 - 4]. Subtract one cellsize to skip that unrelated FIP so the
    # snapshot contains only frames from the ISR itself.
    mv      t0, s5                      # t0 = rp_top (live RSP inside THROW)
    addi    t1, s11, -cellsize          # t1 = rp_base (skip dummy interrupted FIP)

    # Read resolved interrupt slot saved by isrstub (handles both mcause and PLIC slots)
    # and mark it with the ISR flag (bit 15 -> bit 31 after shift).
    lw      t3, TF_SLOT(s11)
    li      t2, 0x7fff
    and     t3, t3, t2                  # clamp id to 15 bits
    li      t2, 0x8000
    or      t3, t3, t2                  # set ISR flag (becomes bit 31 after << 16)

.Ltrace_copy:
    # --- Compute depth and clamp to trace_stack capacity ---
    # t0 = rp_top, t1 = rp_base, t3 = upper 16 bits of header.
    sub     t4, t1, t0                  # t4 = bytes on RS (rp_base - rp_top)
    li      t2, cellsize
    blt     t4, t2, .Ltrace_empty       # empty or underflowed RS -> depth = 0

    li      t2, returnstack_size
    ble     t4, t2, .Ltrace_do_copy
    mv      t4, t2                      # clamp bytes to buffer capacity
    add     t1, t0, t4                  # advance rp_base so we keep the newest frames

.Ltrace_do_copy:
    srli    t4, t4, 2                   # t4 = depth in cells (>= 1)
    slli    t3, t3, 16
    or      t3, t3, t4                  # t3 = final 32-bit header: [I|id|depth]

    # Copy frames downward from [rp_base - 4 .. rp_top] into trace_stack below the
    # 2-word header: pre-decrementing from (RAM_upper_trace_stack - 8) writes the
    # oldest frame at -12 and the newest frame at -(depth + 2)*4 without touching
    # RAM_upper_trace_stack itself.
    la      t2, RAM_upper_trace_stack - trace_header_size
.Ltrace_loop:
    addi    t1, t1, -4                  # step source pointer downward
    addi    t2, t2, -4                  # step destination pointer downward
    lw      t0, 0(t1)                   # load frame from source RS
    sw      t0, 0(t2)                   # store frame into trace_stack
    addi    t4, t4, -1
    bnez    t4, .Ltrace_loop
    j       .Ltrace_finish

.Ltrace_empty:
    slli    t3, t3, 16                  # header word with depth = 0

.Ltrace_finish:
    # Store throw code and header word (common exit for both copy and empty paths).
    la      t2, RAM_upper_trace_stack
    sw      t5, -8(t2)                  # [RAM_upper_trace_stack - 8] = throw code n
    sw      t3, -4(t2)                  # [RAM_upper_trace_stack - 4] = header [I|id|depth]

    andi    t6, t6, 0x8                 # restore previous MIE bit
    csrs    mstatus, t6
    NEXT
END TRACE_SAVE
.endif
    

NOCODE "mtpause", MTPAUSE

    /* No task switch inside an interrupt handler: in-isr? counts the
       Forth handlers that are running (+1 in isrstub, -1 in (exiti)) */

    HART_VAR t0, HART_INISR, IN_ISRQ_ram
    lw      t1, 0(t0)
    bnez    t1, MTPAUSE_done

.if HARTN > 1
    /* -hart: this hart stops here, at a pause, until +hart; in whichever
       task of its ring gets here first, the others being at their own
       pauses. Not HART_PARKED: that says "in RAM, for a flash write", and
       this loop is not. Interrupts stay on, so hart.park still parks it. */
    csrr    t0, mscratch
    sw      s6, HART_UP(t0)     /* the task here: -task, show.tasks */
    lw      t1, HART_STOP(t0)
    beqz    t1, MTPAUSE_go
    fence   rw, rw
    li      t1, -1
    sw      t1, HART_STOPPED(t0)
1:  lw      t1, HART_STOP(t0)
    bnez    t1, 1b
    fence   rw, rw
    sw      zero, HART_STOPPED(t0)
MTPAUSE_go:
.endif

    lw      t0, USER_LINK(s6)
    beq     t0, s6, MTPAUSE_done /* sole task in ring, no switch */

    csrrci  t1, mstatus, 0x8    /* t1 = old mstatus, then clear MIE (atomic) */

    sw      s4, USER_SP(s6)
    sw      s5, USER_RP(s6)
    sw      s2, USER_IP(s6)
    sw      s3, USER_TOS(s6)

    /* Switch to next task */
    mv      s6, t0
.if HARTN > 1
    HART_BLOCK t0
    sw      s6, HART_UP(t0)     /* the task it runs now (show.tasks) */
.endif

    /* Load incoming state */
    lw      s4, USER_SP(s6)
    lw      s5, USER_RP(s6)
    lw      s2, USER_IP(s6)
    lw      s3, USER_TOS(s6)

    andi    t1, t1, 0x8         /* keep only the old MIE bit */
    csrs    mstatus, t1         /* set MIE again only if it was set before */

MTPAUSE_done:
    NEXT
END MTPAUSE

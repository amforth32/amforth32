.globl isrstub
.globl _trap_restore # this is in exiti.s 

nullhandler: 1: j 1b 

faulthandler: 1: j 1b 

# Synchronous faults arrive here only after isrstub has saved the complete
# machine context on ISR_stack. Unsupported and unsafe faults remain a spin.
_trap_exception:
	# Keep the extended path dormant until WARM has finished initializing
	# the VM. A fault before then cannot safely enter THROW.
	HART_VAR t0, HART_FAULT_READY, RAM_rv_fault_ready
	lw t1, 0(t0)
	beqz t1, .Lrv_fault_spin

	# Re-entry means the first fault handler or injected THROW faulted too.
	# Keep the guard set on every spin/rejected path.
	HART_VAR t0, HART_FAULT_ACTIVE, RAM_rv_fault_active
	lw t1, 0(t0)
	bnez t1, .Lrv_fault_spin
	li t1, 1
	sw t1, 0(t0)

	# mstatus.MPP records the privilege mode that was interrupted. AmForth
	# tasks run in M-mode; reject traps from any other privilege level.
	lw t0, TF_MSTATUS(s11)
	srli t0, t0, 11
	andi t0, t0, 3
	li t1, 3
	bne t0, t1, .Lrv_fault_spin

	# M-mode also covers Forth ISRs and trap code, so the nesting count is
	# required to keep a fault from unwinding an ISR or nested trap context.
	HART_VAR t0, HART_INISR, IN_ISRQ_ram
	lw t0, 0(t0)
	bnez t0, .Lrv_fault_spin

	# A catch frame handles either task. Without one, only a background
	# task can be abandoned: unhandled operator THROW returns to its caller.
	# The operator is each hart's first task.
	lw t0, USER_HANDLER(s6)
	bnez t0, .Lrv_fault_context_ok
.if HARTN > 1
	HART_BLOCK t0
	lw t0, HART_UP0(t0)
.else
	la t0, RAM_TASK0
.endif
	beq s6, t0, .Lrv_fault_spin
.Lrv_fault_context_ok:
	# Only data access and data alignment faults have a supported recovery
	# path. Instruction fetch/address faults and illegal instructions may
	# indicate a corrupt PC or code, so they remain on the spin path.
	csrr t0, mcause
	li t1, 5                     # load access fault
	beq t0, t1, .Lrv_fault_bus
	li t1, 7                     # store/AMO access fault
	beq t0, t1, .Lrv_fault_bus
	li t1, 0                     # instruction address misaligned
	beq t0, t1, .Lrv_fault_spin
	li t1, 1                     # instruction access fault
	beq t0, t1, .Lrv_fault_spin
	li t1, 2                     # illegal instruction
	beq t0, t1, .Lrv_fault_spin
	li t1, 4                     # load address misaligned
	beq t0, t1, .Lrv_fault_usage
	li t1, 6                     # store/AMO address misaligned
	beq t0, t1, .Lrv_fault_usage
	j .Lrv_fault_spin

.Lrv_fault_bus:
	li t2, -273                   # EBUS from core/words/throwerr.s
	j .Lrv_fault_inject
.Lrv_fault_usage:
	li t2, -274                   # EUSAGE from core/words/throwerr.s
.Lrv_fault_inject:
	# _trap_restore uses the saved context and mret. Put the exception code
	# in saved TOS and resume at the thread-mode stub instead of the fault PC.
	sw t2, TF_TOS(s11)             # saved s3 / TOS
	la t0, fault_to_throw
	sw t0, TF_MEPC(s11)
	j _trap_restore              # TF_CLAIM is zero for synchronous exceptions

.Lrv_fault_spin:
	j .Lrv_fault_spin

# Runs after _trap_restore has restored the interrupted VM registers.
fault_to_throw:
	HART_VAR t0, HART_FAULT_ACTIVE, RAM_rv_fault_active
	sw zero, 0(t0)
	la s1, XT_THROW
	j DO_EXECUTE

# Cell-sized flags outside task user areas. Startup and WARM own their state.
# With HARTN > 1 each hart has its own, in its hart block.
.if HARTN == 1
.section amramlo,"aw",%nobits
.balign 4
.set RAM_rv_fault_ready, .
.space 4
.set RAM_rv_fault_active, .
.space 4
.balign 4
.section amforth,"ax"
.endif

NOCODE "(rv-faults-ready)", RVFAULTSREADY /* enable fault THROW path after WARM initialization */
	HART_VAR t0, HART_FAULT_READY, RAM_rv_fault_ready
	li t1, 1
	sw t1, 0(t0)
	NEXT
END RVFAULTSREADY

NOCODE "(rv-faults-not-ready)", RVFAULTSNOTREADY /* gate fault handling during WARM initialization */
	HART_VAR t0, HART_FAULT_READY, RAM_rv_fault_ready
	sw zero, 0(t0)
	NEXT
END RVFAULTSNOTREADY


isrstub:

	# QEMU has no HPE so all of the context is saved here, on
	# ISR_stack. s11 points at the current frame; it is reserved, so
	# no scratch register is needed yet. MIE is 0 until the handler
	# runs +int, so nothing here can be interrupted.
	#
	# Like ARM, the handler gets ISR_stack as its return stack:
	#
	#   ISR_stack top          <- s11 when no handler is running
	#     [ frame ]            <- s11 in the handler
	#     [ handler RS ... ]   <- s5 in the handler
	#     [ saved s11 ]        nested trap: pushed on the handler RS
	#     [ nested frame ]     <- s11 in the nested handler
	#     [ nested RS ... ]
	#
	# The old s11 is pushed on the interrupted return stack (the
	# task's, or the outer handler's when nested) and popped by
	# (exiti).
	#
	# Each new frame goes into free space, just below whatever stack
	# is in use:
	#   - a task was interrupted: its RS lies above ISR_stack, so all
	#     of ISR_stack is free and the frame goes at s11 (its top).
	#   - a handler was interrupted: its RS is inside ISR_stack. From
	#     s11 down to s5 is in use (its RS entries and the s11 just
	#     pushed); below s5 is free. s5 is the first free address, so
	#     the frame goes there.
	# bgeu s5, s11 tells the two apart (s5 at or above s11: a task;
	# below: a handler) without needing a scratch register. It relies
	# on every task RS lying above ISR_stack: core/amforth32.s
	# allocates ISR_stack first, and the .if at the end of
	# rv/mcu/qemu/amforth.s checks it.

	push s11                       # old s11 on the interrupted RS
	bgeu s5, s11, 1f               # task: all of ISR_stack is free
	mv   s11, s5                   # handler: s5 is the first free address
1:	addi s11, s11, -TF_SIZE

	sw ra,    0(s11)
	sw t0,    4(s11)
	sw t1,    8(s11)
	sw t2,   12(s11)
	sw t3,   16(s11)
	sw t4,   20(s11)
	sw t5,   24(s11)
	sw t6,   28(s11)
	sw a0,   32(s11)
	sw a1,   36(s11)
	sw a2,   40(s11)
	sw a3,   44(s11)
	sw a4,   48(s11)
	sw a5,   52(s11)
	sw a6,   56(s11)
	sw a7,   60(s11)
	sw s1,   64(s11)
	sw s2,   68(s11)
	sw s3,   TF_TOS(s11)
	sw s4,   76(s11)
	sw s5,   80(s11)
	sw s6,   84(s11)
	sw s7,   88(s11)
	sw s8,   92(s11)
	sw s9,   96(s11)
	sw s10, 100(s11)
	sw zero, TF_CLAIM(s11)

	csrr t0, mepc                  # a nested trap overwrites these,
	sw t0, TF_MEPC(s11)            # so they go in the frame too
	csrr t0, mstatus
	sw t0, TF_MSTATUS(s11)

	# in-isr? counts the Forth handlers that are running (CH32 does
	# the same in _master_int). It is incremented on the Forth path below and decremented
	# at the top of exiti. Other paths enter exiti at _trap_restore.

	csrr t0, mcause                # exception codes overlap interrupt
	bltz t0, 1f                    # codes so they cannot share slots
	j _trap_exception

1:	slli t0, t0, 1                 # drop the interrupt bit
	srli t0, t0, 1                 # t0 has the interrupt code

.if HARTN > 1
	# A hart above 0: its software interrupt is its wake (hart.wake),
	# handled here, never in Forth: count it, clear it, park if asked
	# (hart.park, the RAM routine hart_park). Hart 0's is as before.
	li t1, 3                       # machine software interrupt
	bne t0, t1, 3f
	HART_BLOCK a0
	la t1, RAM_lower_HARTS
	beq a0, t1, 3f
	lw t1, HART_WAKES(a0)
	addi t1, t1, 1
	sw t1, HART_WAKES(a0)
	call hart_unwake               # keeps a0
	lw t1, HART_PARK(a0)
	beqz t1, _trap_return
	la t1, hart_park
	jalr t1                        # keeps a0
	j _trap_return
3:
.endif
	li t1, MCAUSE_MEI
	bne t0, t1, 2f

	li t1, PLIC_CLAIM              # external: the PLIC has the source
	lw t0, 0(t1)
	beqz t0, _trap_return          # spurious, nothing to complete
	sw t0, TF_CLAIM(s11)
	addi t0, t0, PLIC_SLOT_BASE

2:	li t1, TRAP_SLOTS
	bgeu t0, t1, _trap_return

	sw t0, TF_SLOT(s11)            # save resolved interrupt slot for isr#/trace.save
	slli t0, t0, 2                 # t0 has byte offset into the tables

	la t1, RAM_lower_ram_vector    # check RAM trap table first
	add t1, t1, t0                 # 
	lw t2, 0(t1)                   #
	beqz t2, _trap_return          # if zero (currently) just exit cleanly 

	HART_VAR t0, HART_INISR, IN_ISRQ_ram  # one more Forth handler running
	lw t1, 0(t0)
	addi t1, t1, 1
	sw t1, 0(t0)

	lw t0, USER_HANDLER(s6)        # isolate ISR exception handler from interrupted task
	sw t0, TF_HANDLER(s11)
	sw zero, USER_HANDLER(s6)

	mv s1, t2                      # XT of the Forth handler
.if WANT_DEBUGGER == YES
    /* make sure debugger is disabled */
    lw t0, USER_DEBUG_BREAK(s6)
    sw zero, USER_DEBUG_BREAK(s6)
    sw t0, TF_DEBUG_BREAK(s11)
    mv s7, zero
.endif
	mv s5, s11                     # handler RS starts below its frame
	j DO_EXECUTE                   # ;i compiles the return (exiti)

_trap_return:                      # the context restore is in exiti;
	j _trap_restore                # enter after the in-isr? decrement


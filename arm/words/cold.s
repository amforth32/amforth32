CODEWORD "cold", COLD /* ( i*x -- )(R: j*y -- ) assembler part of startup sequence, booting the VM */
/* This is assembly part of the startup sequence that creates the basic runtime environment for the virtual machine.
   It sets up the hardware, the stack pointers and the forth registers for the WARM word, 
   then boots the virtual machine by jumping to the inner interpreter.

   MCUs may override this to inject additional initialization at specific points.
*/

.if HARTN > 1
   bl harts_init     /* every hart block (arm/hart.s), before its fields */
.endif

.if CORTEXM == YES
   /* Keep fault vectors on their early-boot spin path until WARM. */
   HART_VAR r0, r2, HART_FAULT_READY, RAM_arm_fault_ready
   movs r1, #0
   str r1, [r0]

/* Switch to PSP (to leave MSP for interrupts)
   Note: Switching to Unprivileged mode (nPRIV=1) prevents access to the system control block and such,
   so WARM initializations (like systick-init) and similar would fail.
   Privileged mode is more suitable for development activities.
*/
   mrs r0, control
   orr r0, 2         @ CONTROL = SPSEL
   msr control, r0
   isb               @ flush instruction pipeline

   /* Route MemManage, BusFault and UsageFault to their own vectors. */
   ldr r0, =ARM_SHCSR
   ldr r1, [r0]
   ldr r2, =0x00070000
   orr r1, r1, r2
   str r1, [r0]

   /* A fault handler that returns into THROW owns a one-shot guard. */
   HART_VAR r0, r2, HART_FAULT_ACTIVE, RAM_arm_fault_active
   movs r1, #0
   str r1, [r0]
.endif

   ldr r0, =RAM_upper_TASK0_returnstack
   mov sp, r0
   ldr DSP, =RAM_upper_TASK0_datastack

.if WANT_DEBUGGER == YES
   mov DEBUG, 0
.endif

RAMAFILL ram_vector , 0x00

/* Copy RAM functions from Flash to RAM */
   ldr r0, =RAM_lower_res    
   ldr r1, =FSH_lower_res    
   ldr r2, =RAM_upper_res    

copy_ramfunc:
   cmp r0, r2
   beq done_copy
   ldr r3, [r1], #4
   str r3, [r0], #4
   b copy_ramfunc
    
done_copy:

.if HARTN > 1
   bl harts_launch   /* the other harts, now hart_park is in RAM */
.endif

   ldr FW, =XT_WARM
   b DO_EXECUTE

END COLD

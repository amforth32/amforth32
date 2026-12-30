/* SPDX-License-Identifier: GPL-3.0-only */
/* The an521's part of the harts (multi-core.md step 2), built with
   HARTN > 1: starting CPU1 and waking a hart. QEMU 11.1.3 (info mtree,
   hw/misc/iotkit-sysctl.c, hw/misc/armsse-mhu.c), Secure aliases.

   Start: the SSE-200 system control block. CPU1 waits in reset while
   CPUWAIT bit 1 is set (its reset value); clearing it starts CPU1 from
   the vector table in INITSVTOR1.
   Wake: MHU0, a doorbell each way: CPUnINTR_STAT, _SET, _CLR at
   $00 $04 $08 for CPU0 and $10 $14 $18 for CPU1; a bit set raises that
   core's IRQ 6 (HART_WAKE_IRQ). */

.equ SYSCTL_INITSVTOR1 , 0x50021114
.equ SYSCTL_CPUWAIT    , 0x50021118
.equ MHU0              , 0x50003000
.eqv MHU_STAT , 0x00
.eqv MHU_SET  , 0x04
.eqv MHU_CLR  , 0x08

/* hart_launch: r0 = h (1, the an521 has two cores); uses r1-r3. CPU1
   starts from hart 0's vector table: its reset vector is arm_reset. */
    .thumb_func
hart_launch:
    ldr     r1, =ARM_VTOR           @ hart 0's vector table
    ldr     r1, [r1]
    ldr     r2, =SYSCTL_INITSVTOR1
    str     r1, [r2]
    ldr     r2, =SYSCTL_CPUWAIT
    ldr     r3, [r2]
    bic     r3, r3, #2              @ CPU1 may run
    str     r3, [r2]
    dsb
    isb
    bx      lr

/* hart_woken: r1 = this hart's doorbell, not 0 when woken. Keeps r0;
   uses r1, r2. */
    .thumb_func
hart_woken:
    MRS_MSPLIM r2                   @ h * 8 (hart_entry)
    ldr     r1, =MHU0 + MHU_STAT
    add     r1, r1, r2, lsl #1      @ CPUn's registers at $10 * n
    ldr     r1, [r1]
    bx      lr

/* hart_unwake: clear this hart's doorbell, then its pending bit in the
   NVIC (the MHU line is level: down first), so a WFI waits again.
   Keeps r0; uses r1-r3. */
    .thumb_func
hart_unwake:
    MRS_MSPLIM r2                   @ h * 8
    ldr     r1, =MHU0 + MHU_CLR
    add     r1, r1, r2, lsl #1
    movs    r3, #1
    str     r3, [r1]
    dsb
    ldr     r1, =ARM_NVIC_ICPR
    ldr     r3, =1 << HART_WAKE_IRQ
    str     r3, [r1]
    bx      lr

CODEWORD "hart.wake", HARTWAKE /* ( h -- ) wake hart h */
    dmb                             @ its mail before the wake
    ldr     r0, =MHU0 + MHU_SET
    add     r0, r0, TOS, lsl #4
    movs    r1, #1
    str     r1, [r0]
    loadtos
    NEXT
END HARTWAKE

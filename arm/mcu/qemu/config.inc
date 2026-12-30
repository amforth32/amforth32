.include "core/config.inc"

# return stack: 128 cells (core default 40) for nested includes (lib/fs.frt fs.included)
.equ returnstack_size, 128 * cellsize

.if TARGET_VIRT==1
.equ CORTEXM , NO
.else
.equ CORTEXM , YES
.endif

.if TARGET_MPS2 == YES
    /* SysTick's default processor-clock source runs at 25 MHz on the mps2-an386 QEMU machine. */
    .equ SYSTICK_TICKS_PER_MS, 25000
.endif

.if TARGET_AN521 == YES
    /* QEMU mps2-an521: the SSE-200 system clock, 20 MHz (QEMU mps2-tz.c
       sysclk_frq); measured: #5000 ms takes 5.01 s, as on the an386 */
    .equ SYSTICK_TICKS_PER_MS, 20000
    /* harts (multi-core.md): CPU_IDENTITY's CPUID reads 0 / 1, private to
       each core (Secure alias of $4001F000); the wake is MHU0's IRQ 6 */
    .equ HART_CPUID, 0x5001F000
    .equ HART_WAKE_IRQ, 6
    .if HARTN > 2
    .error "HARTN > 2: the an521 has two cores"
    .endif
.endif

.equ WANT_SEE , YES
.equ WANT_DEBUGGER, YES
.equ WANT_TRANSPILER, YES
.equ WANT_HIST, YES
.equ WANT_IGNORECASE , YES



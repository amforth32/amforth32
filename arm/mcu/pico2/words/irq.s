/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Individual interrupt enable for the RP2350 Cortex-M33 (NVIC).

   Slot numbers are the same as for trap! (the exception number):
      15     SysTick (TICKINT in SYST_CSR)
      16-67  RP2350 IRQ n-16 (TIMER0_IRQ_0 = 16, IO_IRQ_BANK0 = 37,
             UART0_IRQ = 49), NVIC enable / pending bits
   Other slots below 16 are faults, not enabled here (-24).

   +int / -int remain the global switch (PRIMASK). The same slot is
   the same source on the RISC-V side (rv/mcu/pico2/words/irq.s).
*/

.equ IRQ_SLOT_BASE, 16
.equ IRQ_COUNT,     52
.equ TRAP_SLOTS,    IRQ_SLOT_BASE + IRQ_COUNT
.equ SLOT_SYSTICK,  15

CODEWORD "irq.on", IRQ_ON /* ( n -- ) enable interrupt slot n, see trap!, throws if slot n has no handler */
    mov     r0, TOS
    cmp     r0, #TRAP_SLOTS             @ slots past the last IRQ have no source
    bhs     9f
    ldr     r1, =RAM_lower_ram_vector   @ refuse a slot with no handler:
    ldr     r1, [r1, r0, lsl #2]        @ the source would trap forever
    cmp     r1, #0
    beq     8f
    cmp     r0, #IRQ_SLOT_BASE
    bhs     1f
    cmp     r0, #SLOT_SYSTICK
    bne     9f
    ldr     r1, =SYST_CSR               @ SysTick: set TICKINT
    ldr     r2, [r1]
    orr     r2, r2, #2
    str     r2, [r1]
    loadtos
    NEXT

1:  sub     r0, r0, #IRQ_SLOT_BASE      @ r0 = IRQ
    ldr     r1, =ARM_NVIC_ISER
    lsr     r2, r0, #5
    and     r0, r0, #31
    movs    r3, #1
    lsl     r3, r3, r0
    str     r3, [r1, r2, lsl #2]        @ write 1 to set the enable bit
    dsb
    isb
    loadtos
    NEXT

8:  throw   ENOISR                      @ no handler in the slot
9:  throw   -24                         @ invalid numeric argument
END IRQ_ON

CODEWORD "irq.off", IRQ_OFF /* ( n -- ) disable interrupt slot n, see trap! */
    mov     r0, TOS
    cmp     r0, #TRAP_SLOTS
    bhs     9f
    cmp     r0, #IRQ_SLOT_BASE
    bhs     1f
    cmp     r0, #SLOT_SYSTICK
    bne     9f
    ldr     r1, =SYST_CSR               @ SysTick: clear TICKINT
    ldr     r2, [r1]
    bic     r2, r2, #2
    str     r2, [r1]
    ldr     r1, =ARM_ICSR               @ and a SysTick already pending
    mov     r2, #(1 << 25)              @ (PENDSTCLR): no gate after TICKINT
    str     r2, [r1]
    loadtos
    NEXT

1:  sub     r0, r0, #IRQ_SLOT_BASE
    ldr     r1, =ARM_NVIC_ICER
    lsr     r2, r0, #5
    and     r0, r0, #31
    movs    r3, #1
    lsl     r3, r3, r0
    str     r3, [r1, r2, lsl #2]        @ write 1 to clear the enable bit
    dsb
    isb
    loadtos
    NEXT

9:  throw   -24                         @ invalid numeric argument
END IRQ_OFF

CODEWORD "irq.pending?", IRQ_PENDINGQ /* ( n -- f ) interrupt slot n is pending (NVIC, or SysTick in ICSR) */
    mov     r0, TOS
    cmp     r0, #TRAP_SLOTS
    bhs     9f
    cmp     r0, #IRQ_SLOT_BASE
    bhs     1f
    cmp     r0, #SLOT_SYSTICK
    bne     9f
    ldr     r1, =ARM_ICSR               @ SysTick: PENDSTSET, bit 26
    ldr     r1, [r1]
    lsr     r1, r1, #26
    b       2f

1:  sub     r0, r0, #IRQ_SLOT_BASE
    ldr     r1, =ARM_NVIC_ISPR
    lsr     r2, r0, #5
    ldr     r1, [r1, r2, lsl #2]
    and     r0, r0, #31
    lsr     r1, r1, r0

2:  and     r1, r1, #1
    rsb     TOS, r1, #0                 @ 0 or -1
    NEXT

9:  throw   -24                         @ invalid numeric argument
END IRQ_PENDINGQ

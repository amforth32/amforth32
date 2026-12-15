/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Pico 2 W (RP2350), Arm Cortex-M33: vector table, IMAGE_DEF block and
   _start, all at the start of the image (0x20000000).

   Replaces arm/vectors.s: reset goes to _start, not straight to COLD,
   because over SWD the core arrives from the boot ROM, not from reset.
   SysTick and the 52 RP2350 IRQs (exceptions 16-67) enter isrstub
   (arm/isr.s), which runs the trap! slot of the exception number:
   slot 16 + n is IRQ n, as on the RISC-V side. _start disables every
   NVIC IRQ the boot ROM may have left on; irq.on enables one
   (words/irq.s). Faults print on UART0 (fault_report), then stop.
*/

vector_table:
.word RAM_upper_ISR_stack @ 00: initial MSP value
.word _start          @ 01: Reset Vector
.word fault_report    @ 02: NMI
.word fault_report    @ 03: HARD fault
.word fault_report    @ 04: MPU fault
.word fault_report    @ 05: bus fault
.word fault_report    @ 06: usage fault
.word fault_report    @ 07: secure fault
.word 0               @ 08: Reserved
.word 0               @ 09: Reserved
.word 0               @ 10: Reserved
.word fault_report    @ 11: SVCall handler
.word fault_report    @ 12: Debug monitor handler
.word 0               @ 13: Reserved
.word fault_report    @ 14: PendSV handler
.word isrstub         @ 15: SysTick handler
.rept 52
.word isrstub         @ 16-67: RP2350 IRQ 0-51 (slot = exception number)
.endr

/*
   IMAGE_DEF block (RP2350 datasheet, boot ROM "block" format), within the
   first 4K: an Arm secure executable for the RP2350. The boot ROM takes
   the vector table at the image start (0x10000000, the start of flash).
*/
.p2align 2
.word 0xffffded3            @ PICOBIN_BLOCK_MARKER_START
.byte 0x42, 0x01            @ IMAGE_TYPE item, 1 word
.hword 0x1021               @   EXE | SECURITY = S | CPU = ARM | CHIP = RP2350
.byte 0xff                  @ LAST item
.hword 1                    @   words of items above
.byte 0
.word 0                     @ offset to next block: none (loop to self)
.word 0xab123579            @ PICOBIN_BLOCK_MARKER_END

/* zero [r0, r1), word aligned; r2 = 0 */
.macro ZERO_RANGE
1:  cmp r0, r1
    bhs 2f
    str r2, [r0], #4
    b 1b
2:
.endm

/* Start a PLL (RP2350 datasheet / pico-sdk pll_init): the PLL is out of
   reset and powered down. Uses r1-r3. */
.macro PLL_START base, refdiv, fbdiv, postdiv1, postdiv2
    ldr r3, =\base
    movs r1, #\refdiv
    str r1, [r3, #PLL_CS]
    movs r1, #\fbdiv
    str r1, [r3, #PLL_FBDIV_INT]
    ldr r2, =\base + REG_CLR + PLL_PWR
    movs r1, #(PLL_PWR_PD | PLL_PWR_VCOPD)  @ power up the PLL and its VCO
    str r1, [r2]
1:  ldr r1, [r3, #PLL_CS]
    cmp r1, #0
    bge 1b                      @ until LOCK (bit 31)
    ldr r1, =(\postdiv1 << 16) | (\postdiv2 << 12)
    str r1, [r3, #PLL_PRIM]
    movs r1, #PLL_PWR_POSTDIVPD @ then the post dividers
    str r1, [r2]
.endm

.thumb_func
.global _start
_start:
    cpsid i                     @ no interrupts until COLD's state is set up

    movs r0, #0                 @ thread mode on MSP, privileged
    msr control, r0
    isb

    ldr r0, =ARM_VTOR           @ our vector table, and its stack
    ldr r1, =vector_table
    str r1, [r0]
    ldr r1, [r1]
    msr msp, r1

    ldr r0, =SYST_CSR           @ SysTick off (warm runs systick.init)
    movs r1, #0
    str r1, [r0]

    mvn r1, #0                  @ NVIC: disable and unpend IRQs 0-63
    ldr r0, =ARM_NVIC_ICER      @ (the boot ROM uses USB interrupts)
    str r1, [r0]
    str r1, [r0, #4]
    ldr r0, =ARM_NVIC_ICPR
    str r1, [r0]
    str r1, [r0, #4]
    dsb
    isb

    /* --- clocks, resets, console pins, UART0 (rp2350.inc) ---
       Same sequence as rv/mcu/pico2/pico2.startup. Change only the SRC
       field of a running clock: rewriting a whole CTRL register can
       switch the (not glitchless) aux mux under a running clock and
       hang the chip and the debug port. */

    ldr r0, =CLOCKS_BASE

    /* 1. clk_sys <- clk_ref (the boot ROM may have left it on a PLL) */
    movs r1, #1
    ldr r2, =CLOCKS_BASE + REG_CLR + CLK_SYS_CTRL
    str r1, [r2]
1:  ldr r2, [r0, #CLK_SYS_SELECTED]
    tst r2, #1
    beq 1b

    /* 2. XOSC on, unless already stable (rewriting CTRL could stop it) */
    ldr r3, =XOSC_BASE
    ldr r1, [r3, #XOSC_STATUS]
    cmp r1, #0
    blt 3f                      @ STABLE is bit 31
    ldr r1, =XOSC_FREQ_1_15MHZ
    str r1, [r3, #XOSC_CTRL]
    ldr r1, =XOSC_STARTUP_DELAY
    str r1, [r3, #XOSC_STARTUP]
    ldr r1, =XOSC_ENABLE
    ldr r2, =XOSC_BASE + REG_SET + XOSC_CTRL
    str r1, [r2]
2:  ldr r1, [r3, #XOSC_STATUS]
    cmp r1, #0
    bge 2b

    /* 3. clk_ref <- XOSC, divide by 1 (SRC only); clk_sys = clk_ref */
3:  ldr r1, =CLK_DIV_1
    str r1, [r0, #CLK_REF_DIV]
    ldr r1, [r0, #CLK_REF_CTRL]
    bic r1, r1, #3
    orr r1, r1, #CLK_REF_SRC_XOSC
    str r1, [r0, #CLK_REF_CTRL]
4:  ldr r1, [r0, #CLK_REF_SELECTED]
    tst r1, #(1 << CLK_REF_SRC_XOSC)
    beq 4b
    ldr r1, =CLK_DIV_1
    str r1, [r0, #CLK_SYS_DIV]

    /* 4. clk_peri off (the boot ROM may run it from PLL_USB) */
    ldr r2, =CLOCKS_BASE + REG_CLR + CLK_PERI_CTRL
    ldr r1, =CLK_PERI_ENABLE
    str r1, [r2]
    movs r1, #64                @ let the old clock stop
5:  subs r1, #1
    bne 5b

.if WANT_PLL
    /* 4a. PLL_SYS 150 MHz, PLL_USB 48 MHz: reset, start, wait for lock */
    ldr r1, =RESET_PLL_SYS | RESET_PLL_USB
    ldr r2, =RESETS_BASE + REG_SET + RESETS_RESET
    str r1, [r2]
    ldr r2, =RESETS_BASE + REG_CLR + RESETS_RESET
    str r1, [r2]
    ldr r3, =RESETS_BASE
10: ldr r2, [r3, #RESETS_RESET_DONE]
    and r2, r2, r1
    cmp r2, r1
    bne 10b
    PLL_START PLL_SYS_BASE, PLL_SYS_REFDIV, PLL_SYS_FBDIV, PLL_SYS_POSTDIV1, PLL_SYS_POSTDIV2
    PLL_START PLL_USB_BASE, PLL_USB_REFDIV, PLL_USB_FBDIV, PLL_USB_POSTDIV1, PLL_USB_POSTDIV2

    /* 4b. clk_sys <- PLL_SYS: set AUXSRC (0 = PLL_SYS) while SRC is still
       clk_ref, then switch SRC to aux (the glitchless mux), SRC only */
    ldr r2, =CLOCKS_BASE + REG_CLR + CLK_SYS_CTRL
    ldr r1, =CLK_SYS_AUXSRC
    str r1, [r2]
    ldr r2, =CLOCKS_BASE + REG_SET + CLK_SYS_CTRL
    movs r1, #1
    str r1, [r2]
11: ldr r2, [r0, #CLK_SYS_SELECTED]
    tst r2, #2                  @ one-hot: bit 1 = aux
    beq 11b
.endif

    /* 4c. clk_peri <- CLK_PERI_SRC (PLL_USB, or clk_sys without PLL),
       divide by 1, start */
    ldr r2, =CLOCKS_BASE + REG_CLR + CLK_PERI_CTRL
    ldr r1, =CLK_PERI_AUXSRC
    str r1, [r2]
    ldr r2, =CLOCKS_BASE + REG_SET + CLK_PERI_CTRL
    ldr r1, =CLK_PERI_SRC << 5
    str r1, [r2]
    ldr r1, =CLK_DIV_1
    str r1, [r0, #CLK_PERI_DIV]
    ldr r1, =CLK_PERI_ENABLE
    str r1, [r2]

    /* 5. IO_BANK0, PADS_BANK0, TIMER0, UART0 out of reset */
    ldr r1, =RESET_IO_BANK0 | RESET_PADS_BANK0 | RESET_TIMER0 | RESET_UART0
    ldr r2, =RESETS_BASE + REG_CLR + RESETS_RESET
    str r1, [r2]
    ldr r3, =RESETS_BASE
6:  ldr r2, [r3, #RESETS_RESET_DONE]
    bics r2, r1, r2             @ bits of the mask not yet done
    bne 6b

    /* 6. GP0 / GP1: pad (still isolated), FUNCSEL UART, then connect */
    ldr r3, =PADS_BANK0_BASE
    ldr r1, =PAD_UART_TX
    str r1, [r3, #PADS_GPIO0]
    ldr r1, =PAD_UART_RX
    str r1, [r3, #PADS_GPIO1]
    ldr r3, =IO_BANK0_BASE
    movs r1, #FUNCSEL_UART
    str r1, [r3, #IO_GPIO0_CTRL]
    str r1, [r3, #IO_GPIO1_CTRL]
    ldr r3, =PADS_BANK0_BASE + REG_CLR
    ldr r1, =PAD_ISO
    str r1, [r3, #PADS_GPIO0]
    str r1, [r3, #PADS_GPIO1]

    /* 7. UART0: BAUD 8N1 from CLK_PERI_HZ, FIFOs on */
    ldr r3, =UART0_BASE
    movs r1, #0
    str r1, [r3, #UART_CR]
    ldr r1, =UART_IBRD_VAL
    str r1, [r3, #UART_IBRD]
    ldr r1, =UART_FBRD_VAL
    str r1, [r3, #UART_FBRD]
    ldr r1, =UART_LCR_H_8N1     @ latches IBRD / FBRD
    str r1, [r3, #UART_LCR_H]
    ldr r1, =UART_CR_ON
    str r1, [r3, #UART_CR]

    /* 8. TIMER0 at 1 MHz (ms, tick@): its tick generator from clk_ref.
       (No step 9: MTIME is the RISC-V timer; Arm uses SysTick.) */
    ldr r3, =TICKS_BASE
    movs r1, #0
    str r1, [r3, #TICKS_TIMER0_CTRL]
    ldr r1, =TICKS_CYCLES_1US
    str r1, [r3, #TICKS_TIMER0_CYCLES]
    movs r1, #1
    str r1, [r3, #TICKS_TIMER0_CTRL]

.if WANT_FIRSTLIGHT == YES
    /* bring-up only: 'U' (0x55, a square wave) forever, no Forth */
    ldr r3, =UART0_BASE
    movs r1, #0x55
7:  ldr r2, [r3, #UART_FR]
    tst r2, #UART_FR_TXFF
    bne 7b
    str r1, [r3, #UART_DR]
    b 7b
.endif

    /* SRAM is not cleared at power up. Clear RAM (what QEMU starts
       with zeroed). FLASH and PVFLASH are the QSPI flash: left alone.
       .data is empty on this target; amramres (words/flash.k) is
       copied by COLD (arm/words/cold.s). */

    movs r2, #0

    ldr r0, =ram.start
    ldr r1, =RAM_ORIGIN
    ldr r3, =RAM_SIZE
    add r1, r1, r3
    ZERO_RANGE

    cpsie i                     @ as after reset; NVIC IRQs stay off
    ldr r0, =PFA_COLD
    bx r0

/* A fault (or NMI, SVC, PendSV, debug monitor): print
     *** fault ipsr pc cfsr: xxxxxxxx xxxxxxxx xxxxxxxx
   on UART0 (polled), then stop. pc is the stacked pc, from the stack
   the exception used (EXC_RETURN bit 2: PSP, the Forth tasks). */
.thumb_func
fault_report:
    cpsid i
    tst lr, #4
    ite eq
    mrseq r4, msp
    mrsne r4, psp
    ldr r5, [r4, #24]           @ stacked pc
    ldr r6, =fault_text
1:  ldrb r0, [r6], #1
    cbz r0, 2f
    bl fault_emit
    b 1b
2:  mrs r1, ipsr
    bl fault_hex
    mov r1, r5
    bl fault_hex
    ldr r1, =ARM_CFSR
    ldr r1, [r1]
    bl fault_hex
    movs r0, #13
    bl fault_emit
    movs r0, #10
    bl fault_emit
3:  b 3b

.thumb_func
fault_hex:                      @ r1 as 8 hex digits and a space
    push {r4, lr}
    movs r4, #8
1:  lsrs r0, r1, #28
    adds r0, #48
    cmp r0, #58
    blo 2f
    adds r0, #39                @ a-f
2:  bl fault_emit
    lsls r1, r1, #4
    subs r4, #1
    bne 1b
    movs r0, #32
    bl fault_emit
    pop {r4, pc}

.thumb_func
fault_emit:                     @ r0 to UART0, waits while the FIFO is full
    ldr r2, =UART0_BASE
1:  ldr r3, [r2, #UART_FR]
    tst r3, #UART_FR_TXFF
    bne 1b
    str r0, [r2, #UART_DR]
    bx lr

fault_text:
    .asciz "\r\n*** fault ipsr pc cfsr: "
    .p2align 2

.ltorg

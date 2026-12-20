/* SPDX-License-Identifier: GPL-3.0-only */
/*
   CYW43439 (Wi-Fi / BT chip of the Pico 2 W): the chip's pins and the
   gSPI bit layer, bit-banged through SIO. Everything above this is
   Forth (lib/pico2/cyw.frt); the RISC-V copy is rv/mcu/pico2/words/cyw-spi.s.
   Pins and CYW_SPI_HALF are in rp2350.inc.

   gSPI is half duplex on WL_D. Bits go MSB first. The host drives WL_D
   while WL_CLK is low and the chip samples on the rising edge; for reads
   the host samples just before the rising edge (as embassy-rs cyw43-pio).
   After the command (and any data) the host releases WL_D and reads the
   words, then a 32-bit status word; WL_CS goes high at the end.
   Scratch (r0-r5 only): r0 SIO_BASE, r1 pin mask / delay count / sample,
   r2 buffer pointer, r3 bit count, r4 shift register, r5 word count.
*/

.macro CYW_DELAY                  @ half a clock period
.if CYW_SPI_HALF
    mov r1, #CYW_SPI_HALF
9:  subs r1, r1, #1
    bne 9b
.endif
.endm

.macro CYW_CLK_PULSE              @ WL_CLK high (rising edge), half period, low
    mov r1, #(1 << WL_CLK_PIN)
    str r1, [r0, #SIO_GPIO_OUT_SET]
    CYW_DELAY
    mov r1, #(1 << WL_CLK_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]
.endm

.macro CYW_TX32                   @ send r4, MSB first; WL_CLK low at the end
    mov r3, #32
8:  mov r1, #(1 << WL_D_PIN)
    lsls r4, r4, #1               @ MSB into carry
    ite cs
    strcs r1, [r0, #SIO_GPIO_OUT_SET]
    strcc r1, [r0, #SIO_GPIO_OUT_CLR]
    CYW_DELAY
    CYW_CLK_PULSE                 @ the chip samples on the rising edge
    subs r3, r3, #1
    bne 8b
.endm

.macro CYW_RX32                   @ read 32 bits into r4; WL_D must be an input
    mov r3, #32
    mov r4, #0
8:  CYW_DELAY
    ldr r1, [r0, #SIO_GPIO_IN]    @ sample, then the rising edge
    ubfx r1, r1, #WL_D_PIN, #1
    orr r4, r1, r4, lsl #1
    CYW_CLK_PULSE
    subs r3, r3, #1
    bne 8b
.endm

.macro CYW_STATUS                 @ status word into TOS, WL_CS high, WL_D output low
    CYW_RX32
    mov TOS, r4
    mov r1, #(1 << WL_CS_PIN)
    str r1, [r0, #SIO_GPIO_OUT_SET]
    mov r1, #(1 << WL_D_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]
    str r1, [r0, #SIO_GPIO_OE_SET]
.endm

CODEWORD "cyw.wl.pins", CYW_WL_PINS /* ( -- ) CYW43 pins to SIO: chip off, CS high, CLK and data low */
    ldr r0, =SIO_BASE
    mov r1, #(1 << WL_CS_PIN)
    str r1, [r0, #SIO_GPIO_OUT_SET]
    ldr r1, =(1 << WL_ON_PIN) | (1 << WL_D_PIN) | (1 << WL_CLK_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]
    ldr r1, =(1 << WL_ON_PIN) | (1 << WL_D_PIN) | (1 << WL_CS_PIN) | (1 << WL_CLK_PIN)
    str r1, [r0, #SIO_GPIO_OE_SET]
    ldr r0, =PADS_BANK0_BASE
    ldr r1, =PAD_WL_OUT
    str r1, [r0, #4 + 4 * WL_ON_PIN]
    str r1, [r0, #4 + 4 * WL_CS_PIN]
    str r1, [r0, #4 + 4 * WL_CLK_PIN]
    ldr r1, =PAD_WL_D
    str r1, [r0, #4 + 4 * WL_D_PIN]
    ldr r0, =IO_BANK0_BASE
    mov r1, #FUNCSEL_SIO
    str r1, [r0, #4 + 8 * WL_ON_PIN]
    str r1, [r0, #4 + 8 * WL_D_PIN]
    str r1, [r0, #4 + 8 * WL_CS_PIN]
    str r1, [r0, #4 + 8 * WL_CLK_PIN]
    ldr r0, =PADS_BANK0_BASE + REG_CLR
    mov r1, #PAD_ISO              @ connect the pads last
    str r1, [r0, #4 + 4 * WL_ON_PIN]
    str r1, [r0, #4 + 4 * WL_D_PIN]
    str r1, [r0, #4 + 4 * WL_CS_PIN]
    str r1, [r0, #4 + 4 * WL_CLK_PIN]
    NEXT
END CYW_WL_PINS

CODEWORD "cyw.wl.on", CYW_WL_ON /* ( -- ) WL_REG_ON high: CYW43 chip on */
    ldr r0, =SIO_BASE
    mov r1, #(1 << WL_ON_PIN)
    str r1, [r0, #SIO_GPIO_OUT_SET]
    NEXT
END CYW_WL_ON

CODEWORD "cyw.wl.off", CYW_WL_OFF /* ( -- ) WL_REG_ON low: CYW43 chip off */
    ldr r0, =SIO_BASE
    mov r1, #(1 << WL_ON_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]
    NEXT
END CYW_WL_OFF

CODEWORD "cyw.spi.tx", CYW_SPI_TX /* ( addr n -- status ) gSPI: send n words from addr (command word first), read status */
    mov r5, TOS                   @ n
    loadtos
    mov r2, TOS                   @ addr
    ldr r0, =SIO_BASE
    mov r1, #(1 << WL_CS_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]   @ CS low
    cmp r5, #0
    beq 2f
1:  ldr r4, [r2], #4
    CYW_TX32
    subs r5, r5, #1
    bne 1b
2:  mov r1, #(1 << WL_D_PIN)
    str r1, [r0, #SIO_GPIO_OE_CLR]    @ turnaround
    CYW_STATUS
    NEXT
END CYW_SPI_TX

CODEWORD "cyw.spi.rx", CYW_SPI_RX /* ( cmd addr n -- status ) gSPI: send cmd, read n words to addr, read status */
    mov r5, TOS                   @ n
    ldr r2, [DSP]                 @ addr
    ldr r4, [DSP, #4]             @ cmd
    add DSP, DSP, #8
    ldr r0, =SIO_BASE
    mov r1, #(1 << WL_CS_PIN)
    str r1, [r0, #SIO_GPIO_OUT_CLR]   @ CS low
    CYW_TX32
    mov r1, #(1 << WL_D_PIN)
    str r1, [r0, #SIO_GPIO_OE_CLR]    @ turnaround
    cmp r5, #0
    beq 2f
1:  CYW_RX32
    str r4, [r2], #4
    subs r5, r5, #1
    bne 1b
2:  CYW_STATUS
    NEXT
END CYW_SPI_RX

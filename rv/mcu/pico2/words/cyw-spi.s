# SPDX-License-Identifier: GPL-3.0-only
#
# CYW43439 (Wi-Fi / BT chip of the Pico 2 W): the chip's pins and the
# gSPI bit layer, bit-banged through SIO. Everything above this is
# Forth (lib/pico2/cyw.frt); the Arm copy is arm/mcu/pico2/words/cyw-spi.s.
# Pins and CYW_SPI_HALF are in rp2350.inc.
#
# gSPI is half duplex on WL_D. Bits go MSB first. The host drives WL_D
# while WL_CLK is low and the chip samples on the rising edge; for reads
# the host samples just before the rising edge (as embassy-rs cyw43-pio).
# After the command (and any data) the host releases WL_D and reads the
# words, then a 32-bit status word; WL_CS goes high at the end.
# Scratch: t0 SIO_BASE, t1 delay count, t2 pin mask / sample,
# t3 bit count, t4 shift register, t5 word count, t6 buffer pointer.

.macro CYW_DELAY                 # half a clock period
.if CYW_SPI_HALF
    li t1, CYW_SPI_HALF
9:  addi t1, t1, -1
    bnez t1, 9b
.endif
.endm

.macro CYW_TX32                  # send t4, MSB first; WL_CLK low at the end
    li t3, 32
8:  li t2, 1 << WL_D_PIN
    bltz t4, 7f
    sw t2, SIO_GPIO_OUT_CLR(t0)
    j 6f
7:  sw t2, SIO_GPIO_OUT_SET(t0)
6:  CYW_DELAY
    li t2, 1 << WL_CLK_PIN
    sw t2, SIO_GPIO_OUT_SET(t0)  # rising edge: the chip samples
    slli t4, t4, 1
    CYW_DELAY
    sw t2, SIO_GPIO_OUT_CLR(t0)
    addi t3, t3, -1
    bnez t3, 8b
.endm

.macro CYW_RX32                  # read 32 bits into t4; WL_D must be an input
    li t3, 32
    li t4, 0
8:  CYW_DELAY
    lw t2, SIO_GPIO_IN(t0)       # sample, then the rising edge
    srli t2, t2, WL_D_PIN
    andi t2, t2, 1
    slli t4, t4, 1
    or t4, t4, t2
    li t2, 1 << WL_CLK_PIN
    sw t2, SIO_GPIO_OUT_SET(t0)
    CYW_DELAY
    sw t2, SIO_GPIO_OUT_CLR(t0)
    addi t3, t3, -1
    bnez t3, 8b
.endm

.macro CYW_STATUS                # status word into TOS, WL_CS high, WL_D output low
    CYW_RX32
    mv s3, t4
    li t2, 1 << WL_CS_PIN
    sw t2, SIO_GPIO_OUT_SET(t0)
    li t2, 1 << WL_D_PIN
    sw t2, SIO_GPIO_OUT_CLR(t0)
    sw t2, SIO_GPIO_OE_SET(t0)
.endm

CODEWORD "cyw.wl.pins", CYW_WL_PINS /* ( -- ) CYW43 pins to SIO: chip off, CS high, CLK and data low */
    li t0, SIO_BASE
    li t2, 1 << WL_CS_PIN
    sw t2, SIO_GPIO_OUT_SET(t0)
    li t2, (1 << WL_ON_PIN) | (1 << WL_D_PIN) | (1 << WL_CLK_PIN)
    sw t2, SIO_GPIO_OUT_CLR(t0)
    li t2, (1 << WL_ON_PIN) | (1 << WL_D_PIN) | (1 << WL_CS_PIN) | (1 << WL_CLK_PIN)
    sw t2, SIO_GPIO_OE_SET(t0)
    li t0, PADS_BANK0_BASE
    li t2, PAD_WL_OUT
    sw t2, 4 + 4 * WL_ON_PIN(t0)
    sw t2, 4 + 4 * WL_CS_PIN(t0)
    sw t2, 4 + 4 * WL_CLK_PIN(t0)
    li t2, PAD_WL_D
    sw t2, 4 + 4 * WL_D_PIN(t0)
    li t0, IO_BANK0_BASE
    li t2, FUNCSEL_SIO
    sw t2, 4 + 8 * WL_ON_PIN(t0)
    sw t2, 4 + 8 * WL_D_PIN(t0)
    sw t2, 4 + 8 * WL_CS_PIN(t0)
    sw t2, 4 + 8 * WL_CLK_PIN(t0)
    li t0, PADS_BANK0_BASE + REG_CLR
    li t2, PAD_ISO               # connect the pads last
    sw t2, 4 + 4 * WL_ON_PIN(t0)
    sw t2, 4 + 4 * WL_D_PIN(t0)
    sw t2, 4 + 4 * WL_CS_PIN(t0)
    sw t2, 4 + 4 * WL_CLK_PIN(t0)
    NEXT
END CYW_WL_PINS

CODEWORD "cyw.wl.on", CYW_WL_ON /* ( -- ) WL_REG_ON high: CYW43 chip on */
    li t0, SIO_BASE
    li t2, 1 << WL_ON_PIN
    sw t2, SIO_GPIO_OUT_SET(t0)
    NEXT
END CYW_WL_ON

CODEWORD "cyw.wl.off", CYW_WL_OFF /* ( -- ) WL_REG_ON low: CYW43 chip off */
    li t0, SIO_BASE
    li t2, 1 << WL_ON_PIN
    sw t2, SIO_GPIO_OUT_CLR(t0)
    NEXT
END CYW_WL_OFF

CODEWORD "cyw.spi.tx", CYW_SPI_TX /* ( addr n -- status ) gSPI: send n words from addr (command word first), read status */
    mv t5, s3                    # n
    loadtos
    mv t6, s3                    # addr
    li t0, SIO_BASE
    li t2, 1 << WL_CS_PIN
    sw t2, SIO_GPIO_OUT_CLR(t0)  # CS low
    beqz t5, 2f
1:  lw t4, 0(t6)
    CYW_TX32
    addi t6, t6, 4
    addi t5, t5, -1
    bnez t5, 1b
2:  li t2, 1 << WL_D_PIN
    sw t2, SIO_GPIO_OE_CLR(t0)   # turnaround
    CYW_STATUS
    NEXT
END CYW_SPI_TX

CODEWORD "cyw.spi.rx", CYW_SPI_RX /* ( cmd addr n -- status ) gSPI: send cmd, read n words to addr, read status */
    mv t5, s3                    # n
    lw t6, 0(s4)                 # addr
    lw t4, 4(s4)                 # cmd
    addi s4, s4, 8
    li t0, SIO_BASE
    li t2, 1 << WL_CS_PIN
    sw t2, SIO_GPIO_OUT_CLR(t0)  # CS low
    CYW_TX32
    li t2, 1 << WL_D_PIN
    sw t2, SIO_GPIO_OE_CLR(t0)   # turnaround
    beqz t5, 2f
1:  CYW_RX32
    sw t4, 0(t6)
    addi t6, t6, 4
    addi t5, t5, -1
    bnez t5, 1b
2:  CYW_STATUS
    NEXT
END CYW_SPI_RX

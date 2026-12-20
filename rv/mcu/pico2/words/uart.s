# SPDX-License-Identifier: GPL-3.0-only
#
# Console on the RP2350 PL011 UART0 (GP0 TX, GP1 RX), 115200 8N1.
# Clocks, pins and the UART itself are set up by the startup
# (pico2.startup), so the console works before any Forth runs.

COLON "serial.init", SERIAL_INIT /* ( -- ) set up the console UART; done by the startup on the Pico 2 */
    .word XT_EXIT
END SERIAL_INIT

COLON "usart1.init", USART1_INIT /* ( -- ) console init called by the turnkey; the Pico 2 console is UART0 */
    .word XT_SERIAL_INIT
    .word XT_EXIT
END USART1_INIT

CODEWORD "serial-key", SERIAL_KEY /* ( -- c ) wait for and read a character from the console UART */
    savetos
    li t0, UART0_BASE
1:  lw t1, UART_FR(t0)
    andi t1, t1, UART_FR_RXFE
    bnez t1, 1b
    lw s3, UART_DR(t0)
    andi s3, s3, 0xff         # drop the error bits
    NEXT
END SERIAL_KEY

CODEWORD "serial-key?", SERIAL_KEYQ /* ( -- f ) true if a character is waiting in the console UART */
    savetos
    li t0, UART0_BASE
    lw t1, UART_FR(t0)
    andi t1, t1, UART_FR_RXFE
    seqz s3, t1               # 1 if not empty
    neg s3, s3                # -1 or 0
    NEXT
END SERIAL_KEYQ

CODEWORD "serial-emit", SERIAL_EMIT /* ( c -- ) wait for room and send a character to the console UART */
    li t0, UART0_BASE
1:  lw t1, UART_FR(t0)
    andi t1, t1, UART_FR_TXFF
    bnez t1, 1b
    sw s3, UART_DR(t0)
    loadtos
    NEXT
END SERIAL_EMIT

CODEWORD "serial-emit?", SERIAL_EMITQ /* ( -- f ) true if the console UART can take a character */
    savetos
    li t0, UART0_BASE
    lw t1, UART_FR(t0)
    andi t1, t1, UART_FR_TXFF
    seqz s3, t1               # 1 if not full
    neg s3, s3                # -1 or 0
    NEXT
END SERIAL_EMITQ

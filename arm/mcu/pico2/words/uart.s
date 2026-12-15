/* SPDX-License-Identifier: GPL-3.0-only */
/*
   Console on the RP2350 PL011 UART0 (GP0 TX, GP1 RX), 115200 8N1.
   Clocks, pins and the UART itself are set up by the startup, so the
   console works before any Forth runs. After arm/mcu/qemu/words/uart-pl011.s.
*/

CODEWORD "uart-init", UART_INIT /* ( base -- ) set up the console UART at base; done by the startup on the Pico 2 */
    loadtos
    NEXT
END UART_INIT

CODEWORD "serial-emit", SERIAL_EMIT /* ( c -- ) wait for room and send a character to the console UART */
    ldr r1, =UART0_BASE
1:  ldr r2, [r1, #UART_FR]
    tst r2, #UART_FR_TXFF
    bne 1b
    str TOS, [r1, #UART_DR]
    loadtos
    NEXT
END SERIAL_EMIT

CODEWORD "serial-emit?", SERIAL_EMITQ /* ( -- f ) true if the console UART can take a character */
    savetos
    mov TOS, #0
    ldr r1, =UART0_BASE
    ldr r2, [r1, #UART_FR]
    tst r2, #UART_FR_TXFF
    bne 1f
    mvns TOS, TOS
1:  NEXT
END SERIAL_EMITQ

CODEWORD "serial-key", SERIAL_KEY /* ( -- c ) wait for and read a character from the console UART */
    savetos
    ldr r1, =UART0_BASE
1:  ldr r2, [r1, #UART_FR]
    tst r2, #UART_FR_RXFE
    bne 1b
    ldr TOS, [r1, #UART_DR]
    and TOS, TOS, #0xff        @ drop the error bits
    NEXT
END SERIAL_KEY

CODEWORD "serial-key?", SERIAL_KEYQ /* ( -- f ) true if a character is waiting in the console UART */
    savetos
    mov TOS, #0
    ldr r1, =UART0_BASE
    ldr r2, [r1, #UART_FR]
    tst r2, #UART_FR_RXFE
    bne 1f
    mvns TOS, TOS
1:  NEXT
END SERIAL_KEYQ

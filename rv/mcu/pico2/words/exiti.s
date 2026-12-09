# SPDX-License-Identifier: GPL-3.0-only
#
# Replaces rv/words/exiti.s (PLIC, QEMU) until the Pico 2 interrupt
# stage. Interrupts are off, so no handler can return here.

NOCODE "(exiti)", EXITI /* return from interrupt handler; compiled by ;i. Pico 2: interrupts not yet supported, stops */
1:  j 1b
END EXITI

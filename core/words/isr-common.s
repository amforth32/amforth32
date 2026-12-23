/* # SPDX-License-Identifier: GPL-3.0-only */

.if HARTN > 1
COLON "in-isr?", IN_ISRQ /* ( -- a ) TRUE when running an ISR handler: this hart's */
    .word XT_HARTNUM, XT_HARTAT, XT_DOLITERAL, HART_INISR, XT_PLUS, XT_EXIT
END IN_ISRQ
.else
VARIABLE "in-isr?" , IN_ISRQ /* TRUE when running an ISR handler */
END IN_ISRQ
.endif

VALUE "isr.disarm", ISRDOTDISARM, -1 /* ( -- f ) disarm trap slot on unhandled ISR throw */
END ISRDOTDISARM



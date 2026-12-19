/* # SPDX-License-Identifier: GPL-3.0-only */

VARIABLE "in-isr?" , IN_ISRQ /* TRUE when running an ISR handler */
END IN_ISRQ

VALUE "isr.disarm", ISRDOTDISARM, -1 /* ( -- f ) disarm trap slot on unhandled ISR throw */
END ISRDOTDISARM



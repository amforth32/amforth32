# SPDX-License-Identifier: GPL-3.0-only

# Pictured numeric output (PNO) uses a buffer of hold_size bytes in each
# task block (core/amforth32.s): <# # #s hold holds sign #> and the words
# built on them are safe in every task, and independent of pad.

USER "hld", HLD, USER_HLD /* PNO: current write position in this task's hold buffer */
END HLD

COLON "hld0", HLD0 /* ( -- a ) PNO: end of this task's hold buffer; digits grow down from a */
    .word XT_UP_FETCH, XT_DOLITERAL, USER_HLD0, XT_PLUS, XT_EXIT
END HLD0

COLON "hold", HOLD /* ( c -- ) PNO: prepend character, move HLD; -17 when the buffer is full */
    .word XT_HLD, XT_FETCH, XT_1MINUS
    # below the start of the buffer (hld0 - hold_size)? overflow
    .word XT_DUP, XT_HLD0, XT_DOLITERAL, hold_size, XT_MINUS, XT_ULESS
    .word XT_DOCONDBRANCH, 1f
    .word XT_DOLITERAL, ENUMOVR, XT_THROW
1:  .word XT_DUP, XT_HLD, XT_STORE, XT_CSTORE, XT_EXIT
END HOLD

COLON "holds", HOLDS /* ( c-addr u -- ) PNO: prepend a string; -17 when the buffer is full */
1:  .word XT_DUP, XT_DOCONDBRANCH, 2f
    .word XT_1MINUS, XT_2DUP, XT_PLUS, XT_CFETCH, XT_HOLD, XT_DOBRANCH, 1b
2:  .word XT_2DROP, XT_EXIT
END HOLDS

# SPDX-License-Identifier: GPL-3.0-only

COLON "defer", DEFER /* ( "name" -- ) create deferred word "name" */
    .word XT_FLAGDOTDEFER
    .word XT_DOTO
    .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTWORD
.endif
    .word XT_DOCREATE
    .word XT_REVEAL
    .word XT_COMPILE
    .word PFA_DODEFER
    .word XT_ZERO
    .word XT_RAMCOMMA
    .word XT_LBRACKET
    .word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTEND
.endif
    .word XT_EXIT
END DEFER



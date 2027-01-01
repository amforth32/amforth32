# SPDX-License-Identifier: GPL-3.0-only

COLON "compile,", COMPILECOMMA /* ( xt -- ) append xt to the current definition */
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTDATAQ, XT_FETCH, XT_TO_R
    .word XT_FALSE, XT_TPILEDOTDATAQ, XT_STORE
    .word XT_DUP, XT_COMMA
    .word XT_R_FROM, XT_TPILEDOTDATAQ, XT_STORE
    .word XT_TPILEDOTXT
.else
    .word XT_COMMA
.endif
    .word XT_EXIT
END COMPILECOMMA

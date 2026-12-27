# SPDX-License-Identifier: GPL-3.0-only

COLON "compile,", COMPILECOMMA /* ( xt -- ) append xt to the current definition */
.if WANT_TRANSPILER == YES
    .word XT_DUP, XT_COMMA, XT_TPILEDOTXT
.else
    .word XT_COMMA
.endif
    .word XT_EXIT
END COMPILECOMMA

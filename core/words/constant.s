# SPDX-License-Identifier: GPL-3.0-only

NOCOLON "constant.compile", CONSTANTDOTCOMPILE /* ( -- x )(C: x "name" -- ) compile constant body shared by constant and constant~ */
    .word XT_DOCREATE
    .word XT_REVEAL
    .word XT_COMPILE
    .word PFA_DOVARIABLE
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTLIT
.endif
    .word XT_COMMA
    .word XT_LBRACKET
    .word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTEND
.endif
    .word XT_EXIT
END CONSTANTDOTCOMPILE

COLON "constant", CONSTANT /* ( -- x )(C: x "name" -- ) create constant "name" with value x */
    .word XT_FLAGDOTCON
    .word XT_DOTO
    .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTWORD
.endif
    .word XT_CONSTANTDOTCOMPILE
    .word XT_EXIT
END CONSTANT

COLON "constant~", CONSTANTTILDE /* ( -- x )(C: x "name" -- ) create a constant that will transpile as NOCON */
/* Equivalent to constant; the only difference is that it will transpile as NOCON. */
    .word XT_FLAGDOTCON
    .word XT_DOTO
    .word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
    .word XT_TPILEDOTNOWORD
.endif
    .word XT_CONSTANTDOTCOMPILE
    .word XT_EXIT
END CONSTANTTILDE

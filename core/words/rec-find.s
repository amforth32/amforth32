# SPDX-License-Identifier: GPL-3.0-only

COLON "rec-find", REC_FIND
    .word XT_FINDXT
    .word XT_DUP
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
        .word XT_DROP
        .word XT_RECTYPE_NULL
        .word XT_EXIT
1:
    .word XT_RECTYPE_XT
    .word XT_EXIT
END REC_FIND

DATA "rectype-xt", RECTYPE_XT
    .word XT_R_WORD_INTERPRET
    .word XT_R_WORD_COMPILE
    .word XT_R_WORD_POSTPONE
END RECTYPE_XT

NOCOLON "rword.interpret", R_WORD_INTERPRET
    .word XT_DROP 
    .word XT_EXECUTE
    .word XT_EXIT
END R_WORD_INTERPRET

NOCOLON "rword.compile", R_WORD_COMPILE
    .word XT_ZEROLESS
    .word XT_DOCONDBRANCH,1f
.if WANT_TRANSPILER == YES
        .word XT_DUP
        .word XT_COMMA
        .word XT_TPILEDOTXT
.else
       .word XT_COMMA
.endif
        .word XT_EXIT
1:
    .word XT_EXECUTE
    .word XT_EXIT
END R_WORD_COMPILE

NOCOLON "rword.postpone", R_WORD_POSTPONE /* ( xt flag -- ) postpone action for rectype-xt */
    .word XT_SWAP
    .word XT_XLITERAL
    .word XT_LITERAL
    .word XT_EXIT
END R_WORD_POSTPONE

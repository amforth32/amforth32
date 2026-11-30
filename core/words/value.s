# No duplicate names found.
#======================================================================
#======================================================================
# transpiling ../../../core/src/value.f on 2026/11/28 19:21:05
# \ # SPDX-License-Identifier: GPL-3.0-only
# 
# : value \# ( x "name" -- ) create value "name" with initial of x
#     flag.value flag.init or to flag.header
# {
#     .if WANT_TRANSPILER == YES
#     .word XT_TPILE_WORD
#     .endif
# }
#     (create) reveal
#     compile (value)
# 
# {
#     .if WANT_TRANSPILER == YES
#     .word XT_TPILE_LIT
#     .endif
# }
#     memmode if
#         dup ram,            \# flash mode : ram pool a and [a]=x
#     else
#         dp 4 cells + ,      \# ram mode   : ram dictionary a
#     then
#     dup ,                   \#  +4 default
#     ['] @ ,                 \#  +8 getter
#     ['] ! ,                 \# +12 setter
#     memmode if
#         drop
#     else
#         ,
#     then                    \# ram mode : [a]=x
#     [ flash.flush
#     {
#     .if WANT_TRANSPILER == YES
#     .word XT_TPILE_END
#     .endif
#     }
# ;

# ----------------------------------------------------------------------
COLON "value", VALUE /* ( x "name" -- ) create value "name" with initial of x  */
	.word XT_FLAGDOTVALUE
	.word XT_FLAGDOTINIT
	.word XT_OR
	.word XT_DOTO
	.word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
.word XT_TPILE_WORD
.endif
	.word XT_DOCREATE
	.word XT_REVEAL
	.word XT_COMPILE
	.word PFA_DOVALUE
.if WANT_TRANSPILER == YES
.word XT_TPILE_LIT
.endif
	.word XT_MEMMODE
	.word XT_DOCONDBRANCH,VALUE_0001 /* if */
	.word XT_DUP
	.word XT_RAMCOMMA
/* flash mode : ram pool a and [a]=x  */
	.word XT_DOBRANCH,VALUE_0002
VALUE_0001: /* else */
	.word XT_DP
	.word XT_FOUR
	.word XT_CELLS
	.word XT_PLUS
	.word XT_COMMA
/* ram mode   : ram dictionary a */
VALUE_0002: /* then */
	.word XT_DUP
	.word XT_COMMA
/*  +4 default */
	.word XT_DOXLITERAL
	.word XT_FETCH
	.word XT_COMMA
/*  +8 getter */
	.word XT_DOXLITERAL
	.word XT_STORE
	.word XT_COMMA
/* +12 setter   */
	.word XT_MEMMODE
	.word XT_DOCONDBRANCH,VALUE_0003 /* if */
	.word XT_DROP
	.word XT_DOBRANCH,VALUE_0004
VALUE_0003: /* else */
	.word XT_COMMA
VALUE_0004: /* then */
/* ram mode : [a]=x */
	.word XT_LBRACKET
	.word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
.word XT_TPILE_END
.endif
	.word XT_EXIT
END VALUE
# ----------------------------------------------------------------------
#=====================================================================
#======================================================================

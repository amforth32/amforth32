# SPDX-License-Identifier: GPL-3.0-only

# : xdefer ( xt "name" -- )
#     a defer with a default action, laid out as the DEFER macro and value:
#     RAM address, default xt, getter, setter, with flag.init, so the
#     default comes back after a reset when compiled to flash.
#     Transpiles to DEFER "name", LABEL, XT_<word>; with symbol XT_FOO
#     before it, to DEFER "name", LABEL, XT_FOO (a word defined later).

COLON "xdefer", XDEFER /* ( xt "name" -- ) create deferred word "name" executing xt until changed by is */
	.word XT_FLAGDOTDEFER
	.word XT_FLAGDOTINIT
	.word XT_OR
	.word XT_DOTO
	.word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTWORD
.endif
	.word XT_DOCREATE
	.word XT_REVEAL
	.word XT_COMPILE
	.word PFA_DODEFER
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTDEFAULT
.endif
	.word XT_MEMMODE
	.word XT_DOCONDBRANCH,XDEFER_0001 /* if */
	.word XT_DUP
	.word XT_RAMCOMMA
/* flash mode : ram pool a and [a]=xt  */
	.word XT_DOBRANCH,XDEFER_0002
XDEFER_0001: /* else */
	.word XT_DP
	.word XT_FOUR
	.word XT_CELLS
	.word XT_PLUS
	.word XT_COMMA
/* ram mode   : ram dictionary a */
XDEFER_0002: /* then */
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
	.word XT_DOCONDBRANCH,XDEFER_0003 /* if */
	.word XT_DROP
	.word XT_DOBRANCH,XDEFER_0004
XDEFER_0003: /* else */
	.word XT_COMMA
XDEFER_0004: /* then */
/* ram mode : [a]=xt */
	.word XT_LBRACKET
	.word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTEND
.endif
	.word XT_EXIT
END XDEFER

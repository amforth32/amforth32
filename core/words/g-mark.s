# SPDX-License-Identifier: GPL-3.0-only

NOCOLON ">mark", GMARK /* ( -- addr ) allocate and store address of forward jump */
.ifdef RA_FLASH
	.word XT_MEMMODE
	.word XT_DOCONDBRANCH,GMARK_0001 /* if */
	.word XT_DP
    .word XT_FLASH_CELL
    .word XT_DRESERVE
	.word XT_DOBRANCH,GMARK_0002
GMARK_0001: /* else */
.endif
     .word XT_DP
     .word XT_CELL
     .word XT_DRESERVE
GMARK_0002: /* # then */
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTFWD
.endif
	.word XT_EXIT
END GMARK

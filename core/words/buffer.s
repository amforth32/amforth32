# SPDX-License-Identifier: GPL-3.0-only
#======================================================================
# hand-transpiled from:
# : buffer: ( n "name" -- )
#     aligned cell / nvariable
# ;
# n is in bytes (Forth 2012), rounded up to whole cells: 1 -> 1 cell,
# 5 -> 2 cells, 0 -> none. All cells zeroed (nvariable -> nram,).
# RAM dictionary under >ram, RAM pool under >flash: same layout as a
# variable (body holds the address of the cells).
# ----------------------------------------------------------------------
COLON "buffer:", BUFFERCOLON /* ( n "<spaces>name" -- ) create name ( -- addr ): n bytes of RAM, rounded up to whole cells, zeroed */
	.word XT_ALIGNED
	.word XT_CELL
	.word XT_SLASH
	.word XT_NVARIABLE
	.word XT_EXIT
END BUFFERCOLON
# ----------------------------------------------------------------------

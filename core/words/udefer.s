# SPDX-License-Identifier: GPL-3.0-only
# User defers (UDEFER, core/macros.inc): the task's console. Each task
# has its own emit, emit?, key, key? in its user area. Laid out as
# xdefer, with Udefer@ / Udefer! as getter and setter (to calls the
# setter). udefer.init puts the defaults there when the task is set up
# (init-task, core/src/mtask.f).

COLON "Udefer@", UDEFER_FETCH
  .word XT_UP_FETCH, XT_PLUS, XT_FETCH
.word XT_EXIT

COLON "Udefer!", UDEFER_STORE
  .word XT_UP_FETCH, XT_PLUS, XT_STORE
.word XT_EXIT

# the user defers, 0 ends the table
udefer_table:
	.word XT_EMIT, XT_EMITQ, XT_KEY, XT_KEYQ, XT_PAUSE, 0

# : udefer.init ( a-task -- )
#   udefer_table begin dup @ ?dup while         \ ( task tbl xt )
#     >body dup cell+ @ swap @                  \ ( task tbl default offset )
#     >r >r over r> swap r> + ! cell+
#   repeat 2drop ;
COLON "udefer.init", UDEFER_INIT /* ( a-task -- ) its user defers to their defaults */
	.word XT_DOLITERAL, udefer_table
1:	.word XT_DUP, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 2f
	.word XT_TO_BODY, XT_DUP, XT_CELLPLUS, XT_FETCH, XT_SWAP, XT_FETCH
	.word XT_TO_R, XT_TO_R, XT_OVER, XT_R_FROM, XT_SWAP, XT_R_FROM, XT_PLUS
	.word XT_STORE, XT_CELLPLUS, XT_DOBRANCH, 1b
2:	.word XT_2DROP, XT_EXIT
END UDEFER_INIT

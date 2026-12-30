# SPDX-License-Identifier: GPL-3.0-only
#
# task-scope user variables (user.md)
#
# index i (0 <= i < USER_VARS) is at offset userarea_size - (i+1)*cellsize
# from a task's UP; USER_VARS, USER_UBASE in core/user.inc

# : user ( i "name" -- )
#     dup 0 USER_VARS within not if EARGN throw then
#     flag.user to flag.header
#     (create) reveal
#     compile (user)
#     [tpile.lit]                          \ transpiler: the index
#     userarea_size swap 1+ cells - ,      \ offset = size - (i+1)*cell
#     [ flash.flush ;

COLON "user", USER /* ( i "name" -- ) define task-scope user variable name at index i (0..7) */
	.word XT_DUP, XT_ZERO, XT_DOLITERAL, USER_VARS, XT_WITHIN, XT_NOT
	.word XT_DOCONDBRANCH, USER_0001 /* if */
	.word XT_DOLITERAL, EARGN, XT_THROW
USER_0001: /* then */
/* index stays on the stack while (create) parses the name */
	.word XT_FLAGDOTUSER
	.word XT_DOTO
	.word XT_FLAGDOTHEADER
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTWORD
.endif
	.word XT_DOCREATE
	.word XT_REVEAL
	.word XT_COMPILE
	.word PFA_DOUSER
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTLIT
.endif
	.word XT_DOLITERAL, userarea_size
	.word XT_SWAP
	.word XT_1PLUS
	.word XT_CELLS
	.word XT_MINUS
	.word XT_COMMA
/* body: one cell, the byte offset from UP, the same as the USER macro */
	.word XT_LBRACKET
	.word XT_FLASHDOTFLUSH
.if WANT_TRANSPILER == YES
	.word XT_TPILEDOTEND
.endif
	.word XT_EXIT
END USER

# : (user.chk) ( xt n -- offset ua )
#     over @ PFA_DOUSER = not if ENMINV throw then
#     dup 0 taskn within not if ENTASK throw then
#     task@ swap >body @ swap ;

NOCOLON "(user.chk)", USERCHK /* ( xt n -- offset ua ) check user variable xt and task n, give offset and task n's user area */
	.word XT_OVER, XT_FETCH, XT_DOLITERAL, PFA_DOUSER, XT_EQUAL, XT_NOT
	.word XT_DOCONDBRANCH, USERCHK_0001 /* if */
	.word XT_DOLITERAL, ENMINV, XT_THROW
USERCHK_0001: /* then */
	.word XT_DUP, XT_ZERO, XT_TASKS, XT_WITHIN, XT_NOT  /* every hart's tasks */
	.word XT_DOCONDBRANCH, USERCHK_0002 /* if */
	.word XT_DOLITERAL, ENTASK, XT_THROW
USERCHK_0002: /* then */
	.word XT_TASKAT
	.word XT_SWAP
	.word XT_TO_BODY
	.word XT_FETCH
	.word XT_SWAP
	.word XT_EXIT
END USERCHK

# : user@ ( xt n -- x )  (user.chk) + @ ;

COLON "user@", USERFETCH /* ( xt n -- x ) read task n's copy of user variable xt */
	.word XT_USERCHK
	.word XT_PLUS
	.word XT_FETCH
	.word XT_EXIT
END USERFETCH

# : user! ( x xt n -- )
#     (user.chk)
#     over USER_UBASE u< if ENMINV throw then   \ system slots not writable
#     + ! ;

COLON "user!", USERSTORE /* ( x xt n -- ) write task n's copy of user variable xt (user-index range only) */
	.word XT_USERCHK
	.word XT_OVER, XT_DOLITERAL, USER_UBASE, XT_ULESS
	.word XT_DOCONDBRANCH, USERSTORE_0001 /* if */
	.word XT_DOLITERAL, ENMINV, XT_THROW
USERSTORE_0001: /* then */
	.word XT_PLUS
	.word XT_STORE
	.word XT_EXIT
END USERSTORE

# : task# ( -- n )
#     up@ RAM_TASK0 - task-block u/mod     ( rem n )
#     swap if ENTASK throw then            \ UP not at a task block start
#     dup tasks u< not if ENTASK throw then ;  \ outside the task blocks

COLON "task#", TASKNUM /* ( -- n ) number of the running task (inverse of task@) */
	.word XT_UP_FETCH
	.word XT_DOLITERAL, RAM_TASK0
	.word XT_MINUS
	.word XT_TASK_BLOCK
	.word XT_USLASHMOD
	.word XT_SWAP
	.word XT_DOCONDBRANCH, TASKNUM_0001 /* if */
	.word XT_DOLITERAL, ENTASK, XT_THROW
TASKNUM_0001: /* then */
	.word XT_DUP, XT_TASKS, XT_ULESS, XT_NOT  /* every hart's tasks (snag 95) */
	.word XT_DOCONDBRANCH, TASKNUM_0002 /* if */
	.word XT_DOLITERAL, ENTASK, XT_THROW
TASKNUM_0002: /* then */
	.word XT_EXIT
END TASKNUM

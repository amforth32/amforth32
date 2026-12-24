# transpiling core/src/harts.f on 2026/12/24 14:28:26

# \# # SPDX-License-Identifier: GPL-3.0-only
# harts.f: show.harts, a line for each hart. Built with HARTN > 1:
# transpiled to core/words/harts.s, included by core/dict_secs.inc after
# hart.s. The fields are the hart block's (core/config.inc HART_...).
# $4A is J and $49 is I: amforth-shell lowercases [char] J and [char] I
# (snag 90).
# -hart +hart stop and start a hart as -task +task do a task: it stops at
# its next pause (mtpause), so never inside a lock, in whichever task of
# its ring gets there first. Needs multi: under single pause does nothing.

# ================================================================================
# :~ hart.field \# ( u-hart u-offset -- a-field ) a field of a hart's block
# ================================================================================
NOCOLON "hart.field", HARTDOTFIELD /* ( u-hart u-offset -- a-field ) a field of a hart's block */
    # swap hart@ + ;
    .word XT_SWAP, XT_HARTAT, XT_PLUS, XT_EXIT
END HARTDOTFIELD

# =================================================================================
# :~ hart.running \# ( u-hart -- c-state ) J running a job, F waiting in hart.serve
# =================================================================================
NOCOLON "hart.running", HARTDOTRUNNING /* ( u-hart -- c-state ) J running a job, F waiting in hart.serve */
    # symbol HART_JOB hart.field @ if $4A else [char] F then ;
    .word XT_DOLITERAL, HART_JOB, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, 0x4A, XT_DOBRANCH, 2f
1:  .word XT_DOLITERAL, 0x46
2:  .word XT_EXIT
END HARTDOTRUNNING

# ================================================================================
# :~ hart.state \# ( u-hart -- c-state ) O P S J F I or - , see show.harts
# ================================================================================
NOCOLON "hart.state", HARTDOTSTATE /* ( u-hart -- c-state ) O P S J F I or - , see show.harts */
    # dup 0= if drop [char] O exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, 0x4F, XT_FINISH
1:
    # dup symbol HART_PARKED hart.field @ if drop [char] P exit then
    .word XT_DUP, XT_DOLITERAL, HART_PARKED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOLITERAL, 0x50, XT_FINISH
2:
    # dup symbol HART_STOPPED hart.field @ if drop [char] S exit then
    .word XT_DUP, XT_DOLITERAL, HART_STOPPED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_DROP, XT_DOLITERAL, 0x53, XT_FINISH
3:
    # dup symbol HART_FORTH hart.field @ if hart.running exit then
    .word XT_DUP, XT_DOLITERAL, HART_FORTH, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 4f, XT_HARTDOTRUNNING, XT_FINISH
4:
    # symbol HART_STARTED hart.field @ if $49 else [char] - then ;
    .word XT_DOLITERAL, HART_STARTED, XT_HARTDOTFIELD, XT_FETCH, XT_DOCONDBRANCH, 5f, XT_DOLITERAL, 0x49, XT_DOBRANCH, 6f
5:  .word XT_DOLITERAL, 0x2D
6:  .word XT_EXIT
END HARTDOTSTATE

# ================================================================================
# :~ hart.mail \# ( u-hart -- u-cells ) cells waiting in its inbox
# ================================================================================
NOCOLON "hart.mail", HARTDOTMAIL /* ( u-hart -- u-cells ) cells waiting in its inbox */
    # dup symbol HART_IN_TAIL hart.field @
    .word XT_DUP, XT_DOLITERAL, HART_IN_TAIL, XT_HARTDOTFIELD, XT_FETCH
    # swap symbol HART_IN_HEAD hart.field @ - ;
    .word XT_SWAP, XT_DOLITERAL, HART_IN_HEAD, XT_HARTDOTFIELD, XT_FETCH, XT_MINUS, XT_EXIT
END HARTDOTMAIL

# ================================================================================
# :~ hart.job \# ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called
# ================================================================================
NOCOLON "hart.job", HARTDOTJOB /* ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called */
    # dup symbol HART_JOB hart.field @
    .word XT_DUP, XT_DOLITERAL, HART_JOB, XT_HARTDOTFIELD, XT_FETCH
    # dup ['] (hart.call) = if drop symbol HART_CALL_XT hart.field @ exit then
    .word XT_DUP, XT_DOXLITERAL, XT_PHARTCALL, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, HART_CALL_XT, XT_HARTDOTFIELD, XT_FETCH, XT_FINISH
1:
    # nip ;
    .word XT_NIP, XT_EXIT
END HARTDOTJOB

# ================================================================================
# :~ hart.show \# ( u-hart -- ) one line of show.harts
# ================================================================================
NOCOLON "hart.show", HARTDOTSHOW /* ( u-hart -- ) one line of show.harts */
    # dup . dup hart@ hex.
    .word XT_DUP, XT_DOT, XT_DUP, XT_HARTAT, XT_HEXDOT
    # dup hart.state emit space
    .word XT_DUP, XT_HARTDOTSTATE, XT_EMIT, XT_SPACE
    # dup hart.mail 4 u.r space
    .word XT_DUP, XT_HARTDOTMAIL, XT_FOUR, XT_UDOTR, XT_SPACE
    # dup symbol HART_ERROR hart.field @ s>d 4 d.r space
    .word XT_DUP, XT_DOLITERAL, HART_ERROR, XT_HARTDOTFIELD, XT_FETCH, XT_S2D, XT_FOUR, XT_DDOTR, XT_SPACE
    # dup 0= if drop ." (the operator)" cr exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "(the operator)"
    .word XT_TYPE, XT_CR, XT_FINISH
1:
    # hart.job ?dup if xt>string type then cr ;
    .word XT_HARTDOTJOB, XT_QDUP, XT_DOCONDBRANCH, 2f, XT_XT2STRING, XT_TYPE
2:  .word XT_CR, XT_EXIT
END HARTDOTSHOW

# ================================================================================
# : show.harts \# ( -- ) a line for each hart: state, inbox, last throw, job
# ================================================================================
COLON "show.harts", SHOWDOTHARTS /* ( -- ) a line for each hart: state, inbox, last throw, job */
    # s" state: O operator, J job, F waiting, S stopped, P parked," type
    STRING "state: O operator, J job, F waiting, S stopped, P parked,"
    .word XT_TYPE
    # s"  I started, - not started" type cr
    STRING " I started, - not started"
    .word XT_TYPE, XT_CR
    # s" H BLOCK... S MAIL  ERR JOB" type cr
    STRING "H BLOCK... S MAIL  ERR JOB"
    .word XT_TYPE, XT_CR
    # symbol HARTN 0 ?do i hart.show loop ;
    .word XT_DOLITERAL, HARTN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_HARTDOTSHOW, XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTHARTS

# -hart and +hart

# ================================================================================
# #1000 constant hart.stop.ms
# ================================================================================
CONSTANT "hart.stop.ms", HARTDOTSTOPDOTMS, 0x3E8
END HARTDOTSTOPDOTMS

# ================================================================================
# :~ hart.other \# ( u-hart -- u-hart ) a hart above 0, or throw
# ================================================================================
NOCOLON "hart.other", HARTDOTOTHER /* ( u-hart -- u-hart ) a hart above 0, or throw */
    # dup 1 symbol HARTN within 0= if symbol EARGN throw then ;
    .word XT_DUP, XT_ONE, XT_DOLITERAL, HARTN, XT_WITHIN, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EARGN, XT_THROW
1:  .word XT_EXIT
END HARTDOTOTHER

# ================================================================================
# :~ hart.stopped? \# ( u-hart -- f-stopped ) has it stopped at a pause
# ================================================================================
NOCOLON "hart.stopped?", HARTDOTSTOPPEDQ /* ( u-hart -- f-stopped ) has it stopped at a pause */
    # symbol HART_STOPPED hart.field @ 0<> ;
    .word XT_DOLITERAL, HART_STOPPED, XT_HARTDOTFIELD, XT_FETCH, XT_NOTZEROEQUAL, XT_EXIT
END HARTDOTSTOPPEDQ

# ==================================================================================
# :~ hart.wait \# ( u-hart -- f-stopped ) wait, hart.stop.ms at most, for it to stop
# ==================================================================================
NOCOLON "hart.wait", HARTDOTWAIT /* ( u-hart -- f-stopped ) wait, hart.stop.ms at most, for it to stop */
    # hart.stop.ms 0 ?do
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # dup hart.stopped? if drop true unloop exit then
        .word XT_DUP, XT_HARTDOTSTOPPEDQ, XT_DOCONDBRANCH, 3f, XT_DROP, XT_TRUE, XT_UNLOOP, XT_FINISH
3:
        # 1 ms
        .word XT_ONE, XT_MS
    # loop
    .word XT_DOLOOP, 2b
1:
    # hart.stopped? ;
    .word XT_HARTDOTSTOPPEDQ, XT_EXIT
END HARTDOTWAIT

# ================================================================================
# : -hart \# ( u-hart -- ) stop hart u at its next pause, as -task; needs multi
# ================================================================================
COLON "-hart", MINUSHART /* ( u-hart -- ) stop hart u at its next pause, as -task; needs multi */
    # hart.other
    .word XT_HARTDOTOTHER
    # ['] pause defer@ ['] nop = if symbol EUNSUP throw then
    .word XT_DOXLITERAL, XT_PAUSE, XT_DEFER_FETCH, XT_DOXLITERAL, XT_NOP, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EUNSUP, XT_THROW
1:
    # true over symbol HART_STOP hart.field !
    .word XT_TRUE, XT_OVER, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE
    # dup hart.wait if drop exit then
    .word XT_DUP, XT_HARTDOTWAIT, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FINISH
2:
    # false swap symbol HART_STOP hart.field !  \ it never paused: not stopped
    .word XT_FALSE, XT_SWAP, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE
    # symbol EUNSUP throw ;
    .word XT_DOLITERAL, EUNSUP, XT_THROW, XT_EXIT
END MINUSHART

# ================================================================================
# : +hart \# ( u-hart -- ) let hart u go on after -hart, as +task
# ================================================================================
COLON "+hart", PLUSHART /* ( u-hart -- ) let hart u go on after -hart, as +task */
    # hart.other false swap symbol HART_STOP hart.field ! ;
    .word XT_HARTDOTOTHER, XT_FALSE, XT_SWAP, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE, XT_EXIT
END PLUSHART

# show.ps: every hart, and under it its own tasks. Hart 0 has tasks 0 to
# taskn-1, hart h has TASKNH from taskn + (h-1)*TASKNH. A hart above 0 keeps
# its running task's UP in its own register: it is known only when its ring
# has one task (then that task is R); with more, none is marked R and their
# depths are as last saved.

# ================================================================================
# :~ ps.n \# ( a-task -- u-n ) a task's number, from its block address
# ================================================================================
NOCOLON "ps.n", PSDOTN /* ( a-task -- u-n ) a task's number, from its block address */
    # symbol RAM_TASK0 - task-block / ;
    .word XT_DOLITERAL, RAM_TASK0, XT_MINUS, XT_TASK_BLOCK, XT_SLASH, XT_EXIT
END PSDOTN

# ================================================================================
# :~ ps.first \# ( u-hart -- u-n ) the number of a hart's first task
# ================================================================================
NOCOLON "ps.first", PSDOTFIRST /* ( u-hart -- u-n ) the number of a hart's first task */
    # ?dup if 1- symbol TASKNH * taskn + else 0 then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 1f, XT_1MINUS, XT_DOLITERAL, TASKNH, XT_STAR, XT_TASKN, XT_PLUS, XT_DOBRANCH, 2f
1:  .word XT_ZERO
2:  .word XT_EXIT
END PSDOTFIRST

# ================================================================================
# :~ ps.owns \# ( u-hart -- u-tasks ) how many tasks a hart has
# ================================================================================
NOCOLON "ps.owns", PSDOTOWNS /* ( u-hart -- u-tasks ) how many tasks a hart has */
    # if symbol TASKNH else taskn then ;
    .word XT_DOCONDBRANCH, 1f, XT_DOLITERAL, TASKNH, XT_DOBRANCH, 2f
1:  .word XT_TASKN
2:  .word XT_EXIT
END PSDOTOWNS

# ==================================================================================
# :~ ps.running? \# ( a-task u-hart -- f-running ) is it the task that hart runs now
# ==================================================================================
NOCOLON "ps.running?", PSDOTRUNNINGQ /* ( a-task u-hart -- f-running ) is it the task that hart runs now */
    # if dup symbol USER_LINK + @ = else up@ = then ;
    .word XT_DOCONDBRANCH, 1f, XT_DUP, XT_DOLITERAL, USER_LINK, XT_PLUS, XT_FETCH, XT_EQUAL, XT_DOBRANCH, 2f
1:  .word XT_UP_FETCH, XT_EQUAL
2:  .word XT_EXIT
END PSDOTRUNNINGQ

# ========================================================================================
# :~ ps.depth \# ( a-task u-bottom u-saved -- n ) cells on a stack, from its saved pointer
# ========================================================================================
NOCOLON "ps.depth", PSDOTDEPTH /* ( a-task u-bottom u-saved -- n ) cells on a stack, from its saved pointer */
    # >r over + swap r> + @ - 2 rshift ;
    .word XT_TO_R, XT_OVER, XT_PLUS, XT_SWAP, XT_R_FROM, XT_PLUS, XT_FETCH, XT_MINUS, XT_TWO, XT_RSHIFT, XT_EXIT
END PSDOTDEPTH

# ================================================================================
# :~ ps.status \# ( a-task f-running -- c-status ) a task's state letter
# ================================================================================
NOCOLON "ps.status", PSDOTSTATUS /* ( a-task f-running -- c-status ) a task's state letter */
/*
   R running, F failed, A in a ring, S suspended
*/
    # if drop [char] R exit then
    .word XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, 0x52, XT_FINISH
1:
    # dup symbol USER_STATUS + @ task.failed = if drop [char] F exit then
    .word XT_DUP, XT_DOLITERAL, USER_STATUS, XT_PLUS, XT_FETCH, XT_TASKDOTFAILED, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DROP, XT_DOLITERAL, 0x46, XT_FINISH
2:
    # symbol USER_LINK + @ if [char] A else [char] S then ;
    .word XT_DOLITERAL, USER_LINK, XT_PLUS, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, 0x41, XT_DOBRANCH, 4f
3:  .word XT_DOLITERAL, 0x53
4:  .word XT_EXIT
END PSDOTSTATUS

# ================================================================================
# :~ ps.none \# ( -- ) no depths to show
# ================================================================================
NOCOLON "ps.none", PSDOTNONE /* ( -- ) no depths to show */
    # ."   -   - " ;
    STRING "  -   - "
    .word XT_TYPE, XT_EXIT
END PSDOTNONE

# ====================================================================================
# :~ ps.depths \# ( a-task -- a-task ) its data and return stack depths, as last saved
# ====================================================================================
NOCOLON "ps.depths", PSDOTDEPTHS /* ( a-task -- a-task ) its data and return stack depths, as last saved */
/*
   a saved SP of 0: a block never set up (a hart's task before hart.start)
*/
    # dup symbol USER_SP + @ 0= if ps.none exit then
    .word XT_DUP, XT_DOLITERAL, USER_SP, XT_PLUS, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_PSDOTNONE, XT_FINISH
1:
    # dup symbol USER_SP0 symbol USER_SP ps.depth 3 u.r space
    .word XT_DUP, XT_DOLITERAL, USER_SP0, XT_DOLITERAL, USER_SP, XT_PSDOTDEPTH, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
    # dup symbol USER_RP0 symbol USER_RP ps.depth 3 u.r space ;
    .word XT_DUP, XT_DOLITERAL, USER_RP0, XT_DOLITERAL, USER_RP, XT_PSDOTDEPTH, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE, XT_EXIT
END PSDOTDEPTHS

# ================================================================================
# :~ ps.task \# ( a-task f-running -- ) one task's line
# ================================================================================
NOCOLON "ps.task", PSDOTTASK /* ( a-task f-running -- ) one task's line */
    # >r
    .word XT_TO_R
    # 2 spaces dup ps.n 2 u.r space
    .word XT_TWO, XT_SPACES, XT_DUP, XT_PSDOTN, XT_TWO, XT_UDOTR, XT_SPACE
    # dup hex.
    .word XT_DUP, XT_HEXDOT
    # dup r@ ps.status emit space
    .word XT_DUP, XT_R_FETCH, XT_PSDOTSTATUS, XT_EMIT, XT_SPACE
    # r> if ps.none else ps.depths then
    .word XT_R_FROM, XT_DOCONDBRANCH, 1f, XT_PSDOTNONE, XT_DOBRANCH, 2f
1:  .word XT_PSDOTDEPTHS
2:
    # symbol USER_XT + @ ?dup if xt>string type else ." -" then cr ;
    .word XT_DOLITERAL, USER_XT, XT_PLUS, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 3f, XT_XT2STRING, XT_TYPE, XT_DOBRANCH, 4f
3:
    STRING "-"
    .word XT_TYPE
4:  .word XT_CR, XT_EXIT
END PSDOTTASK

# ================================================================================
# :~ ps.tasknum \# ( u-n u-hart -- ) the line of task n, one of that hart's
# ================================================================================
NOCOLON "ps.tasknum", PSDOTTASKNUM /* ( u-n u-hart -- ) the line of task n, one of that hart's */
    # >r task@ dup r> ps.running? ps.task ;
    .word XT_TO_R, XT_TASKAT, XT_DUP, XT_R_FROM, XT_PSDOTRUNNINGQ, XT_PSDOTTASK, XT_EXIT
END PSDOTTASKNUM

# ================================================================================
# :~ ps.hart \# ( u-hart -- ) a hart's line, then its tasks
# ================================================================================
NOCOLON "ps.hart", PSDOTHART /* ( u-hart -- ) a hart's line, then its tasks */
    # dup hart.show
    .word XT_DUP, XT_HARTDOTSHOW
    # dup ps.first over ps.owns bounds ?do
    .word XT_DUP, XT_PSDOTFIRST, XT_OVER, XT_PSDOTOWNS, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # i over ps.tasknum
        .word XT_I, XT_OVER, XT_PSDOTTASKNUM
    # loop
    .word XT_DOLOOP, 2b
1:
    # drop ;
    .word XT_DROP, XT_EXIT
END PSDOTHART

# ================================================================================
# : show.ps \# ( -- ) every hart, and under it its tasks
# ================================================================================
COLON "show.ps", SHOWDOTPS /* ( -- ) every hart, and under it its tasks */
    # s" H BLOCK... S MAIL  ERR JOB" type cr
    STRING "H BLOCK... S MAIL  ERR JOB"
    .word XT_TYPE, XT_CR
    # s"    # UP...... ? .DS .RS NAME" type
    STRING "   # UP...... ? .DS .RS NAME"
    .word XT_TYPE
    # s"   (R running, A in a ring, S suspended, F failed)" type cr
    STRING "  (R running, A in a ring, S suspended, F failed)"
    .word XT_TYPE, XT_CR
    # symbol HARTN 0 ?do i ps.hart loop ;
    .word XT_DOLITERAL, HARTN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_PSDOTHART, XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTPS

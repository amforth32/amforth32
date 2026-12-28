# transpiling core/src/harts.f on 2026/12/26 10:46:09

# \# # SPDX-License-Identifier: GPL-3.0-only
# harts.f: show.tasks, every task by hart; -hart +hart. Built with HARTN > 1:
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
# :~ hart.state \# ( u-hart -- c-state ) O P S J F I or - , see hart.says
# ================================================================================
NOCOLON "hart.state", HARTDOTSTATE /* ( u-hart -- c-state ) O P S J F I or - , see hart.says */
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
    .word XT_DUP, XT_DOXLITERAL, XT_LPARENHARTDOTCALLRPAREN, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_DOLITERAL, HART_CALL_XT, XT_HARTDOTFIELD, XT_FETCH, XT_FINISH
1:
    # nip ;
    .word XT_NIP, XT_EXIT
END HARTDOTJOB

# show.tasks: a block for each hart, its line in words, then its tasks
# (task.head task.row, core/src/mtask.f)

# ================================================================================
# :~ hart.says \# ( u-hart -- ) what the hart runs, or its state
# ================================================================================
NOCOLON "hart.says", HARTDOTSAYS /* ( u-hart -- ) what the hart runs, or its state */
/*
   what the hart runs, as it is: its first task's word (quit on hart 0,
   hart.serve above), with the job hart.serve runs if any; or the hart's
   own state. stopped: -hart, at a pause; parked: hart.park, for a flash
   write; idle: started, no Forth yet; held: never started (since reset)
*/
    # dup hart.state case
    .word XT_DUP, XT_HARTDOTSTATE
        # [char] O of ." quit" endof
        .word XT_DOLITERAL, 0x4F, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP
        STRING "quit"
        .word XT_TYPE, XT_DOBRANCH, 2f
1:
        # [char] P of ." parked" endof
        .word XT_DOLITERAL, 0x50, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 3f, XT_DROP
        STRING "parked"
        .word XT_TYPE, XT_DOBRANCH, 2f
3:
        # [char] S of ." stopped" endof
        .word XT_DOLITERAL, 0x53, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
        STRING "stopped"
        .word XT_TYPE, XT_DOBRANCH, 2f
4:
        # $4A of ." hart.serve, job " dup hart.job ?dup if xt>string type then endof
        .word XT_DOLITERAL, 0x4A, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
        STRING "hart.serve, job "
        .word XT_TYPE, XT_DUP, XT_HARTDOTJOB, XT_QDUP, XT_DOCONDBRANCH, 6f, XT_XT2STRING, XT_TYPE
6:      .word XT_DOBRANCH, 2f
5:
        # [char] F of ." hart.serve" endof
        .word XT_DOLITERAL, 0x46, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP
        STRING "hart.serve"
        .word XT_TYPE, XT_DOBRANCH, 2f
7:
        # $49 of ." idle" endof
        .word XT_DOLITERAL, 0x49, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP
        STRING "idle"
        .word XT_TYPE, XT_DOBRANCH, 2f
8:
        # ." held"
        STRING "held"
        .word XT_TYPE
    # endcase
    .word XT_DROP
2:
    # drop ;
    .word XT_DROP, XT_EXIT
END HARTDOTSAYS

# ================================================================================
# :~ hart.line \# ( u-hart -- ) a hart's line of show.tasks
# ================================================================================
NOCOLON "hart.line", HARTDOTLINE /* ( u-hart -- ) a hart's line of show.tasks */
    # ." hart " dup 0 u.r ." : " dup hart.says
    STRING "hart "
    .word XT_TYPE, XT_DUP, XT_ZERO, XT_UDOTR
    STRING ": "
    .word XT_TYPE, XT_DUP, XT_HARTDOTSAYS
    # dup hart.mail ?dup if ." , inbox " 0 u.r then
    .word XT_DUP, XT_HARTDOTMAIL, XT_QDUP, XT_DOCONDBRANCH, 1f
    STRING ", inbox "
    .word XT_TYPE, XT_ZERO, XT_UDOTR
1:
    # symbol HART_ERROR hart.field @ ?dup if ." , last error " . then cr ;
    .word XT_DOLITERAL, HART_ERROR, XT_HARTDOTFIELD, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 2f
    STRING ", last error "
    .word XT_TYPE, XT_DOT
2:  .word XT_CR, XT_EXIT
END HARTDOTLINE

# ================================================================================
# :~ hart.owns \# ( u-hart -- u-tasks ) how many tasks a hart has
# ================================================================================
NOCOLON "hart.owns", HARTDOTOWNS /* ( u-hart -- u-tasks ) how many tasks a hart has */
    # if symbol TASKNH else taskn then ;
    .word XT_DOCONDBRANCH, 1f, XT_DOLITERAL, TASKNH, XT_DOBRANCH, 2f
1:  .word XT_TASKN
2:  .word XT_EXIT
END HARTDOTOWNS

# =================================================================================
# : show.tasks \# ( -- ) every task, by hart: state, switch, stack depths, its word
# =================================================================================
COLON "show.tasks", SHOWDOTTASKS /* ( -- ) every task, by hart: state, switch, stack depths, its word */
    # symbol HARTN 0 ?do
    .word XT_DOLITERAL, HARTN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # i hart.up task.now !  \ once: hart i goes on switching
        .word XT_I, XT_HARTDOTUP, XT_TASKDOTNOW, XT_STORE
        # i hart.line task.head
        .word XT_I, XT_HARTDOTLINE, XT_TASKDOTHEAD
        # i hart.task0 i hart.owns bounds ?do i task.row loop
        .word XT_I, XT_HARTDOTTASK0, XT_I, XT_HARTDOTOWNS, XT_BOUNDS, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:      .word XT_I, XT_TASKDOTROW, XT_DOLOOP, 4b
3:
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTTASKS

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
    # \ its own task must switch: the pause of its first task (a udefer)
    # dup symbol HART_UP0 hart.field @ symbol USER_PAUSE + @
    .word XT_DUP, XT_DOLITERAL, HART_UP0, XT_HARTDOTFIELD, XT_FETCH, XT_DOLITERAL, USER_PAUSE, XT_PLUS, XT_FETCH
    # ['] nop = if symbol EUNSUP throw then
    .word XT_DOXLITERAL, XT_NOP, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, EUNSUP, XT_THROW
1:
    # true over symbol HART_STOP hart.field !
    .word XT_TRUE, XT_OVER, XT_DOLITERAL, HART_STOP, XT_HARTDOTFIELD, XT_STORE
    # dup hart.wake  \ a hart dozing in hart.receive wakes, to pause
    .word XT_DUP, XT_HARTWAKE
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

# ========================================================================================
# :~ hart.came? \# ( u-hart -- f-came ) wait, hart.stop.ms at most, for hart u to be there
# ========================================================================================
NOCOLON "hart.came?", HARTDOTCAMEQ /* ( u-hart -- f-came ) wait, hart.stop.ms at most, for hart u to be there */
/*
   a hart is there once it reaches our code (hart_entry sets HART_STARTED,
   hart?); at boot it may still be on its way, or never come (QEMU
   started without it, a core that fails)
*/
    # hart.stop.ms 0 ?do
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # dup hart? if drop true unloop exit then
        .word XT_DUP, XT_HARTQ, XT_DOCONDBRANCH, 3f, XT_DROP, XT_TRUE, XT_UNLOOP, XT_FINISH
3:
        # 1 ms
        .word XT_ONE, XT_MS
    # loop
    .word XT_DOLOOP, 2b
1:
    # hart? 0<> ;
    .word XT_HARTQ, XT_NOTZEROEQUAL, XT_EXIT
END HARTDOTCAMEQ

# ===================================================================================
# : harts.start \# ( -- ) start each hart above 0 that is there and runs no Forth yet
# ===================================================================================
COLON "harts.start", HARTSDOTSTART /* ( -- ) start each hart above 0 that is there and runs no Forth yet */
/*
   every hart runs Forth from boot (multi-core.md, RC1): warm calls this
   before turnkey; a soft warm leaves the harts that run as they are. A
   hart that is not there is skipped, so boot always reaches the prompt:
   show.tasks shows it held.
*/
    # symbol TASKNH 0= if exit then \ no task blocks above hart 0: none to run
    .word XT_DOLITERAL, TASKNH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # symbol HARTN 1 ?do
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:
        # i hart.forth? 0= i hart.came? and if i hart.start then \ 0= and 0<>
        .word XT_I, XT_HARTDOTFORTHQ, XT_ZEROEQUAL, XT_I, XT_HARTDOTCAMEQ, XT_AND, XT_DOCONDBRANCH, 4f, XT_I, XT_HARTDOTSTART
4:
    # loop ;
    .word XT_DOLOOP, 3b
2:  .word XT_EXIT
END HARTSDOTSTART

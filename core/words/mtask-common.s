# transpiling core/src/mtask.f on 2026/12/26 08:56:55

# \# # SPDX-License-Identifier: GPL-3.0-only


CONSTANT "taskn" , TASKN , TASKN
END TASKN

CONSTANT "task-block" , TASK_BLOCK, TASK_BLOCK_SIZE
END TASK_BLOCK


# ================================================================================
# 0 constant task.ready
# ================================================================================
CONSTANT "task.ready", TASKDOTREADY, 0x0
/*
   valid USER_STATUS values
*/
END TASKDOTREADY
# ================================================================================
# 1 constant task.failed
# ================================================================================
CONSTANT "task.failed", TASKDOTFAILED, 0x1
END TASKDOTFAILED

# ================================================================================
# :~ task0 \# ( - taddr ) address of task0
# ================================================================================
NOCOLON "task0", TASK0
    # symbol RAM_TASK0 ;
    .word XT_DOLITERAL, RAM_TASK0, XT_EXIT
END TASK0

# ================================================================================
# :~ task.link \# ( taddr -- link_addr ) address of task link field
# ================================================================================
NOCOLON "task.link", TASKDOTLINK /* ( taddr -- link_addr ) address of task link field */
    # symbol USER_LINK + ;
    .word XT_DOLITERAL, USER_LINK, XT_PLUS, XT_EXIT
END TASKDOTLINK

# ================================================================================
# :~ task.next \# ( taddr - taddr' ) address of next active task
# ================================================================================
NOCOLON "task.next", TASKDOTNEXT
    # task.link @ ;
    .word XT_TASKDOTLINK, XT_FETCH, XT_EXIT
END TASKDOTNEXT

# ================================================================================
# : vacant \# ( -- ) a task that does nothing
# ================================================================================
COLON "vacant", VACANT /* ( -- ) a task that does nothing */
    # begin pause again ;
1:  .word XT_PAUSE, XT_DOBRANCH, 1b, XT_EXIT
END VACANT

# ================================================================================
# : reserve \# ( a -- ) wait for resource to be available and claim
# ================================================================================
COLON "reserve", RESERVE /* ( a -- ) wait for resource to be available and claim */
    # begin pause dup @ until false swap ! ;
1:  .word XT_PAUSE, XT_DUP, XT_FETCH, XT_DOCONDBRANCH, 1b, XT_FALSE, XT_SWAP, XT_STORE, XT_EXIT
END RESERVE

# ================================================================================
# : release \# ( a -- ) mark resource as not available
# ================================================================================
COLON "release", RELEASE /* ( a -- ) mark resource as not available */
    # true swap ! ;
    .word XT_TRUE, XT_SWAP, XT_STORE, XT_EXIT
END RELEASE

# ================================================================================
# : task@ \# ( n -- a ) returns task block of task n
# ================================================================================
COLON "task@", TASKAT /* ( n -- a ) returns task block of task n */
    # task-block * task0 + ;
    .word XT_TASK_BLOCK, XT_STAR, XT_TASK0, XT_PLUS, XT_EXIT
END TASKAT

# ================================================================================
# : tasks \# ( -- u-count ) all task blocks: hart 0's, then TASKNH a hart
# ================================================================================
COLON "tasks", TASKS /* ( -- u-count ) all task blocks: hart 0's, then TASKNH a hart */
/*
   Task numbers run over every hart's task blocks, one array: hart 0's 0 ..
   taskn-1, then TASKNH for each hart above 0 (multi-core.md). tasks is
   their count; a hart's first task is the head of its ring (its operator,
   or hart.serve) and cannot be loaded, warmed or unlinked.
*/
    # symbol HARTN 1- symbol TASKNH * taskn + ;
    .word XT_DOLITERAL, HARTN, XT_1MINUS, XT_DOLITERAL, TASKNH, XT_STAR, XT_TASKN, XT_PLUS, XT_EXIT
END TASKS

# ================================================================================
# : task.hart \# ( n-task -- u-hart ) the hart task n belongs to
# ================================================================================
COLON "task.hart", TASKDOTHART /* ( n-task -- u-hart ) the hart task n belongs to */
    # dup taskn u< if drop 0 exit then
    .word XT_DUP, XT_TASKN, XT_ULESS, XT_DOCONDBRANCH, 1f, XT_DROP, XT_ZERO, XT_FINISH
1:
    # taskn - symbol TASKNH / 1+ ;
    .word XT_TASKN, XT_MINUS, XT_DOLITERAL, TASKNH, XT_SLASH, XT_1PLUS, XT_EXIT
END TASKDOTHART

# ================================================================================
# : hart.task0 \# ( u-hart -- n-task ) hart u's first task: the head of its ring
# ================================================================================
COLON "hart.task0", HARTDOTTASK0 /* ( u-hart -- n-task ) hart u's first task: the head of its ring */
    # ?dup if 1- symbol TASKNH * taskn + else 0 then ;
    .word XT_QDUP, XT_DOCONDBRANCH, 1f, XT_1MINUS, XT_DOLITERAL, TASKNH, XT_STAR, XT_TASKN, XT_PLUS, XT_DOBRANCH, 2f
1:  .word XT_ZERO
2:  .word XT_EXIT
END HARTDOTTASK0

# ================================================================================
# :~ task.first? \# ( n-task -- f-first ) is task n a hart's first task
# ================================================================================
NOCOLON "task.first?", TASKDOTFIRSTQ /* ( n-task -- f-first ) is task n a hart's first task */
    # dup task.hart hart.task0 = ;
    .word XT_DUP, XT_TASKDOTHART, XT_HARTDOTTASK0, XT_EQUAL, XT_EXIT
END TASKDOTFIRSTQ

# ================================================================================
# :~ task.chk \# ( n-task -- n-task ) ENTASK unless a task, not a hart's first
# ================================================================================
NOCOLON "task.chk", TASKDOTCHK /* ( n-task -- n-task ) ENTASK unless a task, not a hart's first */
    # dup tasks u< 0= if symbol ENTASK throw then
    .word XT_DUP, XT_TASKS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.first? if symbol ENTASK throw then ;
    .word XT_DUP, XT_TASKDOTFIRSTQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ENTASK, XT_THROW
2:  .word XT_EXIT
END TASKDOTCHK

# ================================================================================
# : task.active? \# ( n -- f ) is task n active
# ================================================================================
COLON "task.active?", TASKDOTACTIVEQ /* ( n -- f ) is task n active */
    # task@ task.next 0 <> ;
    .word XT_TASKAT, XT_TASKDOTNEXT, XT_ZERO, XT_NOTEQUAL, XT_EXIT
END TASKDOTACTIVEQ

# ================================================================================
# : task.suspended? \# ( n -- f ) is task n suspended
# ================================================================================
COLON "task.suspended?", TASKDOTSUSPENDEDQ /* ( n -- f ) is task n suspended */
    # task@ task.next 0 = ;
    .word XT_TASKAT, XT_TASKDOTNEXT, XT_ZERO, XT_EQUAL, XT_EXIT
END TASKDOTSUSPENDEDQ

# ================================================================================
# : task.failed? \# ( n -- f ) is task n failed
# ================================================================================
COLON "task.failed?", TASKDOTFAILEDQ /* ( n -- f ) is task n failed */
    # task@ symbol USER_STATUS + @ task.failed = ;
    .word XT_TASKAT, XT_DOLITERAL, USER_STATUS, XT_PLUS, XT_FETCH, XT_TASKDOTFAILED, XT_EQUAL, XT_EXIT
END TASKDOTFAILEDQ


# ================================================================================
# : operator? \# ( -- f ) is current task the operator task?
# ================================================================================
COLON "operator?", OPERATORQ /* ( -- f ) is current task the operator task? */
    # up@ symbol RAM_TASK0 = ;
    .word XT_UP_FETCH, XT_DOLITERAL, RAM_TASK0, XT_EQUAL, XT_EXIT
END OPERATORQ

# ================================================================================
# :~ init-task \# ( n -- ) configure task block for task n
# ================================================================================
NOCOLON "init-task", INITMINUSTASK /* ( n -- ) configure task block for task n */
    # task@ >r
    .word XT_TASKAT, XT_TO_R
    # r@ symbol USER_XT  +  @ >body r@ symbol USER_IP + !
    .word XT_R_FETCH, XT_DOLITERAL, USER_XT, XT_PLUS, XT_FETCH, XT_TO_BODY, XT_R_FETCH, XT_DOLITERAL, USER_IP, XT_PLUS, XT_STORE
    # r@ symbol USER_SP0 +  r@ symbol USER_SP + !
    .word XT_R_FETCH, XT_DOLITERAL, USER_SP0, XT_PLUS, XT_R_FETCH, XT_DOLITERAL, USER_SP, XT_PLUS, XT_STORE
    # r@ symbol USER_RP0 +  r@ symbol USER_RP + !
    .word XT_R_FETCH, XT_DOLITERAL, USER_RP0, XT_PLUS, XT_R_FETCH, XT_DOLITERAL, USER_RP, XT_PLUS, XT_STORE
    # r@ symbol USER_LP0 +  r@ symbol USER_LP + !
    .word XT_R_FETCH, XT_DOLITERAL, USER_LP0, XT_PLUS, XT_R_FETCH, XT_DOLITERAL, USER_LP, XT_PLUS, XT_STORE
    # task.ready            r@ symbol USER_STATUS + !
    .word XT_TASKDOTREADY, XT_R_FETCH, XT_DOLITERAL, USER_STATUS, XT_PLUS, XT_STORE
    # r@ udefer.init        \ its console: emit emit? key key? defaults
    .word XT_R_FETCH, XT_UDEFER_INIT
    # rdrop ;
    .word XT_RDROP, XT_EXIT
END INITMINUSTASK

# ================================================================================
# :~ init-uvars \# ( n -- ) zero the user-index slots of task n
# ================================================================================
NOCOLON "init-uvars", INITMINUSUVARS /* ( n -- ) zero the user-index slots of task n */
    # task@ symbol USER_UBASE +
    .word XT_TASKAT, XT_DOLITERAL, USER_UBASE, XT_PLUS
    # symbol USER_VARS 0 ?do  0 over i cells + !  loop
    .word XT_DOLITERAL, USER_VARS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_ZERO, XT_OVER, XT_I, XT_CELLS, XT_PLUS, XT_STORE, XT_DOLOOP, 2b
1:
    # drop ;
    .word XT_DROP, XT_EXIT
END INITMINUSUVARS

# ================================================================================
# : task.warm \# ( n -- ) reset task n
# ================================================================================
COLON "task.warm", TASKDOTWARM /* ( n -- ) reset task n */
    # task.chk
    .word XT_TASKDOTCHK
    # \ make sure the task is not resetting itself while running
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ETACTV, XT_THROW
1:
    # \ configure the task
    # dup init-task
    .word XT_DUP, XT_INITMINUSTASK
    # \ a task other than the operator switches: its pause is mtpause
    # ['] mtpause over task@ symbol USER_PAUSE + !
    .word XT_DOXLITERAL, XT_MTPAUSE, XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_PAUSE, XT_PLUS, XT_STORE
    # \ user variables (user / UVAR) start at 0
    # dup init-uvars
    .word XT_DUP, XT_INITMINUSUVARS
    # \ reset task state
    # task@ >r
    .word XT_TASKAT, XT_TO_R
    # 0 r@ symbol USER_HANDLER + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, USER_HANDLER, XT_PLUS, XT_STORE
    # 0 r@ symbol USER_LOOP_INDEX + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, USER_LOOP_INDEX, XT_PLUS, XT_STORE
    # 0 r@ symbol USER_LOOP_LIMIT + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, USER_LOOP_LIMIT, XT_PLUS, XT_STORE
    # 10 r@ symbol USER_BASE + !
    .word XT_DOLITERAL, 0xA, XT_R_FETCH, XT_DOLITERAL, USER_BASE, XT_PLUS, XT_STORE
    # rdrop ;
    .word XT_RDROP, XT_EXIT
END TASKDOTWARM

# ================================================================================
# : task! \# ( xt n -- ) write task to slot n
# ================================================================================
COLON "task!", TASKBANG /* ( xt n -- ) write task to slot n */
    # task.chk
    .word XT_TASKDOTCHK
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ETACTV, XT_THROW
1:
    # swap over task@ symbol USER_XT + !
    .word XT_SWAP, XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
    # task.warm ;
    .word XT_TASKDOTWARM, XT_EXIT
END TASKBANG

# ================================================================================
# : task.warm-all \# ( -- ) reset all suspended tasks
# ================================================================================
COLON "task.warm-all", TASKDOTWARMMINUSALL /* ( -- ) reset all suspended tasks */
    # tasks 1 ?do
    .word XT_TASKS, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # i task.first? 0= if
        .word XT_I, XT_TASKDOTFIRSTQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f
            # i task.suspended? if i task.warm then
            .word XT_I, XT_TASKDOTSUSPENDEDQ, XT_DOCONDBRANCH, 3f, XT_I, XT_TASKDOTWARM
3:
        # then
    # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END TASKDOTWARMMINUSALL

# +task and -task change the ring of the task's own hart. Another hart's
# ring is changed while that hart is stopped at its next pause (as -hart),
# then it goes on (as +hart) if it was stopped here: it does not walk its
# ring meanwhile. Not hart.call: a hart busy with a long job would answer
# only when the job ends (multi-core.md).
.if HARTN > 1
# ================================================================================
# :~ hart.hold \# ( n-task -- u-hart f-held ) stop the task's hart, if another's
# ================================================================================
NOCOLON "hart.hold", HARTDOTHOLD /* ( n-task -- u-hart f-held ) stop the task's hart, if another's */
    # task.hart dup hart# = if false exit then
    .word XT_TASKDOTHART, XT_DUP, XT_HARTNUM, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_FALSE, XT_FINISH
1:
    # dup hart@ symbol HART_FORTH + @ 0= if symbol EUNSUP throw then
    .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, EUNSUP, XT_THROW
2:
    # dup hart@ symbol HART_STOPPED + @ if false exit then
    .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_STOPPED, XT_PLUS, XT_FETCH, XT_DOCONDBRANCH, 3f, XT_FALSE, XT_FINISH
3:
    # dup -hart true ;
    .word XT_DUP, XT_MINUSHART, XT_TRUE, XT_EXIT
END HARTDOTHOLD

# ================================================================================
# :~ hart.let \# ( u-hart f-held -- ) let it go on, if hart.hold stopped it
# ================================================================================
NOCOLON "hart.let", HARTDOTLET /* ( u-hart f-held -- ) let it go on, if hart.hold stopped it */
    # 0= if drop exit then
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # dup +hart
    .word XT_DUP, XT_PLUSHART
    # \ till it has left its stop: a hart.hold at once after (-task's retry)
    # \ would see it still stopped and not hold it (a hart that sleeps when
    # \ idle is slower to leave)
    # hart.stop.ms 0 ?do
    .word XT_HARTDOTSTOPDOTMS, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
2:
    #     dup hart@ symbol HART_STOPPED + @ 0= if drop unloop exit then
    .word XT_DUP, XT_HARTAT, XT_DOLITERAL, HART_STOPPED, XT_PLUS, XT_FETCH
    .word XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_DROP, XT_UNLOOP, XT_FINISH
4:
    #     1 ms
    #     loop drop ;
    .word XT_ONE, XT_MS, XT_DOLOOP, 2b
3:  .word XT_DROP, XT_EXIT
END HARTDOTLET

# ================================================================================
# : hart.up \# ( u-hart -- a-up ) the user area of the task hart u runs now
# ================================================================================
COLON "hart.up", HARTDOTUP /* ( u-hart -- a-up ) the user area of the task hart u runs now */
    # dup hart# = if drop up@ else hart@ symbol HART_UP + @ then ;
    .word XT_DUP, XT_HARTNUM, XT_EQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_UP_FETCH, XT_DOBRANCH, 2f
1:  .word XT_HARTAT, XT_DOLITERAL, HART_UP, XT_PLUS, XT_FETCH
2:  .word XT_EXIT
END HARTDOTUP

# ================================================================================
# :~ task.running? \# ( n-task -- f-running ) is it the task its hart runs now
# ================================================================================
NOCOLON "task.running?", TASKDOTRUNNINGQ /* ( n-task -- f-running ) is it the task its hart runs now */
    # dup task@ swap task.hart hart.up = ;
    .word XT_DUP, XT_TASKAT, XT_SWAP, XT_TASKDOTHART, XT_HARTDOTUP, XT_EQUAL, XT_EXIT
END TASKDOTRUNNINGQ

# ================================================================================
# : hart.forth? \# ( u-hart -- f-forth ) does hart u run Forth (hart 0 always)
# ================================================================================
COLON "hart.forth?", HARTDOTFORTHQ /* ( u-hart -- f-forth ) does hart u run Forth (hart 0 always) */
    # dup 0= if drop true exit then
    .word XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DROP, XT_TRUE, XT_FINISH
1:
    # hart@ symbol HART_FORTH + @ 0<> ;
    .word XT_HARTAT, XT_DOLITERAL, HART_FORTH, XT_PLUS, XT_FETCH, XT_NOTZEROEQUAL, XT_EXIT
END HARTDOTFORTHQ

# ================================================================================
# :~ task.vacant \# ( n-task -- ) a task doing nothing: vacant, suspended, warmed
# ================================================================================
NOCOLON "task.vacant", TASKDOTVACANT /* ( n-task -- ) a task doing nothing: vacant, suspended, warmed */
    # ['] vacant over task@ symbol USER_XT + !
    .word XT_DOXLITERAL, XT_VACANT, XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
    # 0 over task@ task.link !
    .word XT_ZERO, XT_OVER, XT_TASKAT, XT_TASKDOTLINK, XT_STORE
    # task.warm ;
    .word XT_TASKDOTWARM, XT_EXIT
END TASKDOTVACANT

# ================================================================================
# :~ init-hart \# ( u-hart -- ) hart u's task blocks, unless it runs Forth
# ================================================================================
NOCOLON "init-hart", INITMINUSHART /* ( u-hart -- ) hart u's task blocks, unless it runs Forth */
/*
   warm runs init-user again while harts above 0 keep running (harts_init
   only at power-up): a hart that runs Forth keeps its live ring as it is
*/
    # dup hart.forth? if drop exit then
    .word XT_DUP, XT_HARTDOTFORTHQ, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # hart.task0
    .word XT_HARTDOTTASK0
    # ['] hart.serve over task@ symbol USER_XT + !
    .word XT_DOXLITERAL, XT_HARTDOTSERVE, XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
    # dup symbol TASKNH + swap 1+ ?do i task.vacant loop ;
    .word XT_DUP, XT_DOLITERAL, TASKNH, XT_PLUS, XT_SWAP, XT_1PLUS, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:  .word XT_I, XT_TASKDOTVACANT, XT_DOLOOP, 3b
2:  .word XT_EXIT
END INITMINUSHART

# ================================================================================
# :~ init-harts \# ( -- ) the task blocks of every hart above 0
# ================================================================================
NOCOLON "init-harts", INITMINUSHARTS /* ( -- ) the task blocks of every hart above 0 */
    # symbol TASKNH 0= if exit then \ no task blocks above hart 0
    .word XT_DOLITERAL, TASKNH, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_FINISH
1:
    # symbol HARTN 1 ?do i init-hart loop ;
    .word XT_DOLITERAL, HARTN, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 2f, XT_DODO
3:  .word XT_I, XT_INITMINUSHART, XT_DOLOOP, 3b
2:  .word XT_EXIT
END INITMINUSHARTS
.else
# ================================================================================
# :~ hart.hold \# ( n-task -- u-hart f-held ) one hart: nothing to stop
# ================================================================================
NOCOLON "hart.hold", HARTDOTHOLD /* ( n-task -- u-hart f-held ) one hart: nothing to stop */
    # drop 0 false ;
    .word XT_DROP, XT_ZERO, XT_FALSE, XT_EXIT
END HARTDOTHOLD

# ================================================================================
# :~ hart.let \# ( u-hart f-held -- ) one hart: nothing to let go on
# ================================================================================
NOCOLON "hart.let", HARTDOTLET /* ( u-hart f-held -- ) one hart: nothing to let go on */
    # 2drop ;
    .word XT_2DROP, XT_EXIT
END HARTDOTLET

# ================================================================================
# :~ task.running? \# ( n-task -- f-running ) is it the running task
# ================================================================================
NOCOLON "task.running?", TASKDOTRUNNINGQ /* ( n-task -- f-running ) is it the running task */
    # task@ up@ = ;
    .word XT_TASKAT, XT_UP_FETCH, XT_EQUAL, XT_EXIT
END TASKDOTRUNNINGQ

# ================================================================================
# : hart.forth? \# ( u-hart -- f-forth ) one hart: it runs Forth
# ================================================================================
COLON "hart.forth?", HARTDOTFORTHQ /* ( u-hart -- f-forth ) one hart: it runs Forth */
    # drop true ;
    .word XT_DROP, XT_TRUE, XT_EXIT
END HARTDOTFORTHQ

# ================================================================================
# :~ init-harts \# ( -- ) one hart: no other task blocks
# ================================================================================
NOCOLON "init-harts", INITMINUSHARTS /* ( -- ) one hart: no other task blocks */
    # ;
    .word XT_EXIT
END INITMINUSHARTS
.endif

# ================================================================================
# :~ init-user \# ( -- )
# ================================================================================
NOCOLON "init-user", INITMINUSUSER /* ( -- ) */

    # \ set the UP register to TASK0
    # task0 up!
    .word XT_TASK0, XT_UP_STORE
    # \ task ring has just the operator task
    # task0 dup task.link !
    .word XT_TASK0, XT_DUP, XT_TASKDOTLINK, XT_STORE

    # taskn 0 ?do
    .word XT_TASKN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:
        # \ set task XT
        # i 0= if ['] quit else ['] vacant then
        .word XT_I, XT_ZEROEQUAL, XT_DOCONDBRANCH, 3f, XT_DOXLITERAL, XT_QUIT, XT_DOBRANCH, 4f
3:      .word XT_DOXLITERAL, XT_VACANT
4:
        # i task@ symbol USER_XT + !
        .word XT_I, XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
        # i 0= if
        .word XT_I, XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f
            # \ cannot use task.warm on TASK0 because it is already running
            # \ just make sure the task is configured properly
            # i init-task
            .word XT_I, XT_INITMINUSTASK
            # \ user variables (user / UVAR) start at 0
            # i init-uvars
            .word XT_I, XT_INITMINUSUVARS
        # else
        .word XT_DOBRANCH, 6f
5:
            # 0 i task@ task.link !
            .word XT_ZERO, XT_I, XT_TASKAT, XT_TASKDOTLINK, XT_STORE
            # i task.warm
            .word XT_I, XT_TASKDOTWARM
        # then
6:  # loop
    .word XT_DOLOOP, 2b
1:
    # init-harts ;
    .word XT_INITMINUSHARTS, XT_EXIT
END INITMINUSUSER

# =====================================================================================
# :~ ring.head \# ( n-task -- a-head ) the first task of task n's hart: its ring's head
# =====================================================================================
NOCOLON "ring.head", RINGDOTHEAD /* ( n-task -- a-head ) the first task of task n's hart: its ring's head */
    # task.hart hart.task0 task@ ;
    .word XT_TASKDOTHART, XT_HARTDOTTASK0, XT_TASKAT, XT_EXIT
END RINGDOTHEAD

# ================================================================================
# : +task \# ( n -- ) make task n active
# ================================================================================
COLON "+task", PLUSTASK /* ( n -- ) make task n active */
/*
   activate the task by inserting it into its hart's ring, after the head
*/
    # task.chk
    .word XT_TASKDOTCHK
    # dup task.active? if drop exit then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 1f, XT_DROP, XT_FINISH
1:
    # dup task.failed? if symbol ETFAIL throw then
    .word XT_DUP, XT_TASKDOTFAILEDQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETFAIL, XT_THROW
2:
    # dup hart.hold 2>r
    .word XT_DUP, XT_HARTDOTHOLD, XT_2TO_R
    # dup ring.head task.link swap task@ >r \ ( link-addr ) of the head
    .word XT_DUP, XT_RINGDOTHEAD, XT_TASKDOTLINK, XT_SWAP, XT_TASKAT, XT_TO_R
    # dup @ r@ task.link !                  \ the task links to the head's next
    .word XT_DUP, XT_FETCH, XT_R_FETCH, XT_TASKDOTLINK, XT_STORE
    # r> swap !                             \ and the head to the task
    .word XT_R_FROM, XT_SWAP, XT_STORE
    # 2r> hart.let ;
    .word XT_2R_FROM, XT_HARTDOTLET, XT_EXIT
END PLUSTASK

# ================================================================================
# :~ suspend \# ( taddr -- taddr' ) unlink task from ring, returning next task
# ================================================================================
NOCOLON "suspend", SUSPEND /* ( taddr -- taddr' ) unlink task from ring, returning next task */
    # >r r@ \ r@ = task address; follow the ring to find the task before r@
    .word XT_TO_R, XT_R_FETCH
    # begin
1:      # task.next \ ( taddr' )
        .word XT_TASKDOTNEXT
        # dup task.next r@ = \ ( taddr' f ) does taddr' link point to r@?
        .word XT_DUP, XT_TASKDOTNEXT, XT_R_FETCH, XT_EQUAL
    # until \ ( taddr' ) found preceding task
    .word XT_DOCONDBRANCH, 1b
    # r@ task.next dup rot task.link ! \ point preceding task to the following task
    .word XT_R_FETCH, XT_TASKDOTNEXT, XT_DUP, XT_ROT, XT_TASKDOTLINK, XT_STORE
    # 0 r> task.link ! ; \ set task's link to 0, leaving following task on stack
    .word XT_ZERO, XT_R_FROM, XT_TASKDOTLINK, XT_STORE, XT_EXIT
END SUSPEND

# ================================================================================
# : -task \# ( n -- ) make task n inactive (suspend)
# ================================================================================
COLON "-task", MINUSTASK /* ( n -- ) make task n inactive (suspend) */
/*
   deactivate the task by removing it from the ring
*/
    # task.chk
    .word XT_TASKDOTCHK
    # dup task.failed? if symbol ETFAIL throw then \ don't allow failed tasks
    .word XT_DUP, XT_TASKDOTFAILEDQ, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ETFAIL, XT_THROW
1:
    # dup task.active? not if drop exit then \ already suspended
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_NOT, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FINISH
2:
    # \ not the task its hart runs now. Another hart that hart.hold stopped in
    # \ that task is let go and stopped again, in another task of its ring
    # \ (its first is always there). Not stopped here (this hart: the caller
    # \ itself; or a hart stopped by -hart in that task): ETACTV at once.
    # #100 0 do
    .word XT_DOLITERAL, 0x64, XT_ZERO, XT_DODO
3:
        # dup hart.hold 2>r
        .word XT_DUP, XT_HARTDOTHOLD, XT_2TO_R
        # dup task.running? 0= if task@ suspend drop 2r> hart.let unloop exit then
        .word XT_DUP, XT_TASKDOTRUNNINGQ, XT_ZEROEQUAL, XT_DOCONDBRANCH, 4f, XT_TASKAT, XT_SUSPEND, XT_DROP, XT_2R_FROM, XT_HARTDOTLET, XT_UNLOOP, XT_FINISH
4:
        # 2r> dup 0= if hart.let symbol ETACTV throw then
        .word XT_2R_FROM, XT_DUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 5f, XT_HARTDOTLET, XT_DOLITERAL, ETACTV, XT_THROW
5:
        # hart.let pause
        .word XT_HARTDOTLET, XT_PAUSE
    # loop
    .word XT_DOLOOP, 3b
    # symbol ETACTV throw ;
    .word XT_DOLITERAL, ETACTV, XT_THROW, XT_EXIT
END MINUSTASK

# ================================================================================
# : single \# ( -- ) disable task switching
# ================================================================================
COLON "single", SINGLE /* ( -- ) disable task switching */
    # ['] nop to pause ;
    .word XT_DOXLITERAL, XT_NOP, XT_DOTO, XT_PAUSE, XT_EXIT
END SINGLE

# ================================================================================
# : multi \# ( -- ) enable task switching
# ================================================================================
COLON "multi", MULTI /* ( -- ) enable task switching */
    # ['] mtpause to pause ;
    .word XT_DOXLITERAL, XT_MTPAUSE, XT_DOTO, XT_PAUSE, XT_EXIT
END MULTI

# ================================================================================
# : task.ds \# ( n -- ) show datastack of task n (when dormant)
# ================================================================================
COLON "task.ds", TASKDOTDS /* ( n -- ) show datastack of task n (when dormant) */
    # dup tasks u< 0= if symbol ENTASK throw then
    .word XT_DUP, XT_TASKS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # task@ dup symbol USER_SP0 + swap symbol USER_SP + @     \# ( sp0 sp )
    .word XT_TASKAT, XT_DUP, XT_DOLITERAL, USER_SP0, XT_PLUS, XT_SWAP, XT_DOLITERAL, USER_SP, XT_PLUS, XT_FETCH
    # over over - 2 rshift s" DS(" type dec. s" ): " type
    .word XT_OVER, XT_OVER, XT_MINUS, XT_TWO, XT_RSHIFT
    STRING "DS("
    .word XT_TYPE, XT_DECDOT
    STRING "): "
    .word XT_TYPE
    # ?do i @ . cell +loop
    .word XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_I, XT_FETCH, XT_DOT, XT_CELL, XT_DOPLUSLOOP, 4b
3:
    # cr ;
    .word XT_CR, XT_EXIT
END TASKDOTDS

# ================================================================================
# : task.rs \# ( n -- ) show return stack of task n (when dormant)
# ================================================================================
COLON "task.rs", TASKDOTRS /* ( n -- ) show return stack of task n (when dormant) */
    # dup tasks u< 0= if symbol ENTASK throw then
    .word XT_DUP, XT_TASKS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # task@ dup symbol USER_RP0 + swap symbol USER_RP + @     \# ( sp0 sp )
    .word XT_TASKAT, XT_DUP, XT_DOLITERAL, USER_RP0, XT_PLUS, XT_SWAP, XT_DOLITERAL, USER_RP, XT_PLUS, XT_FETCH
    # over over - 2 rshift s" RS(" type dec. s" ): " type
    .word XT_OVER, XT_OVER, XT_MINUS, XT_TWO, XT_RSHIFT
    STRING "RS("
    .word XT_TYPE, XT_DECDOT
    STRING "): "
    .word XT_TYPE
    # ?do i @ . cell +loop
    .word XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:  .word XT_I, XT_FETCH, XT_DOT, XT_CELL, XT_DOPLUSLOOP, 4b
3:
    # cr ;
    .word XT_CR, XT_EXIT
END TASKDOTRS

# ================================================================================
# : task.bt \# ( n -- ) show backtrace of task n (when dormant)
# ================================================================================
COLON "task.bt", TASKDOTBT /* ( n -- ) show backtrace of task n (when dormant) */
    # dup tasks u< 0= if symbol ENTASK throw then
    .word XT_DUP, XT_TASKS, XT_ULESS, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # s" BT: " type
    STRING "BT: "
    .word XT_TYPE
    # task@ dup symbol USER_RP0 + swap dup symbol USER_RP + @ swap   \# ( sp0 sp up )
    .word XT_TASKAT, XT_DUP, XT_DOLITERAL, USER_RP0, XT_PLUS, XT_SWAP, XT_DUP, XT_DOLITERAL, USER_RP, XT_PLUS, XT_FETCH, XT_SWAP
    # symbol USER_IP + @ \# ( sp0 sp ip )
    .word XT_DOLITERAL, USER_IP, XT_PLUS, XT_FETCH
    # ?dup if
    .word XT_QDUP, XT_DOCONDBRANCH, 3f
        # \ ip points to next word to be executed
        # dup cell- @ \# (sp0 sp ip wd)
        .word XT_DUP, XT_CELLMINUS, XT_FETCH
        # xt>string type space \# emit wd
        .word XT_XT2STRING, XT_TYPE, XT_SPACE
        # .ip then \# emit ip
        .word XT_DOTIP
3:
    # ?do i @ .ip cell +loop
    .word XT_QDOCHECK, XT_DOCONDBRANCH, 4f, XT_DODO
5:  .word XT_I, XT_FETCH, XT_DOTIP, XT_CELL, XT_DOPLUSLOOP, 5b
4:
    # cr ;
    .word XT_CR, XT_EXIT
END TASKDOTBT

# ================================================================================
# : task.ua \# ( n -- ) show user area of task n
# ================================================================================
COLON "task.ua", TASKDOTUA /* ( n -- ) show user area of task n */
    # \ drop
    # s" OFF A....... [A]..... Desc............ OFF A....... [A]..... Desc............"
    STRING "OFF A....... [A]..... Desc............ OFF A....... [A]..... Desc............"
    # type cr
    .word XT_TYPE, XT_CR
    # symbol userarea_size 4 / 0 do
    .word XT_DOLITERAL, userarea_size, XT_FOUR, XT_SLASH, XT_ZERO, XT_DODO
1:
        # i cells 3 u.r space \ print cell offset
        .word XT_I, XT_CELLS, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
        # dup task@ \ ( n taddr ) addr is taskN UA
        .word XT_DUP, XT_TASKAT
        # i cells + dup hex. @ hex. \ emit i-th UA field address and value
        .word XT_I, XT_CELLS, XT_PLUS, XT_DUP, XT_HEXDOT, XT_FETCH, XT_HEXDOT
        # i cells case
        .word XT_I, XT_CELLS
        # symbol USER_LINK        of s" LINK............ " type endof
        .word XT_DOLITERAL, USER_LINK, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 2f, XT_DROP
        STRING "LINK............ "
        .word XT_TYPE, XT_DOBRANCH, 3f
2:
        # symbol USER_STATUS      of s" STATUS.......... " type endof
        .word XT_DOLITERAL, USER_STATUS, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DROP
        STRING "STATUS.......... "
        .word XT_TYPE, XT_DOBRANCH, 3f
4:
        # symbol USER_XT          of s" XT.............. " type endof
        .word XT_DOLITERAL, USER_XT, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 5f, XT_DROP
        STRING "XT.............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
5:
        # symbol USER_HANDLER     of s" HANDLER......... " type endof
        .word XT_DOLITERAL, USER_HANDLER, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 6f, XT_DROP
        STRING "HANDLER......... "
        .word XT_TYPE, XT_DOBRANCH, 3f
6:
        # symbol USER_LOOP_INDEX  of s" LOOP_INDEX...... " type endof
        .word XT_DOLITERAL, USER_LOOP_INDEX, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP
        STRING "LOOP_INDEX...... "
        .word XT_TYPE, XT_DOBRANCH, 3f
7:
        # symbol USER_LOOP_LIMIT  of s" LOOP_LIMIT...... " type endof
        .word XT_DOLITERAL, USER_LOOP_LIMIT, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP
        STRING "LOOP_LIMIT...... "
        .word XT_TYPE, XT_DOBRANCH, 3f
8:
        # symbol USER_RP          of s" RP.............. " type endof
        .word XT_DOLITERAL, USER_RP, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 9f, XT_DROP
        STRING "RP.............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
9:
        # symbol USER_SP          of s" SP.............. " type endof
        .word XT_DOLITERAL, USER_SP, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 10f, XT_DROP
        STRING "SP.............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
10:
        # symbol USER_LP          of s" LP.............. " type endof
        .word XT_DOLITERAL, USER_LP, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 11f, XT_DROP
        STRING "LP.............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
11:
        # symbol USER_IP          of s" IP.............. " type endof
        .word XT_DOLITERAL, USER_IP, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 12f, XT_DROP
        STRING "IP.............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
12:
        # symbol USER_TOS         of s" TOS............. " type endof
        .word XT_DOLITERAL, USER_TOS, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 13f, XT_DROP
        STRING "TOS............. "
        .word XT_TYPE, XT_DOBRANCH, 3f
13:
        # symbol USER_BASE        of s" BASE............ " type endof
        .word XT_DOLITERAL, USER_BASE, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 14f, XT_DROP
        STRING "BASE............ "
        .word XT_TYPE, XT_DOBRANCH, 3f
14:
        # symbol USER_EMIT        of s" EMIT............ " type endof
        .word XT_DOLITERAL, USER_EMIT, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 15f, XT_DROP
        STRING "EMIT............ "
        .word XT_TYPE, XT_DOBRANCH, 3f
15:
.if WANT_DEBUGGER == 1
        # symbol USER_DEBUG_BREAK of s" USER_DEBUG_BREAK " type endof
        .word XT_DOLITERAL, USER_DEBUG_BREAK, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 16f, XT_DROP
        STRING "USER_DEBUG_BREAK "
        .word XT_TYPE, XT_DOBRANCH, 3f
16:
        # symbol USER_DEBUG_NEXT  of s" USER_DEBUG_NEXT. " type endof
        .word XT_DOLITERAL, USER_DEBUG_NEXT, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 17f, XT_DROP
        STRING "USER_DEBUG_NEXT. "
        .word XT_TYPE, XT_DOBRANCH, 3f
17:
.endif
        # symbol USER_FP          of s" FP (reserved)... " type endof
        .word XT_DOLITERAL, USER_FP, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 18f, XT_DROP
        STRING "FP (reserved)... "
        .word XT_TYPE, XT_DOBRANCH, 3f
18:
        # \ user-index slots: offset userarea_size - (u+1) cells -> U<u>
        # dup symbol USER_UBASE < if
        .word XT_DUP, XT_DOLITERAL, USER_UBASE, XT_LESS, XT_DOCONDBRANCH, 19f
            # s" ................ " type
            STRING "................ "
            .word XT_TYPE
        # else
        .word XT_DOBRANCH, 20f
19:
            # s" U" type  symbol userarea_size over - cell / 1- [char] 0 + emit
            STRING "U"
            .word XT_TYPE, XT_DOLITERAL, userarea_size, XT_OVER, XT_MINUS, XT_CELL, XT_SLASH, XT_1MINUS, XT_DOLITERAL, 0x30, XT_PLUS, XT_EMIT
            # s" .............. " type
            STRING ".............. "
            .word XT_TYPE
        # then
20:     # endcase
        .word XT_DROP
3:
        # i 1+ 2 mod 0= if cr then
        .word XT_I, XT_1PLUS, XT_TWO, XT_MOD, XT_ZEROEQUAL, XT_DOCONDBRANCH, 21f, XT_CR
21:
    # loop
    .word XT_DOLOOP, 1b
    # drop ;
    .word XT_DROP, XT_EXIT
END TASKDOTUA

# --- show.tasks: every task, by hart, in words (multi-core.md) ---
# HARTN > 1: show.tasks is in core/src/harts.f, a block for each hart.

# ================================================================================
# variable task.now \# ( -- a-now ) the running task's user area, for the rows
# ================================================================================
VARIABLE "task.now", TASKDOTNOW /* ( -- a-now ) the running task's user area, for the rows */
/*
   show.tasks reads the task a hart runs once, at its hart line: the hart
   goes on switching while the rows are printed
*/
END TASKDOTNOW
# ================================================================================
# :~ task.shown? \# ( n-task -- f-running ) the running task, as read for the rows
# ================================================================================
NOCOLON "task.shown?", TASKDOTSHOWNQ /* ( n-task -- f-running ) the running task, as read for the rows */
    # task@ task.now @ = ;
    .word XT_TASKAT, XT_TASKDOTNOW, XT_FETCH, XT_EQUAL, XT_EXIT
END TASKDOTSHOWNQ

# ================================================================================
# :~ task.pad \# ( s-text u-width -- ) the string, then blanks to the width
# ================================================================================
NOCOLON "task.pad", TASKDOTPAD /* ( s-text u-width -- ) the string, then blanks to the width */
    # over - 0 max >r type r> spaces ;
    .word XT_OVER, XT_MINUS, XT_ZERO, XT_MAX, XT_TO_R, XT_TYPE, XT_R_FROM, XT_SPACES, XT_EXIT
END TASKDOTPAD

# =======================================================================================
# :~ task.unstarted? \# ( n-task -- f-unstarted ) a hart's first task, no Forth there yet
# =======================================================================================
NOCOLON "task.unstarted?", TASKDOTUNSTARTEDQ /* ( n-task -- f-unstarted ) a hart's first task, no Forth there yet */
    # \ (its saved SP stays 0 while it runs alone: a ring of one never saves it)
    # dup task.first? if task.hart hart.forth? 0= exit then
    .word XT_DUP, XT_TASKDOTFIRSTQ, XT_DOCONDBRANCH, 1f, XT_TASKDOTHART, XT_HARTDOTFORTHQ, XT_ZEROEQUAL, XT_FINISH
1:
    # drop false ;
    .word XT_DROP, XT_FALSE, XT_EXIT
END TASKDOTUNSTARTEDQ

# ================================================================================
# :~ task.state \# ( n-task -- s-state ) running, active, suspended, failed, -
# ================================================================================
NOCOLON "task.state", TASKDOTSTATE /* ( n-task -- s-state ) running, active, suspended, failed, - */
/*
   the states as task.active? task.suspended? task.failed? name them; a
   suspended task holds its word (vacant or another): +task runs it
*/
    # dup task.shown? if drop s" running" exit then
    .word XT_DUP, XT_TASKDOTSHOWNQ, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "running"
    .word XT_FINISH
1:
    # dup task.unstarted? if drop s" -" exit then
    .word XT_DUP, XT_TASKDOTUNSTARTEDQ, XT_DOCONDBRANCH, 2f, XT_DROP
    STRING "-"
    .word XT_FINISH
2:
    # dup task.active? if drop s" active" exit then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 3f, XT_DROP
    STRING "active"
    .word XT_FINISH
3:
    # task.failed? if s" failed" else s" suspended" then ;
    .word XT_TASKDOTFAILEDQ, XT_DOCONDBRANCH, 4f
    STRING "failed"
    .word XT_DOBRANCH, 5f
4:
    STRING "suspended"
5:  .word XT_EXIT
END TASKDOTSTATE

# ===================================================================================
# :~ task.switch \# ( n-task -- s-switch ) its pause: multi (mtpause) or single (nop)
# ===================================================================================
NOCOLON "task.switch", TASKDOTSWITCH /* ( n-task -- s-switch ) its pause: multi (mtpause) or single (nop) */
    # dup task.unstarted? if drop s" -" exit then
    .word XT_DUP, XT_TASKDOTUNSTARTEDQ, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "-"
    .word XT_FINISH
1:
    # task@ symbol USER_PAUSE + @ ['] nop = if s" single" else s" multi" then ;
    .word XT_TASKAT, XT_DOLITERAL, USER_PAUSE, XT_PLUS, XT_FETCH, XT_DOXLITERAL, XT_NOP, XT_EQUAL, XT_DOCONDBRANCH, 2f
    STRING "single"
    .word XT_DOBRANCH, 3f
2:
    STRING "multi"
3:  .word XT_EXIT
END TASKDOTSWITCH

# ==================================================================================
# :~ task.depth \# ( a-task u-bottom u-saved -- n-cells ) cells on a stack, as saved
# ==================================================================================
NOCOLON "task.depth", TASKDOTDEPTH /* ( a-task u-bottom u-saved -- n-cells ) cells on a stack, as saved */
    # >r over + swap r> + @ - cell / ;
    .word XT_TO_R, XT_OVER, XT_PLUS, XT_SWAP, XT_R_FROM, XT_PLUS, XT_FETCH, XT_MINUS, XT_CELL, XT_SLASH, XT_EXIT
END TASKDOTDEPTH

# ================================================================================
# :~ task.depths \# ( n-task -- ) its data and return stack depths, as last saved
# ================================================================================
NOCOLON "task.depths", TASKDOTDEPTHS /* ( n-task -- ) its data and return stack depths, as last saved */
/*
   a running task's pointers are in its hart's registers, not saved; a
   saved SP of 0: a block never set up (a hart's task before hart.start)
*/
    # dup task.shown? over task.unstarted? or
    .word XT_DUP, XT_TASKDOTSHOWNQ, XT_OVER, XT_TASKDOTUNSTARTEDQ, XT_OR
    # over task@ symbol USER_SP + @ 0= or if drop ."    -   -" exit then
    .word XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_SP, XT_PLUS, XT_FETCH, XT_ZEROEQUAL, XT_OR, XT_DOCONDBRANCH, 1f, XT_DROP
    STRING "   -   -"
    .word XT_TYPE, XT_FINISH
1:
    # task@
    .word XT_TASKAT
    # dup symbol USER_SP0 symbol USER_SP task.depth 4 u.r
    .word XT_DUP, XT_DOLITERAL, USER_SP0, XT_DOLITERAL, USER_SP, XT_TASKDOTDEPTH, XT_FOUR, XT_UDOTR
    # symbol USER_RP0 symbol USER_RP task.depth 4 u.r ;
    .word XT_DOLITERAL, USER_RP0, XT_DOLITERAL, USER_RP, XT_TASKDOTDEPTH, XT_FOUR, XT_UDOTR, XT_EXIT
END TASKDOTDEPTHS

# ================================================================================
# :~ task.name \# ( n-task -- ) its word, - if none
# ================================================================================
NOCOLON "task.name", TASKDOTNAME /* ( n-task -- ) its word, - if none */
    # task@ symbol USER_XT + @ ?dup if xt>string type else ." -" then ;
    .word XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_FETCH, XT_QDUP, XT_DOCONDBRANCH, 1f, XT_XT2STRING, XT_TYPE, XT_DOBRANCH, 2f
1:
    STRING "-"
    .word XT_TYPE
2:  .word XT_EXIT
END TASKDOTNAME

# ================================================================================
# : task.head \# ( -- ) the column heads of show.tasks
# ================================================================================
COLON "task.head", TASKDOTHEAD /* ( -- ) the column heads of show.tasks */
    # ."   task  state      switch  ds  rs  runs" cr ;
    STRING "  task  state      switch  ds  rs  runs"
    .word XT_TYPE, XT_CR, XT_EXIT
END TASKDOTHEAD

# ================================================================================
# : task.row \# ( n-task -- ) task n's line of show.tasks
# ================================================================================
COLON "task.row", TASKDOTROW /* ( n-task -- ) task n's line of show.tasks */
    # dup 6 u.r 2 spaces
    .word XT_DUP, XT_DOLITERAL, 0x6, XT_UDOTR, XT_TWO, XT_SPACES
    # dup task.state #11 task.pad
    .word XT_DUP, XT_TASKDOTSTATE, XT_DOLITERAL, 0xB, XT_TASKDOTPAD
    # dup task.switch 6 task.pad
    .word XT_DUP, XT_TASKDOTSWITCH, XT_DOLITERAL, 0x6, XT_TASKDOTPAD
    # dup task.depths 2 spaces
    .word XT_DUP, XT_TASKDOTDEPTHS, XT_TWO, XT_SPACES
    # task.name cr ;
    .word XT_TASKDOTNAME, XT_CR, XT_EXIT
END TASKDOTROW

.if HARTN == 1
# ================================================================================
# : show.tasks \# ( -- ) every task: state, switch, stack depths, its word
# ================================================================================
COLON "show.tasks", SHOWDOTTASKS /* ( -- ) every task: state, switch, stack depths, its word */
    # up@ task.now !
    .word XT_UP_FETCH, XT_TASKDOTNOW, XT_STORE
    # task.head
    .word XT_TASKDOTHEAD
    # taskn 0 ?do i task.row loop ;
    .word XT_TASKN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_TASKDOTROW, XT_DOLOOP, 2b
1:  .word XT_EXIT
END SHOWDOTTASKS
.endif

.if WANT_THROWTXT == YES

# ================================================================================
# : trace.stack \# ( -- a-addr ) address of saved trace_stack header
# ================================================================================
COLON "trace.stack", TRACEDOTSTACK /* ( -- a-addr ) address of saved trace_stack header */
/*
   Return the address of the two-cell saved trace header (throw code, then task/depth).
*/
    # symbol RAM_upper_trace_stack 2 cells - ;
    .word XT_DOLITERAL, RAM_upper_trace_stack, XT_TWO, XT_CELLS, XT_MINUS, XT_EXIT
END TRACEDOTSTACK

# ================================================================================
# : trace.bt \# ( -- ) show saved backtrace from trace_stack
# ================================================================================
COLON "trace.bt", TRACEDOTBT /* ( -- ) show saved backtrace from trace_stack */
/*
   Show saved backtrace from trace_stack (self-contained, independent of UA).
*/
    # symbol RAM_upper_trace_stack cell- @        \ ( hdr )
    .word XT_DOLITERAL, RAM_upper_trace_stack, XT_CELLMINUS, XT_FETCH
    # dup $ffff and ?dup 0= if                    \ ( hdr )
    .word XT_DUP, XT_DOLITERAL, 0xFFFF, XT_AND, XT_QDUP, XT_ZEROEQUAL, XT_DOCONDBRANCH, 1f
        # drop s" BT: (empty)" type exit
        .word XT_DROP
        STRING "BT: (empty)"
        .word XT_TYPE, XT_FINISH
    # then                                        \ ( hdr depth )
1:  # swap                                        \ ( depth hdr )
    .word XT_SWAP
    # base @ >r decimal
    .word XT_BASE, XT_FETCH, XT_TO_R, XT_DECIMAL
    # s" BT: [" type
    STRING "BT: ["
    .word XT_TYPE
    # dup 0< if [char] I else [char] T then emit
    .word XT_DUP, XT_ZEROLESS, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, 0x69, XT_DOBRANCH, 3f
2:  .word XT_DOLITERAL, 0x54
3:  .word XT_EMIT
    # 16 rshift $7fff and 0 u.r space             \ ( depth )
    .word XT_DOLITERAL, 0x10, XT_RSHIFT, XT_DOLITERAL, 0x7FFF, XT_AND, XT_ZERO, XT_UDOTR, XT_SPACE
    # symbol RAM_upper_trace_stack 2 cells - @ s>d 0 d.r
    .word XT_DOLITERAL, RAM_upper_trace_stack, XT_TWO, XT_CELLS, XT_MINUS, XT_FETCH, XT_S2D, XT_ZERO, XT_DDOTR
    # s" ] " type
    STRING "] "
    .word XT_TYPE
    # r> base !                                   \ ( depth )
    .word XT_R_FROM, XT_BASE, XT_STORE
    # cells                                       \ ( depth_bytes )
    .word XT_CELLS
    # symbol RAM_upper_trace_stack 2 cells -      \ ( depth_bytes base )
    .word XT_DOLITERAL, RAM_upper_trace_stack, XT_TWO, XT_CELLS, XT_MINUS
    # tuck swap -                                 \ ( base top )
    .word XT_TUCK, XT_SWAP, XT_MINUS
    # ?do i @ .ip cell +loop ;
    .word XT_QDOCHECK, XT_DOCONDBRANCH, 4f, XT_DODO
5:  .word XT_I, XT_FETCH, XT_DOTIP, XT_CELL, XT_DOPLUSLOOP, 5b
4:  .word XT_EXIT
END TRACEDOTBT

.endif

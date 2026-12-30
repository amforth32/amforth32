# transpiling core/src/mtask.f on 2026/12/29 23:19:34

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
    # dup 1 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ONE, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # \ make sure the task is not resetting itself while running
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # \ configure the task
    # dup init-task
    .word XT_DUP, XT_INITMINUSTASK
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
.if WANT_DEBUGGER == YES
    # 0 r@ symbol USER_DEBUG_BREAK + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, USER_DEBUG_BREAK, XT_PLUS, XT_STORE
    # 0 r@ symbol USER_DEBUG_NEXT + !
    .word XT_ZERO, XT_R_FETCH, XT_DOLITERAL, USER_DEBUG_NEXT, XT_PLUS, XT_STORE
.endif
    # rdrop ;
    .word XT_RDROP, XT_EXIT
END TASKDOTWARM

# ================================================================================
# : task! \# ( xt n -- ) write task to slot n
# ================================================================================
COLON "task!", TASKBANG /* ( xt n -- ) write task to slot n */
    # dup 1 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ONE, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.active? if symbol ETACTV throw then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETACTV, XT_THROW
2:
    # swap over task@ symbol USER_XT + !
    .word XT_SWAP, XT_OVER, XT_TASKAT, XT_DOLITERAL, USER_XT, XT_PLUS, XT_STORE
    # task.warm ;
    .word XT_TASKDOTWARM, XT_EXIT
END TASKBANG

# ================================================================================
# : task.warm-all \# ( -- ) reset all suspended tasks
# ================================================================================
COLON "task.warm-all", TASKDOTWARMMINUSALL /* ( -- ) reset all suspended tasks */
    # taskn 1- 1 ?do i task.suspended? if i task.warm then loop ;
    .word XT_TASKN, XT_1MINUS, XT_ONE, XT_QDOCHECK, XT_DOCONDBRANCH, 1f, XT_DODO
2:  .word XT_I, XT_TASKDOTSUSPENDEDQ, XT_DOCONDBRANCH, 3f, XT_I, XT_TASKDOTWARM
3:  .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END TASKDOTWARMMINUSALL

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
6:  # loop ;
    .word XT_DOLOOP, 2b
1:  .word XT_EXIT
END INITMINUSUSER

# ================================================================================
# : +task \# ( n -- ) make task n active
# ================================================================================
COLON "+task", PLUSTASK /* ( n -- ) make task n active */
/*
   activate the task by inserting it into the ring after TASK0
*/
    # dup 1 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ONE, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.active? if drop exit then
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_DOCONDBRANCH, 2f, XT_DROP, XT_FINISH
2:
    # dup task.failed? if symbol ETFAIL throw then
    .word XT_DUP, XT_TASKDOTFAILEDQ, XT_DOCONDBRANCH, 3f, XT_DOLITERAL, ETFAIL, XT_THROW
3:
    # task@ >r
    .word XT_TASKAT, XT_TO_R
    # task0 task.link dup @ \ ( address link ) read TASK0 link (save the link field address)
    .word XT_TASK0, XT_TASKDOTLINK, XT_DUP, XT_FETCH
    # r@ task.link ! \ ( address ) store it in curren task's link
    .word XT_R_FETCH, XT_TASKDOTLINK, XT_STORE
    # r> swap ! ; \ insert task in TASK0 link
    .word XT_R_FROM, XT_SWAP, XT_STORE, XT_EXIT
END PLUSTASK

# ================================================================================
# :~ suspend \# ( taddr -- taddr' ) unlink task from ring, returning next task
# ================================================================================
NOCOLON "suspend", SUSPEND /* ( taddr -- taddr' ) unlink task from ring, returning next task */
/*
   unlink task at taddr from the ring, returning next active task
*/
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
    # dup 1 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ONE, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
1:
    # dup task.failed? if symbol ETFAIL throw then \ don't allow failed tasks
    .word XT_DUP, XT_TASKDOTFAILEDQ, XT_DOCONDBRANCH, 2f, XT_DOLITERAL, ETFAIL, XT_THROW
2:
    # dup task.active? not if drop exit then \ already suspended
    .word XT_DUP, XT_TASKDOTACTIVEQ, XT_NOT, XT_DOCONDBRANCH, 3f, XT_DROP, XT_FINISH
3:
    # task@ dup up@ = if symbol ETACTV throw then \ running task cannot unlink itself
    .word XT_TASKAT, XT_DUP, XT_UP_FETCH, XT_EQUAL, XT_DOCONDBRANCH, 4f, XT_DOLITERAL, ETACTV, XT_THROW
4:
    # suspend drop ;
    .word XT_SUSPEND, XT_DROP, XT_EXIT
END MINUSTASK

# ================================================================================
# : single \# ( -- ) disable task switching
# ================================================================================
COLON "single", SINGLE /* ( -- ) disable task switching */
    # ['] nop is pause ;
    .word XT_DOXLITERAL, XT_NOP, XT_DOXLITERAL, XT_PAUSE, XT_DEFER_STORE, XT_EXIT
END SINGLE

# ================================================================================
# : multi \# ( -- ) enable task switching
# ================================================================================
COLON "multi", MULTI /* ( -- ) enable task switching */
    # ['] mtpause is pause ;
    .word XT_DOXLITERAL, XT_MTPAUSE, XT_DOXLITERAL, XT_PAUSE, XT_DEFER_STORE, XT_EXIT
END MULTI

# ================================================================================
# : task.ds \# ( n -- ) show datastack of task n (when dormant)
# ================================================================================
COLON "task.ds", TASKDOTDS /* ( n -- ) show datastack of task n (when dormant) */
    # dup 0 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ZERO, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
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
    # dup 0 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ZERO, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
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
    # dup 0 taskn within not if symbol ENTASK throw then
    .word XT_DUP, XT_ZERO, XT_TASKN, XT_WITHIN, XT_NOT, XT_DOCONDBRANCH, 1f, XT_DOLITERAL, ENTASK, XT_THROW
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

# ================================================================================
# : show.tasks \# ( -- ) show all tasks
# ================================================================================
COLON "show.tasks", SHOWDOTTASKS /* ( -- ) show all tasks */
    # \ need single or multi
    # ['] pause defer@ ['] nop = if
    .word XT_DOXLITERAL, XT_PAUSE, XT_DEFER_FETCH, XT_DOXLITERAL, XT_NOP, XT_EQUAL, XT_DOCONDBRANCH, 1f
        # s" single"
        STRING "single"
    # else
    .word XT_DOBRANCH, 2f
1:
        # s" multi"
        STRING "multi"
    # then type cr
2:  .word XT_TYPE, XT_CR
    # s" # UP...... ? LINK.... .DS .RS .LS NAME...." type cr
    STRING "# UP...... ? LINK.... .DS .RS .LS NAME...."
    .word XT_TYPE, XT_CR
    # taskn 0 ?do
    .word XT_TASKN, XT_ZERO, XT_QDOCHECK, XT_DOCONDBRANCH, 3f, XT_DODO
4:
        # i .
        .word XT_I, XT_DOT
        # i task@
        .word XT_I, XT_TASKAT
        # dup hex.
        .word XT_DUP, XT_HEXDOT
        # dup task.next 0 <> if
        .word XT_DUP, XT_TASKDOTNEXT, XT_ZERO, XT_NOTEQUAL, XT_DOCONDBRANCH, 5f
            # [char] A emit
            .word XT_DOLITERAL, 0x41, XT_EMIT
        # else
        .word XT_DOBRANCH, 6f
5:
            # dup symbol USER_STATUS + @
            .word XT_DUP, XT_DOLITERAL, USER_STATUS, XT_PLUS, XT_FETCH
            # case
            # task.ready   of [char] S emit endof
            .word XT_TASKDOTREADY, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 7f, XT_DROP, XT_DOLITERAL, 0x53, XT_EMIT, XT_DOBRANCH, 6f
7:
            # task.failed  of [char] F emit endof
            .word XT_TASKDOTFAILED, XT_OVER, XT_EQUAL, XT_DOCONDBRANCH, 8f, XT_DROP, XT_DOLITERAL, 0x46, XT_EMIT, XT_DOBRANCH, 6f
8:
            # [char] ? emit
            .word XT_DOLITERAL, 0x3F, XT_EMIT
            # endcase
            .word XT_DROP
6:
        # then
        # space
        .word XT_SPACE
        # dup symbol USER_LINK   + @ hex.
        .word XT_DUP, XT_DOLITERAL, USER_LINK, XT_PLUS, XT_FETCH, XT_HEXDOT
        # dup dup symbol USER_SP0 + swap symbol USER_SP + @ - 2 rshift 3 u.r space
        .word XT_DUP, XT_DUP, XT_DOLITERAL, USER_SP0, XT_PLUS, XT_SWAP, XT_DOLITERAL, USER_SP, XT_PLUS, XT_FETCH, XT_MINUS, XT_TWO, XT_RSHIFT, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
        # dup dup symbol USER_RP0 + swap symbol USER_RP + @ - 2 rshift 3 u.r space
        .word XT_DUP, XT_DUP, XT_DOLITERAL, USER_RP0, XT_PLUS, XT_SWAP, XT_DOLITERAL, USER_RP, XT_PLUS, XT_FETCH, XT_MINUS, XT_TWO, XT_RSHIFT, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
        # dup dup symbol USER_LP0 + swap symbol USER_LP + @ - 2 rshift 3 u.r space
        .word XT_DUP, XT_DUP, XT_DOLITERAL, USER_LP0, XT_PLUS, XT_SWAP, XT_DOLITERAL, USER_LP, XT_PLUS, XT_FETCH, XT_MINUS, XT_TWO, XT_RSHIFT, XT_DOLITERAL, 0x3, XT_UDOTR, XT_SPACE
        # symbol USER_XT + @ xt>string type
        .word XT_DOLITERAL, USER_XT, XT_PLUS, XT_FETCH, XT_XT2STRING, XT_TYPE
        # cr
        .word XT_CR
    # loop ;
    .word XT_DOLOOP, 4b
3:  .word XT_EXIT
END SHOWDOTTASKS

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

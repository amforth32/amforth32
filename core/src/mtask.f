\# # SPDX-License-Identifier: GPL-3.0-only

{{
    CONSTANT "taskn" , TASKN , TASKN
    END TASKN

    CONSTANT "task-block" , TASK_BLOCK, TASK_BLOCK_SIZE
    END TASK_BLOCK
}}

\ valid USER_STATUS values
0 constant task.ready
1 constant task.failed

:~ task0 \# ( - taddr ) address of task0
    symbol RAM_TASK0 ;

:~ task.link \# ( taddr -- link_addr ) address of task link field
    symbol USER_LINK + ;

:~ task.next \# ( taddr - taddr' ) address of next active task
    task.link @ ;

: vacant \# ( -- ) a task that does nothing
    begin pause again ;

: reserve \# ( a -- ) wait for resource to be available and claim
    begin pause dup @ until false swap ! ;

: release \# ( a -- ) mark resource as not available
    true swap ! ;

: task@ \# ( n -- a ) returns task block of task n
    task-block * task0 + ;

: task.active? \# ( n -- f ) is task n active
    task@ task.next 0 <> ;

: task.suspended? \# ( n -- f ) is task n suspended
    task@ task.next 0 = ;

: task.failed? \# ( n -- f ) is task n failed
    task@ symbol USER_STATUS + @ task.failed = ;


: operator? \# ( -- f ) is current task the operator task?
    up@ symbol RAM_TASK0 = ;

:~ init-task \# ( n -- ) configure task block for task n
    task@ >r
    r@ symbol USER_XT  +  @ >body r@ symbol USER_IP + !
    r@ symbol USER_SP0 +  r@ symbol USER_SP + !
    r@ symbol USER_RP0 +  r@ symbol USER_RP + !
    r@ symbol USER_LP0 +  r@ symbol USER_LP + !
    task.ready            r@ symbol USER_STATUS + !
    rdrop ;

:~ init-uvars \# ( n -- ) zero the user-index slots of task n
    task@ symbol USER_UBASE +
    symbol USER_VARS 0 ?do  0 over i cells + !  loop
    drop ;

: task.warm \# ( n -- ) reset task n
    dup 1 taskn within not if symbol ENTASK throw then
    \ make sure the task is not resetting itself while running
    dup task.active? if symbol ETACTV throw then

    \ configure the task
    dup init-task
    \ user variables (user / UVAR) start at 0
    dup init-uvars
    \ reset task state
    task@ >r 
    0 r@ symbol USER_HANDLER + !
    0 r@ symbol USER_LOOP_INDEX + !
    0 r@ symbol USER_LOOP_LIMIT + !
    10 r@ symbol USER_BASE + !
{{ .if WANT_DEBUGGER == YES }}
    0 r@ symbol USER_DEBUG_BREAK + !
    0 r@ symbol USER_DEBUG_NEXT + !
{{ .endif }}
    rdrop ;

: task! \# ( xt n -- ) write task to slot n
    dup 1 taskn within not if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    swap over task@ symbol USER_XT + ! 
    task.warm ;

: task.warm-all \# ( -- ) reset all suspended tasks
    taskn 1- 1 ?do i task.suspended? if i task.warm then loop ;

:~ init-user \# ( -- )

    \ set the UP register to TASK0
    task0 up!
    \ task ring has just the operator task
    task0 dup task.link !

    taskn 0 ?do
        \ set task XT
        i 0= if ['] quit else ['] vacant then
        i task@ symbol USER_XT + !
        i 0= if
            \ cannot use task.warm on TASK0 because it is already running
            \ just make sure the task is configured properly
            i init-task
            \ user variables (user / UVAR) start at 0
            i init-uvars
        else
            0 i task@ task.link !
            i task.warm
        then 
    loop ;

\ activate the task by inserting it into the ring after TASK0
: +task \# ( n -- ) make task n active
    dup 1 taskn within not if symbol ENTASK throw then
    dup task.active? if drop exit then
    dup task.failed? if symbol ETFAIL throw then
    task@ >r
    task0 task.link dup @ \ ( address link ) read TASK0 link (save the link field address)
    r@ task.link ! \ ( address ) store it in curren task's link
    r> swap ! ; \ insert task in TASK0 link 

\ unlink task at taddr from the ring, returning next active task
:~ suspend \# ( taddr -- taddr' ) unlink task from ring, returning next task
    >r r@ \ r@ = task address; follow the ring to find the task before r@
    begin
        task.next \ ( taddr' )
        dup task.next r@ = \ ( taddr' f ) does taddr' link point to r@?
    until \ ( taddr' ) found preceding task
    r@ task.next dup rot task.link ! \ point preceding task to the following task
    0 r> task.link ! ; \ set task's link to 0, leaving following task on stack

\ deactivate the task by removing it from the ring
: -task \# ( n -- ) make task n inactive (suspend)
    dup 1 taskn within not if symbol ENTASK throw then
    dup task.failed? if symbol ETFAIL throw then \ don't allow failed tasks
    dup task.active? not if drop exit then \ already suspended
    task@ dup up@ = if symbol ETACTV throw then \ running task cannot unlink itself
    suspend drop ;

: single \# ( -- ) disable task switching
    ['] nop is pause ;

: multi \# ( -- ) enable task switching
    ['] mtpause is pause ;

: task.ds \# ( n -- ) show datastack of task n (when dormant)
    dup 0 taskn within not if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    task@ dup symbol USER_SP0 + swap symbol USER_SP + @     \# ( sp0 sp ) 
    over over - 2 rshift s" DS(" type dec. s" ): " type
    ?do i @ . cell +loop
    cr ;

: task.rs \# ( n -- ) show return stack of task n (when dormant)
    dup 0 taskn within not if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    task@ dup symbol USER_RP0 + swap symbol USER_RP + @     \# ( sp0 sp ) 
    over over - 2 rshift s" RS(" type dec. s" ): " type
    ?do i @ . cell +loop
    cr ;

: task.bt \# ( n -- ) show backtrace of task n (when dormant)
    dup 0 taskn within not if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    s" BT: " type
    task@ dup symbol USER_RP0 + swap dup symbol USER_RP + @ swap   \# ( sp0 sp up )
    symbol USER_IP + @ \# ( sp0 sp ip )
    ?dup if
        \ ip points to next word to be executed
        dup cell- @ \# (sp0 sp ip wd) 
        xt>string type space \# emit wd
        .ip then \# emit ip
    ?do i @ .ip cell +loop
    cr ;

: task.ua \# ( n -- ) show user area of task n
    \ drop
    s" OFF A....... [A]..... Desc............ OFF A....... [A]..... Desc............"
    type cr
    symbol userarea_size 4 / 0 do
        i cells 3 u.r space \ print cell offset
        dup task@ \ ( n taddr ) addr is taskN UA
        i cells + dup hex. @ hex. \ emit i-th UA field address and value
        i cells case
        symbol USER_LINK        of s" LINK............ " type endof
        symbol USER_STATUS      of s" STATUS.......... " type endof
        symbol USER_XT          of s" XT.............. " type endof
        symbol USER_HANDLER     of s" HANDLER......... " type endof
        symbol USER_LOOP_INDEX  of s" LOOP_INDEX...... " type endof
        symbol USER_LOOP_LIMIT  of s" LOOP_LIMIT...... " type endof
        symbol USER_RP          of s" RP.............. " type endof
        symbol USER_SP          of s" SP.............. " type endof
        symbol USER_LP          of s" LP.............. " type endof
        symbol USER_IP          of s" IP.............. " type endof
        symbol USER_TOS         of s" TOS............. " type endof
        symbol USER_BASE        of s" BASE............ " type endof
        symbol USER_EMIT        of s" EMIT............ " type endof
{{ .if WANT_DEBUGGER == 1 }}
        symbol USER_DEBUG_BREAK of s" USER_DEBUG_BREAK " type endof
        symbol USER_DEBUG_NEXT  of s" USER_DEBUG_NEXT. " type endof
{{ .endif }}
        symbol USER_FP          of s" FP (reserved)... " type endof
        \ user-index slots: offset userarea_size - (u+1) cells -> U<u>
        dup symbol USER_UBASE < if
            s" ................ " type
        else
            s" U" type  symbol userarea_size over - cell / 1- [char] 0 + emit
            s" .............. " type
        then
        endcase
        i 1+ 2 mod 0= if cr then
    loop
    drop ;

: show.tasks \# ( -- ) show all tasks
    \ need single or multi
    ['] pause defer@ ['] nop = if
        s" single"
    else
        s" multi"
    then type cr
    s" # UP...... ? LINK.... .DS .RS .LS NAME...." type cr
    taskn 0 ?do
        i .
        i task@
        dup hex.
        dup task.next 0 <> if
            [char] A emit
        else
            dup symbol USER_STATUS + @
            case
            task.ready   of [char] S emit endof
            task.failed  of [char] F emit endof
            [char] ? emit
            endcase
        then
        space
        dup symbol USER_LINK   + @ hex.
        dup dup symbol USER_SP0 + swap symbol USER_SP + @ - 2 rshift 3 u.r space
        dup dup symbol USER_RP0 + swap symbol USER_RP + @ - 2 rshift 3 u.r space
        dup dup symbol USER_LP0 + swap symbol USER_LP + @ - 2 rshift 3 u.r space
        symbol USER_XT + @ xt>string type
        cr
    loop ;

{{ .if WANT_THROWTXT == YES }}

\ Return the address of the two-cell saved trace header (throw code, then task/depth).
: trace.stack \# ( -- a-addr ) address of saved trace_stack header
    symbol RAM_upper_trace_stack 2 cells - ;

\ Show saved backtrace from trace_stack (self-contained, independent of UA).
: trace.bt \# ( -- ) show saved backtrace from trace_stack
    symbol RAM_upper_trace_stack cell- @        \ ( hdr )
    dup $ffff and ?dup 0= if                    \ ( hdr )
        drop s" BT: (empty)" type exit
    then                                        \ ( hdr depth )
    swap                                        \ ( depth hdr )
    base @ >r decimal
    s" BT: [" type
    dup 0< if [char] I else [char] T then emit
    16 rshift $7fff and 0 u.r space             \ ( depth )
    symbol RAM_upper_trace_stack 2 cells - @ s>d 0 d.r
    s" ] " type
    r> base !                                   \ ( depth )
    cells                                       \ ( depth_bytes )
    symbol RAM_upper_trace_stack 2 cells -      \ ( depth_bytes base )
    tuck swap -                                 \ ( base top )
    ?do i @ .ip cell +loop ;

{{ .endif }}

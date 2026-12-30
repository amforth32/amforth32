\# # SPDX-License-Identifier: GPL-3.0-only

{
    CONSTANT "taskn" , TASKN , TASKN
    END TASKN

    CONSTANT "task-block" , TASK_BLOCK, TASK_BLOCK_SIZE
    END TASK_BLOCK
}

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

\ Task numbers run over every hart's task blocks, one array: hart 0's 0 ..
\ taskn-1, then TASKNH for each hart above 0 (multi-core.md). tasks is
\ their count; a hart's first task is the head of its ring (its operator,
\ or hart.serve) and cannot be loaded, warmed or unlinked.
: tasks \# ( -- u-count ) all task blocks: hart 0's, then TASKNH a hart
    symbol HARTN 1- symbol TASKNH * taskn + ;

: task.hart \# ( n-task -- u-hart ) the hart task n belongs to
    dup taskn u< if drop 0 exit then
    taskn - symbol TASKNH / 1+ ;

: hart.task0 \# ( u-hart -- n-task ) hart u's first task: the head of its ring
    ?dup if 1- symbol TASKNH * taskn + else 0 then ;

:~ task.first? \# ( n-task -- f-first ) is task n a hart's first task
    dup task.hart hart.task0 = ;

:~ task.chk \# ( n-task -- n-task ) ENTASK unless a task, not a hart's first
    dup tasks u< 0= if symbol ENTASK throw then
    dup task.first? if symbol ENTASK throw then ;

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
    r@ udefer.init        \ its console: emit emit? key key? defaults
    rdrop ;

:~ init-uvars \# ( n -- ) zero the user-index slots of task n
    task@ symbol USER_UBASE +
    symbol USER_VARS 0 ?do  0 over i cells + !  loop
    drop ;

: task.warm \# ( n -- ) reset task n
    task.chk
    \ make sure the task is not resetting itself while running
    dup task.active? if symbol ETACTV throw then

    \ configure the task
    dup init-task
    \ a task other than the operator switches: its pause is mtpause
    ['] mtpause over task@ symbol USER_PAUSE + !
    \ user variables (user / UVAR) start at 0
    dup init-uvars
    \ reset task state
    task@ >r 
    0 r@ symbol USER_HANDLER + !
    0 r@ symbol USER_LOOP_INDEX + !
    0 r@ symbol USER_LOOP_LIMIT + !
    10 r@ symbol USER_BASE + !
    rdrop ;

: task! \# ( xt n -- ) write task to slot n
    task.chk
    dup task.active? if symbol ETACTV throw then
    swap over task@ symbol USER_XT + ! 
    task.warm ;

: task.warm-all \# ( -- ) reset all suspended tasks
    tasks 1 ?do
        i task.first? 0= if
            i task.suspended? if i task.warm then
        then
    loop ;

\ +task and -task change the ring of the task's own hart. Another hart's
\ ring is changed while that hart is stopped at its next pause (as -hart),
\ then it goes on (as +hart) if it was stopped here: it does not walk its
\ ring meanwhile. Not hart.call: a hart busy with a long job would answer
\ only when the job ends (multi-core.md).
{ .if HARTN > 1 }
:~ hart.hold \# ( n-task -- u-hart f-held ) stop the task's hart, if another's
    task.hart dup hart# = if false exit then
    dup hart@ symbol HART_FORTH + @ 0= if symbol EUNSUP throw then
    dup hart@ symbol HART_STOPPED + @ if false exit then
    dup -hart true ;

:~ hart.let \# ( u-hart f-held -- ) let it go on, if hart.hold stopped it
    0= if drop exit then
    dup +hart
    \ till it has left its stop: a hart.hold at once after (-task's retry)
    \ would see it still stopped and not hold it (a hart that sleeps when
    \ idle is slower to leave)
    hart.stop.ms 0 ?do
        dup hart@ symbol HART_STOPPED + @ 0= if drop unloop exit then
        1 ms
    loop drop ;

: hart.up \# ( u-hart -- a-up ) the user area of the task hart u runs now
    dup hart# = if drop up@ else hart@ symbol HART_UP + @ then ;

:~ task.running? \# ( n-task -- f-running ) is it the task its hart runs now
    dup task@ swap task.hart hart.up = ;

: hart.forth? \# ( u-hart -- f-forth ) does hart u run Forth (hart 0 always)
    dup 0= if drop true exit then
    hart@ symbol HART_FORTH + @ 0<> ;

:~ task.vacant \# ( n-task -- ) a task doing nothing: vacant, suspended, warmed
    ['] vacant over task@ symbol USER_XT + !
    0 over task@ task.link !
    task.warm ;

\ warm runs init-user again while harts above 0 keep running (harts_init
\ only at power-up): a hart that runs Forth keeps its live ring as it is
:~ init-hart \# ( u-hart -- ) hart u's task blocks, unless it runs Forth
    dup hart.forth? if drop exit then
    hart.task0
    ['] hart.serve over task@ symbol USER_XT + !
    dup symbol TASKNH + swap 1+ ?do i task.vacant loop ;

:~ init-harts \# ( -- ) the task blocks of every hart above 0
    symbol TASKNH 0= if exit then \ no task blocks above hart 0
    symbol HARTN 1 ?do i init-hart loop ;
{ .else }
:~ hart.hold \# ( n-task -- u-hart f-held ) one hart: nothing to stop
    drop 0 false ;

:~ hart.let \# ( u-hart f-held -- ) one hart: nothing to let go on
    2drop ;

:~ task.running? \# ( n-task -- f-running ) is it the running task
    task@ up@ = ;

: hart.forth? \# ( u-hart -- f-forth ) one hart: it runs Forth
    drop true ;

:~ init-harts \# ( -- ) one hart: no other task blocks
    ;
{ .endif }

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
    loop
    init-harts ;

:~ ring.head \# ( n-task -- a-head ) the first task of task n's hart: its ring's head
    task.hart hart.task0 task@ ;

\ activate the task by inserting it into its hart's ring, after the head
: +task \# ( n -- ) make task n active
    task.chk
    dup task.active? if drop exit then
    dup task.failed? if symbol ETFAIL throw then
    dup hart.hold 2>r
    dup ring.head task.link swap task@ >r \ ( link-addr ) of the head
    dup @ r@ task.link !                  \ the task links to the head's next
    r> swap !                             \ and the head to the task
    2r> hart.let ;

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
    task.chk
    dup task.failed? if symbol ETFAIL throw then \ don't allow failed tasks
    dup task.active? not if drop exit then \ already suspended
    \ not the task its hart runs now. Another hart that hart.hold stopped in
    \ that task is let go and stopped again, in another task of its ring
    \ (its first is always there). Not stopped here (this hart: the caller
    \ itself; or a hart stopped by -hart in that task): ETACTV at once.
    #100 0 do
        dup hart.hold 2>r
        dup task.running? 0= if task@ suspend drop 2r> hart.let unloop exit then
        2r> dup 0= if hart.let symbol ETACTV throw then
        hart.let pause
    loop
    symbol ETACTV throw ;

: single \# ( -- ) disable task switching
    ['] nop to pause ;

: multi \# ( -- ) enable task switching
    ['] mtpause to pause ;

: task.ds \# ( n -- ) show datastack of task n (when dormant)
    dup tasks u< 0= if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    task@ dup symbol USER_SP0 + swap symbol USER_SP + @     \# ( sp0 sp ) 
    over over - 2 rshift s" DS(" type dec. s" ): " type
    ?do i @ . cell +loop
    cr ;

: task.rs \# ( n -- ) show return stack of task n (when dormant)
    dup tasks u< 0= if symbol ENTASK throw then
    dup task.active? if symbol ETACTV throw then
    task@ dup symbol USER_RP0 + swap symbol USER_RP + @     \# ( sp0 sp ) 
    over over - 2 rshift s" RS(" type dec. s" ): " type
    ?do i @ . cell +loop
    cr ;

: task.bt \# ( n -- ) show backtrace of task n (when dormant)
    dup tasks u< 0= if symbol ENTASK throw then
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
{ .if WANT_DEBUGGER == 1 }
        symbol USER_DEBUG_BREAK of s" USER_DEBUG_BREAK " type endof
        symbol USER_DEBUG_NEXT  of s" USER_DEBUG_NEXT. " type endof
{ .endif }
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

\ --- show.tasks: every task, by hart, in words (multi-core.md) ---
\ HARTN > 1: show.tasks is in core/src/harts.f, a block for each hart.

\ show.tasks reads the task a hart runs once, at its hart line: the hart
\ goes on switching while the rows are printed
variable task.now \# ( -- a-now ) the running task's user area, for the rows
:~ task.shown? \# ( n-task -- f-running ) the running task, as read for the rows
    task@ task.now @ = ;

:~ task.pad \# ( s-text u-width -- ) the string, then blanks to the width
    over - 0 max >r type r> spaces ;

:~ task.unstarted? \# ( n-task -- f-unstarted ) a hart's first task, no Forth there yet
    \ (its saved SP stays 0 while it runs alone: a ring of one never saves it)
    dup task.first? if task.hart hart.forth? 0= exit then
    drop false ;

\ the states as task.active? task.suspended? task.failed? name them; a
\ suspended task holds its word (vacant or another): +task runs it
:~ task.state \# ( n-task -- s-state ) running, active, suspended, failed, -
    dup task.shown? if drop s" running" exit then
    dup task.unstarted? if drop s" -" exit then
    dup task.active? if drop s" active" exit then
    task.failed? if s" failed" else s" suspended" then ;

:~ task.switch \# ( n-task -- s-switch ) its pause: multi (mtpause) or single (nop)
    dup task.unstarted? if drop s" -" exit then
    task@ symbol USER_PAUSE + @ ['] nop = if s" single" else s" multi" then ;

:~ task.depth \# ( a-task u-bottom u-saved -- n-cells ) cells on a stack, as saved
    >r over + swap r> + @ - cell / ;

\ a running task's pointers are in its hart's registers, not saved; a
\ saved SP of 0: a block never set up (a hart's task before hart.start)
:~ task.depths \# ( n-task -- ) its data and return stack depths, as last saved
    dup task.shown? over task.unstarted? or
    over task@ symbol USER_SP + @ 0= or if drop ."    -   -" exit then
    task@
    dup symbol USER_SP0 symbol USER_SP task.depth 4 u.r
    symbol USER_RP0 symbol USER_RP task.depth 4 u.r ;

:~ task.name \# ( n-task -- ) its word, - if none
    task@ symbol USER_XT + @ ?dup if xt>string type else ." -" then ;

: task.head \# ( -- ) the column heads of show.tasks
    ."   task  state      switch  ds  rs  runs" cr ;

: task.row \# ( n-task -- ) task n's line of show.tasks
    dup 6 u.r 2 spaces
    dup task.state #11 task.pad
    dup task.switch 6 task.pad
    dup task.depths 2 spaces
    task.name cr ;

{ .if HARTN == 1 }
: show.tasks \# ( -- ) every task: state, switch, stack depths, its word
    up@ task.now !
    task.head
    taskn 0 ?do i task.row loop ;
{ .endif }

{ .if WANT_THROWTXT == YES }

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

{ .endif }

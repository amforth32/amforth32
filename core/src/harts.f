\# # SPDX-License-Identifier: GPL-3.0-only
\ harts.f: show.tasks, every task by hart; -hart +hart. Built with HARTN > 1:
\ transpiled to core/words/harts.s, included by core/dict_secs.inc after
\ hart.s. The fields are the hart block's (core/config.inc HART_...).
\ $4A is J and $49 is I: amforth-shell lowercases [char] J and [char] I
\ (snag 90).
\ -hart +hart stop and start a hart as -task +task do a task: it stops at
\ its next pause (mtpause), so never inside a lock, in whichever task of
\ its ring gets there first. Needs multi: under single pause does nothing.

:~ hart.field \# ( u-hart u-offset -- a-field ) a field of a hart's block
    swap hart@ + ;

:~ hart.running \# ( u-hart -- c-state ) J running a job, F waiting in hart.serve
    symbol HART_JOB hart.field @ if $4A else [char] F then ;

:~ hart.state \# ( u-hart -- c-state ) O P S J F I or - , see hart.says
    dup 0= if drop [char] O exit then
    dup symbol HART_PARKED hart.field @ if drop [char] P exit then
    dup symbol HART_STOPPED hart.field @ if drop [char] S exit then
    dup symbol HART_FORTH hart.field @ if hart.running exit then
    symbol HART_STARTED hart.field @ if $49 else [char] - then ;

:~ hart.mail \# ( u-hart -- u-cells ) cells waiting in its inbox
    dup symbol HART_IN_TAIL hart.field @
    swap symbol HART_IN_HEAD hart.field @ - ;

:~ hart.job \# ( u-hart -- xt|0 ) the xt it runs; for hart.call the one called
    dup symbol HART_JOB hart.field @
    dup ['] (hart.call) = if drop symbol HART_CALL_XT hart.field @ exit then
    nip ;

\ show.tasks: a block for each hart, its line in words, then its tasks
\ (task.head task.row, core/src/mtask.f)

\ what its first task's word does (the row shows the word: quit on hart 0,
\ hart.serve above), or the hart's own state. prompt: hart 0, quit runs
\ your lines; job <word>: hart.serve runs a job; no job: hart.serve, its
\ inbox empty; stopped: -hart, at a pause; parked: hart.park, for a flash
\ write; idle: started, no Forth yet; held: never started (since reset)
:~ hart.says \# ( u-hart -- ) what the hart does, in a word or two
    dup hart.state case
        [char] O of ." prompt" endof
        [char] P of ." parked" endof
        [char] S of ." stopped" endof
        $4A of ." job " dup hart.job ?dup if xt>string type then endof
        [char] F of ." no job" endof
        $49 of ." idle" endof
        ." held"
    endcase
    drop ;

:~ hart.line \# ( u-hart -- ) a hart's line of show.tasks
    ." hart " dup 0 u.r ." : " dup hart.says
    dup hart.mail ?dup if ." , inbox " 0 u.r then
    symbol HART_ERROR hart.field @ ?dup if ." , last error " . then cr ;

:~ hart.owns \# ( u-hart -- u-tasks ) how many tasks a hart has
    if symbol TASKNH else taskn then ;

: show.tasks \# ( -- ) every task, by hart: state, switch, stack depths, its word
    symbol HARTN 0 ?do
        i hart.up task.now !  \ once: hart i goes on switching
        i hart.line task.head
        i hart.task0 i hart.owns bounds ?do i task.row loop
    loop ;

\ -hart and +hart

#1000 constant hart.stop.ms

:~ hart.other \# ( u-hart -- u-hart ) a hart above 0, or throw
    dup 1 symbol HARTN within 0= if symbol EARGN throw then ;

:~ hart.stopped? \# ( u-hart -- f-stopped ) has it stopped at a pause
    symbol HART_STOPPED hart.field @ 0<> ;

:~ hart.wait \# ( u-hart -- f-stopped ) wait, hart.stop.ms at most, for it to stop
    hart.stop.ms 0 ?do
        dup hart.stopped? if drop true unloop exit then
        1 ms
    loop
    hart.stopped? ;

: -hart \# ( u-hart -- ) stop hart u at its next pause, as -task; needs multi
    hart.other
    \ its own task must switch: the pause of its first task (a udefer)
    dup symbol HART_UP0 hart.field @ symbol USER_PAUSE + @
    ['] nop = if symbol EUNSUP throw then
    true over symbol HART_STOP hart.field !
    dup hart.wait if drop exit then
    false swap symbol HART_STOP hart.field !  \ it never paused: not stopped
    symbol EUNSUP throw ;

: +hart \# ( u-hart -- ) let hart u go on after -hart, as +task
    hart.other false swap symbol HART_STOP hart.field ! ;

\ a hart is there once it reaches our code (hart_entry sets HART_STARTED,
\ hart?); at boot it may still be on its way, or never come (QEMU
\ started without it, a core that fails)
:~ hart.came? \# ( u-hart -- f-came ) wait, hart.stop.ms at most, for hart u to be there
    hart.stop.ms 0 ?do
        dup hart? if drop true unloop exit then
        1 ms
    loop
    hart? 0<> ;

\ every hart runs Forth from boot (multi-core.md, RC1): warm calls this
\ before turnkey; a soft warm leaves the harts that run as they are. A
\ hart that is not there is skipped, so boot always reaches the prompt:
\ show.tasks shows it held.
: harts.start \# ( -- ) start each hart above 0 that is there and runs no Forth yet
    symbol TASKNH 0= if exit then \ no task blocks above hart 0: none to run
    symbol HARTN 1 ?do
        i hart.forth? 0= i hart.came? and if i hart.start then \ 0= and 0<>
    loop ;

\ win-emit.frt: one terminal, three zones, each task prints in its own
\ amforth32 with emit as a user defer (branch udefer); Forth-2012
\ needs an ANSI / VT100 terminal of at least 24 rows and 80 columns
\ rv/mcu/qemu: make stdio
\
\   row  1      heading, task 2
\   rows 2-5    task 2, green
\   row  6      heading, task 1
\   rows 7-10   task 1, red
\   row  11     heading, task 0, the operator
\   rows 12-24  the operator: prompt and typing, its own scroll region
\
\ Tasks 1 and 2 each set their own emit to win.emit; the operator keeps
\ the default. win.emit finds the zone by task number.
\
\ usage:  win.start   tasks 1 and 2 count, the prompt works below
\         win.stop    stop them, give the terminal back
\
\ lib/hardware/vt100.frt is not reused: its words print through emit,
\ which inside win.emit would call win.emit again. Everything here is
\ sent with win.raw instead.

\ layout

4 constant win.zone.rows ( -- u-rows )
2 constant win.t2.top ( -- u-row )
7 constant win.t1.top ( -- u-row )
#12 constant win.op.top ( -- u-row )
#24 constant win.op.bottom ( -- u-row )
#80 constant win.width ( -- u-cols )
1 constant win.red ( -- u-colour )
2 constant win.green ( -- u-colour )

create win.zones ( -- a-zones ) \ tasks 1, 2: top row, rows, colour
    win.t1.top , win.zone.rows , win.red ,
    win.t2.top , win.zone.rows , win.green ,

4 nvariable win.cursors ( -- a-cursors ) \ tasks 1, 2: line, column

\ raw output: no pause, so no other task can split an escape sequence

#27 constant win.esc ( -- c-esc )

: win.raw ( c-char -- ) begin serial-emit? until serial-emit ;
: win.csi ( -- ) win.esc win.raw [char] [ win.raw ;

\ BASE independent, as escape sequences need decimal; up to 99 only
: win.n ( u-n -- ) #10 /mod ?dup if [char] 0 + win.raw then [char] 0 + win.raw ;

: win.at ( u-row u-col -- ) swap win.csi win.n [char] ; win.raw win.n [char] H win.raw ;
: win.save ( -- ) win.esc win.raw [char] 7 win.raw ;
: win.restore ( -- ) win.esc win.raw [char] 8 win.raw ;
: win.colour! ( u-colour -- ) win.csi #30 + win.n [char] m win.raw ;
: win.plain ( -- ) win.csi [char] 0 win.raw [char] m win.raw ;
: win.clear-line ( -- ) win.csi [char] 2 win.raw [char] K win.raw ;
: win.page ( -- ) win.csi [char] 2 win.raw [char] J win.raw ;

\ only rows u-top to u-bottom scroll
: win.region ( u-top u-bottom -- )
    swap win.csi win.n [char] ; win.raw win.n [char] r win.raw ;

: win.region.off ( -- ) win.csi [char] r win.raw ;

\ the running task's zone

: win.zone ( -- a-zone ) task# 1- 3 cells * win.zones + ;
: win.top ( -- u-row ) win.zone @ ;
: win.rows ( -- u-rows ) win.zone cell+ @ ;
: win.colour ( -- u-colour ) win.zone 2 cells + @ ;
: win.line ( -- a-line ) task# 1- 2 cells * win.cursors + ;
: win.col ( -- a-col ) win.line cell+ ;
: win.row ( -- u-row ) win.top win.line @ + ;

\ the next line of the zone, wrapping to its top, cleared
: win.newline ( -- )
    win.line @ 1+ win.rows mod win.line !
    0 win.col !
    win.save win.row 1 win.at win.clear-line win.restore ;

\ the operator's cursor is saved and put back round every character
: win.put ( c-char -- )
    win.save win.row win.col @ 1+ win.at
    win.colour win.colour! win.raw win.plain win.restore
    1 win.col +! ;

: win.char ( c-char -- )
    win.col @ win.width = if win.newline then
    win.put ;

\ the emit of tasks 1 and 2; pauses once a character, like the default
: win.emit ( c-char -- )
    pause
    case
        #10 of win.newline endof
        #13 of endof
        dup win.char
    endcase ;

\ the jobs

: win.tell ( u-count -- ) ." task " task# . ." count " . cr ;

\ never returns
: win.count ( u-ms -- )
    0 begin
        dup win.tell 1+
        over ms
    again ;

: win.job1 ( -- ) ['] win.emit to emit #700 win.count ;
: win.job2 ( -- ) ['] win.emit to emit #1100 win.count ;

\ start and stop, run by the operator

: win.rule ( u-row -- ) 1 win.at #20 0 ?do [char] - emit loop ;

: win.frame ( -- )
    win.page
    win.t2.top 1- win.rule ."  task 2"
    win.t1.top 1- win.rule ."  task 1"
    win.op.top 1- win.rule ."  task 0, the operator"
    win.op.top win.op.bottom win.region
    win.op.bottom 1 win.at ;

: win.start ( -- )
    single
    win.cursors 4 cells 0 fill
    win.frame
    ['] win.job1 1 task!
    1 +task
    ['] win.job2 2 task!
    2 +task
    multi ;

: win.stop ( -- )
    single
    1 -task
    2 -task
    win.region.off
    win.page
    1 1 win.at ;

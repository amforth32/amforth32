\ bing.frt: one terminal in four zones, LEDs and a line of text per hart
\ amforth32, multicore branch, a 4-hart build with TASKNH=2 or more
\ (RV QEMU: make multi, then make stdio). A VT100 terminal of 80x34 or more.
\
\   rows  1-2   hart 1: its tasks' LEDs, then its text line
\   rows  4-5   hart 2
\   rows  7-8   hart 3
\   rows 10-34  the operator: a scroll region, the prompt scrolls there
\   rows 3 6 9: a rule under each zone
\
\ Load from power-up, then: bing.go
\ +led and -led light and blank the LED of the task that runs them, in any
\ task on harts 1 to 3: `' -led 9 task!  9 +task` works too. Each task's
\ LED has its place: its hart's zone, its number on the hart's column.
\ A task that sets its emit to zone.emit prints in its hart's text line.
\ All output goes through serial-emit under zone.lock, so a draw is never
\ cut by another hart's, and the cursor goes back to the operator's place
\ after every draw. No number formatting on the way (no hold buffer): the
\ task printing may be in the middle of one.

\ layout
#3 constant zone.rows ( -- u-rows ) \ a zone's rows: LEDs, text, rule
#80 constant zone.width ( -- u-cols )
#12 constant led.width ( -- u-cols ) \ an LED's place in its row
#10 constant op.top ( -- u-row ) \ the operator's scroll region
#34 constant op.bottom ( -- u-row )

variable zone.lock ( -- a-lock ) \ one terminal, shared by every hart
#4 nvariable zone.cols ( -- a-cols ) \ for each hart: its text column, from 0

\ VT100 output, straight to the serial port
: zone.esc ( -- ) $1B serial-emit ;
: zone.csi ( -- ) zone.esc [char] [ serial-emit ;

: zone.n ( u-num -- ) \ in decimal, no hold buffer
    #10 /mod ?dup if recurse then
    [char] 0 + serial-emit ;

: zone.pair ( u-1 u-2 -- ) swap zone.csi zone.n [char] ; serial-emit zone.n ;
: zone.goto ( u-row u-col -- ) zone.pair [char] H serial-emit ; \ from 1
: zone.erase ( -- ) zone.csi [char] 2 serial-emit [char] K serial-emit ;
: zone.sgr ( u-sgr -- ) zone.csi zone.n [char] m serial-emit ;
: zone.plain ( -- ) zone.csi [char] m serial-emit ;

: zone.dashes ( u-count -- )
    0 ?do [char] - serial-emit loop ;

\ the cursor hidden while a zone is drawn, so it does not flick about
: zone.cursor! ( c-hl -- ) zone.csi [char] ? serial-emit #25 zone.n serial-emit ;

\ the cursor's shape (xterm DECSCUSR): 0 the terminal's default
4 constant zone.underline ( -- u-shape ) \ steady _
: zone.shape ( u-shape -- ) zone.csi zone.n bl serial-emit [char] q serial-emit ;

\ a draw: the terminal to itself, the operator's cursor kept
: zone.take ( -- )
    zone.lock hart.lock
    [char] l zone.cursor!
    zone.esc [char] 7 serial-emit ;

: zone.give ( -- )
    zone.esc [char] 8 serial-emit
    [char] h zone.cursor!
    zone.lock hart.unlock ;

\ this hart's zone
: zone.top ( -- u-row ) hart# 1- zone.rows * 1+ ; \ its LED row
: zone.col ( -- a-col ) zone.cols hart# cells + ;
: zone.cursor ( -- ) zone.top 1+ zone.col @ 1+ zone.goto ;

\ the text line: full, it is cleared and written again from the left
: zone.newline ( -- ) 0 zone.col ! zone.cursor zone.erase ;

: zone.put ( c-char -- )
    zone.col @ zone.width = if zone.newline then
    zone.cursor serial-emit
    1 zone.col +! ;

: zone.char ( c-char -- )
    case
        #10 of zone.newline endof
        #13 of endof
        dup zone.put
    endcase ;

: zone.emit ( c-char -- ) zone.take zone.char zone.give ; \ harts 1 to 3

\ the operator's emit: a character at a time, between whole draws
: op.emit ( c-char -- ) zone.lock hart.lock serial-emit zone.lock hart.unlock ;

\ the LEDs: bright font colours, SGR codes
create led.colours ( -- a-sgrs ) 0 , #91 , #92 , #94 , \ -, red, green, blue

: led.task ( -- u-task ) task# hart# hart.task0 - ; \ its number on its hart

: led.label ( -- ) \ hart:task (task number)
    hart# zone.n [char] : serial-emit led.task zone.n
    bl serial-emit [char] ( serial-emit task# zone.n [char] ) serial-emit ;

: led.lit ( -- ) led.colours hart# cells + @ zone.sgr led.label zone.plain ;
: led.blank ( -- ) led.width 1- 0 ?do bl serial-emit loop ;

: led.draw ( xt-draw -- ) \ this task's LED, drawn by xt
    hart# 0= if #-21 throw then \ unsupported operation: hart 0 has no zone
    zone.take
    zone.top led.task led.width * 1+ zone.goto
    execute
    zone.give ;

: +led ( -- ) ['] led.lit led.draw ;
: -led ( -- ) ['] led.blank led.draw ;

\ the screen
: zone.rule ( u-row -- ) 1 zone.goto zone.width zone.dashes ;

: bing.screen ( -- )
    zone.csi [char] 2 serial-emit [char] J serial-emit
    #4 1 do i zone.rows * zone.rule loop
    op.top op.bottom zone.pair [char] r serial-emit
    op.top 1 zone.goto
    zone.underline zone.shape ;

\ the tasks
: bing.ms ( -- u-ms ) hart# #200 * ; \ hart 1 fastest

: bing ( -- ) \ a task: a line in its zone, then its LED flashing
    ['] zone.emit to emit
    ." flashing every " bing.ms 0 u.r ."  ms"
    begin +led bing.ms ms -led bing.ms ms again ;

: bing.task ( u-hart -- ) \ bing in hart u's task 1 (every hart runs Forth from boot)
    hart.task0 1+ ['] bing over task!
    +task ;

: bing.go ( -- ) \ once, from power-up
    zone.cols #4 cells 0 fill
    bing.screen
    ['] op.emit to emit
    #4 1 do i bing.task loop ;

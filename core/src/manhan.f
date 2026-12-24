\# # SPDX-License-Identifier: GPL-3.0-only
\ manhan: the Tower of Hanoi and a rolling Mandelbrot as two tasks on the
\ left half of a wide terminal, the operator's prompt on the right half.
\ Transpiled to core/words/manhan.s, included by rv/mcu/qemu/dict_mcu.inc.
\ Needs emit as a user defer (udefer) and task slots 1 and 2.
\ From examples/hanoi.frt, examples/mandel-roll.frt, examples/hanoi-mandel.frt.
\
\ The terminal must have left and right margins (DECLRMM, mode 69, and
\ DECSLRM): Ghostty, iTerm2 or xterm, not macOS Terminal. It must be
\ manhan.width columns by manhan.bottom rows (170 x 40).
\
\   cols 1-80, rows 1-11      task 1: Hanoi, 6 disks
\   cols 1-80, rows 13-40     task 2: the Mandelbrot, scrolling in its box
\   col 81                    the divider
\   cols 82-170, rows 1-40    the operator: prompt and output, scrolling
\
\ usage:  manhan        start; the prompt carries on on the right
\         manhan.stop   stop both tasks, the prompt gets the whole screen
\         manhan2       built with HARTN > 1: the same, and hart 1 ready to take
\                       the Mandelbrot over: 2 -task 1 +hart; back: 1 -hart 2 +task
\         manhan2.stop  stop manhan2 (or manhan3)
\         manhan3       built with HARTN > 1: the same, step by step, played
\                       (rv/mcu/qemu/play.md)
\         clear         clear the right half (the whole screen without manhan)
\
\ The tasks' emit, manhan.emit, does not pause, so they switch only in ms:
\ what a task draws between two ms is never split. The operator's emit,
\ manhan.op.emit, pauses once a character and then sends its margins, rows,
\ place and the character in one go. Every burst sets the margins and rows
\ it needs and places the cursor first, so none moves the cursor under
\ another. With a second hart drawing, not pausing is not enough: every
\ burst takes the screen lock (manhan.lock). The { .if HARTN > 1 } lines
\ go to manhan.s as they are: the hart words exist only in such a build.

\ ANSI: manhan carries its own; lib/hardware/vt100.frt is not in the image.
\ Sent with manhan.emit, not emit: in the operator, emit is manhan.op.emit,
\ which uses these words.

#27 constant manhan.esc

:~ manhan.emit \# ( c-char -- ) send a character, no pause
    begin serial-emit? until serial-emit ;

:~ manhan.csi \# ( -- ) start an ANSI control sequence: ESC [
    manhan.esc manhan.emit [char] [ manhan.emit ;

\ Not <# #s #>: the operator's emit calls this, and the hold buffer is the
\ one a number being typed (. hex. u.r) is still in. 0 to 999, BASE not used.
:~ manhan.digit \# ( u-0-9 -- ) send one decimal digit
    [char] 0 + manhan.emit ;

:~ manhan.n \# ( u-n -- ) send u-n, 0 to 999, in decimal, no space
    dup #99 > if dup #100 / manhan.digit then
    dup #9 > if dup #10 / #10 mod manhan.digit then
    #10 mod manhan.digit ;

:~ manhan.sep.n \# ( u-n -- ) send ; and u-n
    [char] ; manhan.emit manhan.n ;

:~ manhan.at \# ( u-col u-row -- ) cursor to column, row, both from 0
    1+ manhan.csi manhan.n 1+ manhan.sep.n [char] H manhan.emit ;

\ $4A is J: snag 90, amforth-shell turns [char] J into [char] j
:~ manhan.page \# ( -- ) cursor top left, then clear the screen
    0 0 manhan.at manhan.csi [char] 2 manhan.emit $4A manhan.emit ;

:~ manhan.sgr \# ( u-n -- ) set a display attribute
    manhan.csi manhan.n [char] m manhan.emit ;

:~ manhan.fg \# ( u-colour -- ) text colour, 0 to 7
    #30 + manhan.sgr ;

:~ manhan.bg \# ( u-colour -- ) background colour, 0 to 7
    #40 + manhan.sgr ;

:~ manhan.normal \# ( -- ) default colours
    0 manhan.sgr ;

:~ manhan.region \# ( u-top u-bottom -- ) only rows u-top to u-bottom scroll, from 1
    swap manhan.csi manhan.n manhan.sep.n [char] r manhan.emit ;

:~ manhan.region.off \# ( -- ) the whole screen scrolls again
    manhan.csi [char] r manhan.emit ;

:~ manhan.margins \# ( u-left u-right -- ) only columns u-left to u-right scroll, from 1
    swap manhan.csi manhan.n manhan.sep.n [char] s manhan.emit ;

:~ manhan.mode \# ( u-mode c-set -- ) DEC private mode u-mode on (h) or off (l)
    manhan.csi [char] ? manhan.emit swap manhan.n manhan.emit ;

:~ manhan.margins.on \# ( -- ) allow left and right margins: DECLRMM
    #69 [char] h manhan.mode ;

:~ manhan.margins.off \# ( -- ) no left and right margins
    #69 [char] l manhan.mode ;

:~ manhan.cursor.off \# ( -- ) hide the cursor
    #25 [char] l manhan.mode ;

:~ manhan.cursor.on \# ( -- ) show the cursor
    #25 [char] h manhan.mode ;

:~ manhan.cursor.shape \# ( u-shape -- ) 2 a steady block, 0 the terminal's own
    manhan.csi manhan.n bl manhan.emit [char] q manhan.emit ;

\ the screen

#170 constant manhan.width
#40 constant manhan.bottom
#81 constant manhan.split
#13 constant manhan.mandel.top
6 constant manhan.disks

\ the operator's box: its own cursor, from 1

variable manhan.op.col
variable manhan.op.row

:~ manhan.op.left \# ( -- u-col ) the box's first column
    manhan.split 1+ ;

:~ manhan.op.place \# ( -- ) the cursor to the operator's place
    manhan.op.col @ 1- manhan.op.row @ 1- manhan.at ;

\ the screen lock: one burst at a time. The terminal has one cursor and
\ every burst moves it: hidden for the burst, then back where the operator
\ types, shown, a steady block.

variable manhan.held
variable manhan.run

{ .if HARTN > 1 }
:~ manhan.take \# ( -- ) take the screen
    manhan.held hart.lock ;

:~ manhan.give \# ( -- ) give the screen back
    manhan.held hart.unlock ;
{ .else }
:~ manhan.take \# ( -- ) one hart: tasks that do not pause in a burst need no lock
    ;

:~ manhan.give \# ( -- ) one hart: nothing to give back
    ;
{ .endif }

:~ manhan.lock \# ( -- ) take the screen for one burst, the cursor hidden
    manhan.take manhan.cursor.off ;

:~ manhan.unlock \# ( -- ) cursor shown at the operator's place; the screen given back
    manhan.op.place manhan.cursor.on manhan.give ;

\ Hanoi: pegs 0 1 2, a disk's height 0 is the bottom one

6 constant hanoi.max
#10 constant hanoi.base.y
1 constant hanoi.lift.y
#25 constant hanoi.delay

:~ hanoi.x \# ( u-peg -- u-col ) a peg's column
    #26 * #13 + ;

:~ hanoi.y \# ( u-height -- u-row ) the row of a disk at that height
    hanoi.base.y 1- swap - ;

:~ hanoi.pole.top \# ( -- u-row ) the top row of a pole
    hanoi.max hanoi.y ;

:~ hanoi.colour \# ( u-disk -- u-colour ) red to cyan
    6 mod 1+ ;

#18 nvariable hanoi.disks
3 nvariable hanoi.heights

:~ hanoi.height \# ( u-peg -- a-height ) number of disks on a peg
    cells hanoi.heights + ;

:~ hanoi.slot \# ( u-peg u-height -- a-slot ) a place for a disk
    swap hanoi.max * + cells hanoi.disks + ;

:~ hanoi.top \# ( u-peg -- a-slot ) the next free place on a peg
    dup hanoi.height @ hanoi.slot ;

:~ hanoi.push \# ( u-disk u-peg -- ) put a disk on a peg
    tuck hanoi.top ! 1 swap hanoi.height +! ;

:~ hanoi.pop \# ( u-peg -- u-disk ) take the top disk off a peg
    -1 over hanoi.height +! hanoi.top @ ;

\ drawing: disk k is 2k+1 characters wide, centred on u-col

:~ hanoi.left \# ( u-disk u-col u-row -- u-disk ) cursor to a disk's left end
    >r over - r> manhan.at ;

:~ hanoi.chars \# ( u-disk c-char -- ) a disk's width of c-char
    swap 2* 1+ 0 ?do dup emit loop drop ;

:~ hanoi.show \# ( u-disk u-col u-row -- ) draw a disk
    hanoi.left
    dup hanoi.colour manhan.fg
    [char] = hanoi.chars
    manhan.normal ;

:~ hanoi.hide \# ( u-disk u-col u-row -- ) rub out a disk
    hanoi.left bl hanoi.chars ;

:~ hanoi.floor \# ( -- ) the floor under the pegs
    0 hanoi.base.y manhan.at #79 0 ?do [char] - emit loop ;

:~ hanoi.poles \# ( -- ) the three poles
    3 0 ?do
        hanoi.max 1+ 0 ?do
            j hanoi.x i hanoi.y manhan.at [char] | emit
        loop
    loop ;

\ the disk on the move

variable hanoi.disk
variable hanoi.col
variable hanoi.row

:~ hanoi.here \# ( -- u-disk u-col u-row ) the moving disk and where it is
    hanoi.disk @ hanoi.col @ hanoi.row @ ;

\ hiding a disk on a peg rubs out the pole too: draw it again
:~ hanoi.mend \# ( -- ) draw the pole again where the disk was
    hanoi.row @ hanoi.pole.top < if exit then
    hanoi.col @ hanoi.row @ manhan.at [char] | emit ;

:~ hanoi.step \# ( n-dcol n-drow -- ) move the disk one place
    manhan.lock
    hanoi.here hanoi.hide hanoi.mend
    hanoi.row +! hanoi.col +!
    hanoi.here hanoi.show
    manhan.unlock
    hanoi.delay ms ;

:~ hanoi.rise \# ( -- ) lift the disk above the poles
    begin hanoi.row @ hanoi.lift.y > while 0 -1 hanoi.step repeat ;

:~ hanoi.fall \# ( u-row -- ) drop the disk to u-row
    begin dup hanoi.row @ > while 0 1 hanoi.step repeat drop ;

:~ hanoi.slide \# ( u-col -- ) carry the disk across to u-col
    begin dup hanoi.col @ <> while
        dup hanoi.col @ > if 1 else -1 then 0 hanoi.step
    repeat
    drop ;

:~ hanoi.lift \# ( u-peg -- ) take the top disk of a peg as the moving one
    dup hanoi.pop hanoi.disk !
    dup hanoi.x hanoi.col !
    hanoi.height @ hanoi.y hanoi.row ! ;

:~ hanoi.drop \# ( u-peg -- ) carry the moving disk to a peg
    dup hanoi.x hanoi.slide
    dup hanoi.height @ hanoi.y hanoi.fall
    hanoi.disk @ swap hanoi.push ;

:~ hanoi.move \# ( u-from u-to -- ) move one disk, animated
    swap hanoi.lift hanoi.rise hanoi.drop ;

:~ hanoi.spare \# ( u-from u-to -- u-via ) the third peg
    + 3 swap - ;

\ the return stack holds from and to; 4 items at most, for the recursion
:~ hanoi.solve \# ( u-n u-from u-to -- ) move n disks
    rot ?dup 0= if 2drop exit then \ ( from to n )
    1- -rot 2>r \ ( n-1 )
    dup 2r@ drop 2r@ hanoi.spare recurse
    2r@ hanoi.move
    2r> tuck hanoi.spare swap recurse ;

:~ hanoi.place \# ( u-disk u-peg -- ) put a disk on a peg and draw it
    2dup hanoi.push
    dup hanoi.x swap hanoi.height @ 1- hanoi.y
    hanoi.show ;

:~ hanoi.stack \# ( u-n -- ) n disks on peg 0
    begin ?dup while dup 0 hanoi.place 1- repeat ;

:~ hanoi.setup \# ( u-n -- ) floor, poles and the disks
    manhan.lock
    hanoi.floor hanoi.poles
    hanoi.heights 3 cells 0 fill
    hanoi.stack
    manhan.unlock ;

:~ hanoi.run \# ( u-n -- ) move n disks back and forth; never returns
    1 max hanoi.max min
    dup hanoi.setup
    begin
        dup 0 2 hanoi.solve #1000 ms
        dup 2 0 hanoi.solve #1000 ms
    again ;

\ the Mandelbrot: fixed point, 1.0 is mandel.one; one character is one point

#4096 constant mandel.one
#16384 constant mandel.limit
#30 constant mandel.depth
#79 constant mandel.cols
#32 constant mandel.rows
#-9011 constant mandel.left
#154 constant mandel.dx
#-4915 constant mandel.top
#308 constant mandel.dy
\ ms after each row; 1 to mandel.pace runs it nearly flat out, a pause a
\ row; 0 never pauses (0 ms returns at once): only on hart 1, alone there
#100 value mandel.pace

:~ mandel.x \# ( u-col -- n-x ) a column's real part, -2.2 to 0.77
    mandel.dx * mandel.left + ;

:~ mandel.y \# ( u-row -- n-y ) a row's imaginary part, -1.2 to 1.2
    mandel.dy * mandel.top + ;

variable mandel.cr
variable mandel.ci
variable mandel.zr
variable mandel.zi

:~ mandel.sq \# ( n-x -- n-sq ) a fixed point square
    dup mandel.one */ ;

:~ mandel.escaped? \# ( -- f-out ) is z out of the circle of radius 2
    mandel.zr @ mandel.sq mandel.zi @ mandel.sq + mandel.limit > ;

:~ mandel.iterate \# ( -- ) z = z*z + c
    mandel.zr @ mandel.zi @ mandel.one */ 2* mandel.ci @ + \ ( zi' )
    mandel.zr @ mandel.sq mandel.zi @ mandel.sq - mandel.cr @ + \ ( zi' zr' )
    mandel.zr ! mandel.zi ! ;

:~ mandel.start \# ( n-x n-y -- ) c is the point, z is 0
    mandel.ci ! mandel.cr ! 0 mandel.zr ! 0 mandel.zi ! ;

:~ mandel.count \# ( n-x n-y -- u-n ) iterations before z escapes, at most mandel.depth
    mandel.start
    0 begin dup mandel.depth < while
        mandel.escaped? if exit then
        mandel.iterate 1+
    repeat ;

variable mandel.shift
variable mandel.last

:~ mandel.colour \# ( u-n -- u-colour ) black inside the set, 1 to 7 outside
    dup mandel.depth = if drop 0 exit then
    mandel.shift @ + 7 mod 1+ ;

\ a colour sequence only when the colour changes
:~ mandel.paint \# ( u-colour -- ) one point
    dup mandel.last @ <> if
        dup manhan.bg dup mandel.last !
    then
    drop space ;

\ a row is worked out first, then sent: on hart 1 the sum needs no lock
#20 nvariable mandel.buf

:~ mandel.calc \# ( n-y -- ) a row's colours into mandel.buf, one byte a point
    mandel.cols 0 ?do
        i mandel.x over mandel.count mandel.colour
        mandel.buf i + c!
    loop
    drop ;

:~ mandel.send \# ( -- ) the row in mandel.buf, then cr
    -1 mandel.last !
    mandel.cols 0 ?do mandel.buf i + c@ mandel.paint loop
    manhan.normal cr ;

:~ manhan.divider \# ( -- ) the line between the halves
    manhan.bottom 0 ?do
        manhan.split 1- i manhan.at [char] | manhan.emit
    loop ;

\ task 1

\ named, not :~, so show.tasks can show it
: manhan.hanoi \# ( -- ) Hanoi, run as task 1
    ['] manhan.emit to emit manhan.disks hanoi.run ;

\ task 2: each row starts at the bottom of its box, where its cr scrolls
\ the box only

:~ manhan.mandel.box \# ( -- ) margins and rows of the Mandelbrot
    1 manhan.split 1- manhan.margins
    manhan.mandel.top manhan.bottom manhan.region ;

:~ manhan.pass \# ( -- ) the Mandelbrot, top to bottom, once, while manhan.run
    mandel.rows 0 ?do
        manhan.run @ 0= if leave then
        i mandel.y mandel.calc
        manhan.lock
        manhan.mandel.box
        0 manhan.bottom 1- manhan.at
        mandel.send
        manhan.unlock
        mandel.pace ms
    loop ;

\ named, not :~, so show.tasks and show.harts can show it
: manhan.mandel \# ( -- ) the Mandelbrot, run as task 2 or on hart 1
    ['] manhan.emit to emit
    0 mandel.shift !
    begin manhan.run @ while
        manhan.pass
        1 mandel.shift +!
    repeat ;

:~ manhan.op.box \# ( -- ) margins and rows of the operator
    manhan.op.left manhan.width manhan.margins
    1 manhan.bottom manhan.region ;

:~ manhan.op.cr \# ( -- ) back to the box's first column
    manhan.op.left manhan.op.col ! ;

\ on the bottom row a line feed scrolls the box: send one there
:~ manhan.op.lf \# ( -- ) down a line, scrolling the box at the bottom
    manhan.op.row @ manhan.bottom < if 1 manhan.op.row +! exit then
    manhan.op.box manhan.op.place #10 manhan.emit ;

:~ manhan.op.bs \# ( -- ) back a column, not past the box's first
    manhan.op.col @ manhan.op.left > if -1 manhan.op.col +! then ;

:~ manhan.op.char \# ( c-char -- ) one character at the operator's place
    manhan.op.col @ manhan.width > if manhan.op.cr manhan.op.lf then
    manhan.op.box manhan.op.place manhan.emit
    1 manhan.op.col +! ;

:~ manhan.op.emit \# ( c-char -- ) the operator's emit: the right half
    pause
    manhan.lock
    case
        #10 of manhan.op.lf endof
        #13 of manhan.op.cr endof
        8 of manhan.op.bs endof
        dup manhan.op.char
    endcase
    manhan.unlock ;

\ clear: blanks the operator's box only; ESC [ 2 J would clear the whole
\ screen, margins or not

:~ manhan.erase \# ( u-n -- ) blank n characters from the cursor: ECH
    manhan.csi manhan.n [char] X manhan.emit ;

:~ manhan.op.blank \# ( -- ) blank the operator's box, row by row
    manhan.bottom 0 ?do
        manhan.op.left 1- i manhan.at
        manhan.width manhan.op.left - 1+ manhan.erase
    loop ;

:~ manhan.op.on? \# ( -- f-on ) is the running task's emit manhan.op.emit
    ['] emit >body @ Udefer@ ['] manhan.op.emit = ;

: clear \# ( -- ) clear the right half under manhan, else the whole screen
    manhan.lock
    manhan.op.on? if
        manhan.op.blank manhan.op.cr 1 manhan.op.row !
    else
        manhan.page
    then
    manhan.unlock ;

\ start and stop, run by the operator

:~ manhan.screen \# ( -- ) clear, margins on, cursor off and a block, the divider
    manhan.page manhan.margins.on
    manhan.cursor.off 2 manhan.cursor.shape
    manhan.divider ;

:~ manhan.begin \# ( -- ) the screen and the operator's box, before the drawing starts
    single
    manhan.screen
    manhan.op.cr manhan.bottom manhan.op.row !
    true manhan.run ! ;

:~ manhan.task1 \# ( -- ) Hanoi as task 1
    ['] manhan.hanoi 1 task!
    1 +task ;

:~ manhan.end \# ( -- ) the drawing runs, the prompt goes on the right
    multi
    ['] manhan.op.emit to emit ;

:~ manhan.finish \# ( -- ) the prompt gets the whole screen back
    ['] serial-emit-pause to emit
    manhan.margins.off manhan.region.off
    0 manhan.cursor.shape manhan.cursor.on
    manhan.page ;

:~ manhan.task2 \# ( -- ) the Mandelbrot as task 2
    ['] manhan.mandel 2 task!
    2 +task ;

: manhan \# ( -- ) Hanoi and a Mandelbrot on the left half, the prompt on the right
    manhan.begin
    manhan.task1
    manhan.task2
    manhan.end ;

: manhan.stop \# ( -- ) stop manhan, the prompt gets the whole screen back
    single
    false manhan.run !
    1 -task
    2 -task
    manhan.finish ;

{ .if HARTN > 1 }

\ manhan2: the Mandelbrot on hart 1; Hanoi as task 1 and the prompt on hart 0

:~ manhan.hart \# ( -- ) Forth on hart 1, unless it runs already
    1 ['] hart.start catch if drop then ;

:~ manhan.none \# ( -- ) for hart.call: back at once
    ;

\ hart 1 is stopped (-hart, after multi) before it has the job, so only
\ task 2 draws; 2 -task 1 +hart moves the Mandelbrot to hart 1, 1 -hart
\ 2 +task back. Both run manhan.mandel on the same variables, one at a time.
: manhan2 \# ( -- ) as manhan, and hart 1 ready to take the Mandelbrot over
    manhan.begin
    manhan.hart
    manhan.task1
    manhan.task2
    manhan.end
    1 -hart
    ['] manhan.mandel 1 hart.send ;

\ +hart lets hart 1 see manhan.run is off; hart.call returns once it has
\ left manhan.mandel
: manhan2.stop \# ( -- ) stop manhan2 or manhan3, the prompt gets the screen back
    false manhan.run !
    hart.unpark
    2 -task
    1 +hart
    ['] manhan.none 1 hart.call
    single
    1 -task
    manhan.finish ;

\ manhan3: the demo played, a step at a time (rv/mcu/qemu/play.md)

#80 constant manhan.key.ms

:~ manhan.label \# ( s-text u-row -- ) a zone's label at column 1 of row u-row, from 1
    manhan.lock
    0 swap 1- manhan.at
    bounds ?do i c@ manhan.emit loop
    manhan.unlock ;

:~ manhan.labels \# ( -- ) the labels of the two zones on the left
    s" task 1: Hanoi" 1 manhan.label
    s" task 2 or hart 1: Mandelbrot" manhan.mandel.top 1- manhan.label ;

:~ manhan.typed \# ( s-line -- ) a line typed out, a key every manhan.key.ms
    bounds ?do i c@ emit manhan.key.ms ms loop ;

\ a throw is shown and the play goes on
:~ manhan.say \# ( s-line -- ) type a line at the prompt, then run it
    ." > " 2dup manhan.typed cr
    ['] evaluate catch ?dup if ." error " . cr exit then
    ."  ok" cr ;

:~ manhan.act1 \# ( -- ) the start: only the operator runs
    s" show +" manhan.say
    s" #1000 ms" manhan.say
    s" show.tasks" manhan.say
    s" #1000 ms" manhan.say ;

:~ manhan.act2 \# ( -- ) Hanoi, then the Mandelbrot, as tasks on hart 0
    s" 1 +task" manhan.say
    s" #2000 ms" manhan.say
    s" show +" manhan.say
    s" #1000 ms" manhan.say
    s" 2 +task" manhan.say
    s" #2000 ms" manhan.say
    s" show +" manhan.say ;

:~ manhan.act3 \# ( -- ) the Mandelbrot flat out: hart 0 is shared
    s" 1 to mandel.pace" manhan.say
    s" show +" manhan.say ;

:~ manhan.act4 \# ( -- ) the Mandelbrot moves to hart 1
    s" 2 -task" manhan.say
    s" #1000 ms" manhan.say
    s" show.harts" manhan.say
    s" ' manhan.mandel 1 hart.send  hart.unpark  1 +hart" manhan.say
    s" show -" manhan.say
    s" show -" manhan.say
    s" show -" manhan.say
    s" show -" manhan.say
    s" show -" manhan.say
    s" show.harts" manhan.say ;

:~ manhan.ready3 \# ( -- ) three zones, tasks 1 and 2 loaded, hart 1 stopped and parked
    manhan.begin
    #100 to mandel.pace
    manhan.labels
    ['] manhan.hanoi 1 task!
    ['] manhan.mandel 2 task!
    manhan.hart
    manhan.end
    1 -hart
    hart.park ;

: manhan3 \# ( -- ) the manhan2 demo, a step at a time, played; manhan2.stop ends it
    manhan.ready3
    ." task 0: the operator" cr
    manhan.act1 manhan.act2 manhan.act3 manhan.act4 ;
{ .endif }

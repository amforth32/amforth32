\ mandel-roll.frt: a rolling Mandelbrot set in colours, on an ANSI / VT100 terminal
\ amforth32, Forth-2012; needs lib/hardware/vt100.frt loaded first
\ (page background text_normal); 80 columns
\
\ usage:  mandel.run   rows scroll up for ever, the colours turn each pass
\         (never returns: kill the terminal)
\
\ from rv/mcu/qemu:
\   (cat ../../../lib/hardware/vt100.frt ../../../examples/mandel-roll.frt;
\    echo mandel.run) | make stdio
\
\ The core mandelbrot (core/words/mlc.s) is not reused: its inner words
\ have no headers, and it draws one fixed picture in grey ASCII.

\ fixed point: 1.0 is mandel.one; one character is one point

#4096 constant mandel.one ( -- n-one )
#16384 constant mandel.limit ( -- n-limit ) \ 4.0: |z| squared past it escapes
#30 constant mandel.depth ( -- u-iterations ) \ counted as inside the set
#79 constant mandel.cols ( -- u-cols ) \ not 80: no wrap at the last column
#32 constant mandel.rows ( -- u-rows ) \ one pass, top to bottom
#-9011 constant mandel.left ( -- n-x ) \ -2.2
#154 constant mandel.dx ( -- n-dx ) \ 0.0376 a column
#-4915 constant mandel.top ( -- n-y ) \ -1.2
#308 constant mandel.dy ( -- n-dy ) \ two columns: a character is twice as tall
#40 constant mandel.delay ( -- u-ms ) \ after each row

: mandel.x ( u-col -- n-x ) mandel.dx * mandel.left + ;
: mandel.y ( u-row -- n-y ) mandel.dy * mandel.top + ;

\ the escape count: z = z*z + c from z = 0

variable mandel.cr ( -- a-cr )
variable mandel.ci ( -- a-ci )
variable mandel.zr ( -- a-zr )
variable mandel.zi ( -- a-zi )

: mandel.sq ( n-x -- n-sq ) dup mandel.one */ ;

: mandel.escaped? ( -- f-out )
    mandel.zr @ mandel.sq mandel.zi @ mandel.sq + mandel.limit > ;

: mandel.iterate ( -- )
    mandel.zr @ mandel.zi @ mandel.one */ 2* mandel.ci @ + \ ( zi' )
    mandel.zr @ mandel.sq mandel.zi @ mandel.sq - mandel.cr @ + \ ( zi' zr' )
    mandel.zr ! mandel.zi ! ;

: mandel.start ( n-x n-y -- ) mandel.ci ! mandel.cr ! 0 mandel.zr ! 0 mandel.zi ! ;

: mandel.count ( n-x n-y -- u-n )
    mandel.start
    0 begin dup mandel.depth < while
        mandel.escaped? if exit then
        mandel.iterate 1+
    repeat ;

\ colours: black inside the set, 1 to 7 outside, turned by mandel.shift

variable mandel.shift ( -- a-shift )
variable mandel.last ( -- a-colour ) \ the background now set, -1 for none

: mandel.colour ( u-n -- u-colour )
    dup mandel.depth = if drop 0 exit then
    mandel.shift @ + 7 mod 1+ ;

\ a colour sequence only when the colour changes
: mandel.paint ( u-colour -- )
    dup mandel.last @ <> if
        dup background dup mandel.last !
    then
    drop space ;

: mandel.row ( n-y -- )
    -1 mandel.last !
    mandel.cols 0 ?do
        i mandel.x over mandel.count mandel.colour mandel.paint
    loop
    drop text_normal cr ;

: mandel.pass ( -- ) mandel.rows 0 ?do i mandel.y mandel.row mandel.delay ms loop ;

\ never returns
: mandel.run ( -- )
    page
    0 mandel.shift !
    begin
        mandel.pass
        1 mandel.shift +!
    again ;

\ hanoi.frt: the Tower of Hanoi, animated on an ANSI / VT100 terminal
\ amforth32, Forth-2012; needs lib/hardware/vt100.frt loaded first
\ (at-xy page foreground text_normal); 80 columns, 12 rows
\
\ usage:  6 hanoi.run   1 to 6 disks; moves them back and forth for ever
\         (never returns: kill the terminal)
\
\ from rv/mcu/qemu:
\   (cat ../../../lib/hardware/vt100.frt ../../../examples/hanoi.frt;
\    echo 6 hanoi.run) | make stdio

\ layout: pegs 0 1 2, a disk's height 0 is the bottom one

6 constant hanoi.max ( -- u-disks )
#10 constant hanoi.base.y ( -- u-row ) \ the floor
1 constant hanoi.lift.y ( -- u-row ) \ disks cross over the pegs here
#25 constant hanoi.delay ( -- u-ms ) \ one step of a moving disk

: hanoi.x ( u-peg -- u-col ) #26 * #13 + ;
: hanoi.y ( u-height -- u-row ) hanoi.base.y 1- swap - ;
: hanoi.pole.top ( -- u-row ) hanoi.max hanoi.y ;
: hanoi.colour ( u-disk -- u-colour ) 6 mod 1+ ; \ red to cyan

\ the pegs: a stack of disk sizes each

#18 nvariable hanoi.disks ( -- a-disks ) \ 3 pegs, hanoi.max cells each
3 nvariable hanoi.heights ( -- a-heights ) \ disks on each peg

: hanoi.height ( u-peg -- a-height ) cells hanoi.heights + ;
: hanoi.slot ( u-peg u-height -- a-slot ) swap hanoi.max * + cells hanoi.disks + ;
: hanoi.top ( u-peg -- a-slot ) dup hanoi.height @ hanoi.slot ; \ the next free one
: hanoi.push ( u-disk u-peg -- ) tuck hanoi.top ! 1 swap hanoi.height +! ;
: hanoi.pop ( u-peg -- u-disk ) -1 over hanoi.height +! hanoi.top @ ;

\ drawing: disk k is 2k+1 characters wide, centred on u-col

: hanoi.left ( u-disk u-col u-row -- u-disk ) >r over - r> at-xy ;
: hanoi.chars ( u-disk c-char -- ) swap 2* 1+ 0 ?do dup emit loop drop ;

: hanoi.show ( u-disk u-col u-row -- )
    hanoi.left
    dup hanoi.colour foreground
    [char] = hanoi.chars
    text_normal ;

: hanoi.hide ( u-disk u-col u-row -- ) hanoi.left bl hanoi.chars ;

: hanoi.floor ( -- ) 0 hanoi.base.y at-xy #79 0 ?do [char] - emit loop ;

: hanoi.poles ( -- )
    3 0 ?do
        hanoi.max 1+ 0 ?do
            j hanoi.x i hanoi.y at-xy [char] | emit
        loop
    loop ;

\ the disk on the move

variable hanoi.disk ( -- a-disk )
variable hanoi.col ( -- a-col )
variable hanoi.row ( -- a-row )

: hanoi.here ( -- u-disk u-col u-row ) hanoi.disk @ hanoi.col @ hanoi.row @ ;

\ hiding a disk on a peg rubs out the pole too: draw it again
: hanoi.mend ( -- )
    hanoi.row @ hanoi.pole.top < if exit then
    hanoi.col @ hanoi.row @ at-xy [char] | emit ;

: hanoi.step ( n-dcol n-drow -- )
    hanoi.here hanoi.hide hanoi.mend
    hanoi.row +! hanoi.col +!
    hanoi.here hanoi.show
    hanoi.delay ms ;

: hanoi.rise ( -- ) begin hanoi.row @ hanoi.lift.y > while 0 -1 hanoi.step repeat ;
: hanoi.fall ( u-row -- ) begin dup hanoi.row @ > while 0 1 hanoi.step repeat drop ;

: hanoi.slide ( u-col -- )
    begin dup hanoi.col @ <> while
        dup hanoi.col @ > if 1 else -1 then 0 hanoi.step
    repeat
    drop ;

: hanoi.lift ( u-peg -- )
    dup hanoi.pop hanoi.disk !
    dup hanoi.x hanoi.col !
    hanoi.height @ hanoi.y hanoi.row ! ;

: hanoi.drop ( u-peg -- )
    dup hanoi.x hanoi.slide
    dup hanoi.height @ hanoi.y hanoi.fall
    hanoi.disk @ swap hanoi.push ;

: hanoi.move ( u-from u-to -- ) swap hanoi.lift hanoi.rise hanoi.drop ;

\ solving

: hanoi.spare ( u-from u-to -- u-via ) + 3 swap - ;

\ the return stack holds from and to; 4 items at most, for the recursion
: hanoi.solve ( u-n u-from u-to -- )
    rot ?dup 0= if 2drop exit then \ ( from to n )
    1- -rot 2>r \ ( n-1 )
    dup 2r@ drop 2r@ hanoi.spare recurse
    2r@ hanoi.move
    2r> tuck hanoi.spare swap recurse ;

\ the start: n disks on peg 0

: hanoi.place ( u-disk u-peg -- )
    2dup hanoi.push
    dup hanoi.x swap hanoi.height @ 1- hanoi.y
    hanoi.show ;

: hanoi.stack ( u-n -- ) begin ?dup while dup 0 hanoi.place 1- repeat ;

: hanoi.setup ( u-n -- )
    page hanoi.floor hanoi.poles
    hanoi.heights 3 cells 0 fill
    hanoi.stack ;

\ never returns
: hanoi.run ( u-n -- )
    1 max hanoi.max min
    dup hanoi.setup
    begin
        dup 0 2 hanoi.solve #1000 ms
        dup 2 0 hanoi.solve #1000 ms
    again ;

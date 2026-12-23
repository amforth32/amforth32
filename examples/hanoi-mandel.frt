\ hanoi-mandel.frt: Hanoi on top, the rolling Mandelbrot below, as two tasks
\ amforth32 with emit as a user defer (branch udefer); Forth-2012
\ needs, loaded first: lib/hardware/vt100.frt, examples/hanoi.frt,
\ examples/mandel-roll.frt; ANSI / VT100 terminal, 80 columns, duo.bottom rows
\
\   rows 1-11            task 1: Hanoi (hanoi.frt draws there)
\   rows 13-duo.bottom   task 2: the Mandelbrot, its own scroll region
\
\ usage:  duo.run   never returns, no prompt: kill the terminal
\
\ from rv/mcu/qemu:
\   (cd ../../..; cat lib/hardware/vt100.frt examples/hanoi.frt
\    examples/mandel-roll.frt examples/hanoi-mandel.frt; echo duo.run) | make stdio
\
\ Both tasks set their emit to duo.emit, which does not pause, so they
\ switch only in ms. What a task draws between two ms is never split by
\ the other, and each burst places the cursor first (at-xy): neither
\ moves the cursor under the other.

#40 constant duo.bottom ( -- u-row ) \ the terminal's last row, 1-based
#13 constant duo.mandel.top ( -- u-row ) \ below Hanoi's floor, row 11
6 constant duo.disks ( -- u-disks )

: duo.emit ( c-char -- ) begin serial-emit? until serial-emit ;

\ only rows duo.mandel.top to duo.bottom scroll
: duo.region ( -- ) ESC[ duo.mandel.top .n duo.bottom .;n [char] r emit ;
: duo.cursor.off ( -- ) ESC[ [char] ? emit #25 .n [char] l emit ;

\ task 1

: duo.hanoi ( -- ) ['] duo.emit to emit duo.disks hanoi.run ;

\ task 2: as mandel.run, but each row starts at the bottom of its zone,
\ where its cr scrolls the zone only

: duo.mandel.pass ( -- )
    mandel.rows 0 ?do
        0 duo.bottom 1- at-xy
        i mandel.y mandel.row
        mandel.delay ms
    loop ;

: duo.mandel ( -- )
    ['] duo.emit to emit
    0 mandel.shift !
    begin
        duo.mandel.pass
        1 mandel.shift +!
    again ;

\ the operator: starts them, then idles

\ never returns
: duo.run ( -- )
    page duo.region duo.cursor.off
    ['] duo.hanoi 1 task!
    1 +task
    ['] duo.mandel 2 task!
    2 +task
    multi
    begin #1000 ms again ;

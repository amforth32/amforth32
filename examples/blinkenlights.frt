\ blinkenlights.frt: three tasks blink faux LEDs; the operator restyles
\ them by writing to each task's user variables.
\
\ The screen is split with VT100 codes: the top rows are three panels,
\ one per task (tasks 1, 2 and 3); below a divider is a scrolling region
\ where the operator prompt works as usual. Needs a VT100/ANSI terminal
\ of at least 80 x 24 and a target with user variables (user, user@,
\ user!) and taskn >= 4.
\
\ Run from rv/mcu/qemu; keys go straight to AmForth, no local echo:
\   stty -echo -icanon
\   (cat ../../../examples/blinkenlights.frt; cat) | make stdio
\   stty sane
\ Quit QEMU with Ctrl-C, then stty sane if the terminal is still odd.
\
\ Each task has its own copy of the led.* user variables. A task only
\ reads its own copies (led.on @); the operator changes another task's
\ copy with user! and reads it with user@:
\
\   char # 1 on!            task 1 lit LEDs become #
\   34 2 color!             task 2 turns blue (ANSI 30..37)
\   50 3 rate!              task 3 steps every 50 ms
\   1 1 mode!               task 1 scans (0 count, 1 scan, 2 random)
\   char + ' led.off 2 user!    the same, without the helper words
\   ' led.rate 3 user@ .    read task 3's rate
\   lights-off              stop the tasks, restore the screen
\
\ Why the tasks draw with pemit, not emit: emit calls pause before every
\ character, so another task, or the operator echoing a key, could cut
\ into a half-drawn escape sequence. pemit never pauses, so each panel
\ update reaches the terminal in one piece (cooperative multitasking:
\ nothing else runs until the task pauses in ms). For the same reason
\ the tasks print numbers with pu, not . or <# #>: hld and pad are shared
\ by all tasks.

single  decimal

\ ---- layout

24 constant rows      \ terminal height
 9 constant split     \ last row of the LED area; divider is the next row
26 constant width     \ width of one panel

\ ---- user variables: one cell per task, at a fixed index (0..7)

0 user led.on      \ character for a lit LED
1 user led.off     \ character for a dark LED
2 user led.color   \ ANSI foreground colour 30..37
3 user led.rate    \ ms between steps
4 user led.mode    \ 0 binary count, 1 scanner, 2 random
5 user led.state   \ current pattern (the task's own bookkeeping)
6 user led.count   \ steps so far    (the task's own bookkeeping)

\ ---- terminal output that never pauses

: pemit    ( c -- )     begin serial-emit? until serial-emit ;
: ptype    ( a u -- )   bounds ?do i c@ pemit loop ;
: pu       ( u -- )     10 u/mod ?dup if recurse then [char] 0 + pemit ;
: pesc     ( -- )       27 pemit [char] [ pemit ;
: pat      ( row col -- )   pesc swap pu [char] ; pemit pu [char] H pemit ;
: pcolor   ( n -- )     pesc pu [char] m pemit ;
: psave    ( -- )       27 pemit [char] 7 pemit ;
: prestore ( -- )       27 pemit [char] 8 pemit ;
: pregion  ( top bottom -- )   pesc swap pu [char] ; pemit pu [char] r pemit ;
: pcls     ( -- )       pesc s" 2J" ptype ;

\ ---- panel position of the running task

: left  ( -- col )   task# 1- width * 2 + ;

\ ---- patterns

: xorshift ( x -- x' )
  dup 13 lshift xor  dup 17 rshift xor  dup 5 lshift xor ;

: scan ( -- bits )   \ one LED bouncing 0..7..0
  led.count @ 14 u/mod drop  dup 7 > if 14 swap - then  1 swap lshift ;

: step ( -- )
  led.mode @  dup 0 3 within 0= if drop 0 then
  case
    0 of led.state @ 1+ endof
    1 of scan endof
    2 of led.state @ 1 or xorshift endof
  endcase
  led.state !  1 led.count +! ;

\ ---- one panel update, in one piece (no pause inside)

: .leds ( -- )
  led.color @ pcolor
  8 0 do
    led.state @ 128 i rshift and if led.on else led.off then @ pemit
    bl pemit
  loop
  0 pcolor ;

: .panel ( -- )
  psave
  3 left pat  s" task " ptype task# pu
  5 left pat  .leds
  7 left pat  s" rate " ptype led.rate @ pu
              s"  ms  mode " ptype led.mode @ pu  s"    " ptype
  prestore ;

\ ---- the task

: blink ( -- )   begin step .panel led.rate @ 10 max ms again ;

\ ---- operator helpers: restyle task n (1..3)

: on!    ( c n -- )      ['] led.on    swap user! ;
: off!   ( c n -- )      ['] led.off   swap user! ;
: color! ( 30..37 n -- ) ['] led.color swap user! ;
: rate!  ( ms n -- )     ['] led.rate  swap user! ;
: mode!  ( 0..2 n -- )   ['] led.mode  swap user! ;

: style ( on off color rate mode n -- )
  >r  r@ mode!  r@ rate!  r@ color!  r@ off!  r@ on!
  0 ['] led.state r@ user!  0 ['] led.count r> user! ;

\ ---- the screen

: divider ( -- )   split 1+ 1 pat  width 3 * 2 + 0 do [char] - pemit loop ;

\ (keep source lines short: the input buffer holds about 96 characters)
: title ( -- )
  1 2 pat  s" AmForth32 blinkenlights: " ptype
           s" one task per panel, styled by user variables" ptype ;

: help ( -- )
  8 2 pat  s" try:  char # 1 on!   34 2 color!   50 3 rate!" ptype
           s"    1 1 mode!   lights-off" ptype
  9 2 pat  s" read: ' led.rate 3 user@ .     raw: " ptype
           s" char + ' led.off 2 user!" ptype ;

: screen ( -- )
  0 pcolor pcls  title help divider
  split 2 + rows pregion  rows 1 pat ;

: lights-on ( -- )
  single decimal
  taskn 4 < if s" needs taskn >= 4" ptype exit then
  screen
  4 1 do ['] blink i task! loop
  [char] * [char] .  31  100  0  1 style   \ red binary counter
  [char] O [char] o  32  120  1  2 style   \ green scanner
  [char] # [char] -  33  300  2  3 style   \ yellow random
  4 1 do i +task loop
  multi ;

: lights-off ( -- )
  4 1 do i -task loop
  1 rows pregion  0 pcolor pcls  1 1 pat ;

lights-on

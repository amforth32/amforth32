\ hist.f: line editing and history for the Forth prompt, in any VT100
\ terminal (screen, minicom, picocom). Needs nothing but the core.
\
\   fs.include hist.frt
\   +hist              on
\   -hist              off: the prompt reads lines as before
\
\   Up Down, C-p C-n            earlier, later line
\   Left Right, C-b C-f         move      C-a C-e, Home End   line start, end
\   Backspace (C-h), DEL $7F    delete back        C-d Delete    delete here
\   C-k  kill to the line end              C-u      kill the whole line
\   C-y  put the last kill in at the cursor
\   Return                      take the line, wherever the cursor is
\
\ hist.on is the state, true or false. A program may store false there and
\ later put the old value back: the next prompt follows it.
\
\ refill reads the line (hist.refill). fs.included saves and restores
\ refill, so a +hist in boot.frt would be undone at the end of the file:
\ hist.ready, in .ready, puts hist.refill back at each prompt. hist.ok, in
\ .ok, is for lines skipped by [if]: condcomp.s answers them with ok only
\ when refill is refill-tib, so hist.refill does it here.
\
\ Plain typing echoes as accept does, so amforth-shell works with it on.
\ Other control characters are ignored (accept makes them blanks).
\ A line wider than the terminal can be typed, but not edited across the
\ wrap. The history is in RAM: a reset clears it.
\ Copied from lib/hist.frt (37f60b2) to transpile it into the RV QEMU image
\ (rv/mcu/qemu/words/hist.s); buffer: is not on this branch, so nvariable;
\ hist.find is a case instead of the hist.keys table (snag 91).
\ Loaded in RAM: -hist before empty.ram or boot>flash, or the prompt calls
\ words that are gone.

\ loaded again: the copy before off first, or +hist would go on top of it
[defined] -hist [if] -hist [then]

\ --- state ---

#1024 constant hist.size          \ the history, bytes
variable hist.on                  \ true: on
variable hist.old                 \ the .ready before +hist
variable hist.oldok               \ the .ok before +hist
variable hist.due                 \ a line was read and not answered yet
variable hist.a                   \ the line: address
variable hist.n                   \ its length
variable hist.c                   \ the cursor in it
hist.size 1 cells / nvariable hist.b \ entries, oldest first: length, text, length
variable hist.e                   \ bytes used in it
variable hist.p                   \ the entry shown; hist.e: the new line
refill-buf-size 1 cells / nvariable hist.d \ the new line while an entry is shown
variable hist.dn                  \ and its length
refill-buf-size 1 cells / nvariable hist.kb \ the last kill
variable hist.kn                  \ and its length

\ --- the line ---

: hist.back ( n -- ) 0 ?do 8 emit loop ;
: hist.tail ( -- c-addr u )       \ from the cursor to the end
  hist.a @ hist.c @ + hist.n @ hist.c @ - ;
: hist.show ( n -- )              \ the tail again, n blanks, cursor back
  hist.tail type dup 0 ?do space loop hist.tail nip + hist.back ;
: hist.left ( -- ) hist.c @ if 8 emit -1 hist.c +! then ;
: hist.right ( -- )
  hist.tail if c@ emit 1 hist.c +! else drop then ;
: hist.home ( -- ) hist.c @ hist.back 0 hist.c ! ;
: hist.end ( -- ) hist.tail type hist.n @ hist.c ! ;
: hist.ins ( c -- )               \ a full line drops it, as accept does
  hist.n @ refill-buf-size < 0= if drop exit then
  hist.tail over 1+ swap move
  dup hist.a @ hist.c @ + c! 1 hist.n +! 1 hist.c +!
  emit 0 hist.show ;
: hist.del ( -- )                 \ the character at the cursor
  hist.tail dup 0= if 2drop exit then
  1- over 1+ -rot move -1 hist.n +! 1 hist.show ;
: hist.bs ( -- ) hist.c @ if hist.left hist.del then ;
: hist.cut ( -- )                 \ delete to the end
  hist.tail nip dup 0 ?do space loop hist.back hist.c @ hist.n ! ;
: hist.kill ( -- )                \ the same, kept for C-y
  hist.tail dup if dup hist.kn ! hist.kb swap move else 2drop then hist.cut ;
: hist.killall ( -- ) hist.home hist.kill ;
: hist.yank ( -- ) hist.kn @ 0 ?do hist.kb i + c@ hist.ins loop ;
: hist.put ( c-addr u -- )        \ another line in its place
  hist.home hist.cut dup hist.n ! hist.a @ swap move hist.end ;

\ --- the history ---

: hist.len ( n -- u ) hist.b + c@ ; \ the length byte at n
: hist.entry ( -- c-addr u ) hist.p @ dup hist.b + 1+ swap hist.len ;
: hist.up ( -- )
  hist.p @ 0= if exit then
  hist.p @ hist.e @ = if          \ leaving the new line: keep it
    hist.a @ hist.d hist.n @ move hist.n @ hist.dn !
  then
  hist.p @ dup 1- hist.len - 2 - hist.p ! hist.entry hist.put ;
: hist.down ( -- )
  hist.p @ hist.e @ = if exit then
  hist.p @ dup hist.len + 2 + dup hist.p !
  hist.e @ = if hist.d hist.dn @ else hist.entry then hist.put ;
: hist.drop ( -- )                \ forget the oldest entry
  0 hist.len 2 + dup hist.b + hist.b rot hist.e @ swap - dup hist.e ! move ;
: hist.same? ( -- f )             \ the line is the newest entry
  hist.e @ dup 0= if exit then
  dup 1- hist.len - 2 - hist.p ! hist.entry hist.a @ hist.n @ compare 0= ;
: hist.add ( -- )                 \ not an empty line, nor the same again
  hist.n @ 0= if exit then hist.same? if exit then
  begin hist.e @ hist.n @ + 2 + hist.size > while hist.drop repeat
  hist.n @ hist.b hist.e @ + 2dup c!
  1+ hist.a @ over hist.n @ move over + c!
  hist.n @ 2 + hist.e +! ;

\ --- keys ---
\ A key is one number: the character, $200 + x for ESC [ x and ESC O x, or
\ $300 + n for ESC [ n ~. Any other key after an ESC counts as itself.

: hist.param ( c -- n c' )        \ the number of ESC [ n ; m x, and x
  0 swap begin dup [char] 0 - dup #10 u< while
    nip swap #10 * + key
  repeat drop
  begin dup $30 $40 within while drop key repeat ;
: hist.key ( -- k )
  key begin dup #27 = while
    drop key dup [char] [ = over [char] O = or if
      drop key hist.param
      dup [char] ~ = if drop $300 + else nip $200 + then exit
    then
  repeat ;

\ a case, not a table of xts: the transpiler writes an xt in a create table
\ as a RAM address (snag 91)
: hist.find ( k -- xt | 0 )
  case
    $01 of ['] hist.home endof
    $02 of ['] hist.left endof
    $04 of ['] hist.del endof
    $05 of ['] hist.end endof
    $06 of ['] hist.right endof
    $08 of ['] hist.bs endof
    $0B of ['] hist.kill endof
    $0E of ['] hist.down endof
    $10 of ['] hist.up endof
    $15 of ['] hist.killall endof
    $19 of ['] hist.yank endof
    $7F of ['] hist.bs endof
    $241 of ['] hist.up endof     \ ESC [ A
    $242 of ['] hist.down endof
    $243 of ['] hist.right endof
    $244 of ['] hist.left endof
    $246 of ['] hist.end endof    \ End: ESC [ F
    $248 of ['] hist.home endof   \ Home: ESC [ H
    $301 of ['] hist.home endof   \ Home: ESC [ 1 ~
    $303 of ['] hist.del endof    \ Delete
    $304 of ['] hist.end endof    \ End: ESC [ 4 ~
    0 swap
  endcase ;
: hist.do ( k -- )
  dup hist.find ?dup if nip execute exit then
  dup #9 = if drop bl then        \ a tab is a blank, as in accept
  dup bl $100 within if hist.ins else drop then ;
: hist.line ( -- )                \ read one line, to CR or LF
  begin hist.key dup ?crlf 0= while hist.do repeat hist.end emit ;

\ --- on and off ---

: hist.refill ( -- f )            \ refill while on
  hist.on @ 0= if ['] refill-tib is refill refill-tib exit then
  hist.due @ if .ok then          \ the line before was skipped by [if]
  tib hist.a ! 0 hist.n ! 0 hist.c ! hist.e @ hist.p !
  hist.line hist.add
  hist.n @ #tib ! 0 >in ! true hist.due ! true ;
: hist.ok ( -- ) false hist.due ! hist.oldok @ execute ;
: hist.ready ( -- )               \ the prompt, then hist.refill if it is on
  hist.old @ execute false hist.due !
  hist.on @ if
    ['] refill defer@ ['] refill-tib = if ['] hist.refill is refill then
  then ;
: +hist ( -- )                    \ line editing and history on
  ['] .ready defer@ ['] hist.ready <> if
    ['] .ready defer@ hist.old ! ['] .ok defer@ hist.oldok !
    ['] hist.ready is .ready ['] hist.ok is .ok
  then false hist.due ! true hist.on ! ;
: -hist ( -- )                    \ off, every hook taken out
  false hist.on !
  ['] refill defer@ ['] hist.refill = if ['] refill-tib is refill then
  ['] .ready defer@ ['] hist.ready = if hist.old @ is .ready then
  ['] .ok defer@ ['] hist.ok = if hist.oldok @ is .ok then ;

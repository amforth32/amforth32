\ SPDX-License-Identifier: GPL-3.0-only

\ condcomp.frt: conditional compilation and interpretation loops
\ (Forth 2012 tools extension). [defined] and [undefined] are in
\ core/words/immediate.s.
\
\   flag [if] ... [else] ... [then]   either branch may span lines
\   limit index [do] ... [loop]       interpreted loop: the whole loop on one
\   limit index [do] ... n [+loop]    line; [i] [j] give the indexes;
\                                     [+loop]: positive step only
\
\ Skipping goes word by word and does not know comments: a [if], [else] or
\ [then] inside a \ or ( ) comment in a skipped branch counts as a real one
\ (as in Forth 2012). Case: matching follows WANT_IGNORECASE (compare),
\ like the interpreter.
\
\ Lines skipped by [if] / [else] are read here by refill, so they never
\ return to quit and get no " ok" prompt. When reading from the terminal,
\ parse-next prints it before reading the next line, as quit does, so
\ amforth-shell sees an answer for each line. In a file loaded with
\ fs.included nothing is printed. (snag 14)

: parse-next ( -- addr len )
  begin
    parse-name dup 0> if exit then
    2drop
    ['] refill defer@ ['] refill-tib = if .ok then
    refill drop
  again
;

: skip-if-block ( -- )
  1 >r
  begin
    parse-next
    2dup s" [if]" compare 0= if 2drop r> 1+ >r else
    2dup s" [then]" compare 0= if 2drop r> 1- dup >r 0= if rdrop exit then else
    2dup s" [else]" compare 0= if 2drop r@ 1 = if rdrop exit then else
    2drop then then then
  again
;

: [then] ; immediate
: [else] skip-if-block ; immediate
: [if] 0= if skip-if-block then ; immediate

\ [do] stack: index, limit and >in of each open loop, 3 cells per level
variable [do]-stack #31 cells allot     \ 32 cells
0 value [do]-sp                         \ next free slot; 0 at every start

: [do]-push ( n -- ) [do]-sp cells [do]-stack + ! [do]-sp 1+ to [do]-sp ;
: [do]-pop ( -- n ) [do]-sp 1- dup to [do]-sp cells [do]-stack + @ ;

: [do] ( limit index -- )
  [do]-push                             \ index -> slot n
  [do]-push                             \ limit -> slot n+1
  >in @ [do]-push                       \ >in -> slot n+2
; immediate

: [loop]
  [do]-sp 3 - cells [do]-stack + dup @ 1+ swap !      \ increment index
  [do]-sp 3 - cells [do]-stack + @                    \ index < limit?
  [do]-sp 2 - cells [do]-stack + @
  < if
    [do]-sp 1- cells [do]-stack + @ >in !
  else
    [do]-pop drop [do]-pop drop [do]-pop drop
  then
; immediate

: [+loop] ( step -- )
  [do]-sp 3 - cells [do]-stack + dup @ rot + swap !
  [do]-sp 3 - cells [do]-stack + @
  [do]-sp 2 - cells [do]-stack + @
  < if
    [do]-sp 1- cells [do]-stack + @ >in !
  else
    [do]-pop drop [do]-pop drop [do]-pop drop
  then
; immediate

: [i] [do]-sp 3 - cells [do]-stack + @ ; immediate
: [j] [do]-sp 6 - cells [do]-stack + @ ; immediate

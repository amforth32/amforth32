\ pio.frt: a PIO assembler and state machine words for the Raspberry Pi
\ Pico 2 (RP2350). Same source on both cores.
\ Needs gpio.frt (lib/pico2/pico2-gpio.frt) for gp and pin.func: loaded from the
\ board's file system if it is not there.
\
\ A program is assembled between <pio and pio>, then loaded on a state
\ machine n, 0-11 (PIO0 SM0-3, PIO1 SM0-3, PIO2 SM0-3):
\   <pio init <wrap loop wrap> pio> name     name ( -- prog )
\   name n sm.load   khz n sm.khz!   pin n sm.pins   n sm.go
\   x n >sm   n sm> ( -- x )   pio.see name   n sm.?
\ Instructions end with a comma, operands first, pioasm order reversed:
\   1 pins set, #31 delay,   1 x out,   x if, ... else, ... then,
\ Example, a square wave on GP13 (toggle13 at the end does it slowly):
\   <pio 1 pindirs set, <wrap 1 pins set, 0 pins set, wrap> pio> sq
\   sq 4 sm.load #1000 4 sm.khz! #13 4 sm.pins 4 sm.go
\ Register offsets from the RP2040 / RP2350 PIO register map: to check
\ against the RP2350 datasheet (plan step P0).

[defined] gp 0= [if] fs.include gpio.frt [then]

\ --- buffers and state ---------------------------------------------------
$40020000 constant resets         \ RESETS; PIO0-2 are bits 11-13
#150000000 value clk.sys          \ the system clock in Hz

\ the program being assembled (<pio ... pio>)
#128 buffer: pio.cache            \ 32 instructions, one per cell
pio.cache value pio.dp            \ next free cell
0 value pio.wb                    \ wrap bottom: the target (<wrap)
-1 value pio.wt                   \ wrap top (wrap>), -1 until set
0 value pio.sn                    \ side-set bits (sideset)
0 value pio.so                    \ 1: side, is optional (sideset-opt)
0 value pio.sp                    \ 1: side, drives pin directions (sideset-pindirs)
0 value pio.names                 \ the newest operand / condition record

\ the source text of each instruction (for pio.see)
#1024 buffer: pio.text            \ 32 counted strings, up to 31 characters
#128 buffer: pio.line             \ copy of the source line seen last
0 value pio.llen                  \ its length
0 value pio.mark                  \ >in where the next text starts

\ the listing (pio.see)
#32 buffer: pio.out               \ one decoded instruction, counted
0 value pio.ds                    \ the side-set cell of the program listed
0 value pio.off                   \ pio.say: the cell compared
0 value pio.kd                    \ pio.say: the kind wanted

\ loading and pins (sm.load@, sm.gos, sm.setall)
#48 buffer: sm.orgs               \ each SM: origin | length << 8
sm.orgs #48 0 fill
0 value pio.at                    \ sm.load@: the origin; sm.gos: the block's SM 0
0 value pio.lo                    \ sm.load@: the slots asked for, first
0 value pio.hi                    \ ... and last
0 value pio.dm                    \ the set instruction sm.setall runs

\ FIFO join (sm.join!)
$40000000 constant join.tx        \ TX FIFO 8 deep, no RX FIFO
$80000000 constant join.rx        \ RX FIFO 8 deep, no TX FIFO
$8000 constant join.put           \ RP2350: the RX FIFO as 4 slots the SM writes
$4000 constant join.get           \ RP2350: ... the SM reads (rxput, rxget,)

\ --- source capture ------------------------------------------------------
\ The text that made each instruction, copied when the instruction is
\ compiled (refill overwrites the line). An instruction's text runs from
\ the end of the previous one on the same line (pio.mark) to the end of
\ its word; modifiers (delay,) add theirs.
: pio.slot ( n -- c-addr ) #32 * pio.text + ;
: pio.$+ ( addr u c-addr -- )     \ append to a counted string, up to 31
  >r r@ c@ #31 swap - min 0 max
  r@ count + swap dup r@ c@ + r@ c! move r> drop ;
: pio.trim ( addr u -- addr' u' ) \ without leading and trailing spaces
  begin dup if over c@ bl = else 0 then while 1 /string repeat
  begin dup if 2dup + 1- c@ bl = else 0 then while 1- repeat ;
: pio.sameline? ( -- f )          \ still on the line seen last?
  source nip pio.llen = 0= if 0 exit then
  source drop pio.llen #128 min pio.line over compare 0=
  >in @ pio.mark > and ;
: pio.newline ( -- ) source dup to pio.llen #128 min pio.line swap move 0 to pio.mark ;
: pio.text+ ( n -- )              \ the source since pio.mark onto slot n
  pio.sameline? 0= if pio.newline then
  pio.slot >r
  source drop pio.mark + >in @ pio.mark - 0 max >in @ to pio.mark
  pio.trim dup 0= if 2drop r> drop exit then
  r@ c@ if s"  " r@ pio.$+ then r> pio.$+ ;

\ --- the cache and <pio --------------------------------------------------
\ A program is assembled in pio.cache (RAM), then pio> copies it into the
\ dictionary as name ( -- prog ): count, then the instructions.
: pio.here ( -- n ) pio.dp pio.cache - cell / ;     \ next PIO address, 0-31
: pio, ( instr -- )               \ append one instruction (and its source)
  pio.here #32 < 0= if #-8 throw then
  0 pio.here pio.slot c! pio.here pio.text+
  pio.dp ! pio.dp cell + to pio.dp ;
: <pio ( -- )                     \ start a program
  pio.cache to pio.dp pio.newline >in @ to pio.mark
  0 to pio.wb -1 to pio.wt 0 to pio.sn 0 to pio.so 0 to pio.sp ;

\ --- side-set declaration ------------------------------------------------
\ pioasm .side_set n [opt] [pindirs]: right after <pio, before the first
\ instruction. It takes the top bits of the delay field: n bits, and one
\ more for opt (bit 12 marks an instruction that has side,).
: pio.first ( -- ) pio.here if #-22 throw then ;   \ no instruction yet?
: pio.sc ( -- n ) pio.sn pio.so + ;                \ bits 12:8 side-set takes
: pio.dbits ( -- n ) 5 pio.sc - ;                  \ bits left for delay,
: sideset ( n -- ) pio.first to pio.sn pio.sc 5 > if 0 to pio.sn #-24 throw then ;
: sideset-opt ( -- ) pio.first 1 to pio.so pio.sc 5 > if 0 to pio.so #-24 throw then ;
: sideset-pindirs ( -- ) pio.first 1 to pio.sp ;

\ --- operands and conditions ---------------------------------------------
\ One record each, linked, newest first. The token is the record's
\ address. +0 link, +1 xt (the name), +2 kind (1 operand, 2 cond, 3 wait
\ source), +3 jmp code (jmp,), +4 skip code (if,), -1 if none; an operand
\ then has its code in set out in movd movs (fields 0-4).
: pio.rec ( kind "name" -- )      \ the xt is the cell before here (RAM)
  <builds here cell - pio.names here to pio.names , , , ;
: cond: ( jmp skip "name" -- ) 2 pio.rec swap , , does> ;
: operand: ( jmp skip set out in movd movs "name" -- )
  1 pio.rec 7 0 do 6 i - pick , loop 7 0 do drop loop does> ;
: waitsrc: ( code "name" -- ) 3 pio.rec , -1 , does> ;
: pio.tok ( x -- rec )            \ x must be a record
  pio.names begin dup while 2dup = if nip exit then @ repeat #-12 throw ;
: pio.kind ( rec -- kind ) 2 cells + @ ;
: pio.code ( tok field -- code )  \ the operand's code in field 0-4
  swap pio.tok dup pio.kind 1 <> if #-12 throw then
  5 cells + swap cells + @ dup 0< if #-12 throw then ;

\ operands: the code each instruction field takes (-1: not allowed);
\ jmp and skip are its codes as a condition (only x and y, for if,)
\ jmp skip set out  in movd movs
   -1   -1   0   0   0    0    0 operand: pins
   -1    1   1   1   1    1    1 operand: x        \ x if,: skip with jmp !x
   -1    3   2   2   2    2    2 operand: y        \ y if,: skip with jmp !y
   -1   -1  -1   3   3   -1    3 operand: null
   -1   -1   4   4  -1    3   -1 operand: pindirs
   -1   -1  -1   5  -1    5   -1 operand: pc
   -1   -1  -1   6   6    6    6 operand: isr
   -1   -1  -1  -1   7    7    7 operand: osr
   -1   -1  -1   7  -1    4   -1 operand: exec
   -1   -1  -1  -1  -1   -1    5 operand: status

\ jmp conditions: the code jmp, uses, and the one if, and until, skip
\ with (-1: none); ~x ~y first, so the decoder finds the pioasm names
\ jmp skip
    1    2 cond: ~x               \ X is zero; ~x if, skips with jmp x--
    3    4 cond: ~y               \ Y is zero; ~y if, skips with jmp y--
    1    2 cond: !x               \ X is zero
    2    1 cond: x--              \ X is not zero, then decrement X
    3    4 cond: !y               \ Y is zero
    4    3 cond: y--              \ Y is not zero, then decrement Y
    5   -1 cond: x!=y             \ X is not Y
    6   -1 cond: pin              \ the jmp pin is high
    7   -1 cond: !osre            \ the OSR is not empty

\ wait sources: the source code wait, uses; pin is the condition above
\ (in wait, it means an in pin: code 1)
\ code
     0 waitsrc: gpio              \ an absolute GPIO
     2 waitsrc: irq               \ an IRQ flag
     3 waitsrc: jmppin            \ the jmp pin + idx (RP2350)

\ --- instructions --------------------------------------------------------
: set, ( n dest -- )              \ set dest, n (0-31)
  0 pio.code 5 lshift
  over $1F u> if #-24 throw then or $E000 or pio, ;
: out, ( n dest -- )              \ out dest, n (1-32 bits from the OSR)
  1 pio.code 5 lshift
  over 1 #33 within 0= if #-24 throw then
  swap $1F and or $6000 or pio, ;
: in, ( n src -- )                \ in src, n (1-32 bits into the ISR)
  2 pio.code 5 lshift
  over 1 #33 within 0= if #-24 throw then
  swap $1F and or $4000 or pio, ;
: mov, ( dst src -- )             \ mov dst, src
  4 pio.code swap 3 pio.code 5 lshift or $A000 or pio, ;
: nop, ( -- ) $A042 pio, ;       \ mov y, y
: push, ( -- ) $8020 pio, ;      \ push block
: pull, ( -- ) $80A0 pio, ;      \ pull block
: rxput, ( idx -- )               \ mov rxfifo[idx], isr (RP2350): idx 0-3 or y
  dup y = if drop $8010 else dup 3 u> if #-24 throw then $8018 or then pio, ;
: rxget, ( idx -- )               \ mov osr, rxfifo[idx] (RP2350): idx 0-3 or y
  dup y = if drop $8090 else dup 3 u> if #-24 throw then $8098 or then pio, ;
: jmp, ( addr [cond] -- )         \ jmp [cond,] addr (0-31)
  dup $20 u< if 0 else pio.tok 3 cells + @ dup 0< if #-12 throw then 5 lshift then
  swap dup $1F u> if #-24 throw then or pio, ;
: pio.wsrc ( tok -- code )        \ wait source code
  dup pin = if drop 1 exit then
  pio.tok dup pio.kind 3 <> if #-12 throw then 3 cells + @ ;
: wait, ( pol src idx -- )        \ wait pol src idx: pol 0 / 1, idx 0-31
  dup $1F u> if #-24 throw then swap pio.wsrc 5 lshift or
  swap 0<> $80 and or $2000 or pio, ;
: pio.irqn ( n op -- ) over 7 u> if #-24 throw then or pio, ;
: irq, ( n -- ) $C000 pio.irqn ;                    \ irq set n (no wait)
: irqwait, ( n -- ) $C020 pio.irqn ;                \ irq wait n
: irqclear, ( n -- ) $C040 pio.irqn ;               \ irq clear n

\ --- modifiers: change the last instruction ------------------------------
: pio.last ( -- w ) pio.here 0= if #-12 throw then pio.dp cell - @ ;
: pio.last! ( bits -- )           \ or bits into the last instruction, and its text
  pio.last or pio.dp cell - ! pio.here 1- pio.text+ ;
: pio.is ( mask op -- )           \ the last instruction must be op under mask
  pio.last rot and <> if #-12 throw then ;
: delay, ( n -- )                 \ [n] on the last instruction
  dup 1 pio.dbits lshift u< 0= if #-24 throw then 8 lshift pio.last! ;
: side, ( v -- )                  \ side v on the last instruction
  pio.sn 0= if #-12 throw then
  dup 1 pio.sn lshift u< 0= if #-24 throw then
  pio.dbits 8 + lshift pio.so if $1000 or then pio.last! ;
: invert, ( -- ) $E000 $A000 pio.is $08 pio.last! ;    \ mov dst, ~src
: reverse, ( -- ) $E000 $A000 pio.is $10 pio.last! ;   \ mov dst, ::src
: iffull, ( -- ) $E080 $8000 pio.is $40 pio.last! ;    \ push iffull
: ifempty, ( -- ) $E080 $8080 pio.is $40 pio.last! ;   \ pull ifempty
: noblock, ( -- )                 \ push / pull noblock
  $E000 $8000 pio.is pio.last $20 invert and pio.dp cell - ! pio.here 1- pio.text+ ;
: pio.idx ( bits -- )             \ index mode of the last irq / wait irq (RP2350)
  pio.last dup $E000 and $C000 = swap $E060 and $2040 = or
  0= if #-12 throw then pio.last! ;
: prev, ( -- ) $08 pio.idx ;      \ the flag of the previous PIO block
: rel, ( -- ) $10 pio.idx ;       \ relative: index + SM number, mod 4
: nxt, ( -- ) $18 pio.idx ;       \ the next PIO block (next, is the loop word)

\ --- control flow --------------------------------------------------------
\ Tags on the data stack: $10000 a counted loop, $20000 a forward jmp,
\ $40000 a loop start; the low bits hold the address.
\ counted loops: forx, / fory, leave the jmp that next, compiles, tagged
\ ($10000) so next, can tell it from other control flow
: forx, ( n -- tag ) x set, pio.here $40 or $10000 or ;  \ set x, n: n+1 passes
: fory, ( n -- tag ) y set, pio.here $80 or $10000 or ;  \ set y, n
: next, ( tag -- )                \ jmp x-- / jmp y-- back to after the set
  dup $10000 and 0= if #-22 throw then $FFFF and pio, ;
\ if, else, then,: a tag ($20000 + address of the jmp) on the data stack
: pio.skip ( tok -- cond )        \ the jmp condition that skips the body
  pio.tok 4 cells + @ dup 0< if #-12 throw then ;
: pio.resolve ( tag -- )          \ point the tagged jmp at the next address
  dup $20000 and 0= if #-22 throw then
  $1F and cells pio.cache + dup @ pio.here $1F and or swap ! ;
: if, ( tok -- tag ) pio.skip 5 lshift pio.here swap pio, $20000 or ;
: else, ( tag -- tag' ) pio.here $20000 or 0 pio, swap pio.resolve ;
: then, ( tag -- ) pio.resolve ;
\ begin, ... cond until, | begin, ... again, | begin, ... cond while, ... repeat,
\ begin, leaves a tag ($40000 + address). until, jumps back unless cond
\ holds (the skip code, as if,): ~x until, is jmp x-- (X is decremented).
: begin, ( -- tag ) pio.here $40000 or ;
: pio.back ( tag -- addr ) dup $40000 and 0= if #-22 throw then $1F and ;
: until, ( tag tok -- ) pio.skip 5 lshift swap pio.back or pio, ;
: again, ( tag -- ) pio.back pio, ;
: while, ( tag tok -- tag' tag ) if, swap ;
: repeat, ( tag' tag -- ) again, then, ;

\ --- wrap and pio> -------------------------------------------------------
\ <pio init <wrap loop wrap> pio> name: the loop runs from <wrap to wrap>
\ and back; init runs once, from 0 (sm.go). Both marks may be left out:
\ the wrap is then 0 .. the last instruction.
: pio.ends ( -- )                 \ jumps to here go to the wrap target
  pio.here 0 ?do
    pio.cache i cells + dup @ ( a w )
    dup $E000 and 0= over $1F and pio.here = and
    if $FFE0 and pio.wb or swap ! else 2drop then
  loop ;
: <wrap ( -- ) pio.here to pio.wb ;                 \ the loop starts here
: wrap> ( -- ) pio.ends pio.here 1- to pio.wt ;     \ and ends here
: pio> ( "name" -- )              \ name ( -- prog ): count, bottom, top, side-set,
  pio.wt 0< if wrap> then         \ instructions, count, sources
  <builds pio.here dup , pio.wb , pio.wt ,
    pio.sn pio.so 8 lshift or pio.sp 9 lshift or ,
    0 ?do pio.cache i cells + @ , loop
    pio.here dup , 0 ?do i pio.slot count s, loop
  builds> does> ;
: pio.side ( prog -- x ) 3 cells + @ ;  \ side-set: bits, opt << 8, pindirs << 9
: pio.i ( prog i -- w ) 4 + cells + @ ;             \ instruction i

\ --- pio.see: listing with pioasm text, cycles and source ----------------
\ cyc = 1 + delay; stalls and how often a line runs depend on the path.
\ Side-set and delay share bits 12:8 (pio.ds). For the prompt only (prints).
: pio.o ( addr u -- ) pio.out pio.$+ ;
: pio.n ( u -- ) base @ >r decimal 0 <# #s #> pio.o r> base ! ;
: pio.field ( i addr w -- )       \ field i of a table of w-wide names
  rot over * rot + swap
  begin dup if 2dup + 1- c@ bl = else 0 then while 1- repeat pio.o ;
: pio.bits ( w -- n ) $1F and ?dup 0= if #32 then ;  \ 0 means 32
: pio.name ( rec -- ) cell+ @ xt>nfa count pio.o ;
: pio.say ( code off kind -- )    \ the newest name of that kind with code at off
  to pio.kd to pio.off pio.names
  begin dup while
    dup pio.kind pio.kd = if 2dup pio.off cells + @ = if nip pio.name exit then then
    @
  repeat 2drop s" ?" pio.o ;
: pio.opname ( code field -- ) 5 + 1 pio.say ;      \ operand in field 0-4
: pio.cname ( code -- ) 3 2 pio.say ;               \ jmp condition
\ name tables: n names, each w characters wide (lines stay under 96:
\ the console input buffer, refill_buf_size)
: pio.t.wait ( -- addr )  \ wait sources, 6 wide
  s" gpio  pin   irq   jmppin" drop ;
: pio.t.op ( -- addr )  \ mov operations, 3 wide
  s"    ~  :: ?  " drop ;
: pio.t.irq ( -- addr )  \ irq index modes, 5 wide
  s"       prev rel  next" drop ;
\ one decoder for each opcode
: pio.d.jmp ( w -- )
  s" jmp " pio.o
  dup 5 rshift 7 and ?dup if
    pio.cname s" , " pio.o
  then $1F and pio.n ;
: pio.d.wait ( w -- )
  s" wait " pio.o dup 7 rshift 1 and pio.n s"  " pio.o
  dup 5 rshift 3 and pio.t.wait 6 pio.field s"  " pio.o
  dup 5 rshift 3 and 2 = if       \ irq: index 0-7 and its mode
    dup 7 and pio.n 3 rshift 3 and pio.t.irq 5 pio.field exit then
  $1F and pio.n ;
: pio.d.in ( w -- )
  s" in " pio.o
  dup 5 rshift 7 and 2 pio.opname
  s" , " pio.o pio.bits pio.n ;
: pio.d.out ( w -- )
  s" out " pio.o
  dup 5 rshift 7 and 1 pio.opname
  s" , " pio.o pio.bits pio.n ;
: pio.d.fifo ( w -- )             \ RP2350: mov to / from the RX FIFO
  dup $80 and if s" mov osr, rxfifo[" else s" mov rxfifo[" then pio.o
  dup 8 and if dup 3 and pio.n else s" y" pio.o then
  $80 and if s" ]" else s" ], isr" then pio.o ;
: pio.d.pp ( w -- )               \ push / pull
  dup $10 and if pio.d.fifo exit then
  dup $80 and if s" pull" else s" push" then pio.o
  dup $40 and if dup $80 and if s"  ifempty" else s"  iffull" then pio.o then
  $20 and if s"  block" else s"  noblock" then pio.o ;
: pio.d.mov ( w -- )
  dup $E0FF and $A042 = if drop s" nop" pio.o exit then  \ mov y, y
  s" mov " pio.o
  dup 5 rshift 7 and 3 pio.opname
  s" , " pio.o
  dup 3 rshift 3 and pio.t.op 3 pio.field
  7 and 4 pio.opname ;
: pio.d.irq ( w -- )              \ RP2350: bits 4:3 prev / rel / next
  s" irq " pio.o
  dup $40 and if s" clear " else dup $20 and if s" wait " else s" set " then then pio.o
  dup 7 and pio.n
  3 rshift 3 and pio.t.irq 5 pio.field ;
: pio.d.set ( w -- )
  s" set " pio.o
  dup 5 rshift 7 and 0 pio.opname
  s" , " pio.o $1F and pio.n ;
\ side-set and delay, then the whole instruction
: pio.see.sc ( -- n ) pio.ds $FF and pio.ds 8 rshift 1 and + ;
: pio.dly ( w -- d ) 8 rshift $1F and 1 5 pio.see.sc - lshift 1- and ;
: pio.sd ( w -- )                 \ side v of w into pio.out, if it has one
  pio.ds $FF and 0= if drop exit then
  pio.ds $100 and if dup $1000 and 0= if drop exit then then
  8 rshift $1F and 5 pio.see.sc - rshift 1 pio.ds $FF and lshift 1- and
  s"  side " pio.o pio.n ;
: pio.decode ( w -- )             \ pioasm text of w into pio.out
  0 pio.out c!
  dup #13 rshift
  case
    0 of dup pio.d.jmp endof
    1 of dup pio.d.wait endof
    2 of dup pio.d.in endof
    3 of dup pio.d.out endof
    4 of dup pio.d.pp endof
    5 of dup pio.d.mov endof
    6 of dup pio.d.irq endof
    7 of dup pio.d.set endof
  endcase
  dup pio.sd pio.dly ?dup if s"  [" pio.o pio.n s" ]" pio.o then ;
: (pio.see) ( prog -- )           \ listing: addr word cycles instruction source
  dup @ >r dup pio.side to pio.ds
  cr r@ . ." instructions, wrap " dup cell+ @ . ." .. " dup 2 cells + @ .
  pio.ds $FF and if
    ." side-set " pio.ds $FF and . pio.ds $100 and if ." opt " then
    pio.ds $200 and if ." pindirs " then
  then
  cr ." addr  word  cyc  instruction             source"
  dup r@ 4 + cells + dup @ r@ = if cell+ else drop 0 then ( prog t )
  r@ 0 ?do
    over cell+ @ i = if cr #17 spaces ." <wrap" then
    cr i 4 u.r
    over i pio.i ( prog t w )
    base @ >r hex 2 spaces dup 0 <# # # # # #> type r> base !
    dup pio.dly 1+ 5 u.r 2 spaces
    pio.decode pio.out count dup >r type #24 r> - 1 max spaces
    dup if dup count type dup c@ 1+ + aligned then
    over 2 cells + @ i = if cr #17 spaces ." wrap>" then
  loop 2drop r> drop ;
\ The name is not run to find out: words made by pio> have its does> part in
\ their code field. pio.any is one to compare with.
<pio nop, pio> pio.any
: pio.prog? ( xt -- f ) @ ['] pio.any @ = ;
: pio.see ( "name" -- )           \ list the program name
  ' dup pio.prog? 0= if drop ." not a PIO program" cr exit then execute (pio.see) ;

\ --- state machine registers ---------------------------------------------
\ n is 0-11, PIO0 SM0-3, PIO1 SM0-3, PIO2 SM0-3
: sm.pio ( n -- base )            \ the block's registers; CTRL at +0
  dup #11 u> if #-24 throw then
  2 rshift #20 lshift $50200000 + ;
: sm.bit ( n -- mask ) 3 and 1 swap lshift ;     \ the SM's bit in CTRL, FSTAT
: sm ( n -- addr )                \ the SM's registers: CLKDIV at +0
  dup sm.pio swap 3 and $18 * + $C8 + ;
: sm.bits! ( x mask addr -- )     \ write just the bits in mask
  >r r@ @ swap invert and or r> ! ;
: sm.on ( n -- )                  \ the block out of reset; harmless if it is out
  2 rshift #11 + 1 swap lshift
  dup resets $3000 + !            \ RESET bit, clear alias
  begin dup resets 8 + @ and until drop ;           \ wait for RESET_DONE

\ clock
: sm.div! ( int frac n -- ) >r 8 lshift swap #16 lshift or r> sm ! ;
: sm.hz! ( hz n -- )              \ SM clock: clk.sys / 65536 .. clk.sys, in 1/256 steps
  >r dup #16 clk.sys 1+ within 0= if #-24 throw then
  clk.sys #256 um* rot um/mod nip
  dup $FFFFFF u> if #-24 throw then
  8 lshift r> sm ! ;
: sm.khz! ( khz n -- ) >r #1000 * r> sm.hz! ;
: sm.mhz! ( mhz n -- ) >r #1000000 * r> sm.hz! ;
: sm.hz@ ( n -- hz )              \ the clock the divider gives (rounded down)
  sm @ 8 rshift dup $100 < if $1000000 + then       \ int 0 means 65536
  >r clk.sys #256 um* r> um/mod nip ;

\ program counter, wrap, side-set, instruction memory
: sm.pc ( n -- pc ) sm $C + @ ;
: sm.exec ( instr n -- ) sm $10 + ! ;               \ run it now
: sm.wrap! ( bottom top n -- )    \ loop from top back to bottom
  >r #12 lshift swap 7 lshift or $1FF80 r> sm 4 + sm.bits! ;
: sm.side! ( side n -- )          \ side-set count, opt and pindirs from a program
  >r dup $FF and over 8 rshift 1 and + #29 lshift $E0000000 r@ sm $14 + sm.bits!
  dup 8 rshift 1 and #30 lshift swap 9 rshift 1 and #29 lshift or
  $60000000 r> sm 4 + sm.bits! ;
: sm.instr! ( instr i n -- ) sm.pio $48 + swap cells + ! ;   \ INSTR_MEMi

\ shift and autopull / autopush; < shifts left, > shifts right; 32 bits is 0
: sm.autopull< ( bits n -- )
  >r $1F and #25 lshift $20000 or $3E0A0000 r> sm 8 + sm.bits! ;
: sm.autopull> ( bits n -- )
  >r $1F and #25 lshift $A0000 or $3E0A0000 r> sm 8 + sm.bits! ;
: sm.autopush< ( bits n -- )
  >r $1F and #20 lshift $10000 or $1F50000 r> sm 8 + sm.bits! ;
: sm.autopush> ( bits n -- )
  >r $1F and #20 lshift $50000 or $1F50000 r> sm 8 + sm.bits! ;

\ FIFO join and flush
: sm.join! ( x n -- ) >r $C000C000 r> sm 8 + sm.bits! ;   \ 0: none; flushes
: sm.fifo0 ( n -- )               \ empty both FIFOs: toggling FJOIN_RX flushes them
  sm 8 + dup @ dup $80000000 xor 2 pick ! swap ! ;

\ settings: status (mov x, status), sticky and inline out enable
: sm.status! ( sel level n -- )   \ sel 0: TX level < level, 1: RX level <
  >r swap 5 lshift or $7F r> sm 4 + sm.bits! ;      \ level, 2: IRQ flag level
: sm.sticky! ( f n -- ) >r 0<> $20000 and $20000 r> sm 4 + sm.bits! ;
: sm.outen! ( bit f n -- )        \ inline out enable: OUT data bit enables output
  >r 0<> $40000 and swap #19 lshift or $FC0000 r> sm 4 + sm.bits! ;

\ --- pins ----------------------------------------------------------------
\ pins: set, out, in, side-set, jmp; directions by exec (set pindirs, up to
\ 5 pins at a time, with PINCTRL changed for it and put back)
: sm.setpins! ( base count n -- ) \ the pins written by set pins / pindirs
  >r #26 lshift swap 5 lshift or $1C0003E0 r> sm $14 + sm.bits! ;
: sm.outpins! ( base count n -- ) >r #20 lshift or $3F0001F r> sm $14 + sm.bits! ;
: sm.inbase! ( base n -- ) >r #15 lshift $F8000 r> sm $14 + sm.bits! ;
: sm.sidepins! ( base n -- ) >r #10 lshift $7C00 r> sm $14 + sm.bits! ;
: sm.jmppin! ( pin n -- ) >r #24 lshift $1F000000 r> sm 4 + sm.bits! ;
: sm.>pio ( pin n -- ) 2 rshift 6 + >r gp r> pin.func ;     \ PIO0-2 are 6-8
: sm.pins ( pin n -- )            \ set pins base (one pin); pin to the block
  2dup sm.>pio >r 1 r> sm.setpins! ;
: sm.setall ( base count n -- )   \ exec pio.dm on count pins from base
  >r r@ sm $14 + @ rot rot        ( pinctrl base count )
  begin dup 0> while
    2dup 5 min r@ sm.setpins! pio.dm r@ sm.exec
    5 - swap 5 + swap
  repeat 2drop
  r> sm $14 + ! ;
: sm.dirs! ( base count f n -- )  \ directions of count pins; f: outputs
  >r if $E09F else $E080 then to pio.dm r> sm.setall ;    \ set pindirs, 31 / 0
: sm.levels! ( base count f n -- ) \ output levels of count pins; f: high
  >r if $E01F else $E000 then to pio.dm r> sm.setall ;    \ set pins, 31 / 0

\ --- load and go ---------------------------------------------------------
\ load offsets: a program can go anywhere in its block's 32 slots; its
\ jumps and wrap move with it. Each SM keeps its origin and length
\ (sm.org); a load is refused (-24, nothing changed) when its slots meet
\ the program of another enabled SM of the block.
: sm.start ( n -- ) dup sm.bit swap sm.pio $2000 + ! ;       \ CTRL set alias
: sm.stop ( n -- ) dup sm.bit swap sm.pio $3000 + ! ;        \ CTRL clear alias
: sm.restart ( n -- ) dup sm.bit 4 lshift swap sm.pio $2000 + ! ;
: sm.on? ( n -- f ) dup sm.pio @ swap sm.bit and 0<> ;
: sm.busy? ( n -- f )             \ another SM of n's block enabled?
  dup sm.pio @ $F and swap sm.bit invert and 0<> ;
: sm.org ( n -- addr ) cells sm.orgs + ;
: sm.meets? ( m -- f )            \ SM m's program in pio.lo .. pio.hi?
  sm.org @ dup $FF and swap 8 rshift over + 1-        ( lo' hi' )
  pio.lo < 0= swap pio.hi > 0= and ;
: sm.clash? ( n -- f )            \ another enabled SM of n's block in the slots?
  0 4 0 do
    over -4 and i +
    dup 3 pick <> over sm.on? and if sm.meets? or else drop then
  loop nip ;
: pio.reloc ( w -- w' ) dup $E000 and 0= if pio.at + then ;   \ a jmp moves
: sm.load@ ( prog n off -- )      \ stop n, the program at off, the wrap moved
  to pio.at over @ pio.at + #32 > if #-24 throw then
  pio.at to pio.lo over @ pio.at + 1- to pio.hi
  dup sm.on dup sm.clash? if #-24 throw then
  dup sm.stop dup sm.fifo0
  over @ 0 ?do over i pio.i pio.reloc i pio.at + 2 pick sm.instr! loop
  over @ 8 lshift pio.at or over sm.org !
  >r dup cell+ @ pio.at + over 2 cells + @ pio.at + r@ sm.wrap!
  pio.side r> sm.side! ;
: sm.load ( prog n -- ) 0 sm.load@ ;                \ at 0
: sm.entry ( n -- ) dup sm.org @ $FF and swap sm.exec ;   \ jmp origin
: sm.go ( n -- )                  \ restart, jmp to its origin, enable
  dup sm.restart dup sm.entry sm.start ;
: sm.gos ( mask n -- )            \ the SMs in mask (bit i: SM i of n's block):
  -4 and to pio.at                \ restart, jmp to origin, then enabled and
  4 0 do                          \ their clocks restarted in one write
    dup 1 i lshift and if pio.at i + dup sm.restart sm.entry then
  loop dup 8 lshift or pio.at sm.pio $2000 + ! ;

\ --- FIFOs, IRQ flags and state ------------------------------------------
: sm.wait ( mask base -- mask base ) \ in a FIFO wait: throw -24 if the SM is
  over dup 8 rshift or dup #16 rshift or $F and  \ stopped (it would wait for ever),
  over @ and 0= if #-24 throw then pause ;       \ else pause
: >sm ( x n -- )                  \ to the SM's TX FIFO; wait while it is full
  dup sm.bit #16 lshift over sm.pio
  begin 2dup 4 + @ and while sm.wait repeat nip
  swap 3 and cells + $10 + ! ;
: sm> ( n -- x )                  \ from the SM's RX FIFO; wait while it is empty
  dup sm.bit 8 lshift over sm.pio
  begin 2dup 4 + @ and while sm.wait repeat nip
  swap 3 and cells + $20 + @ ;
: sm.txf ( n -- addr ) dup sm.pio swap 3 and cells + $10 + ;   \ TX FIFO register
: sm.rxf ( n -- addr ) sm.txf $10 + ;                          \ RX FIFO register
: sm.dreq ( n -- dreq ) dup 2 rshift 8 * swap 3 and + ;        \ its TX DREQ; RX + 4
: sm.slot ( idx n -- addr )       \ RX FIFO slot idx (join.put / join.get)
  dup sm.pio swap 3 and $10 * + swap cells + $128 + ;

\ the block's IRQ flags 0-7 (wait irq, irq,)
: sm.irq@ ( n -- x ) sm.pio $30 + @ ;
: sm.irq0 ( mask n -- ) sm.pio $30 + ! ;            \ clear (write 1s)
: sm.irq! ( mask n -- ) sm.pio $34 + ! ;            \ set (IRQ_FORCE)

\ state: FIFO levels, debug flags, and all of it for the prompt
: sm.level ( n -- rx tx )         \ words in the RX and TX FIFO (FLEVEL)
  dup sm.pio $C + @ swap 3 and 8 * rshift dup 4 rshift $F and swap $F and ;
: sm.flags ( n -- f )             \ FDEBUG: 1 RX stall, 2 RX underflow, 4 TX overflow,
  dup sm.pio 8 + @ swap 3 and rshift  \ 8 TX stall; cleared by sm.flags0
  dup 1 and over 7 rshift 2 and or over #14 rshift 4 and or swap #21 rshift 8 and or ;
: sm.flags0 ( n -- ) dup sm.bit $01010101 * swap sm.pio 8 + ! ;
: sm.? ( n -- )                   \ state of SM n: on, pc, FIFO levels, flags
  base @ >r decimal
  cr ." sm " dup . dup sm.pio @ over sm.bit and if ." on " else ." off " then
  ." pc " dup sm.pc . ." rx " dup sm.level swap . ." tx " .
  ." flags " sm.flags . r> base ! ;

\ --- examples ------------------------------------------------------------
\ toggle: a slow square wave on the SET pin
\ half period 32 + 32 + 32 * 32 = 1088 cycles, period 2176 cycles
<pio
  0 pins set,
  1 pindirs set,
<wrap
  1 pins set, #31 delay,
  #31 forx, #31 delay,
  next, #31 delay,
  0 pins set, #31 delay,
  #31 forx, #31 delay,
  next, #31 delay,
wrap>
pio> toggle

: toggle13 ( -- )                 \ GP13 at 3 Hz, PIO1 SM0
  toggle 4 sm.load
  #6528 4 sm.hz!                  \ 2176 cycles a period, 3 a second
  #13 4 sm.pins
  4 sm.go ;

\ ws2812: one bit per pass, the line is the SET pin; colours GRB in the
\ top 24 bits, shifted left, autopull at 24 bits. Cycles per bit:
\ 1: high 1+1+15+1 = 18, low 1+1+7+1 = 10; 0: high 1+1+8 = 10, low
\ 1+1+8+1+1 = 12 (the last else, jumps to the wrap target)
<pio
  0 pins set,
  1 pindirs set,
<wrap
  1 x out,                        \ next bit; stalls, line low, when no data
  1 pins set,
  x if,
    nop, #14 delay,
  else,
    nop, 7 delay,
  then,
  0 pins set,
  ~x if,
    nop, 7 delay,
  else,
    nop, 6 delay,
  then,
wrap>
pio> ws2812

0 constant ws.sm                  \ PIO0 SM0
: ws28 ( -- )                     \ ws2812 on GP28
  ws2812 ws.sm sm.load
  #22500 ws.sm sm.khz!            \ 44 ns a cycle
  #28 ws.sm sm.pins
  #24 ws.sm sm.autopull<          \ GRB in the top 24 bits
  ws.sm sm.go ;
: >ws ( grb -- ) 8 lshift ws.sm >sm ;               \ one LED, $GGRRBB

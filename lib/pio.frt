\ pio.frt: PIO on the Raspberry Pi Pico 2 (RP2350), the minimum to assemble
\ a program (set, out, jmp, nop, delay, forx, next, if, ...) and run it on
\ any state machine n, 0-11 (PIO0 SM0-3, PIO1 SM0-3, PIO2 SM0-3).
\ Same source on both cores.
\ Needs gpio.frt (lib/pico2-gpio.frt) for gp and pin.func.
\ Register offsets from the RP2040 / RP2350 PIO register map: to check
\ against the RP2350 datasheet (plan step P0).

$40020000 constant resets         \ RESETS; PIO0-2 are bits 11-13

\ --- assembler: <pio ... pio> name ----------------------------------------
\ A program is assembled in pio.cache (RAM), then pio> copies it into the
\ dictionary as name ( -- prog ): count, then the instructions.

#128 buffer: pio.cache            \ 32 instructions, one per cell
pio.cache value pio.dp            \ next free cell

\ source capture: the text that made each instruction, for pio.see.
\ Copied when the instruction is compiled (refill overwrites the line).
\ An instruction's text runs from the end of the previous one on the same
\ line (pio.mark) to the end of its word; modifiers (delay,) add theirs.
#1024 buffer: pio.text            \ 32 counted strings, up to 31 characters
#128 buffer: pio.line             \ copy of the source line seen last
0 value pio.llen                  \ its length
0 value pio.mark                  \ >in where the next text starts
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

: pio.here ( -- n ) pio.dp pio.cache - cell / ;     \ next PIO address, 0-31
: pio, ( instr -- )               \ append one instruction (and its source)
  pio.here #32 < 0= if #-8 throw then
  0 pio.here pio.slot c! pio.here pio.text+
  pio.dp ! pio.dp cell + to pio.dp ;

: <pio ( -- )                     \ start a program
  pio.cache to pio.dp pio.newline >in @ to pio.mark ;

\ operand tokens: $400 token, $200 operand, $100 test, $80 sense,
\ bits 6:4 jump condition, bits 3:0 operand id (pins 0 x 1 y 2 null 3 pindirs 4)
: pio.id ( tok -- id ) dup $600 and $600 <> if #-12 throw then $F and ;
: pio.code ( tok table -- code )  \ the operand's code in one instruction
  swap pio.id cells + @ dup 0< if #-12 throw then ;
\ ids:       pins  x  y null pindirs
create set.dest 0 , 1 , 2 , -1 , 4 ,
create out.dest 0 , 1 , 2 , 3 , 4 ,

: pins ( -- tok ) $600 ;
: x ( -- tok ) $711 ;
: y ( -- tok ) $732 ;
: pindirs ( -- tok ) $604 ;
: ~x ( -- tok ) $590 ;      \ test X = 0
: ~y ( -- tok ) $5B0 ;      \ test Y = 0
: set, ( n dest -- )              \ set dest, n (0-31)
  set.dest pio.code 5 lshift
  over $1F u> if #-24 throw then or $E000 or pio, ;
: delay, ( n -- )                 \ [n] on the last instruction, 0-31
  dup $1F u> if #-24 throw then
  8 lshift pio.dp cell - tuck @ or swap !
  pio.here 1- pio.text+ ;
\ counted loops: forx, / fory, leave the jmp that next, compiles, tagged
\ ($10000) so next, can tell it from other control flow
: forx, ( n -- tag ) x set, pio.here $40 or $10000 or ;  \ set x, n: n+1 passes
: fory, ( n -- tag ) y set, pio.here $80 or $10000 or ;  \ set y, n
: next, ( tag -- )                \ jmp x-- / jmp y-- back to after the set
  dup $10000 and 0= if #-22 throw then $FFFF and pio, ;

: out, ( n dest -- )              \ out dest, n (1-32 bits from the OSR)
  out.dest pio.code 5 lshift
  over 1 #33 within 0= if #-24 throw then
  swap $1F and or $6000 or pio, ;
: nop, ( -- ) $A042 pio, ;       \ mov y, y

\ jmp conditions, as pioasm names them; for jmp, only (if, takes x y ~x ~y)
: !x ( -- tok ) $410 ;            \ X is zero
: x-- ( -- tok ) $420 ;           \ X is not zero, then decrement X
: !y ( -- tok ) $430 ;            \ Y is zero
: y-- ( -- tok ) $440 ;           \ Y is not zero, then decrement Y
: x!=y ( -- tok ) $450 ;          \ X is not Y
: pin ( -- tok ) $460 ;           \ the jmp pin is high
: !osre ( -- tok ) $470 ;         \ the OSR is not empty
: jmp, ( addr [cond] -- )         \ jmp [cond,] addr (0-31)
  dup $400 and if
    dup $300 and if #-12 throw then $70 and 1 lshift
  else 0 then
  swap dup $1F u> if #-24 throw then or pio, ;

\ if, else, then,: a tag ($20000 + address of the jmp) on the data stack
: pio.skip ( tok -- cond )        \ the jmp condition that skips the body
  dup $100 and 0= if #-12 throw then
  dup 4 rshift 7 and
  swap $80 and 0= if exit then    \ x y x=y ...: the hardware has it
  dup 1 = if drop 2 exit then     \ ~x: jmp x-- (X is decremented)
  dup 3 = if drop 4 exit then     \ ~y: jmp y-- (Y is decremented)
  #-12 throw ;
: pio.resolve ( tag -- )          \ point the tagged jmp at the next address
  dup $20000 and 0= if #-22 throw then
  $1F and cells pio.cache + dup @ pio.here $1F and or swap ! ;
: if, ( tok -- tag ) pio.skip 5 lshift pio.here swap pio, $20000 or ;
: else, ( tag -- tag' ) pio.here $20000 or 0 pio, swap pio.resolve ;
: then, ( tag -- ) pio.resolve ;

: pio.ends ( -- )                 \ jumps to the end go to the wrap target, 0
  pio.here 0 ?do
    pio.cache i cells + dup @ ( a w )
    dup $E000 and 0= over $1F and pio.here = and
    if $FFE0 and swap ! else 2drop then
  loop ;
: pio> ( "name" -- )              \ name ( -- prog )
  pio.ends                        \ count, instructions, count, sources
  <builds pio.here dup , 0 ?do pio.cache i cells + @ , loop
    pio.here dup , 0 ?do i pio.slot count s, loop
  builds> does> ;

\ --- pio.see: listing with pioasm text, cycles and source --------------
\ cyc = 1 + delay; stalls and how often a line runs depend on the path.
\ No side-set yet: bits 12:8 are all delay. For the prompt only (prints).
#32 buffer: pio.out               \ one decoded instruction, counted
: pio.o ( addr u -- ) pio.out pio.$+ ;
: pio.n ( u -- ) base @ >r decimal 0 <# #s #> pio.o r> base ! ;
: pio.field ( i addr w -- )       \ field i of a table of w-wide names
  rot over * rot + swap
  begin dup if 2dup + 1- c@ bl = else 0 then while 1- repeat pio.o ;
: pio.bits ( w -- n ) $1F and ?dup 0= if #32 then ;  \ 0 means 32
\ name tables: n names, each w characters wide (lines stay under 96:
\ the console input buffer, refill_buf_size)
: pio.t.jmp ( -- addr )  \ jmp conditions, 5 wide
  s"      !x   x--  !y   y--  x!=y pin  !osre" drop ;
: pio.t.wait ( -- addr )  \ wait sources, 6 wide
  s" gpio  pin   irq   jmppin" drop ;
: pio.t.in ( -- addr )  \ in sources, 5 wide
  s" pins x    y    null ?    ?    isr  osr  " drop ;
: pio.t.out ( -- addr )  \ out destinations, 8 wide
  s" pins    x       y       null    pindirs pc      isr     exec    " drop ;
: pio.t.movd ( -- addr )  \ mov destinations, 8 wide
  s" pins    x       y       pindirs exec    pc      isr     osr     " drop ;
: pio.t.op ( -- addr )  \ mov operations, 3 wide
  s"    ~  :: ?  " drop ;
: pio.t.movs ( -- addr )  \ mov sources, 7 wide
  s" pins   x      y      null   ?      status isr    osr    " drop ;
: pio.t.irq ( -- addr )  \ irq index modes, 5 wide
  s"       prev rel  next" drop ;
: pio.t.set ( -- addr )  \ set destinations, 8 wide
  s" pins    x       y       ?       pindirs ?       ?       ?       " drop ;
: pio.d.jmp ( w -- )
  s" jmp " pio.o
  dup 5 rshift 7 and ?dup if
    pio.t.jmp 5 pio.field s" , " pio.o
  then $1F and pio.n ;
: pio.d.wait ( w -- )
  s" wait " pio.o dup 7 rshift 1 and pio.n s"  " pio.o
  dup 5 rshift 3 and pio.t.wait 6 pio.field
  s"  " pio.o $1F and pio.n ;
: pio.d.in ( w -- )
  s" in " pio.o
  dup 5 rshift 7 and pio.t.in 5 pio.field
  s" , " pio.o pio.bits pio.n ;
: pio.d.out ( w -- )
  s" out " pio.o
  dup 5 rshift 7 and pio.t.out 8 pio.field
  s" , " pio.o pio.bits pio.n ;
: pio.d.pp ( w -- )               \ push / pull
  dup $80 and if s" pull" else s" push" then pio.o
  dup $40 and if dup $80 and if s"  ifempty" else s"  iffull" then pio.o then
  $20 and if s"  block" else s"  noblock" then pio.o ;
: pio.d.mov ( w -- )
  dup $E0FF and $A042 = if drop s" nop" pio.o exit then  \ mov y, y
  s" mov " pio.o
  dup 5 rshift 7 and pio.t.movd 8 pio.field
  s" , " pio.o
  dup 3 rshift 3 and pio.t.op 3 pio.field
  7 and pio.t.movs 7 pio.field ;
: pio.d.irq ( w -- )              \ RP2350: bits 4:3 prev / rel / next
  s" irq " pio.o
  dup $40 and if s" clear " else dup $20 and if s" wait " else s" set " then then pio.o
  dup 7 and pio.n
  3 rshift 3 and pio.t.irq 5 pio.field ;
: pio.d.set ( w -- )
  s" set " pio.o
  dup 5 rshift 7 and pio.t.set 8 pio.field
  s" , " pio.o $1F and pio.n ;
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
  8 rshift $1F and ?dup if s"  [" pio.o pio.n s" ]" pio.o then ;
: pio.see ( prog -- )             \ listing: addr word cycles instruction source
  dup @ >r
  cr r@ . ." instructions, wrap 0 .. " r@ 1- .
  cr ." addr  word  cyc  instruction         source"
  dup r@ 1+ cells + dup @ r@ = if cell+ else drop 0 then ( prog t )
  r@ 0 ?do
    cr i 4 u.r
    over i 1+ cells + @ ( prog t w )
    base @ >r hex 2 spaces dup 0 <# # # # # #> type r> base !
    dup 8 rshift $1F and 1+ 5 u.r 2 spaces
    pio.decode pio.out count dup >r type #20 r> - 0 max spaces
    dup if dup count type dup c@ 1+ + aligned then
    over @ i 1+ = if ."   <- wrap to 0" then
  loop 2drop r> drop ;

\ --- state machines: n is 0-11, PIO0 SM0-3, PIO1 SM0-3, PIO2 SM0-3 -----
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

: sm.div! ( int frac n -- ) >r 8 lshift swap #16 lshift or r> sm ! ;
: sm.hz! ( hz n -- )              \ SM clock in Hz, from clk_sys 150 MHz
  >r #150000000 #256 um* rot um/mod nip
  dup $100 $1000000 within 0= if #-24 throw then
  8 lshift r> sm ! ;
: sm.wrap! ( bottom top n -- )    \ loop from top back to bottom
  >r #12 lshift swap 7 lshift or $1FF80 r> sm 4 + sm.bits! ;
: sm.pc ( n -- pc ) sm $C + @ ;
: sm.exec ( instr n -- ) sm $10 + ! ;               \ run it now
: sm.setpins! ( base count n -- ) \ the pins written by set pins / pindirs
  >r #26 lshift swap 5 lshift or $1C0003E0 r> sm $14 + sm.bits! ;

\ shift and autopull / autopush; < shifts left, > shifts right; 32 bits is 0
: sm.autopull< ( bits n -- )
  >r $1F and #25 lshift $20000 or $3E0A0000 r> sm 8 + sm.bits! ;
: sm.autopull> ( bits n -- )
  >r $1F and #25 lshift $A0000 or $3E0A0000 r> sm 8 + sm.bits! ;
: sm.autopush< ( bits n -- )
  >r $1F and #20 lshift $10000 or $1F50000 r> sm 8 + sm.bits! ;
: sm.autopush> ( bits n -- )
  >r $1F and #20 lshift $50000 or $1F50000 r> sm 8 + sm.bits! ;

: sm.start ( n -- ) dup sm.bit swap sm.pio $2000 + ! ;       \ CTRL set alias
: sm.stop ( n -- ) dup sm.bit swap sm.pio $3000 + ! ;        \ CTRL clear alias
: sm.restart ( n -- ) dup sm.bit 4 lshift swap sm.pio $2000 + ! ;

: >sm ( x n -- )                  \ to the SM's TX FIFO; wait while it is full
  dup sm.bit #16 lshift over sm.pio
  begin 2dup 4 + @ and while pause repeat nip
  swap 3 and cells + $10 + ! ;

: sm.instr! ( instr i n -- ) sm.pio $48 + swap cells + ! ;   \ INSTR_MEMi
: sm.load ( prog n -- )           \ instructions from 0, wrap over the program
  dup sm.on
  over @ 0 ?do over i 1+ cells + @ i 2 pick sm.instr! loop
  swap @ 1- 0 swap rot sm.wrap! ;

\ <exec ... n exec>: assemble, then run each instruction on SM n now
: <exec ( -- ) <pio ;
: exec> ( n -- ) pio.here 0 ?do pio.cache i cells + @ over sm.exec loop drop ;

: sm.>pio ( pin n -- ) 2 rshift 6 + >r gp r> pin.func ;     \ PIO0-2 are 6-8
: sm.outpin ( pin n -- )          \ set pins base; pin to the block, low, output
  2dup sm.>pio
  2dup >r 1 r> sm.setpins!
  nip <exec 0 pins set, 1 pindirs set, exec> ;
: sm.go ( n -- )                  \ restart, jmp 0, enable
  dup sm.restart
  <exec 0 jmp, dup exec>
  sm.start ;

\ toggle: a slow square wave on the SET pin
\ half period 32 + 32 + 32 * 32 = 1088 cycles, period 2176 cycles
<pio
  1 pins set, #31 delay,
  #31 forx, #31 delay,
  next, #31 delay,
  0 pins set, #31 delay,
  #31 forx, #31 delay,
  next, #31 delay,
pio> toggle

: toggle13 ( -- )                 \ GP13 at 3 Hz, PIO1 SM0
  4 sm.stop
  toggle 4 sm.load
  #6528 4 sm.hz!                  \ 2176 cycles a period, 3 a second
  #13 4 sm.outpin
  4 sm.go ;

\ ws2812: one bit per pass, the line is the SET pin; colours GRB in the
\ top 24 bits, shifted left, autopull at 24 bits. Cycles per bit:
\ 1: high 1+1+15+1 = 18, low 1+1+7+1 = 10; 0: high 1+1+8 = 10, low
\ 1+1+8+1+1 = 12 (the last else, jumps to the wrap target, 0)
<pio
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
pio> ws2812

0 constant ws.sm                  \ PIO0 SM0
: ws28 ( -- )                     \ ws2812 on GP28
  ws.sm sm.stop
  ws2812 ws.sm sm.load
  #22500000 ws.sm sm.hz!          \ 44 ns a cycle
  #28 ws.sm sm.outpin
  #24 ws.sm sm.autopull<          \ GRB in the top 24 bits
  ws.sm sm.go ;
: >ws ( grb -- ) 8 lshift ws.sm >sm ;               \ one LED, $GGRRBB

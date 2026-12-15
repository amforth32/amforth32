\ pico2-gpio.frt: GPIO words for the Raspberry Pi Pico 2 W (RP2350A, GP0-29)
\ Arm and RISC-V cores alike (SIO, IO_BANK0, PADS_BANK0 are the same), RAM or
\ flash (>flash fs.include pico2-gpio.frt >ram). No interrupts.
\ Registers: pico-sdk src/rp2350/hardware_regs (sio.h, io_bank0.h,
\ pads_bank0.h); newpico2.md stage G.
\
\ A pin is ( mask port ): a bit mask and the SIO base, as in unopin.forth.
\ The verbs take any mask, so a group of pins (rawpin:) is driven in one
\ store. On the RP2350A there is one port (pin.sio); the pair keeps the
\ unopin shape and the RP2350B's second bank possible.
\
\   #15 pin: led1        defines led1 ( -- mask port )
\   #14 gp               a pin without a name
\   led1 pin.>sio  led1 pin.w.set  led1 pin.high  led1 pin.toggle
\   show.pins            all pins at a glance
\
\ Pins in system use (UART0 GP0/1, CYW43439 GP23/24/25/29) throw -266
\ "pin in system use" on every word that changes a pin; reading is allowed.
\ pins.freed holds pins the user releases from that guard (0 after reset:
\ everything guarded), e.g. 3 pins.freed ! with the console on USB.

$d0000000 constant pin.sio      \ SIO: GPIO_IN +4, OUT_SET +$18, OUT_CLR +$20 ...
$40028000 constant pin.io       \ IO_BANK0: STATUS at 8n, CTRL at 8n+4
$40038000 constant pin.pads     \ PADS_BANK0: GPn at 4+4n
#30 constant pin.count          \ GP0-29
#-266 constant pin.esys          \ "pin in system use" (core EPINSYS)

\ --- the guard -------------------------------------------------------------

$23800003 constant pins.fixed   \ GP0 GP1 (UART0), GP23 GP24 GP25 GP29 (CYW43439)
variable pins.freed             \ pins released by the user (0: none)
: pins.system ( -- mask )  pins.fixed pins.freed @ invert and ;
: pin.sys? ( mask port -- mask port )  \ throw if mask holds a system pin
  over pins.system and if pin.esys throw then ;

\ --- naming pins ------------------------------------------------------------

: gp ( n -- mask port )  \ pin GPn
  dup 0 pin.count within 0= if #-24 throw then  1 swap lshift pin.sio ;
: pin: ( n "name" -- )  gp <builds , , does> 2@ ;          \ name ( -- mask port )
: rawpin: ( mask port "name" -- )  <builds , , does> 2@ ; \ a group of pins

\ --- verbs: one store to an atomic SIO register each --------------------------

: pin.high   ( mask port -- )  pin.sys? $18 + ! ;   \ GPIO_OUT_SET
: pin.low    ( mask port -- )  pin.sys? $20 + ! ;   \ GPIO_OUT_CLR
: pin.toggle ( mask port -- )  pin.sys? $28 + ! ;   \ GPIO_OUT_XOR
: pin.w.set  ( mask port -- )  pin.sys? $38 + ! ;   \ GPIO_OE_SET: output
: pin.r.set  ( mask port -- )  pin.sys? $40 + ! ;   \ GPIO_OE_CLR: input
: pin.high?  ( mask port -- f )  4 + @ over and = ;  \ all pins of mask high
: pin.low?   ( mask port -- f )  4 + @ and 0= ;      \ all pins of mask low
: pin@       ( mask port -- 0|1 )  4 + @ and 0<> negate ;  \ 0|1, not a flag
: port@      ( mask port -- n )  nip 4 + @ ;          \ GPIO_IN, all pins
\ reading needs the pad's input enabled (pin.+in, or pin.>sio); at reset IE = 0
\ RP2350 erratum E9: with the input enabled, the internal pull-down cannot
\ pull a pin that was high back to low (it stays near 2 V and reads 1; seen
\ on the board, GP14/GP15). Use an external pull-down, or pin.-in pin.+in
\ before reading; pull-ups are not affected.

\ --- per pin: pads and function select ----------------------------------------

: pin.pad    ( n -- addr )  cells cell+ pin.pads + ;
: pin.ctrl   ( n -- addr )  8 * cell+ pin.io + ;
: pin.status ( n -- addr )  8 * pin.io + ;

variable pin.xt   \ the word pin.each runs (not re-entrant)
: pin.each ( x mask port xt -- x )  \ xt ( x n -- x ) for every pin n of mask
  pin.xt !  drop
  pin.count 0 do  dup 1 and if  swap i pin.xt @ execute swap  then  1 rshift  loop
  drop ;

\ pad bits through the atomic aliases: +$2000 set, +$3000 clear
: (pad+) ( bits n -- bits )  over swap pin.pad $2000 + ! ;
: (pad-) ( bits n -- bits )  over swap pin.pad $3000 + ! ;
: pin.pad+ ( mask port bits -- )  >r pin.sys? r> -rot ['] (pad+) pin.each drop ;
: pin.pad- ( mask port bits -- )  >r pin.sys? r> -rot ['] (pad-) pin.each drop ;

: pin.+pullup   ( mask port -- )  2dup 4 pin.pad-  8 pin.pad+ ;  \ PUE on, PDE off
: pin.+pulldown ( mask port -- )  2dup 8 pin.pad-  4 pin.pad+ ;
: pin.-pulls    ( mask port -- )  $c pin.pad- ;
: pin.+schmitt  ( mask port -- )  2 pin.pad+ ;
: pin.-schmitt  ( mask port -- )  2 pin.pad- ;
: pin.+in       ( mask port -- )  $40 pin.pad+ ;   \ input enable
: pin.-in       ( mask port -- )  $40 pin.pad- ;
: pin.+fast     ( mask port -- )  1 pin.pad+ ;     \ fast slew
: pin.-fast     ( mask port -- )  1 pin.pad- ;
: pin.drive ( mask port 0..3 -- )  >r 2dup $30 pin.pad-  r> 3 and 4 lshift pin.pad+ ;
: pin.2mA  ( mask port -- )  0 pin.drive ;
: pin.4mA  ( mask port -- )  1 pin.drive ;
: pin.8mA  ( mask port -- )  2 pin.drive ;
: pin.12mA ( mask port -- )  3 pin.drive ;

\ function select: pad (input on, output not disabled), FUNCSEL with the
\ overrides normal, then clear the pad isolation (RP2350 order)
: (fsel) ( f n -- f )  over swap pin.ctrl ! ;
: pin.fsel ( mask port f -- )  >r pin.sys? r> -rot ['] (fsel) pin.each drop ;
: pin.connect ( mask port -- )  $100 pin.pad- ;    \ clear ISO
: pin.isolate ( mask port -- )  $100 pin.pad+ ;    \ set ISO
: pin.func ( mask port f -- )
  >r  2dup $40 pin.pad+  2dup $80 pin.pad-  2dup r> pin.fsel  pin.connect ;
: pin.>spi  ( mask port -- )  1 pin.func ;
: pin.>uart ( mask port -- )  2 pin.func ;
: pin.>i2c  ( mask port -- )  3 pin.func ;
: pin.>pwm  ( mask port -- )  4 pin.func ;
: pin.>sio  ( mask port -- )  5 pin.func ;
: pin.>pio0 ( mask port -- )  6 pin.func ;
: pin.>pio1 ( mask port -- )  7 pin.func ;
: pin.>pio2 ( mask port -- )  8 pin.func ;
: pin.>null ( mask port -- )  2dup pin.isolate  #31 pin.fsel ;  \ ISO, no function

\ --- looking at pins ------------------------------------------------------

\ name of function f on pin n (RP2350 function table: rules plus F0 / F9)
: pin.type4 ( i c-addr -- )  swap 4 * + 4 type ;   \ i-th 4-character field
: pin.f0 ( n -- )
  dup 4 < if ." jtag" drop exit then
  dup #12 #20 within if ." hstx" #12 - . exit then  drop ." -" ;
: pin.f9 ( n -- )
  case
    0 of ." xip_ss1" endof  8 of ." xip_ss1" endof  #19 of ." xip_ss1" endof
    1 of ." trace_clk" endof
    #12 of ." gpin0" endof  #20 of ." gpin0" endof
    #14 of ." gpin1" endof  #22 of ." gpin1" endof
    #13 of ." gpout0" endof  #21 of ." gpout0" endof
    #15 of ." gpout1" endof  #23 of ." gpout1" endof
    #24 of ." gpout2" endof  #25 of ." gpout3" endof
    dup 2 6 within if ." trace" dup 2 - . else ." -" then
  endcase ;
: pin.uart# ( n -- u )  4 + 8 / 1 and ;
: pin.fn. ( n f -- )  \ name of function f on pin n
  case
    0 of pin.f0 endof
    1 of ." spi" dup 8 / 1 and 0 u.r ." _" 3 and s" rx  ss_nsclktx  " drop pin.type4 endof
    2 of ." uart" dup pin.uart# 0 u.r ." _" 3 and s" tx  rx  cts rts " drop pin.type4 endof
    3 of ." i2c" dup 2/ 1 and 0 u.r 1 and if ." _scl" else ." _sda" then endof
    4 of ." pwm" dup 2/ 7 and 0 u.r 1 and if ." b" else ." a" then endof
    5 of drop ." sio" endof
    6 of drop ." pio0" endof
    7 of drop ." pio1" endof
    8 of drop ." pio2" endof
    9 of pin.f9 endof
    #10 of 3 mod s" ocd vbusven  " drop pin.type4 ." (usb)" endof
    #11 of dup 3 and 2 < if drop ." -" else
           ." uart" dup pin.uart# 0 u.r 1 and if ." _rx" else ." _tx" then then endof
    #31 of drop ." null" endof
    nip ." f" dup 0 u.r
  endcase ;

: .fns ( mask port -- )  \ the functions each pin of the mask can have
  drop pin.count 0 do
    dup 1 and if
      cr ." GP" i 2 u.r ."  "
      #12 0 do  j i pin.fn. space  loop
    then  1 rshift
  loop drop cr ;

\ one line per pin, from the pin's own registers (STATUS: what reaches the
\ pad, whatever the function); fixed columns under the show.pins header:
\ pin   oe out in | IE OD  drv PU PD ST F ISO | sys function
: pin.flag ( x bit c-addr u -- x )  2>r over and if 2r> type else 2r> nip spaces then space ;
: pin.padbits. ( x -- )   \ IE OD drive PU PD ST F ISO, each in its column
  $40 s" IE" pin.flag  $80 s" OD" pin.flag
  dup 4 rshift 3 and s"  2mA 4mA 8mA12mA" drop pin.type4 space
  8 s" PU" pin.flag  4 s" PD" pin.flag  2 s" ST" pin.flag  1 s" F" pin.flag
  $100 s" ISO" pin.flag  drop ;
: pin.line ( n -- )
  ." GP" dup 2 u.r 2 spaces
  dup pin.status @
  dup #13 rshift 1 and 2 u.r space  dup 9 rshift 1 and 3 u.r space  #17 rshift 1 and 2 u.r
  ."  | " dup pin.pad @ pin.padbits. ." | "
  1 over lshift pins.system and if ." sys " else 4 spaces then
  dup dup pin.ctrl @ $1f and pin.fn.
  pin.ctrl @ $3003f000 and if ."  (override)" then  cr ;
: pin.header ( -- )  ." pin   oe out in | IE OD  drv PU PD ST F ISO | sys function" cr ;
: pin.rule ( -- )  #72 0 do $2d emit loop cr ;   \ under the header, past any function
: (pin.line) ( x n -- x )  pin.line ;
: .pin ( mask port -- )  \ state of each pin of the mask
  cr pin.header pin.rule  0 -rot ['] (pin.line) pin.each drop ;
: show.pins ( -- )  \ state of all pins GP0-29
  cr pin.header pin.rule  pin.count 0 do i pin.line loop ;

\ --- short names (decision 82): the same words without pin. --------------

synonym high    pin.high
synonym low     pin.low
synonym toggle  pin.toggle
synonym w.set   pin.w.set
synonym r.set   pin.r.set
synonym high?   pin.high?
synonym low?    pin.low?
synonym +pullup   pin.+pullup
synonym +pulldown pin.+pulldown
synonym -pulls    pin.-pulls
synonym +schmitt  pin.+schmitt
synonym -schmitt  pin.-schmitt
synonym +in     pin.+in
synonym -in     pin.-in
synonym +fast   pin.+fast
synonym -fast   pin.-fast
synonym 2mA     pin.2mA
synonym 4mA     pin.4mA
synonym 8mA     pin.8mA
synonym 12mA    pin.12mA
synonym >spi    pin.>spi
synonym >uart   pin.>uart
synonym >i2c    pin.>i2c
synonym >pwm    pin.>pwm
synonym >sio    pin.>sio
synonym >pio0   pin.>pio0
synonym >pio1   pin.>pio1
synonym >pio2   pin.>pio2
synonym >null   pin.>null
synonym connect pin.connect
synonym isolate pin.isolate

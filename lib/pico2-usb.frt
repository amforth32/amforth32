\ SPDX-License-Identifier: GPL-3.0-only
\ pico2-usb.frt: USB device of the Pico 2 W (RP2350 USBCTRL), CDC ACM, polled
\ (no interrupts). Same source for RISC-V and Arm. Plan and names:
\ newpico2.md, stage S. Upload into the RAM dictionary with amforth-shell.
\ Lines under 90 chars.
\ Registers from the pico-sdk RP2350 headers (usb.h, usb_dpram.h, resets.h,
\ clocks.h); init order after TinyUSB (dcd_rp2040.c). The DPRAM is accessed
\ with c@ / c! for packet data and with @ / ! for the aligned control words.
\ usb.poll never pauses.
\ S0: enumeration, the standard requests on EP0.
\ S1: CDC requests (line coding, DTR / RTS), endpoints 81 / 02 / 82 enabled
\ by SET_CONFIGURATION.
\ S2: 256-byte rings, EP2 OUT / IN data, usb-key? usb-key usb-emit? usb-emit.
\ S3: the operator on UART and USB at once (usb.start / usb.stop), usb-task
\ (task 2) polls while the operator pauses; multi.

decimal

\ --- registers -----------------------------------------------------------

$50110000 constant usb.addr-endp   \ device address, bits 6:0
$50110040 constant usb.main-ctrl   \ CONTROLLER_EN 0, HOST_NDEVICE 1, PHY_ISO 2
$5011004c constant usb.sie-ctrl
$50110050 constant usb.sie-status  \ status bits: write 1 to clear
$50110058 constant usb.buff-status \ EPn IN bit 2n, OUT bit 2n+1: write 1 to clear
$50110068 constant usb.stall-arm   \ EP0 IN 0, EP0 OUT 1
$50110074 constant usb.muxing
$50110078 constant usb.pwr
$2000 constant usb.set             \ atomic alias offsets (set / clear bits)
$3000 constant usb.clr

$80000 constant usb.st-bus-reset   \ SIE_STATUS
$20000 constant usb.st-setup
$20000000 constant usb.sie-ep0-1buf  \ SIE_CTRL: BUFF_STATUS bit per EP0 buffer
$10000 constant usb.sie-pullup

$40020000 constant usb.resets      \ RESETS_RESET
$40020008 constant usb.reset-done
$10000000 constant usb.reset-bit   \ USBCTRL
$40010060 constant usb.clk-ctrl    \ CLK_USB_CTRL: ENABLE 11, AUXSRC 7:5 (0 PLL_USB)
$40010064 constant usb.clk-div     \ CLK_USB_DIV: INT 19:16

\ DPRAM: setup packet 0, buffer control EP0 IN $80 / OUT $84, EP0 buffer $100
$50100000 constant usb.dpram
$50100080 constant usb.ep0-in-bc
$50100084 constant usb.ep0-out-bc
$50100100 constant usb.ep0-buf
\ endpoint control EP1 IN $08, EP2 IN $10, EP2 OUT $14; buffer control EP1 IN
\ $88, EP2 IN $90, EP2 OUT $94; data buffers 64 bytes from $180
$50100008 constant usb.ep1-in-ctrl
$50100010 constant usb.ep2-in-ctrl
$50100014 constant usb.ep2-out-ctrl
$50100088 constant usb.ep1-in-bc
$50100090 constant usb.ep2-in-bc
$50100094 constant usb.ep2-out-bc
$180 constant usb.ep1-in-off
$1c0 constant usb.ep2-out-off
$200 constant usb.ep2-in-off
$a0000000 constant usb.ep-on       \ ENABLE, INTERRUPT_PER_BUFFER
2 #26 lshift constant usb.ep-bulk   \ endpoint type bits 27:26
3 #26 lshift constant usb.ep-intr
$8000 constant usb.bc-full
$2000 constant usb.bc-data1
$0800 constant usb.bc-stall
$0400 constant usb.bc-avail

\ --- state ---------------------------------------------------------------

variable usb.addr                  \ from SET_ADDRESS
variable usb.addr-pending          \ set the address after the status stage
variable usb.config                \ from SET_CONFIGURATION
variable usb.ep0.ptr               \ IN data stage: next byte
variable usb.ep0.left              \ bytes still to send
variable usb.ep0.pid               \ next IN packet DATA1?
variable usb.ep0.zlp               \ a zero-length packet ends the data stage
variable usb.ep0.data?             \ IN data stage running (status OUT follows)
variable usb.ep0.out-req           \ OUT data stage running for this request
variable usb.line-coding  cell allot \ CDC: baud (32), stop bits, parity, data bits
variable usb.lines                 \ CDC: DTR bit 0, RTS bit 1
variable usb.pkt 8 cell- allot             \ copy of the last setup packet
variable usb.str-buf #64 cell- allot        \ string descriptor, built on request

\ rings: in / out are free-running counters, index = counter and 255
#256 constant usb.ring#
variable usb.rx #256 cell- allot            \ received from the host (EP2 OUT)
variable usb.tx #256 cell- allot            \ to the host (EP2 IN)
variable usb.rx.in   variable usb.rx.out
variable usb.tx.in   variable usb.tx.out
variable usb.out.pid               \ EP2 OUT: next packet DATA1?
variable usb.out.armed             \ EP2 OUT buffer handed to the controller
variable usb.in.pid                \ EP2 IN: next packet DATA1?
variable usb.in.busy               \ EP2 IN packet not yet taken by the host
variable usb.in.zlp                \ last packet was 64 bytes: a ZLP ends it

variable usb.n.reset   variable usb.n.setup   variable usb.n.stall
variable usb.n.in      variable usb.n.out
variable usb.log #64 cells cell- allot      \ first 32 setup packets, 2 cells each
variable usb.log#

\ --- helpers -------------------------------------------------------------

: usb.bc! ( x a -- )  \ buffer control: other bits first, then AVAILABLE
  over usb.bc-avail invert and over !  ! ;
: usb>dp ( src dst n -- )  \ copy n bytes bytewise (DPRAM)
  0 ?do over i + c@ over i + c! loop 2drop ;
: usb.sb ( i -- c )  usb.pkt + c@ ;            \ setup packet byte
: usb.sh ( i -- u )  dup usb.sb swap 1+ usb.sb 8 lshift or ;  \ 16 bit LE
: usb.rtype ( -- c )  0 usb.sb ;
: usb.req ( -- c )  1 usb.sb ;
: usb.wvalue ( -- u )  2 usb.sh ;
: usb.windex ( -- u )  4 usb.sh ;
: usb.wlength ( -- u )  6 usb.sh ;

\ --- EP0 -----------------------------------------------------------------

: usb.ep0.pid> ( -- x )  \ PID bits of the next IN packet, toggled
  usb.ep0.pid @ dup 0= usb.ep0.pid !  if usb.bc-data1 else 0 then ;
: usb.ep0.in ( n -- )  \ send the n bytes in the EP0 buffer
  usb.bc-full or usb.ep0.pid> or usb.bc-avail or usb.ep0-in-bc usb.bc!
  1 usb.n.in +! ;
: usb.ep0.packet ( -- )  \ next packet of the IN data stage
  usb.ep0.left @ #64 min >r
  usb.ep0.ptr @ usb.ep0-buf r@ usb>dp
  r@ usb.ep0.ptr +!  r@ negate usb.ep0.left +!  r> usb.ep0.in ;
: usb.send ( addr len -- )  \ IN data stage, cut to wLength
  usb.wlength min
  dup usb.wlength <  over #63 and 0= and  over 0<> and  usb.ep0.zlp !
  usb.ep0.left !  usb.ep0.ptr !  true usb.ep0.data? !  1 usb.ep0.pid !
  usb.ep0.packet ;
: usb.status-in ( -- )  \ zero-length status stage IN
  false usb.ep0.data? !  0 usb.ep0.left !  false usb.ep0.zlp !
  1 usb.ep0.pid !  0 usb.ep0.in ;
: usb.status-out ( -- )  \ accept the host's zero-length status OUT
  #64 usb.bc-data1 or usb.bc-avail or usb.ep0-out-bc usb.bc! ;
: usb.stall ( -- )  \ refuse the request
  3 usb.stall-arm !  usb.bc-stall usb.ep0-in-bc !  usb.bc-stall usb.ep0-out-bc !
  1 usb.n.stall +! ;

\ --- descriptors ---------------------------------------------------------

\ device: USB 2.0, class EF/02/01 (IAD), EP0 64, pid.codes 1209:0001
create usb.dev-desc
  #18 c, 1 c, $00 c, $02 c, $EF c, $02 c, $01 c, #64 c,
  $09 c, $12 c, $01 c, $00 c, $00 c, $01 c, 1 c, 2 c, 3 c, 1 c,

\ configuration: CDC ACM, IAD, interface 0 (comm, notification EP 81),
\ interface 1 (data, bulk EP 02 out / 82 in, 64 bytes); 75 bytes
create usb.cfg-desc
  9 c, 2 c, #75 c, 0 c, 2 c, 1 c, 0 c, $80 c, #50 c,
  8 c, $0B c, 0 c, 2 c, 2 c, 2 c, 0 c, 0 c,
  9 c, 4 c, 0 c, 0 c, 1 c, 2 c, 2 c, 0 c, 0 c,
  5 c, $24 c, 0 c, $10 c, $01 c,
  5 c, $24 c, 1 c, 0 c, 1 c,
  4 c, $24 c, 2 c, 2 c,
  5 c, $24 c, 6 c, 0 c, 1 c,
  7 c, 5 c, $81 c, 3 c, 8 c, 0 c, #16 c,
  9 c, 4 c, 1 c, 0 c, 2 c, $0A c, 0 c, 0 c, 0 c,
  7 c, 5 c, $02 c, 2 c, #64 c, 0 c, 0 c,
  7 c, 5 c, $82 c, 2 c, #64 c, 0 c, 0 c,

create usb.lang  4 c, 3 c, $09 c, $04 c,       \ string 0: English (US)

: usb.str ( c-addr u -- addr len )  \ ASCII as a string descriptor
  #31 min  dup 2* 2 + dup usb.str-buf c!  3 usb.str-buf 1+ c!  >r
  0 ?do dup i + c@ usb.str-buf 2 + i 2* + dup >r c! 0 r> 1+ c! loop
  drop usb.str-buf r> ;

: usb.get-string ( index -- )
  case
    0 of usb.lang 4 usb.send endof
    1 of s" AmForth" usb.str usb.send endof
    2 of s" AmForth Pico 2 W" usb.str usb.send endof
    3 of s" 0001" usb.str usb.send endof
    usb.stall
  endcase ;
: usb.get-descriptor ( -- )
  usb.wvalue dup 8 rshift
  case
    1 of drop usb.dev-desc #18 usb.send endof
    2 of drop usb.cfg-desc #75 usb.send endof
    3 of $ff and usb.get-string endof
    nip usb.stall
  endcase ;

\ --- requests ------------------------------------------------------------

: usb.endpoints ( -- )  \ enable EP1 IN (interrupt), EP2 OUT / IN (bulk)
  usb.ep-on usb.ep-intr or usb.ep1-in-off or usb.ep1-in-ctrl !
  usb.ep-on usb.ep-bulk or usb.ep2-out-off or usb.ep2-out-ctrl !
  usb.ep-on usb.ep-bulk or usb.ep2-in-off or usb.ep2-in-ctrl ! ;
: usb.endpoints-off ( -- )  \ as after a bus reset
  0 usb.ep1-in-ctrl !  0 usb.ep2-in-ctrl !  0 usb.ep2-out-ctrl !
  0 usb.ep1-in-bc !  0 usb.ep2-in-bc !  0 usb.ep2-out-bc ! ;
: usb.data0 ( -- )  \ EP2 back to DATA0, nothing armed or in flight
  0 usb.out.pid !  false usb.out.armed !
  0 usb.in.pid !  false usb.in.busy !  false usb.in.zlp ! ;

: usb.standard ( -- )
  usb.req
  case
    6 of usb.get-descriptor endof
    5 of usb.wvalue $7f and usb.addr !  true usb.addr-pending !
         usb.status-in endof
    9 of usb.wvalue $ff and dup usb.config !
         if usb.endpoints else usb.endpoints-off then  usb.data0
         usb.status-in endof
    8 of usb.config 1 usb.send endof
    0 of 0 usb.str-buf !  usb.str-buf 2 usb.send endof     \ GET_STATUS
    1 of usb.status-in endof                               \ CLEAR_FEATURE
    3 of usb.status-in endof                               \ SET_FEATURE
    #11 of usb.status-in endof                              \ SET_INTERFACE
    #10 of 0 usb.str-buf !  usb.str-buf 1 usb.send endof    \ GET_INTERFACE
    usb.stall
  endcase ;

: usb.out-data ( -- )  \ OUT data stage: receive up to 64 bytes on EP0
  usb.req usb.ep0.out-req !
  #64 usb.bc-data1 or usb.bc-avail or usb.ep0-out-bc usb.bc! ;
: usb.class ( -- )  \ CDC ACM requests (interface 0)
  usb.req
  case
    $20 of usb.out-data endof                              \ SET_LINE_CODING
    $21 of usb.line-coding 7 usb.send endof                \ GET_LINE_CODING
    $22 of usb.wvalue 3 and usb.lines !  usb.status-in endof  \ SET_CONTROL_LINE_STATE
    $23 of usb.status-in endof                             \ SEND_BREAK
    usb.stall
  endcase ;
: usb.ep0-out-done ( -- )  \ OUT data stage complete: take the data, status IN
  usb.ep0.out-req @ 0= if exit then
  usb.ep0.out-req @ $20 = if usb.ep0-buf usb.line-coding 7 usb>dp then
  0 usb.ep0.out-req !  usb.status-in ;

: usb.log-it ( -- )  \ keep the first 32 setup packets
  usb.log# @ dup #32 < if
    2* cells usb.log +
    usb.rtype usb.req 8 lshift or usb.wvalue #16 lshift or over !
    usb.windex usb.wlength #16 lshift or swap cell+ !
  else drop then
  1 usb.log# +! ;

: usb.setup ( -- )  \ a setup packet arrived
  usb.st-setup usb.sie-status !
  usb.dpram usb.pkt 8 usb>dp
  1 usb.n.setup +!  usb.log-it
  0 usb.stall-arm !  0 usb.ep0.out-req !
  usb.rtype $60 and
  case
    $00 of usb.standard endof
    $20 of usb.class endof
    usb.stall
  endcase ;

: usb.ep0-in-done ( -- )
  usb.addr-pending @ if
    usb.addr @ usb.addr-endp !  false usb.addr-pending ! exit then
  usb.ep0.left @ if usb.ep0.packet exit then
  usb.ep0.zlp @ if false usb.ep0.zlp !  0 usb.ep0.in exit then
  usb.ep0.data? @ if false usb.ep0.data? !  usb.status-out then ;

\ --- EP2 data ------------------------------------------------------------

: usb.rx# ( -- n )  usb.rx.in @ usb.rx.out @ - ;   \ bytes in the rings
: usb.tx# ( -- n )  usb.tx.in @ usb.tx.out @ - ;
: usb.pid ( var -- x )  \ PID bits from a toggle variable, toggled
  dup @ dup 0= rot !  if usb.bc-data1 else 0 then ;

: usb.out-arm ( -- )  \ hand EP2 OUT to the controller if 64 bytes are free
  usb.config @ 0=  usb.out.armed @ or  if exit then
  usb.ring# usb.rx# - #64 < if exit then
  #64 usb.out.pid usb.pid or usb.bc-avail or usb.ep2-out-bc usb.bc!
  true usb.out.armed ! ;
: usb.out-done ( -- )  \ EP2 OUT packet received: into the rx ring
  usb.ep2-out-bc @ $3ff and
  0 ?do
    usb.dpram usb.ep2-out-off + i + c@  usb.rx.in @ $ff and usb.rx + c!
    1 usb.rx.in +!
  loop
  false usb.out.armed ! ;
: usb.in-send ( -- )  \ next EP2 IN packet from the tx ring, or a ZLP
  usb.config @ 0=  usb.in.busy @ or  if exit then
  usb.tx# #64 min  dup 0= if
    drop  usb.in.zlp @ 0= if exit then  false usb.in.zlp !  0
  else
    dup 0 ?do
      usb.tx.out @ $ff and usb.tx + c@  usb.dpram usb.ep2-in-off + i + c!
      1 usb.tx.out +!
    loop
    dup #64 = usb.in.zlp !
  then
  usb.bc-full or usb.in.pid usb.pid or usb.bc-avail or usb.ep2-in-bc usb.bc!
  true usb.in.busy ! ;

: usb.buffs ( x -- )  \ handle BUFF_STATUS bits
  dup 1 and if 1 usb.buff-status !  usb.ep0-in-done then
  dup 2 and if 2 usb.buff-status !  1 usb.n.out +!  usb.ep0-out-done then
  dup $10 and if $10 usb.buff-status !  false usb.in.busy ! then
  dup $20 and if $20 usb.buff-status !  usb.out-done then
  $33 invert and ?dup if usb.buff-status ! then ;

: usb.state0 ( -- )  \ state after a bus reset
  false usb.addr-pending !  0 usb.config !  false usb.ep0.data? !
  0 usb.ep0.left !  false usb.ep0.zlp !  0 usb.ep0.out-req !  0 usb.lines !
  usb.endpoints-off  usb.data0
  0 usb.rx.in !  0 usb.rx.out !  0 usb.tx.in !  0 usb.tx.out ! ;
: usb.bus-reset ( -- )
  usb.st-bus-reset usb.sie-status !  0 usb.addr-endp !  usb.state0
  1 usb.n.reset +! ;

: usb.poll ( -- )  \ service the controller; never pauses
  usb.sie-status @
  dup usb.st-bus-reset and if usb.bus-reset then
  usb.buff-status @ ?dup if usb.buffs then
  usb.st-setup and if usb.setup then
  usb.out-arm  usb.in-send ;

\ --- operator words ------------------------------------------------------

: usb.terminal? ( -- f )  \ configured and a terminal open (DTR)
  usb.config @ 0<>  usb.lines @ 1 and 0<> and ;
: usb-key? ( -- f )  usb.poll usb.rx# 0<> ;
: usb-key ( -- c )  \ pause until a character is there
  begin usb-key? 0= while pause repeat
  usb.rx.out @ $ff and usb.rx + c@  1 usb.rx.out +! ;
: usb-emit? ( -- f )  usb.poll usb.tx# usb.ring# < ;
: usb-emit ( c -- )  \ pause while the ring is full; dropped without a terminal
  begin usb.terminal? 0= if drop exit then usb-emit? 0= while pause repeat
  usb.tx.in @ $ff and usb.tx + c!  1 usb.tx.in +! ;

\ --- operator on UART and USB at once ------------------------------------

variable usb.s-key?   variable usb.s-key    \ the actions before usb.start
variable usb.s-emit?  variable usb.s-emit
: usb.op-key? ( -- f )  usb.s-key? @ execute  usb-key? or ;
: usb.op-key ( -- c )  \ from whichever side has a character
  begin
    usb.s-key? @ execute if usb.s-key @ execute exit then
    usb-key? if usb-key exit then
    pause
  again ;
: usb.op-emit? ( -- f )  usb.s-emit? @ execute ;
: usb.op-emit ( c -- )  dup usb.s-emit @ execute  usb-emit ;


\ --- start / stop --------------------------------------------------------

: usb.up? ( -- f )  \ controller out of reset
  usb.reset-done @ usb.reset-bit and 0<> ;
: usb.off ( -- )  \ pull-up off: the host sees a detach
  usb.up? if usb.sie-pullup usb.sie-ctrl usb.clr + !  5 ms then ;
: usb.clock ( -- )  \ clk_usb 48 MHz from PLL_USB
  0 usb.clk-ctrl !  1 #16 lshift usb.clk-div !  $800 usb.clk-ctrl ! ;
: usb.reset ( -- )  \ USBCTRL through reset
  usb.reset-bit usb.resets usb.set + !
  usb.reset-bit usb.resets usb.clr + !
  begin usb.up? until ;
: usb.init ( -- )  \ device mode, VBUS forced, EP0, pull-up on
  usb.off  usb.clock  usb.reset
  #1024 0 do 0 usb.dpram i cells + ! loop
  $09 usb.muxing !             \ TO_PHY SOFTCON
  $0c usb.pwr !                \ VBUS_DETECT, VBUS_DETECT_OVERRIDE_EN
  1 usb.main-ctrl !            \ controller on, device, PHY isolation off
  usb.sie-ep0-1buf usb.sie-ctrl !
  usb.state0  0 usb.log# !  0 usb.line-coding !  0 usb.line-coding cell+ !
  0 usb.n.reset !  0 usb.n.setup !  0 usb.n.stall !  0 usb.n.in !  0 usb.n.out !
  usb.sie-pullup usb.sie-ctrl usb.set + ! ;

\ --- test ----------------------------------------------------------------

: usb.run ( -- )  \ poll until a key arrives on the operator
  begin usb.poll key? until key drop ;
: usb.echo ( -- )  \ USB in -> UART and USB out, until a key on the operator
  begin usb-key? if usb-key dup emit usb-emit then key? until key drop ;
: usb.stats ( -- )
  cr ." reset " usb.n.reset @ .  ." setup " usb.n.setup @ .
  ." in " usb.n.in @ .  ." out " usb.n.out @ .  ." stall " usb.n.stall @ .
  ." addr " usb.addr-endp @ .  ." config " usb.config @ .
  cr ." baud " usb.line-coding @ .  ." format " usb.line-coding cell+ @ hex.
  ." lines " usb.lines @ . ;
: usb.log. ( -- )  \ type|req|value  index|length
  usb.log# @ #32 min 0 ?do
    cr usb.log i 2* cells + dup @ hex. cell+ @ hex.
  loop ;

\ --- start / stop the dual operator ----------------------------------------

2 constant usb.task#
: usb-task ( -- )  begin usb.poll pause again ;  \ keeps USB serviced in pauses
: usb.started? ( -- f )  ['] key defer@ ['] usb.op-key = ;
: usb.start ( -- )  \ USB up, usb-task (task 2), multi, operator on both
  usb.started? if exit then
  ['] key? defer@ usb.s-key? !  ['] key defer@ usb.s-key !
  ['] emit? defer@ usb.s-emit? !  ['] emit defer@ usb.s-emit !
  usb.init  ['] usb-task usb.task# task!  usb.task# +task  multi
  ['] usb.op-key? is key?  ['] usb.op-key is key
  ['] usb.op-emit? is emit?  ['] usb.op-emit is emit ;
: usb.stop ( -- )  \ operator back to the UART, usb-task stopped, USB detached
  usb.started? 0= if exit then
  usb.s-emit @ is emit  usb.s-emit? @ is emit?
  usb.s-key @ is key  usb.s-key? @ is key?
  usb.task# -task  usb.off ;

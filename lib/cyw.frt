\ SPDX-License-Identifier: GPL-3.0-only
\ CYW43439 (Wi-Fi / BT chip of the Pico 2 W), all layers above the bit
\ layer (words/cyw-spi.s in the Pico 2 targets: cyw.wl.pins cyw.wl.on
\ cyw.wl.off cyw.spi.tx cyw.spi.rx). Same source for RISC-V and Arm.
\ Protocol after embassy-rs cyw43 (bus.rs, consts.rs) and the CYW43439
\ datasheet. Plan and names: newpico2.md, stage C.
\ Upload into the RAM dictionary with amforth-shell. Lines under 90 chars.

decimal

\ --- cyw.wl: the chip's pins ----------------------------------------------

: cyw.wl.reset ( -- )  \ power-cycle the chip
  cyw.wl.pins  cyw.wl.off 20 ms  cyw.wl.on 250 ms ;

\ --- cyw.spi: gSPI bus ----------------------------------------------------

0 constant cyw.spi.f-bus       \ functions: bus registers (F0)
1 constant cyw.spi.f-bp        \ backplane (F1)
2 constant cyw.spi.f-wlan      \ WLAN packets (F2)

$00 constant cyw.spi.ctrl      \ F0 registers: bus control
$14 constant cyw.spi.test-ro   \ reads FEEDBEAD
$18 constant cyw.spi.test-rw   \ read / write test register

\ bus control: WORD_LENGTH_32 HIGH_SPEED INTERRUPT_POLARITY_HIGH WAKE_UP,
\ response delay 4, STATUS_ENABLE INTR_WITH_STATUS
$000304B1 constant cyw.spi.ctrl-32
$1d constant cyw.spi.resp-delay-f1  \ F1 read padding, bytes
$04 constant cyw.spi.irq       \ 16 bit, write 1 to clear
$06 constant cyw.spi.irq-enable    \ 16 bit
$99 constant cyw.spi.irq-errors    \ DATA_UNAVAILABLE CMD_ERROR DATA_ERROR F1_OVERFLOW
$20BE constant cyw.spi.irq-wanted  \ FIFO, errors, F2 packet, F1 overflow, F1_INTR (BT)

: cyw.spi.swap16 ( x -- x' )  \ swap the 16-bit halves (16-bit-swapped mode)
  dup 16 lshift  swap 16 rshift or ;

variable cyw.spi.status        \ status word of the last 32-bit access
variable cyw.spi.tries         \ FEEDBEAD polls cyw.spi.init needed
create cyw.spi.buf 2 cells allot   \ command word, data word

: cyw.spi.cmd ( write? fn addr len -- cmd )  \ gSPI command word, incrementing
  $7ff and  swap $1ffff and 11 lshift or  swap 3 and 28 lshift or
  swap if $80000000 or then  $40000000 or ;

\ 32-bit mode (after cyw.spi.init), len 1..4 bytes
: cyw.spi@ ( fn addr len -- x )
  >r >r >r false r> r> r> cyw.spi.cmd
  cyw.spi.buf 1 cyw.spi.rx cyw.spi.status !  cyw.spi.buf @ ;
: cyw.spi! ( x fn addr len -- )
  >r >r >r true r> r> r> cyw.spi.cmd cyw.spi.buf !  cyw.spi.buf cell+ !
  cyw.spi.buf 2 cyw.spi.tx cyw.spi.status ! ;

\ 16-bit-swapped mode (the state after power-up), bus registers only
: cyw.spi.s@ ( addr -- x )
  false cyw.spi.f-bus rot 4 cyw.spi.cmd cyw.spi.swap16
  cyw.spi.buf 1 cyw.spi.rx drop  cyw.spi.buf @ cyw.spi.swap16 ;
: cyw.spi.s! ( x addr -- )
  true cyw.spi.f-bus rot 4 cyw.spi.cmd cyw.spi.swap16 cyw.spi.buf !
  cyw.spi.swap16 cyw.spi.buf cell+ !  cyw.spi.buf 2 cyw.spi.tx drop ;

: cyw.spi.feedbead? ( -- f )  \ poll test-ro, up to 50 reads
  50 0 do
    cyw.spi.test-ro cyw.spi.s@ $FEEDBEAD = if i 1+ cyw.spi.tries ! true unloop exit then
  loop  false ;

: cyw.spi.init ( -- f )  \ power-cycle, FEEDBEAD, switch to 32-bit mode
  cyw.wl.reset
  cyw.spi.feedbead? 0= if ." no FEEDBEAD" cr false exit then
  $12345678 cyw.spi.test-rw cyw.spi.s!
  cyw.spi.test-rw cyw.spi.s@ $12345678 <> if ." test-rw (16) failed" cr false exit then
  cyw.spi.ctrl-32 cyw.spi.ctrl cyw.spi.s!
  cyw.spi.f-bus cyw.spi.test-ro 4 cyw.spi@ $FEEDBEAD <>
  if ." FEEDBEAD (32) failed" cr false exit then
  $9ABCDEF0 cyw.spi.f-bus cyw.spi.test-rw 4 cyw.spi!
  cyw.spi.f-bus cyw.spi.test-rw 4 cyw.spi@ $9ABCDEF0 <>
  if ." test-rw (32) failed" cr false exit then
  4 cyw.spi.f-bus cyw.spi.resp-delay-f1 1 cyw.spi!
  cyw.spi.irq-errors cyw.spi.f-bus cyw.spi.irq 1 cyw.spi!
  cyw.spi.irq-wanted cyw.spi.f-bus cyw.spi.irq-enable 2 cyw.spi!
  true ;

\ F1 (backplane) reads: the first word read is the response-delay padding
: cyw.spi.f1@ ( addr len -- x )
  >r >r false cyw.spi.f-bp r> r> cyw.spi.cmd
  cyw.spi.buf 2 cyw.spi.rx cyw.spi.status !  cyw.spi.buf cell+ @ ;

\ --- cyw.bp: backplane --------------------------------------------------

$10008 constant cyw.bp.f2-watermark  \ F1 registers, 8 bit
$1000A constant cyw.bp.win-low     \ backplane window, address bits 15..8
$1000B constant cyw.bp.win-mid     \ bits 23..16
$1000C constant cyw.bp.win-high    \ bits 31..24
$1000E constant cyw.bp.clock-csr
$08 constant cyw.bp.alp-req        \ in cyw.bp.clock-csr
$40 constant cyw.bp.alp-avail

: cyw.bp.reg@ ( reg -- c )  1 cyw.spi.f1@ $ff and ;
: cyw.bp.reg! ( c reg -- )  cyw.spi.f-bp swap 1 cyw.spi! ;

variable cyw.bp.win            \ window now set (address bits 31..15)
: cyw.bp.win-reset ( -- )  $AAAAAAAA cyw.bp.win ! ;  \ never matches
: cyw.bp.window ( addr -- )  \ point the 32 KB window at addr
  $FFFF8000 and  dup cyw.bp.win @ = if drop exit then
  dup  8 rshift $ff and cyw.bp.win-low  cyw.bp.reg!
  dup 16 rshift $ff and cyw.bp.win-mid  cyw.bp.reg!
  dup 24 rshift         cyw.bp.win-high cyw.bp.reg!
  cyw.bp.win ! ;
: cyw.bp.addr ( addr len -- f1addr len )  \ offset in window, 32-bit flag
  >r dup cyw.bp.window  $7fff and  r@ 4 = if $8000 or then  r> ;

: cyw.bp@ ( addr len -- x )  cyw.bp.addr cyw.spi.f1@ ;  \ len 1..4
: cyw.bp! ( x addr len -- )  cyw.bp.addr >r >r cyw.spi.f-bp r> r> cyw.spi! ;
: cyw.bpc@ ( addr -- c )  1 cyw.bp@ $ff and ;
: cyw.bpc! ( c addr -- )  1 cyw.bp! ;

\ block write: 64-byte chunks that never cross the 32 KB window
create cyw.bp.buf 17 cells allot   \ command word + 16 data words
: cyw.bp.chunk ( src addr n -- )  \ n 1..64, addr 4-aligned
  >r  dup cyw.bp.window  $7fff and $8000 or
  true cyw.spi.f-bp rot r@ cyw.spi.cmd cyw.bp.buf !
  cyw.bp.buf cell+ r@ 3 + -4 and move   \ whole words: may read 3 bytes past src+n
  cyw.bp.buf r> 3 + 2 rshift 1+ cyw.spi.tx cyw.spi.status ! ;
: cyw.bp.write ( src addr len -- )  \ copy len bytes to chip memory at addr
  begin dup while
    over $7fff and $8000 swap - over min 64 min  >r
    2 pick 2 pick r@ cyw.bp.chunk
    rot r@ + rot r@ + rot r> -
  repeat  drop 2drop ;

\ read back the word at every 4 KB and the last whole word, compare
variable cyw.bp.src   variable cyw.bp.dst
: cyw.bp.same? ( off -- f )  dup cyw.bp.dst @ + 4 cyw.bp@  swap cyw.bp.src @ + @ = ;
: cyw.bp.check ( src addr len -- f )  \ len >= 4, src and addr 4-aligned
  -4 and 4 -  >r  cyw.bp.dst !  cyw.bp.src !
  r@ cyw.bp.same?  r> 0 ?do  i cyw.bp.same? and  4096 +loop ;

\ --- cyw: the chip ------------------------------------------------------

$18000000 constant cyw.chipcommon  \ chip ID in bits 15..0, rev in 19..16

: cyw.alp ( -- f )  \ request the ALP clock, wait up to 100 ms
  cyw.bp.alp-req cyw.bp.clock-csr cyw.bp.reg!
  $10 cyw.bp.f2-watermark cyw.bp.reg!
  cyw.bp.f2-watermark cyw.bp.reg@ $10 <> if ." watermark failed" cr false exit then
  100 0 do
    cyw.bp.clock-csr cyw.bp.reg@ cyw.bp.alp-avail and
    if 0 cyw.bp.clock-csr cyw.bp.reg! true unloop exit then  1 ms
  loop  ." no ALP clock" cr false ;
: cyw.id ( -- id )  cyw.chipcommon 2 cyw.bp@ $ffff and ;  \ 43439 = $A9AF

\ cores (embassy chip.rs / whd_chip.c): wrapper base addresses, CYW43439
$18103000 constant cyw.core-wlan     \ ARM CM3 (WLAN) core wrapper
$18104000 constant cyw.core-socsram  \ SOCSRAM core wrapper
$18004000 constant cyw.socsram       \ SOCSRAM core registers
$18002000 constant cyw.sdiod         \ SDIO / SPI device core registers
$408 constant cyw.ioctrl             \ wrapper offsets
$800 constant cyw.resetctrl
$01 constant cyw.io-clock-en
$02 constant cyw.io-fgc
$24 constant cyw.sdio-int-host-mask  \ in cyw.sdiod
512 1024 * constant cyw.ram-size     \ chip RAM at address 0
$80 constant cyw.bp.ht-avail         \ in cyw.bp.clock-csr
$10 constant cyw.bp.ht-req           \ in cyw.bp.clock-csr
$1000F constant cyw.bp.pull-up       \ F1 register: SDIO pad pull-ups
$08 constant cyw.spi.bus-status      \ F0, 32 bit
$20 constant cyw.spi.f2-rx-ready     \ in cyw.spi.bus-status

: cyw.core-disable ( core -- )  \ put a core into reset
  dup cyw.resetctrl + cyw.bpc@ drop
  dup cyw.resetctrl + cyw.bpc@ 1 and if drop exit then   \ already in reset
  0 over cyw.ioctrl + cyw.bpc!  dup cyw.ioctrl + cyw.bpc@ drop  1 ms
  1 over cyw.resetctrl + cyw.bpc!  cyw.resetctrl + cyw.bpc@ drop ;
: cyw.core-reset ( core -- )  \ reset a core and let it run
  dup cyw.core-disable
  cyw.io-fgc cyw.io-clock-en or over cyw.ioctrl + cyw.bpc!
  dup cyw.ioctrl + cyw.bpc@ drop
  0 over cyw.resetctrl + cyw.bpc!  1 ms
  cyw.io-clock-en over cyw.ioctrl + cyw.bpc!  cyw.ioctrl + cyw.bpc@ drop  1 ms ;
: cyw.core-up? ( core -- f )
  dup cyw.ioctrl + cyw.bpc@  cyw.io-fgc cyw.io-clock-en or and  cyw.io-clock-en =
  swap cyw.resetctrl + cyw.bpc@ 1 and 0=  and ;

\ blobs come from the file system (stage F), names as in toolchain/cyw43-firmware
: cyw.blob ( c-addr u -- addr len )  \ file data in place; throws -38 if missing
  2dup fs.file? if  2swap 2drop exit  then
  ." cyw.blob: no file " type cr  -38 throw ;

: cyw.fw ( -- f )  \ Wi-Fi firmware to chip RAM 0, timed, spot-checked
  cyw.core-wlan cyw.core-disable  cyw.core-socsram cyw.core-disable
  cyw.core-socsram cyw.core-reset
  3 cyw.socsram $10 + 4 cyw.bp!  0 cyw.socsram $44 + 4 cyw.bp!  \ 4343x: SRAM_3 remap off
  s" 43439A0.bin" cyw.blob  ( addr len )
  tick@ >r  2dup 0 swap cyw.bp.write  tick@ r> -
  ." fw " over . ." bytes, " 1000 / . ." ms" cr
  0 swap cyw.bp.check ;

: cyw.nvram-addr ( len -- addr )  3 + -4 and  cyw.ram-size 4 - swap - ;
: cyw.nvram ( -- f )  \ NVRAM text below the top of chip RAM, length word on top
  s" nvram_rp2040.bin" cyw.blob  ( addr len )
  2dup dup cyw.nvram-addr swap cyw.bp.write
  dup 3 + 2 rshift  dup invert 16 lshift or         ( addr len magic )
  dup cyw.ram-size 4 - 4 cyw.bp!  cyw.ram-size 4 - 4 cyw.bp@ =  >r
  dup cyw.nvram-addr swap cyw.bp.check  r> and ;

: cyw.ht ( -- f )  \ wait for the HT clock, up to 500 ms
  500 0 do  cyw.bp.clock-csr cyw.bp.reg@ cyw.bp.ht-avail and
    if unloop true exit then  1 ms  loop  false ;
: cyw.f2-ready ( -- f )  \ wait for the firmware: F2 ready in bus status, up to 1 s
  1000 0 do  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ cyw.spi.f2-rx-ready and
    if unloop true exit then  1 ms  loop  false ;

: cyw.up ( -- )  \ power up the chip and start the Wi-Fi firmware; throws on failure
  cyw.spi.init 0= abort" cyw.up: gSPI"
  cyw.bp.win-reset  cyw.alp 0= abort" cyw.up: ALP clock"
  cyw.fw 0= abort" cyw.up: firmware readback"
  cyw.nvram 0= abort" cyw.up: NVRAM readback"
  cyw.core-wlan cyw.core-reset
  cyw.core-wlan cyw.core-up? 0= abort" cyw.up: WLAN core not up"
  cyw.ht 0= abort" cyw.up: no HT clock"
  $20 cyw.sdiod cyw.sdio-int-host-mask + 4 cyw.bp!   \ I_HMB_FC_CHANGE (for BT)
  $2020 cyw.spi.f-bus cyw.spi.irq-enable 2 cyw.spi!  \ F2_PACKET_AVAILABLE F1_INTR
  $20 cyw.bp.f2-watermark cyw.bp.reg!
  cyw.f2-ready 0= abort" cyw.up: F2 not ready (firmware not running)"
  0 cyw.bp.pull-up cyw.bp.reg!  cyw.bp.pull-up cyw.bp.reg@ drop   \ init_cyw43439:
  cyw.bp.ht-req cyw.bp.clock-csr cyw.bp.reg!                      \ pulls off, HT
  cyw.ht 0= abort" cyw.up: no HT clock after HT request" ;

\ --- cyw.bt: Bluetooth core -----------------------------------------------
\ embassy bluetooth.rs init_bluetooth / hci_write / handle_irq (consts.rs)

$19000000 constant cyw.bt.base       \ BT core address space on the backplane
$18000c7c constant cyw.bt.ctrl       \ BT -> host status
$18000d6c constant cyw.bt.host-ctrl  \ host -> BT control
$18000d68 constant cyw.bt.wlan-ram   \ chip RAM address of the ring buffers
1 24 lshift constant cyw.bt.fw-rdy   \ in cyw.bt.ctrl
1  8 lshift constant cyw.bt.awake    \ in cyw.bt.ctrl
1 24 lshift constant cyw.bt.sw-rdy   \ in cyw.bt.host-ctrl
1 17 lshift constant cyw.bt.wake-req \ in cyw.bt.host-ctrl
2           constant cyw.bt.data-valid  \ in cyw.bt.host-ctrl, toggled per message
$20 constant cyw.sdio-int-status     \ in cyw.sdiod; bit $20 I_HMB_FC_CHANGE

\ BT firmware file: <len> version string <1 byte>, then records
\   <n> <addr hi> <addr lo> <type> <n data bytes>   until n = 0
\ type 0 data, 4 extended address (upper 16 bits)
: cyw.bt.version ( -- c-addr u )  s" 43439A0_btfw.bin" cyw.blob drop  dup 1+ swap c@ 1- ;
variable cyw.bt.p    variable cyw.bt.hi
variable cyw.bt.n    variable cyw.bt.a    variable cyw.bt.src
: cyw.bt.byte ( -- c )  cyw.bt.p @ c@  1 cyw.bt.p +! ;
: cyw.bt.next ( -- type )  \ read a record header, skip its data
  cyw.bt.byte cyw.bt.n !  cyw.bt.byte 8 lshift cyw.bt.byte or cyw.bt.a !
  cyw.bt.byte  cyw.bt.p @ cyw.bt.src !  cyw.bt.n @ cyw.bt.p +! ;

\ n bytes to an unaligned chip address: whole words, the bytes around the
\ record kept from what the chip holds (as embassy)
create cyw.bt.buf 66 cells allot
variable cyw.bt.start   variable cyw.bt.pre   variable cyw.bt.tot
: cyw.bt.rec ( dest src n -- )
  rot dup 3 and cyw.bt.pre !  -4 and cyw.bt.start !
  dup cyw.bt.pre @ + cyw.bt.tot !
  cyw.bt.pre @ if  cyw.bt.start @ 4 cyw.bp@ cyw.bt.buf !  then
  cyw.bt.tot @ 3 and if
    cyw.bt.tot @ -4 and  dup cyw.bt.start @ + 4 cyw.bp@  swap cyw.bt.buf + !  then
  >r cyw.bt.buf cyw.bt.pre @ + r> move
  cyw.bt.buf cyw.bt.start @ cyw.bt.tot @ 3 + -4 and cyw.bp.write ;

: cyw.bt.fw ( -- records )  \ write the BT firmware records into the BT core
  s" 43439A0_btfw.bin" cyw.blob drop  dup c@ + 2 + cyw.bt.p !  0 cyw.bt.hi !  0
  begin cyw.bt.next cyw.bt.n @ while
    dup 4 = if  cyw.bt.src @ dup c@ 8 lshift swap 1+ c@ or cyw.bt.hi !  then
    0= if  1+  cyw.bt.hi @ 16 lshift cyw.bt.a @ + cyw.bt.base +
           cyw.bt.src @ cyw.bt.n @ cyw.bt.rec  then
  repeat drop ;

variable cyw.bt.hc                   \ host copy of cyw.bt.host-ctrl
: cyw.bt.hc! ( x -- )  dup cyw.bt.hc !  cyw.bt.host-ctrl 4 cyw.bp! ;
: cyw.bt.toggle ( -- )  cyw.bt.hc @ cyw.bt.data-valid xor cyw.bt.hc! ;
: cyw.bt.wait ( mask -- f )  \ wait for a bit in cyw.bt.ctrl, up to 300 ms
  300 0 do  cyw.bt.ctrl 4 cyw.bp@ over and if drop unloop true exit then  1 ms
  loop  drop false ;

\ rings in chip RAM at cyw.bt.ring: host->BT buffer +0, BT->host +$1000
\ ($1000 bytes each); pointers +$2000 h2b in, +$2004 h2b out,
\ +$2008 b2h in, +$200C b2h out. Packet: header word = len | type << 24,
\ payload in whole words.
variable cyw.bt.ring   variable cyw.bt.wp   variable cyw.bt.rp
: cyw.bt.ring+ ( off -- addr )  cyw.bt.ring @ + ;
: cyw.bt.rings ( -- f )  \ ring address from the chip, pointers zeroed
  cyw.bt.wlan-ram 4 cyw.bp@ dup cyw.bt.ring !  0= if false exit then
  $2010 $2000 do  0 i cyw.bt.ring+ 4 cyw.bp!  4 +loop
  0 cyw.bt.wp !  0 cyw.bt.rp !  true ;

: cyw.bt.up ( -- )  \ BT firmware and rings, after cyw.up; throws on failure
  3 cyw.bt.base $640894 + 4 cyw.bp!  2 ms            \ BT2WLAN_PWRUP_WAKE
  ." BT fw " cyw.bt.version type cr
  tick@ >r cyw.bt.fw tick@ r> -  swap . ." records, " 1000 / . ." ms" cr
  cyw.bt.fw-rdy cyw.bt.wait 0= abort" cyw.bt.up: BT firmware not ready"
  cyw.bt.rings 0= abort" cyw.bt.up: no ring address"
  cyw.bt.awake cyw.bt.wait 0= abort" cyw.bt.up: BT not awake"
  0 cyw.bt.hc !  cyw.bt.sw-rdy cyw.bt.hc!  cyw.bt.toggle ;

: cyw.bt.wake ( -- f )  \ embassy bt_bus_request: WAKE_BT, wait for BT_AWAKE
  cyw.bt.hc @ cyw.bt.wake-req or  dup cyw.bt.hc @ <> if cyw.bt.hc! else drop then
  cyw.bt.awake cyw.bt.wait ;
: cyw.bt.room ( -- n )  $2004 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.wp @ 4 + -  $fff and ;
: cyw.bt.w! ( x -- )  \ a word into the host->BT ring, advance the write pointer
  cyw.bt.wp @ cyw.bt.ring+ 4 cyw.bp!  cyw.bt.wp @ 4 + $fff and cyw.bt.wp ! ;

: cyw.bt.send ( addr len type -- f )  \ one packet into the host->BT ring
  cyw.bt.wake 0= if drop 2drop ." BT wake failed" cr false exit then
  over 3 + -4 and 4 + cyw.bt.room > if drop 2drop ." ring full" cr false exit then
  24 lshift over or cyw.bt.w!
  3 + -4 and 0 ?do  dup i + @ cyw.bt.w!  4 +loop drop
  cyw.bt.wp @ $2000 cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;

create cyw.bt.rx 256 allot   variable cyw.bt.rx#   variable cyw.bt.rxtype
: cyw.bt.avail ( -- n )  $2008 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ -  $fff and ;
: cyw.bt.r@ ( -- x )
  cyw.bt.rp @ $1000 + cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ 4 + $fff and cyw.bt.rp ! ;
: cyw.bt.fc-ack ( -- )  \ clear I_HMB_FC_CHANGE, as embassy
  cyw.sdiod cyw.sdio-int-status + 4 cyw.bp@ $20 and
  ?dup if cyw.sdiod cyw.sdio-int-status + 4 cyw.bp! then ;
: cyw.bt.recv ( -- f )  \ one packet from the BT->host ring into cyw.bt.rx
  cyw.bt.fc-ack  cyw.bt.avail 0= if false exit then
  cyw.bt.r@ dup $ffffff and cyw.bt.rx# !  24 rshift cyw.bt.rxtype !
  cyw.bt.rx# @ 256 > if ." packet too long: " cyw.bt.rx# @ . cr false exit then
  cyw.bt.rx# @ 3 + -4 and 0 ?do  cyw.bt.r@ cyw.bt.rx i + !  4 +loop
  cyw.bt.rp @ $200C cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;

\ --- cyw.hci: HCI packets -------------------------------------------------
\ command:  opcode plen cyw.hci.cmd  <parameters with cyw.hci.b, cyw.hci.w,>
\           cyw.hci.send
create cyw.hci.pkt 64 allot   variable cyw.hci.n
: cyw.hci.b, ( c -- )  cyw.hci.pkt cyw.hci.n @ + c!  1 cyw.hci.n +! ;
: cyw.hci.w, ( u -- )  dup cyw.hci.b,  8 rshift cyw.hci.b, ;
: cyw.hci.cmd ( opcode plen -- )  0 cyw.hci.n !  swap cyw.hci.w, cyw.hci.b, ;
: cyw.hci.send ( -- f )  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send ;   \ type 1: command

: cyw.hci.c. ( c -- )  0 <# # # #> type space ;
: cyw.hci.. ( -- )  \ print the received packet in hex
  ." type " cyw.bt.rxtype @ .  ." : "
  base @ hex  cyw.bt.rx# @ 0 ?do cyw.bt.rx i + c@ cyw.hci.c. loop  base !  cr ;
: cyw.hci.recv ( ms -- f )  \ wait for one packet and print it
  0 ?do  cyw.bt.recv if cyw.hci.. unloop true exit then  1 ms  loop
  ." no reply" cr false ;
: cyw.hci.reset ( -- f )  $0C03 0 cyw.hci.cmd cyw.hci.send ;

: cyw.hci.s, ( addr len -- )  0 ?do  dup i + c@ cyw.hci.b,  loop drop ;
: cyw.hci.zeros, ( n -- )  0 ?do  0 cyw.hci.b,  loop ;
: cyw.hci.status ( -- c )  cyw.bt.rx 5 + c@ ;  \ status byte of a Command Complete
: cyw.hci.ok? ( -- f )  \ wait for the reply, print it: Command Complete, status 00?
  500 cyw.hci.recv 0= if false exit then
  cyw.bt.rxtype @ 4 =  cyw.bt.rx c@ $0E = and  cyw.hci.status 0= and
  dup 0= if ." command failed" cr then ;
: cyw.hci.done ( f -- f )  \ after a send: if it went out, wait for a good reply
  if cyw.hci.ok? else false then ;

\ --- cyw.le: BLE advertising ----------------------------------------------
\ Non-connectable advertising (ADV_NONCONN_IND) every 100 ms from a random
\ static address; advertising data: flags + complete local name.

: cyw.le.random-addr ( -- f )  \ C0:FF:EE:A3:F0:42 (top bits 11: static), LSB first
  $2005 6 cyw.hci.cmd
  $42 cyw.hci.b, $F0 cyw.hci.b, $A3 cyw.hci.b,
  $EE cyw.hci.b, $FF cyw.hci.b, $C0 cyw.hci.b,
  cyw.hci.send ;

: cyw.le.adv-params ( -- f )
  $2006 15 cyw.hci.cmd
  $00A0 cyw.hci.w,  $00A0 cyw.hci.w,   \ interval min / max: 160 x 0.625 ms = 100 ms
  $03 cyw.hci.b,                       \ ADV_NONCONN_IND
  $01 cyw.hci.b,                       \ own address: random
  $00 cyw.hci.b,  6 cyw.hci.zeros,     \ peer address type / address (unused)
  $07 cyw.hci.b,                       \ channels 37, 38, 39
  $00 cyw.hci.b,                       \ no filter
  cyw.hci.send ;

: cyw.le.adv-data ( -- f )  \ 31 bytes: flags, complete local name "AmForth", zeros
  $2008 32 cyw.hci.cmd
  12 cyw.hci.b,                                   \ significant length
  2 cyw.hci.b, $01 cyw.hci.b, $06 cyw.hci.b,      \ flags: LE general discoverable
  8 cyw.hci.b, $09 cyw.hci.b, s" AmForth" cyw.hci.s,  \ complete local name
  19 cyw.hci.zeros,  cyw.hci.send ;

: cyw.le.adv-enable ( f -- f )  $200A 1 cyw.hci.cmd  0<> 1 and cyw.hci.b,  cyw.hci.send ;

\ stop advertising; the controller answers 0C (Command Disallowed) when it
\ is already off, so 00 and 0C both count (bt.md B6)
: cyw.le.adv-off ( -- f )
  false cyw.le.adv-enable 0= if false exit then
  500 cyw.hci.recv 0= if false exit then
  cyw.hci.status dup 0= swap $0C = or  dup 0= if ." command failed" cr then ;

\ address and parameters may not change while advertising: off first
: cyw.le.adv-on ( -- f )
  ." adv off:     "  cyw.le.adv-off 0= if false exit then
  ." random addr: "  cyw.le.random-addr cyw.hci.done 0= if false exit then
  ." adv params:  "  cyw.le.adv-params cyw.hci.done 0= if false exit then
  ." adv data:    "  cyw.le.adv-data cyw.hci.done 0= if false exit then
  ." adv enable:  "  true cyw.le.adv-enable cyw.hci.done ;

\ --- stage test words (not API) ------------------------------------------

: c0 ( -- )  \ stage C0: bus up
  cyw.spi.init if
    ." gSPI up after " cyw.spi.tries @ . ." reads, ctrl "
    cyw.spi.f-bus cyw.spi.ctrl 4 cyw.spi@ hex u.
    ." status " cyw.spi.status @ u. decimal cr
  then ;

: c1 ( -- )  \ stage C1: backplane, chip ID
  cyw.spi.init 0= if exit then
  cyw.bp.win-reset  cyw.alp 0= if exit then
  ." chip id " cyw.id dup . hex ." = $" u.
  ." chipcommon " cyw.chipcommon 4 cyw.bp@ u.
  ." window " cyw.bp.win @ u. ." status " cyw.spi.status @ u. decimal cr ;

: c2 ( -- )  \ stage C2: Wi-Fi firmware from the file system, chip running
  tick@ >r  cyw.up  tick@ r> -
  ." firmware running (F2 ready) after " 1000 / . ." ms, bus status "
  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ hex u. decimal cr ;

: c3 ( -- )  \ stage C3: BT firmware, rings, HCI Reset
  cyw.up  cyw.bt.up
  ." BT ready, rings at " cyw.bt.ring @ hex u. ." ctrl " cyw.bt.ctrl 4 cyw.bp@ u.
  decimal cr  ." HCI Reset: "  cyw.hci.reset 0= if exit then  500 cyw.hci.recv drop ;

: c4 ( -- )  \ stage C4: advertise "AmForth"
  cyw.up  cyw.bt.up
  ." HCI Reset:   "  cyw.hci.reset cyw.hci.done 0= if exit then
  cyw.le.adv-on if ." advertising as AmForth (C0:FF:EE:A3:F0:42)" cr then ;

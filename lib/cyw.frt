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
  cyw.wl.pins  cyw.wl.off #20 ms  cyw.wl.on #250 ms ;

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
  dup #16 lshift  swap #16 rshift or ;

variable cyw.spi.status        \ status word of the last 32-bit access
variable cyw.spi.tries         \ FEEDBEAD polls cyw.spi.init needed
variable cyw.spi.buf 2 cells cell- allot   \ command word, data word

: cyw.spi.cmd ( write? fn addr len -- cmd )  \ gSPI command word, incrementing
  $7ff and  swap $1ffff and #11 lshift or  swap 3 and #28 lshift or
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
  #50 0 do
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
  dup #16 rshift $ff and cyw.bp.win-mid  cyw.bp.reg!
  dup #24 rshift         cyw.bp.win-high cyw.bp.reg!
  cyw.bp.win ! ;
: cyw.bp.addr ( addr len -- f1addr len )  \ offset in window, 32-bit flag
  >r dup cyw.bp.window  $7fff and  r@ 4 = if $8000 or then  r> ;

: cyw.bp@ ( addr len -- x )  cyw.bp.addr cyw.spi.f1@ ;  \ len 1..4
: cyw.bp! ( x addr len -- )  cyw.bp.addr >r >r cyw.spi.f-bp r> r> cyw.spi! ;
: cyw.bpc@ ( addr -- c )  1 cyw.bp@ $ff and ;
: cyw.bpc! ( c addr -- )  1 cyw.bp! ;

\ block write: 64-byte chunks that never cross the 32 KB window
variable cyw.bp.buf #17 cells cell- allot   \ command word + 16 data words
: cyw.bp.chunk ( src addr n -- )  \ n 1..64, addr 4-aligned
  >r  dup cyw.bp.window  $7fff and $8000 or
  true cyw.spi.f-bp rot r@ cyw.spi.cmd cyw.bp.buf !
  cyw.bp.buf cell+ r@ 3 + -4 and move   \ whole words: may read 3 bytes past src+n
  cyw.bp.buf r> 3 + 2 rshift 1+ cyw.spi.tx cyw.spi.status ! ;
: cyw.bp.write ( src addr len -- )  \ copy len bytes to chip memory at addr
  begin dup while
    over $7fff and $8000 swap - over min #64 min  >r
    2 pick 2 pick r@ cyw.bp.chunk
    rot r@ + rot r@ + rot r> -
  repeat  drop 2drop ;

\ read back the word at every 4 KB and the last whole word, compare
variable cyw.bp.src   variable cyw.bp.dst
: cyw.bp.same? ( off -- f )  dup cyw.bp.dst @ + 4 cyw.bp@  swap cyw.bp.src @ + @ = ;
: cyw.bp.check ( src addr len -- f )  \ len >= 4, src and addr 4-aligned
  -4 and 4 -  >r  cyw.bp.dst !  cyw.bp.src !
  r@ cyw.bp.same?  r> 0 ?do  i cyw.bp.same? and  #4096 +loop ;

\ --- cyw: the chip ------------------------------------------------------

$18000000 constant cyw.chipcommon  \ chip ID in bits 15..0, rev in 19..16

: cyw.alp ( -- f )  \ request the ALP clock, wait up to 100 ms
  cyw.bp.alp-req cyw.bp.clock-csr cyw.bp.reg!
  $10 cyw.bp.f2-watermark cyw.bp.reg!
  cyw.bp.f2-watermark cyw.bp.reg@ $10 <> if ." watermark failed" cr false exit then
  #100 0 do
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
#512 #1024 * constant cyw.ram-size     \ chip RAM at address 0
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
  ." cyw.blob: no file " type cr  #-38 throw ;

: cyw.fw ( -- f )  \ Wi-Fi firmware to chip RAM 0, timed, spot-checked
  cyw.core-wlan cyw.core-disable  cyw.core-socsram cyw.core-disable
  cyw.core-socsram cyw.core-reset
  3 cyw.socsram $10 + 4 cyw.bp!  0 cyw.socsram $44 + 4 cyw.bp!  \ 4343x: SRAM_3 remap off
  s" 43439A0.bin" cyw.blob  ( addr len )
  tick@ >r  2dup 0 swap cyw.bp.write  tick@ r> -
  ." fw " over . ." bytes, " #1000 / . ." ms" cr
  0 swap cyw.bp.check ;

: cyw.nvram-addr ( len -- addr )  3 + -4 and  cyw.ram-size 4 - swap - ;
: cyw.nvram ( -- f )  \ NVRAM text below the top of chip RAM, length word on top
  s" nvram_rp2040.bin" cyw.blob  ( addr len )
  2dup dup cyw.nvram-addr swap cyw.bp.write
  dup 3 + 2 rshift  dup invert #16 lshift or         ( addr len magic )
  dup cyw.ram-size 4 - 4 cyw.bp!  cyw.ram-size 4 - 4 cyw.bp@ =  >r
  dup cyw.nvram-addr swap cyw.bp.check  r> and ;

: cyw.ht ( -- f )  \ wait for the HT clock, up to 500 ms
  #500 0 do  cyw.bp.clock-csr cyw.bp.reg@ cyw.bp.ht-avail and
    if unloop true exit then  1 ms  loop  false ;
: cyw.f2-ready ( -- f )  \ wait for the firmware: F2 ready in bus status, up to 1 s
  #1000 0 do  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ cyw.spi.f2-rx-ready and
    if unloop true exit then  1 ms  loop  false ;

variable cyw.wifi.seq     \ sequence number of the next frame to the chip (cyw.wifi)
variable cyw.wifi.credit  \ highest sequence number the chip takes now
variable cyw.running      \ true once cyw.up has finished
variable cyw.wl.radio     \ true once cyw.wl.up has run (radio brought up)

\ One task at a time talks to the chip: the top-level words (cyw.up, cyw.bt.up,
\ cyw.wifi.ioctl, cyw.hci.send, cyw.hci.recv) hold cyw.lock; their waits
\ (ms) pause, and another task wanting the chip waits in reserve. Not
\ re-entrant: a locked word must not call another one.
variable cyw.lock  true cyw.lock !   \ true = free; compiled into flash it is
                                    \ 0 (held) after a reset: demo releases it
: cyw.locked ( i*x xt -- j*x )  \ execute xt holding cyw.lock; released on a throw
  cyw.lock reserve  catch  cyw.lock release  throw ;
\ Stopping a task that uses the chip: with the lock held here, the task is
\ in ms or waiting in reserve, never half way through a chip word. A plain
\ -task could freeze it holding the lock, and the next chip word would wait
\ for ever. Through cyw.locked, so a throw from -task (a bad task number)
\ releases the lock too.
: cyw.-task ( n -- )  \ stop task n safely (a task that uses the chip)
  ['] -task cyw.locked ;

: (cyw.up) ( -- )
  0 cyw.wifi.seq !  0 cyw.wifi.credit !  false cyw.running !  false cyw.wl.radio !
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
  cyw.ht 0= abort" cyw.up: no HT clock after HT request"
  true cyw.running ! ;
: cyw.up ( -- )  \ power up the chip and start the Wi-Fi firmware; throws on failure
  ['] (cyw.up) cyw.locked ;
: cyw.up? ( -- f )  \ chip up and the Wi-Fi firmware running?
  cyw.running @ 0= if false exit then
  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ cyw.spi.f2-rx-ready and 0<> ;

\ --- cyw.bt: Bluetooth core -----------------------------------------------
\ embassy bluetooth.rs init_bluetooth / hci_write / handle_irq (consts.rs)

$19000000 constant cyw.bt.base       \ BT core address space on the backplane
$18000c7c constant cyw.bt.ctrl       \ BT -> host status
$18000d6c constant cyw.bt.host-ctrl  \ host -> BT control
$18000d68 constant cyw.bt.wlan-ram   \ chip RAM address of the ring buffers
1 #24 lshift constant cyw.bt.fw-rdy   \ in cyw.bt.ctrl
1  8 lshift constant cyw.bt.awake    \ in cyw.bt.ctrl
1 #24 lshift constant cyw.bt.sw-rdy   \ in cyw.bt.host-ctrl
1 #17 lshift constant cyw.bt.wake-req \ in cyw.bt.host-ctrl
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
variable cyw.bt.buf #66 cells cell- allot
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
    0= if  1+  cyw.bt.hi @ #16 lshift cyw.bt.a @ + cyw.bt.base +
           cyw.bt.src @ cyw.bt.n @ cyw.bt.rec  then
  repeat drop ;

variable cyw.bt.hc                   \ host copy of cyw.bt.host-ctrl
: cyw.bt.hc! ( x -- )  dup cyw.bt.hc !  cyw.bt.host-ctrl 4 cyw.bp! ;
: cyw.bt.toggle ( -- )  cyw.bt.hc @ cyw.bt.data-valid xor cyw.bt.hc! ;
: cyw.bt.wait ( mask -- f )  \ wait for a bit in cyw.bt.ctrl, up to 300 ms
  #300 0 do  cyw.bt.ctrl 4 cyw.bp@ over and if drop unloop true exit then  1 ms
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

: (cyw.bt.up) ( -- )
  3 cyw.bt.base $640894 + 4 cyw.bp!  2 ms            \ BT2WLAN_PWRUP_WAKE
  ." BT fw " cyw.bt.version type cr
  tick@ >r cyw.bt.fw tick@ r> -  swap . ." records, " #1000 / . ." ms" cr
  cyw.bt.fw-rdy cyw.bt.wait 0= abort" cyw.bt.up: BT firmware not ready"
  cyw.bt.rings 0= abort" cyw.bt.up: no ring address"
  cyw.bt.awake cyw.bt.wait 0= abort" cyw.bt.up: BT not awake"
  0 cyw.bt.hc !  cyw.bt.sw-rdy cyw.bt.hc!  cyw.bt.toggle ;
: cyw.bt.up ( -- )  \ BT firmware and rings, after cyw.up; throws on failure
  ['] (cyw.bt.up) cyw.locked ;

: cyw.bt.wake ( -- f )  \ embassy bt_bus_request: WAKE_BT, wait for BT_AWAKE
  cyw.bt.hc @ cyw.bt.wake-req or  dup cyw.bt.hc @ <> if cyw.bt.hc! else drop then
  cyw.bt.awake cyw.bt.wait ;
: cyw.bt.room ( -- n )  $2004 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.wp @ 4 + -  $fff and ;
: cyw.bt.w! ( x -- )  \ a word into the host->BT ring, advance the write pointer
  cyw.bt.wp @ cyw.bt.ring+ 4 cyw.bp!  cyw.bt.wp @ 4 + $fff and cyw.bt.wp ! ;

: cyw.bt.send ( addr len type -- f )  \ one packet into the host->BT ring
  cyw.bt.wake 0= if drop 2drop ." BT wake failed" cr false exit then
  over 3 + -4 and 4 + cyw.bt.room > if drop 2drop ." ring full" cr false exit then
  #24 lshift over or cyw.bt.w!
  3 + -4 and 0 ?do  dup i + @ cyw.bt.w!  4 +loop drop
  cyw.bt.wp @ $2000 cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;

variable cyw.bt.rx #256 cell- allot   variable cyw.bt.rx#   variable cyw.bt.rxtype
: cyw.bt.avail ( -- n )  $2008 cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ -  $fff and ;
: cyw.bt.r@ ( -- x )
  cyw.bt.rp @ $1000 + cyw.bt.ring+ 4 cyw.bp@  cyw.bt.rp @ 4 + $fff and cyw.bt.rp ! ;
: cyw.bt.fc-ack ( -- )  \ clear I_HMB_FC_CHANGE, as embassy
  cyw.sdiod cyw.sdio-int-status + 4 cyw.bp@ $20 and
  ?dup if cyw.sdiod cyw.sdio-int-status + 4 cyw.bp! then ;
: cyw.bt.recv ( -- f )  \ one packet from the BT->host ring into cyw.bt.rx
  cyw.bt.fc-ack  cyw.bt.avail 0= if false exit then
  cyw.bt.r@ dup $ffffff and cyw.bt.rx# !  #24 rshift cyw.bt.rxtype !
  cyw.bt.rx# @ #256 > if ." packet too long: " cyw.bt.rx# @ . cr false exit then
  cyw.bt.rx# @ 3 + -4 and 0 ?do  cyw.bt.r@ cyw.bt.rx i + !  4 +loop
  cyw.bt.rp @ $200C cyw.bt.ring+ 4 cyw.bp!  cyw.bt.toggle  true ;

\ --- cyw.hci: HCI packets -------------------------------------------------
\ command:  opcode plen cyw.hci.cmd  <parameters with cyw.hci.b, cyw.hci.w,>
\           cyw.hci.send
variable cyw.hci.pkt #64 cell- allot   variable cyw.hci.n
: cyw.hci.b, ( c -- )  cyw.hci.pkt cyw.hci.n @ + c!  1 cyw.hci.n +! ;
: cyw.hci.w, ( u -- )  dup cyw.hci.b,  8 rshift cyw.hci.b, ;
: cyw.hci.cmd ( opcode plen -- )  0 cyw.hci.n !  swap cyw.hci.w, cyw.hci.b, ;
: (cyw.hci.send) ( -- f )  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send ;   \ type 1: command
: cyw.hci.send ( -- f )  ['] (cyw.hci.send) cyw.locked ;

: cyw.hci.c. ( c -- )  0 <# # # #> type space ;
: cyw.hci.. ( -- )  \ print the received packet in hex
  ." type " cyw.bt.rxtype @ .  ." : "
  base @ hex  cyw.bt.rx# @ 0 ?do cyw.bt.rx i + c@ cyw.hci.c. loop  base !  cr ;
: (cyw.hci.recv) ( ms -- f )
  0 ?do  cyw.bt.recv if cyw.hci.. unloop true exit then  1 ms  loop
  ." no reply" cr false ;
: cyw.hci.recv ( ms -- f )  \ wait for one packet and print it
  ['] (cyw.hci.recv) cyw.locked ;
: cyw.hci.reset ( -- f )  $0C03 0 cyw.hci.cmd cyw.hci.send ;

: cyw.hci.s, ( addr len -- )  0 ?do  dup i + c@ cyw.hci.b,  loop drop ;
: cyw.hci.zeros, ( n -- )  0 ?do  0 cyw.hci.b,  loop ;
: cyw.hci.status ( -- c )  cyw.bt.rx 5 + c@ ;  \ status byte of a Command Complete
: cyw.hci.ok? ( -- f )  \ wait for the reply, print it: Command Complete, status 00?
  #500 cyw.hci.recv 0= if false exit then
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
  $2006 #15 cyw.hci.cmd
  $00A0 cyw.hci.w,  $00A0 cyw.hci.w,   \ interval min / max: 160 x 0.625 ms = 100 ms
  $03 cyw.hci.b,                       \ ADV_NONCONN_IND
  $01 cyw.hci.b,                       \ own address: random
  $00 cyw.hci.b,  6 cyw.hci.zeros,     \ peer address type / address (unused)
  $07 cyw.hci.b,                       \ channels 37, 38, 39
  $00 cyw.hci.b,                       \ no filter
  cyw.hci.send ;

: cyw.le.adv-data ( -- f )  \ 31 bytes: flags, complete local name "AmForth", zeros
  $2008 #32 cyw.hci.cmd
  #12 cyw.hci.b,                                   \ significant length
  2 cyw.hci.b, $01 cyw.hci.b, $06 cyw.hci.b,      \ flags: LE general discoverable
  8 cyw.hci.b, $09 cyw.hci.b, s" AmForth" cyw.hci.s,  \ complete local name
  #19 cyw.hci.zeros,  cyw.hci.send ;

: cyw.le.adv-enable ( f -- f )  $200A 1 cyw.hci.cmd  0<> 1 and cyw.hci.b,  cyw.hci.send ;

\ stop advertising; the controller answers 0C (Command Disallowed) when it
\ is already off, so 00 and 0C both count (bt.md B6)
: cyw.le.adv-off ( -- f )
  false cyw.le.adv-enable 0= if false exit then
  #500 cyw.hci.recv 0= if false exit then
  cyw.hci.status dup 0= swap $0C = or  dup 0= if ." command failed" cr then ;

\ address and parameters may not change while advertising: off first
: cyw.le.adv-on ( -- f )
  ." adv off:     "  cyw.le.adv-off 0= if false exit then
  ." random addr: "  cyw.le.random-addr cyw.hci.done 0= if false exit then
  ." adv params:  "  cyw.le.adv-params cyw.hci.done 0= if false exit then
  ." adv data:    "  cyw.le.adv-data cyw.hci.done 0= if false exit then
  ." adv enable:  "  true cyw.le.adv-enable cyw.hci.done ;

\ Advertising data from any task: a name and manufacturer data, changed
\ while advertising runs (cyw.le.adv-on first: demo does it). Silent; the
\ packet has its own buffer, built, sent and answered with cyw.lock held,
\ so cyw.hci.pkt (the operator's) is never touched. Data: flags, complete
\ local name, manufacturer specific (company id, then the bytes): name and
\ data together at most 22 bytes, else -24.
variable cyw.le.name  7 cells allot   \ count byte, up to 29 bytes
variable cyw.le.mfr   7 cells allot   \ count byte, company id (2), data
variable cyw.le.pkt  #11 cells allot  \ opcode, length, 32 parameter bytes
variable cyw.le.n
: cyw.le.b, ( c -- )  cyw.le.pkt cyw.le.n @ + c!  1 cyw.le.n +! ;
: cyw.le.s, ( c-addr u -- )  0 ?do  dup i + c@ cyw.le.b,  loop drop ;
: cyw.le.room? ( name-u mfr-u -- )  + #22 > if #-24 throw then ;
: cyw.le.name! ( c-addr u -- )  \ the advertised name
  dup cyw.le.mfr c@ dup if 2 - then cyw.le.room?
  dup cyw.le.name c!  cyw.le.name 1+ swap move ;
: cyw.le.mfr! ( c-addr u id -- )  \ manufacturer data: company id, u bytes
  >r  cyw.le.name c@ over cyw.le.room?
  dup 2 + cyw.le.mfr c!  r@ cyw.le.mfr 1+ c!  r> 8 rshift cyw.le.mfr 2 + c!
  cyw.le.mfr 3 + swap move ;
: cyw.le.data ( -- )  \ LE Set Advertising Data into cyw.le.pkt
  cyw.le.pkt #48 0 fill  0 cyw.le.n !
  $08 cyw.le.b,  $20 cyw.le.b,  #32 cyw.le.b,  0 cyw.le.b,   \ significant length later
  2 cyw.le.b,  $01 cyw.le.b,  $06 cyw.le.b,                  \ flags
  cyw.le.name c@ ?dup if
    dup 1+ cyw.le.b,  $09 cyw.le.b,  cyw.le.name 1+ swap cyw.le.s,  then
  cyw.le.mfr c@ ?dup if
    dup 1+ cyw.le.b,  $FF cyw.le.b,  cyw.le.mfr 1+ swap cyw.le.s,  then
  cyw.le.n @ 4 - cyw.le.pkt 3 + c! ;
: (cyw.le.update) ( -- f )
  cyw.le.data  cyw.le.pkt #35 1 cyw.bt.send 0= if false exit then
  #500 0 do
    cyw.bt.recv if
      cyw.bt.rxtype @ 4 =  cyw.bt.rx c@ $0E = and if
        cyw.hci.status 0= unloop exit then
    then  1 ms
  loop  false ;
: cyw.le.update ( -- f )  \ send the name and data now; true when accepted
  ['] (cyw.le.update) cyw.locked ;

\ --- cyw.wifi: Wi-Fi control channel (SDPCM frames over F2) ---------------
\ Every F2 frame starts with a 12-byte SDPCM header: len, ~len (16 bit),
\ sequence, channel (low 4 bits: 0 control, 1 event, 2 data), next length,
\ header length (offset of the payload), flow control, credit (the highest
\ sequence number the chip will take), 2 reserved. Event payloads are
\ big-endian. Messages are printed by the operator task only (led-task is
\ silent).

: cyw.wifi.h@ ( addr -- u )  dup c@ swap 1+ c@ 8 lshift or ;   \ 16 bit, little-endian
: cyw.wifi.bh@ ( addr -- u )  dup c@ 8 lshift swap 1+ c@ or ;  \ 16 bit, big-endian
: cyw.wifi.b@ ( addr -- u )  dup cyw.wifi.bh@ #16 lshift swap 2 + cyw.wifi.bh@ or ;

#2048 constant cyw.wifi.max
variable cyw.wifi.rx cyw.wifi.max cell- allot   \ received frame
variable cyw.wifi.rx#                   \ its length

: cyw.wifi.pending ( -- len )  \ length of the F2 frame waiting, 0 if none
  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@
  dup $100 and if $FFE00 and 9 rshift else drop 0 then ;
: cyw.wifi.wait ( ms -- len )  \ wait up to ms for a frame
  0 ?do  cyw.wifi.pending ?dup if unloop exit then  1 ms  loop  0 ;
: cyw.wifi.read ( len -- )  \ read the waiting frame (len 1..2047) into cyw.wifi.rx
  dup cyw.wifi.rx# !  >r false cyw.spi.f-wlan 0 r@ cyw.spi.cmd
  cyw.wifi.rx r> 3 + 2 rshift cyw.spi.rx cyw.spi.status ! ;

: cyw.wifi.chan ( -- n )  cyw.wifi.rx 5 + c@ $f and ;
: cyw.wifi.hdr ( -- n )  cyw.wifi.rx 7 + c@ ;
: cyw.wifi.valid? ( -- f )  \ len and ~len agree, len = frame, header length sane
  cyw.wifi.rx cyw.wifi.h@  dup cyw.wifi.rx 2 + cyw.wifi.h@ xor $ffff =
  swap cyw.wifi.rx# @ = and
  cyw.wifi.hdr dup #12 < 0= swap cyw.wifi.rx# @ > 0= and and ;
: cyw.wifi.credit! ( -- )  \ take the credit from a received header (channels 0..2)
  cyw.wifi.chan 3 < if
    cyw.wifi.rx 9 + c@  dup cyw.wifi.seq @ - $ff and $40 > if
      drop cyw.wifi.seq @ 2 + $ff and  then
    cyw.wifi.credit !  then ;
: cyw.wifi.recv ( -- f )  \ read the waiting frame, if any; check it, take its credit
  cyw.wifi.pending ?dup 0= if false exit then
  cyw.wifi.read  cyw.wifi.valid? dup if cyw.wifi.credit! then ;

: cyw.wifi.payload ( -- addr )  cyw.wifi.rx cyw.wifi.hdr + ;
: cyw.wifi.event ( -- addr )  \ event frame: after the 4-byte BDC header + its offset
  cyw.wifi.payload dup 3 + c@ 4 * + 4 + ;
: cyw.wifi.dump ( addr n -- )  \ hex, 16 bytes a line
  base @ >r hex
  0 ?do  dup i + c@ cyw.hci.c.  i #15 and #15 = if cr then  loop drop
  r> base ! cr ;
: cyw.wifi.. ( -- )  \ print the received frame's header (and event type)
  base @ >r decimal
  ." len " cyw.wifi.rx cyw.wifi.h@ .  ." seq " cyw.wifi.rx 4 + c@ .
  ." chan " cyw.wifi.chan .  ." hdr " cyw.wifi.hdr .  ." credit " cyw.wifi.rx 9 + c@ .
  cyw.wifi.chan 1 = if
    cyw.wifi.event  dup #12 + cyw.wifi.bh@ $886C = if
      ." event " dup #28 + cyw.wifi.b@ .  ." status " dup #32 + cyw.wifi.b@ .
      ." reason " #36 + cyw.wifi.b@ .
    else drop ." (not an event)" then
  then  r> base ! cr ;

\ Sending: an ioctl is one frame on the control channel: SDPCM header
\ (len unpadded, hdr 12), CDC header (cmd, data len, flags = kind,
\ id, status), data; written to F2 padded to 4 bytes. The reply carries
\ the same id; its CDC status 0 = done, the data follows the CDC header.
0 constant cyw.wifi.get   2 constant cyw.wifi.set   \ CDC kind
#262 constant cyw.wifi.getvar   #263 constant cyw.wifi.setvar

variable cyw.wifi.tx  cyw.wifi.max cell+ cell- allot  \ command word, frame
: cyw.wifi.frame ( -- addr )  cyw.wifi.tx cell+ ;
: cyw.wifi.c! ( c off -- )  cyw.wifi.frame + c! ;
: cyw.wifi.h! ( u off -- )  2dup cyw.wifi.c!  swap 8 rshift swap 1+ cyw.wifi.c! ;
: cyw.wifi.w! ( u off -- )  2dup cyw.wifi.h!  swap #16 rshift swap 2 + cyw.wifi.h! ;
variable cyw.wifi.id      \ id of the last ioctl
variable cyw.wifi.trace   \ true: print frames skipped while waiting for a reply
variable cyw.wifi.hook    \ xt run on each received frame that is not the reply
                          \ (0 = none): any task, cyw.lock held: no output, no chip words

: cyw.wifi.credit? ( -- f )  \ may we send a frame?
  cyw.wifi.credit @ cyw.wifi.seq @ -  dup $ff and 0<>  swap $80 and 0= and ;
: cyw.wifi.get-credit ( -- f )  \ read frames for up to 100 ms until we may send
  #100 0 do  cyw.wifi.credit? if unloop true exit then
    cyw.wifi.recv drop  1 ms  loop  cyw.wifi.credit? ;
: cyw.wifi.cdc ( -- addr )  cyw.wifi.payload ;  \ of a received control frame
: cyw.wifi.reply ( -- addr )  cyw.wifi.cdc #16 + ;  \ its data
: cyw.wifi.status ( -- u )  \ CDC status of the reply, 0 = done
  cyw.wifi.cdc #12 + dup cyw.wifi.h@ swap 2 + cyw.wifi.h@ #16 lshift or ;

: cyw.wifi.send ( data len cmd kind -- f )  \ build the ioctl frame and write it
  cyw.wifi.get-credit 0= if
    2drop 2drop  operator? if ." cyw.wifi: no credit" cr then  false exit  then
  2swap  dup #28 + >r                       ( cmd kind data len  r: total )
  cyw.wifi.frame r@ 3 + -4 and 0 fill
  r@ 0 cyw.wifi.h!  r@ invert $ffff and 2 cyw.wifi.h!
  cyw.wifi.seq @ 4 cyw.wifi.c!  #12 7 cyw.wifi.c!   \ channel 0, header 12
  dup #16 cyw.wifi.w!  cyw.wifi.frame #28 + swap move  ( cmd kind )
  #20 cyw.wifi.h!  #12 cyw.wifi.w!
  cyw.wifi.id @ 1+ $ffff and dup cyw.wifi.id !  #22 cyw.wifi.h!
  cyw.wifi.seq @ 1+ $ff and cyw.wifi.seq !
  r> 3 + -4 and  >r true cyw.spi.f-wlan 0 r@ cyw.spi.cmd cyw.wifi.tx !
  cyw.wifi.tx r> 2 rshift 1+ cyw.spi.tx cyw.spi.status !  true ;

: cyw.wifi.mine? ( -- f )  \ received frame is the reply to the last ioctl?
  cyw.wifi.chan 0=  cyw.wifi.cdc #10 + cyw.wifi.h@ cyw.wifi.id @ = and ;
: cyw.wifi.answer ( ms -- f )  \ wait for the reply; true if its status is 0
  0 ?do
    cyw.wifi.pending ?dup if
      cyw.wifi.read  cyw.wifi.valid? if
        cyw.wifi.credit!
        cyw.wifi.mine? if
          unloop cyw.wifi.status
          dup operator? and if ." ioctl status " dup . cr then  0= exit
        then
        cyw.wifi.hook @ ?dup if execute then
        cyw.wifi.trace @ operator? and if ." skipped: " cyw.wifi.. then
      else operator? if ." cyw.wifi: bad SDPCM header" cr then then
    else 1 ms then
  loop  operator? if ." cyw.wifi: no reply" cr then  false ;
: (cyw.wifi.ioctl) ( data len cmd kind -- f )
  cyw.wifi.send 0= if false exit then  #500 cyw.wifi.answer ;
: cyw.wifi.ioctl ( data len cmd kind -- f )  \ send, wait up to 500 ms for the reply
  ['] (cyw.wifi.ioctl) cyw.locked ;

\ iovars: data = name, NUL, value; for a get the reply data is the value
variable cyw.wifi.vbuf #256 cell- allot
: cyw.wifi.name ( c-addr u -- n )  \ name and NUL to cyw.wifi.vbuf, n = u + 1
  cyw.wifi.vbuf #256 0 fill  dup >r cyw.wifi.vbuf swap move  r> 1+ ;
: cyw.wifi.iovar@ ( c-addr u len -- addr f )  \ get an iovar: len bytes at addr
  >r cyw.wifi.name r> max  cyw.wifi.vbuf swap
  cyw.wifi.getvar cyw.wifi.get cyw.wifi.ioctl
  cyw.wifi.reply swap ;
: cyw.wifi.iovar! ( data len c-addr u -- f )  \ set an iovar to len bytes from data
  cyw.wifi.name                                   ( data len n )
  2dup + #256 > if drop 2drop ." cyw.wifi: iovar too long" cr false exit then
  2dup + >r  cyw.wifi.vbuf + swap move            \ value after the name
  cyw.wifi.vbuf r> cyw.wifi.setvar cyw.wifi.set cyw.wifi.ioctl ;

\ chip GPIOs (0..2); the Pico 2 W LED is on GPIO 0
variable cyw.gpio.buf 2 cells cell- allot   \ "gpioout": mask, value (LE words)
: cyw.gpio! ( f n -- f )  \ set chip GPIO n on / off
  1 swap lshift  dup cyw.gpio.buf !  and cyw.gpio.buf cell+ !
  cyw.gpio.buf 8 s" gpioout" cyw.wifi.iovar! ;
: cyw.wifi.drain ( -- )  \ read the frames waiting (startup credit, events)
  begin #50 cyw.wifi.wait while cyw.wifi.recv drop repeat ;

\ --- on-board LED (chip GPIO 0) -----------------------------------------
\ The chip cannot report gpioout, so the state is kept here.
variable led.state
variable led.errors   \ gpioout ioctls that failed
: cyw.led ( f -- )  dup led.state !  0 cyw.gpio! 0= if 1 led.errors +! then ;
: +led ( -- )  true cyw.led ;   \ LED on
: -led ( -- )  false cyw.led ;  \ LED off
: led? ( -- f )  led.state @ ;  \ LED on?
: ^led ( -- )  led? 0= cyw.led ;  \ toggle the LED
: led.init ( -- )  \ start the chip if it is not running (stops BT), LED off
  cyw.up? 0= if cyw.up cyw.wifi.drain then  -led ;
: led.step ( f -- )  cyw.up? if cyw.led else drop then ;  \ skipped while chip down
: led-task ( -- )  \ task: flash the LED at 2 Hz, silent (see demo)
  begin  true led.step #250 ms  false led.step #250 ms  again ;
: led.on ( -- )  \ start blinking: chip up, led-task as task 1, multitasking on
  1 task.active? if exit then
  led.init  ['] led-task 1 task!  1 +task  multi ;
: led.off ( -- )  \ stop blinking, LED off (+led / -led switch the LED itself)
  1 cyw.-task  -led ;
: demo ( -- )  \ power-up demo: chip, BT advertising "AmForth", LED blinking (task 1)
  1 task.active? if exit then
  cyw.lock release   \ nothing holds it yet (RAM is cleared at reset)
  cyw.up  cyw.wifi.drain  cyw.bt.up
  cyw.hci.reset cyw.hci.done drop  cyw.le.adv-on drop  led.on ;

\ --- cyw.wl: Wi-Fi radio, user words (stage N) ------------------------------
\ The cyw.wifi. words below return flags; these throw (core/words/throwerr.s):
\ -267 firmware refused, -268 chip or radio not up, -269 country refused
\ (the radio is then on XX), -270 channel not allowed in the country.
\ The country starts as XX (worldwide, cautious): a fresh board fails safe.

2   constant cyw.wlc.up         3   constant cyw.wlc.down
#22  constant cyw.wlc.set-auth   #30  constant cyw.wlc.set-channel
#64  constant cyw.wlc.set-antdiv #110 constant cyw.wlc.set-gmode
#118 constant cyw.wlc.set-ap     #142 constant cyw.wlc.set-band
#162 constant cyw.wlc.get-up
#159 constant cyw.wlc.get-assoclist
#268 constant cyw.wlc.set-wsec-pmk

: cyw.wl.ok ( f -- )  0= if #-267 throw then ;
variable cyw.wl.buf  #10 cells cell- allot   \ small ioctl / iovar values
: cyw.wl.u32! ( u c-addr u -- )  \ set a u32 iovar
  rot cyw.wl.buf !  cyw.wl.buf 4 2swap cyw.wifi.iovar! cyw.wl.ok ;
: cyw.wl.2u32! ( u1 u2 c-addr u -- )  \ set a two-u32 iovar (bsscfg index, value)
  2swap cyw.wl.buf cell+ !  cyw.wl.buf !  cyw.wl.buf 8 2swap cyw.wifi.iovar! cyw.wl.ok ;
: cyw.wl.u32@ ( c-addr u -- u )  4 cyw.wifi.iovar@ cyw.wl.ok @ ;
: cyw.wl.cmd! ( u cmd -- )  \ ioctl set with a u32
  swap cyw.wl.buf !  cyw.wl.buf 4 rot cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok ;
: cyw.wl.cmd ( cmd -- )  0 0 rot cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok ;  \ no data
: cyw.wl.cmd@ ( cmd -- u )  \ ioctl get of a u32
  0 cyw.wl.buf !  cyw.wl.buf 4 rot cyw.wifi.get cyw.wifi.ioctl cyw.wl.ok  cyw.wifi.reply @ ;

\ CLM (regulatory data) from the file system, in chunks through "clmload"
#228 constant cyw.wl.clm-max
variable cyw.wl.dl  cyw.wl.clm-max #12 + cell- allot   \ 12-byte header, chunk
: cyw.wl.clm-chunk ( src n flag -- )
  $1000 or $20000 or cyw.wl.dl !  dup cyw.wl.dl cell+ !  0 cyw.wl.dl 8 + !
  >r cyw.wl.dl #12 + r@ move  cyw.wl.dl r> #12 + s" clmload" cyw.wifi.iovar! cyw.wl.ok ;
: cyw.wl.clm ( -- )  \ load the CLM blob; clmload_status must be 0
  s" 43439A0_clm.bin" cyw.blob  2                    ( addr len flag )
  begin over while
    >r 2dup cyw.wl.clm-max min                       ( addr len addr' n )
    dup 3 pick = r> swap if 4 or then                ( addr len addr' n flag )
    over >r cyw.wl.clm-chunk  r> /string  0
  repeat drop 2drop
  s" clmload_status" cyw.wl.u32@ if #-267 throw then ;

\ country: abbrev[4], rev -1, ccode[4]; cyw.wl.code holds the requested code
variable cyw.wl.code                       \ 2 chars; 0 (after reset) = XX
variable cyw.wl.cc  2 cells allot          \ 12 bytes
: cyw.wl.code$ ( -- c-addr u )
  cyw.wl.code @ if cyw.wl.code 2 else s" XX" then ;
: (cyw.wl.cc!) ( c-addr u -- f )  \ send a 2-char country, read it back, compare
  2 min  cyw.wl.cc #12 0 fill  2dup cyw.wl.cc swap move  2dup cyw.wl.cc 8 + swap move
  -1 cyw.wl.cc cell+ !  cyw.wl.cc #12 s" country" cyw.wifi.iovar! 0= if 2drop false exit then
  #100 ms  s" country" #12 cyw.wifi.iovar@ 0= if drop 2drop false exit then
  8 + 2 compare 0= ;
: cyw.wl.country-apply ( -- )  \ the requested code, or XX and throw -269
  cyw.wl.code$ (cyw.wl.cc!) if exit then
  0 cyw.wl.code !  s" XX" (cyw.wl.cc!) drop  #-269 throw ;

\ radio up / down
\ cyw.wl.up? is a flag, not WLC_GET_UP: with mpc 1 (the default) the firmware
\ turns the radio off while idle (no AP, not joined) and GET_UP then reads 0.
: cyw.wl.up? ( -- f )  cyw.up? cyw.wl.radio @ and ;
: cyw.wl.events-off ( -- )  \ no firmware events for now: iface 0, 24 bytes of 0
  cyw.wl.buf #28 0 fill  cyw.wl.buf #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;
: cyw.wl.up ( -- )  \ Wi-Fi radio up: CLM, country (XX unless set), WLC_UP
  cyw.up? 0= if #-268 throw then  cyw.wl.up? if exit then
  cyw.wl.clm  0 s" bus:txglom" cyw.wl.u32!  cyw.wl.country-apply
  0 cyw.wlc.set-antdiv cyw.wl.cmd!  cyw.wl.events-off
  cyw.wlc.up cyw.wl.cmd  #50 ms
  1 cyw.wlc.set-gmode cyw.wl.cmd!  0 cyw.wlc.set-band cyw.wl.cmd!  true cyw.wl.radio ! ;
: cyw.wl.down ( -- )
  cyw.wl.up? 0= if exit then  cyw.wlc.down cyw.wl.cmd  false cyw.wl.radio ! ;

\ country words
: cyw.wl.country! ( c-addr u -- )  \ "GB": set (now, if the radio is up); XX on refusal
  dup 2 <> if 2drop #-24 throw then  cyw.wl.code swap move
  cyw.wl.up? if cyw.wl.country-apply then ;
: cyw.wl.country. ( -- )  \ country and rev reported by the firmware
  s" country" #12 cyw.wifi.iovar@ cyw.wl.ok  dup 8 + 2 type ."  rev " cell+ @ . ;
\ channels: per_chan_info flags, bit 0/1 valid (hw/sw), $20 passive (listen
\ only), $40 seen with $20 (meaning unknown). WLC_GET_VALID_CHANNELS also lists
\ passive channels, so it is not used. With the Pico 2 W CLM, XX and GB both
\ give 1-11 (12-13 passive).
: cyw.wl.chan-info ( ch -- u )  \ per_chan_info flags of channel ch
  >r s" per_chan_info" cyw.wifi.name  r> over cyw.wifi.vbuf + c!   \ byte: unaligned
  4 + cyw.wifi.vbuf swap  cyw.wifi.getvar cyw.wifi.get cyw.wifi.ioctl cyw.wl.ok
  cyw.wifi.reply @ ;
: cyw.wl.chan? ( ch -- f )  \ may the radio send on channel ch? valid, not passive
  dup 1 #15 within 0= if drop false exit then  cyw.wl.chan-info $63 and 3 = ;
: cyw.wl.channels. ( -- )  \ channels the AP may use in the current country
  #15 1 do i cyw.wl.chan? if i . then loop ;
: cyw.wl.hw. ( addr -- )  \ the 6-byte MAC address at addr, hex with colons
  base @ >r hex  6 0 do dup i + c@ 0 <# # # #> type  i 5 < if [char] : emit then loop
  drop r> base ! ;
: cyw.wl.mac. ( -- )  \ MAC address, hex
  s" cur_etheraddr" 6 cyw.wifi.iovar@ cyw.wl.ok cyw.wl.hw. ;

\ While the AP is up, cyw.wl.task (task 3) reads every frame the chip sends
\ every 20 ms: once stations can join, frames arrive and must be read or the
\ chip's buffers fill. cyw.wl.frame (also run by cyw.wifi.answer through
\ cyw.wifi.hook) counts them and logs the join/leave events in a ring of 8.
\ Data frames are dropped: there is no IP stack yet.
8 constant cyw.wl.log#
variable cyw.wl.log  cyw.wl.log# 5 * cells cell- allot   \ ms, event, reason, MAC
variable cyw.wl.logn     \ events logged since power-up
variable cyw.wl.frames   \ data frames received (dropped)
variable cyw.wl.events   \ events received
: (cyw.wl.log) ( ev -- )  \ log the received event
  cyw.wl.logn @ cyw.wl.log# 1- and 5 * cells cyw.wl.log +  >r
  tick@ #1000 / r@ !  r@ cell+ !  cyw.wifi.event  dup #36 + cyw.wifi.b@ r@ 2 cells + !
  #48 + r> 3 cells + 6 move  1 cyw.wl.logn +! ;
: cyw.wl.frame ( -- )  \ count the received frame; log it if it is an event
  cyw.wifi.chan 2 = if 1 cyw.wl.frames +! exit then
  cyw.wifi.chan 1 <> if exit then
  cyw.wifi.event  dup #12 + cyw.wifi.bh@ $886C <> if drop exit then
  1 cyw.wl.events +!  #28 + cyw.wifi.b@ (cyw.wl.log) ;
: cyw.wl.events-ap ( -- )  \ events: deauth 6, assoc 8, reassoc 10, disassoc 12, authorized 136
  cyw.wl.buf #28 0 fill  $40 cyw.wl.buf 4 + c!  $15 cyw.wl.buf 5 + c!  1 cyw.wl.buf #21 + c!
  cyw.wl.buf #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;
: cyw.wl.ev$ ( ev -- c-addr u )
  case  6 of s" deauth" endof  8 of s" assoc" endof  #10 of s" reassoc" endof
    #12 of s" disassoc" endof  #136 of s" authorized" endof  s" ?" rot  endcase ;
: cyw.wl.log. ( -- )  \ the last 8 events: ms, event, reason, MAC
  cyw.wl.logn @  dup cyw.wl.log# - 0 max ?do
    i cyw.wl.log# 1- and 5 * cells cyw.wl.log +
    dup @ .  dup cell+ @ dup . cyw.wl.ev$ type space
    dup 2 cells + @ .  3 cells + cyw.wl.hw. cr
  loop ;
: cyw.wl.stats. ( -- )  \ frames and events received while the AP was up
  ." frames " cyw.wl.frames @ .  ." events " cyw.wl.events @ . ;

3 constant cyw.wl.task#
: (cyw.wl.poll) ( -- )  \ read every frame waiting
  cyw.up? 0= if exit then  begin cyw.wifi.recv while cyw.wl.frame repeat ;
: cyw.wl.task ( -- )  \ task: drain the chip's frames every 20 ms, silent
  begin  ['] (cyw.wl.poll) ['] cyw.locked catch if drop then  #20 ms  again ;
: cyw.wl.task.on ( -- )
  cyw.wl.task# task.active? if exit then
  ['] cyw.wl.task cyw.wl.task# task!  cyw.wl.task# +task  multi ;
: cyw.wl.task.off ( -- )
  cyw.wl.task# task.active? if cyw.wl.task# cyw.-task then ;

\ stations associated now: GET_ASSOCLIST {u32 max, then max MACs}; copied
\ out while the lock is held (another task's ioctl reuses cyw.wifi.rx)
variable cyw.wl.sta  #13 cells allot   \ u32 count, 8 MACs
: (cyw.wl.clients) ( -- f )
  8 cyw.wl.sta !  cyw.wl.sta #52 cyw.wlc.get-assoclist cyw.wifi.get (cyw.wifi.ioctl)
  dup if cyw.wifi.reply cyw.wl.sta #52 move then ;
: cyw.wl.clients ( -- n )  \ stations associated (up to 8); MACs at cyw.wl.sta cell+
  ['] (cyw.wl.clients) cyw.locked cyw.wl.ok  cyw.wl.sta @ 8 min ;
: cyw.wl.clients. ( -- )  \ MACs of the stations associated now
  cyw.wl.clients 0 ?do  cyw.wl.sta cell+ i 6 * + cyw.wl.hw. cr  loop ;

\ access point, open or WPA2 (AES, PSK; the firmware runs the handshake:
\ idauth): AP only, on interface 0
variable cyw.wl.ssid  9 cells allot   \ u32 bsscfg index 0, u32 len, 32 bytes
: cyw.wl.ssid! ( c-addr u -- )
  cyw.wl.ssid #40 0 fill  #32 min dup cyw.wl.ssid cell+ !  cyw.wl.ssid 8 + swap move ;
: cyw.wl.ap? ( -- f )  \ AP running?
  cyw.wl.up? 0= if false exit then
  s" bss" 8 cyw.wifi.iovar@ if @ 0<> else drop false then ;   \ name, index 0
variable cyw.wl.sec   \ for (cyw.wl.ap): false open, true WPA2 (cyw.wl.pmk)
variable cyw.wl.pmk  #16 cells allot   \ u16 len, u16 flags (1 = passphrase), 64 bytes
: cyw.wl.pmk! ( c-addr u -- )  \ WPA2 passphrase: 8 to 63 characters, else -24
  dup 8 #64 within 0= if 2drop #-24 throw then
  cyw.wl.pmk #68 0 fill  dup cyw.wl.pmk c!  1 cyw.wl.pmk 2 + c!  cyw.wl.pmk 4 + swap move ;
: (cyw.wl.ap) ( c-addr u ch -- )
  cyw.wl.up? 0= if drop 2drop #-268 throw then
  dup cyw.wl.chan? 0= if drop 2drop #-270 throw then
  >r cyw.wl.ssid!
  cyw.wlc.down cyw.wl.cmd  0 0 s" bsscfg:sup_wpa" cyw.wl.2u32!
  0 s" apsta" cyw.wl.u32!  cyw.wlc.up cyw.wl.cmd
  0 cyw.wlc.set-auth cyw.wl.cmd!  1 cyw.wlc.set-ap cyw.wl.cmd!
  cyw.wl.ssid #40 s" bsscfg:ssid" cyw.wifi.iovar! cyw.wl.ok
  r> cyw.wlc.set-channel cyw.wl.cmd!
  0 cyw.wl.sec @ 4 and s" bsscfg:wsec" cyw.wl.2u32!  0 s" mfp" cyw.wl.u32!  \ AES
  0 cyw.wl.sec @ $84 and s" bsscfg:wpa_auth" cyw.wl.2u32!   \ WPA2 PSK, WPA PSK
  cyw.wl.sec @ if  #100 ms
    cyw.wl.pmk #68 cyw.wlc.set-wsec-pmk cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok  then
  #22 s" 2g_mrate" cyw.wl.u32!            \ multicast 11 Mb/s (units of 500 kb/s)
  ['] cyw.wl.frame cyw.wifi.hook !  cyw.wl.events-ap  cyw.wl.task.on
  0 1 s" bss" cyw.wl.2u32! ;              \ BSS up: beacons start
: cyw.wl.ap ( c-addr u ch -- )  \ open AP named c-addr u on channel ch
  false cyw.wl.sec !  (cyw.wl.ap) ;
: cyw.wl.ap.wpa2 ( c-addr1 u1 c-addr2 u2 ch -- )  \ WPA2 AP: name 1, passphrase 2
  >r cyw.wl.pmk!  true cyw.wl.sec !  r> (cyw.wl.ap) ;
: cyw.wl.ap.off ( -- )  \ stop the AP, radio back up as a station
  cyw.wl.task.off  0 cyw.wifi.hook !
  cyw.wl.up? 0= if exit then  cyw.wl.events-off
  0 0 s" bss" cyw.wl.2u32!  0 cyw.wlc.set-ap cyw.wl.cmd!
  cyw.wlc.down cyw.wl.cmd  1 s" apsta" cyw.wl.u32!  cyw.wlc.up cyw.wl.cmd ;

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
  ." firmware running (F2 ready) after " #1000 / . ." ms, bus status "
  cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ hex u. decimal cr ;

: c3 ( -- )  \ stage C3: BT firmware, rings, HCI Reset
  cyw.up  cyw.bt.up
  ." BT ready, rings at " cyw.bt.ring @ hex u. ." ctrl " cyw.bt.ctrl 4 cyw.bp@ u.
  decimal cr  ." HCI Reset: "  cyw.hci.reset 0= if exit then  #500 cyw.hci.recv drop ;

: c4 ( -- )  \ stage C4: advertise "AmForth"
  cyw.up  cyw.bt.up
  ." HCI Reset:   "  cyw.hci.reset cyw.hci.done 0= if exit then
  cyw.le.adv-on if ." advertising as AmForth (C0:FF:EE:A3:F0:42)" cr then ;

: l0 ( -- )  \ stage L0: read the frames the firmware sends after cyw.up
  cyw.up  ." bus status " cyw.spi.f-bus cyw.spi.bus-status 4 cyw.spi@ hex u. decimal cr
  8 0 do
    #200 cyw.wifi.wait ?dup 0= if ." no more frames" cr leave then
    ." frame, " dup . ." bytes: "  cyw.wifi.read
    cyw.wifi.valid? if cyw.wifi.credit! cyw.wifi.. else ." bad SDPCM header" cr then
    cyw.wifi.rx cyw.wifi.rx# @ #64 min cyw.wifi.dump
  loop  ." next seq " cyw.wifi.seq @ .  ." credit " cyw.wifi.credit @ . cr ;

: cyw.wifi.cdc. ( -- )  \ print the CDC header of the reply
  base @ >r decimal  ." cmd " cyw.wifi.cdc @ .  ." len " cyw.wifi.cdc 4 + @ .
  ." flags " cyw.wifi.cdc 8 + cyw.wifi.h@ .  ." id " cyw.wifi.cdc #10 + cyw.wifi.h@ .
  ." status " cyw.wifi.status .  r> base ! cr ;
: l1 ( -- )  \ stage L1: first ioctl, read the Wi-Fi MAC address (cur_etheraddr)
  cyw.up  cyw.wifi.drain  true cyw.wifi.trace !
  ." credit " cyw.wifi.credit @ . cr
  s" cur_etheraddr" 6 cyw.wifi.iovar@  ." reply: " cyw.wifi.cdc.
  0= if drop exit then
  ." MAC " base @ >r hex  6 0 do dup i + c@ cyw.hci.c. loop drop  r> base !
  ."  next seq " cyw.wifi.seq @ .  ." credit " cyw.wifi.credit @ . cr ;

: l2 ( -- )  \ stage L2: first iovar set: LED (chip GPIO 0) on
  cyw.up  cyw.wifi.drain  true cyw.wifi.trace !
  ." LED on: "  true 0 cyw.gpio!  cyw.wifi.cdc.
  if ." LED should be on" else ." gpioout failed" then cr ;

: l3 ( -- )  \ stage L3: LED words with BT advertising on
  c4  true cyw.wifi.trace !
  ." cyw.up? " cyw.up? .
  cyw.wifi.id @  led.init  ." led.init ids " cyw.wifi.id @ swap - .
  tick@ #10 0 do ^led loop tick@ swap -  ." toggle " #10 / . ." us"
  +led ."  LED on, led? " led? . cr ;

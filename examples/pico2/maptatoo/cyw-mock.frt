\ SPDX-License-Identifier: GPL-3.0-only
\ Minimal CYW43439 mock layer for running maptatoo.frt tests on QEMU.
\ Provides only the cyw.* words referenced by maptatoo.frt, plus TX/RX
\ capture helpers (mock.*) for assertions in tests.fr.

decimal

\ QEMU images default to TASKN=4, while mtt.task# is 5 (Pico 2 W TASKN=8).
: task.active? ( n -- f )
  dup taskn < if task.active? else drop false then ;

$18000c7c constant cyw.bt.ctrl
$18000d6c constant cyw.bt.host-ctrl
1 #24 lshift constant cyw.bt.fw-rdy
1 #24 lshift constant cyw.bt.sw-rdy

variable cyw.lock       true cyw.lock !
variable cyw.bt.ring
variable cyw.bt.hc
variable cyw.bt.rx      #256 cell- allot
variable cyw.bt.rx#
variable cyw.bt.rxtype
variable cyw.hci.pkt    #64 cell- allot
variable cyw.hci.n
variable cyw.le.name    7 cells allot
variable cyw.le.mfr     7 cells allot

\ Mock state & counters
variable mock.bt.ctrl
variable mock.bt.hctrl
variable mock.up.flag
variable mock.up.calls
variable mock.btup.calls
variable mock.drain.calls
variable mock.lock.depth
variable mock.lock.err
variable mock.tx.ok     true mock.tx.ok !
variable mock.tx.buf    #256 cell- allot
variable mock.tx.len
variable mock.tx.type
variable mock.tx.count
variable mock.le.upd.ok true mock.le.upd.ok !
variable mock.le.upd.n

\ 4-slot FIFO queue for simulated BT->host packets returned by cyw.bt.recv
4 constant mock.rxq.max
#264 constant mock.rxq.stride \ type (4) + len (4) + data (256)
variable mock.rxq       mock.rxq.max mock.rxq.stride * cell- allot
variable mock.rxq.head
variable mock.rxq.tail
variable mock.rxq.cnt

: mock.rxq.slot ( i -- addr )  mock.rxq.stride * mock.rxq + ;
: mock.rxq.reset ( -- )  0 mock.rxq.head !  0 mock.rxq.tail !  0 mock.rxq.cnt ! ;
: mock.rx.push ( addr len type -- )
  mock.rxq.cnt @ mock.rxq.max >= abort" mock.rx.push: full"
  mock.rxq.tail @ mock.rxq.slot >r
  r@ !  dup r@ cell+ !  r> 2 cells + swap move
  mock.rxq.tail @ 1+ mock.rxq.max mod mock.rxq.tail !
  1 mock.rxq.cnt +! ;

: mock.tx.reset ( -- )
  0 mock.tx.len !  0 mock.tx.type !  0 mock.tx.count !
  true mock.tx.ok ! ;

: mock.reset ( -- )
  mock.rxq.reset  mock.tx.reset
  0 mock.bt.ctrl !  0 mock.bt.hctrl !  0 cyw.bt.ring !  0 cyw.bt.hc !
  0 mock.up.calls !  0 mock.btup.calls !  0 mock.drain.calls !
  0 mock.lock.depth !  0 mock.lock.err !  0 mock.le.upd.n !
  true mock.up.flag !  true mock.le.upd.ok !
  0 cyw.le.name c!  0 cyw.le.mfr c! ;

: cyw.locked ( i*x xt -- j*x )
  1 mock.lock.depth +!
  mock.lock.depth @ 1 > if 1 mock.lock.err +! then
  catch  -1 mock.lock.depth +!  throw ;

: cyw.up? ( -- f )  mock.up.flag @ ;
: cyw.up ( -- )  1 mock.up.calls +!  true mock.up.flag ! ;
: cyw.bt.up ( -- )
  1 mock.btup.calls +!
  $6861C cyw.bt.ring !  cyw.bt.sw-rdy cyw.bt.hc !
  cyw.bt.fw-rdy mock.bt.ctrl !  cyw.bt.sw-rdy mock.bt.hctrl ! ;
: cyw.wifi.drain ( -- )  1 mock.drain.calls +! ;
: cyw.-task ( n -- )  drop ;

: cyw.bp@ ( addr len -- x )
  drop dup cyw.bt.ctrl = if drop mock.bt.ctrl @ exit then
  cyw.bt.host-ctrl = if mock.bt.hctrl @ exit then  0 ;

: cyw.bt.send ( addr len type -- f )
  mock.tx.type !  dup mock.tx.len !
  mock.tx.buf swap move
  1 mock.tx.count +!  mock.tx.ok @ ;

: cyw.bt.recv ( -- f )
  mock.rxq.cnt @ 0= if false exit then
  mock.rxq.head @ mock.rxq.slot >r
  r@ @ cyw.bt.rxtype !  r@ cell+ @ dup cyw.bt.rx# !
  r> 2 cells + cyw.bt.rx rot move
  mock.rxq.head @ 1+ mock.rxq.max mod mock.rxq.head !
  -1 mock.rxq.cnt +!  true ;

: cyw.hci.b, ( c -- )  cyw.hci.pkt cyw.hci.n @ + c!  1 cyw.hci.n +! ;
: cyw.hci.w, ( u -- )  dup cyw.hci.b,  8 rshift cyw.hci.b, ;
: cyw.hci.cmd ( opcode plen -- )  0 cyw.hci.n !  swap cyw.hci.w, cyw.hci.b, ;
: cyw.hci.zeros, ( n -- )  0 ?do  0 cyw.hci.b,  loop ;
: (cyw.hci.send) ( -- f )  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send ;
: cyw.hci.send ( -- f )  ['] (cyw.hci.send) cyw.locked ;
: cyw.hci.reset ( -- f )  $0C03 0 cyw.hci.cmd cyw.hci.send ;

: cyw.le.random-addr ( -- f )
  $2005 6 cyw.hci.cmd
  $42 cyw.hci.b, $F0 cyw.hci.b, $A3 cyw.hci.b,
  $EE cyw.hci.b, $FF cyw.hci.b, $C0 cyw.hci.b,
  cyw.hci.send ;
: cyw.le.adv-enable ( f -- f )
  $200A 1 cyw.hci.cmd  0<> 1 and cyw.hci.b,  cyw.hci.send ;
: cyw.le.name! ( c-addr u -- )
  dup cyw.le.name c!  cyw.le.name 1+ swap move ;
: cyw.le.update ( -- f )
  1 mock.le.upd.n +!  mock.le.upd.ok @ ;

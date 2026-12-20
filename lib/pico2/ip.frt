\ ip.frt: an IP address by DHCP, and answers to ping (Pico 2 W).
\ Needs wifi.frt: loaded from the board's file system if it is not there.
\
\   fs.include ip.frt
\   wifi.join
\   ip.up              asks the router for an address, and keeps it
\   ip.                shows it, and how many pings were answered
\   ip.down            stops; wifi.leave leaves the network
\
\ Task 5 does the work and is the only one that takes and sends frames.
\ If the network is lost the address goes; a new one is asked for after
\ the next wifi.join. Addresses are one cell, 192.168.0.1 = $C0A80001.
\ Not done: fragments, and asking if the address given is already in use.

[defined] wifi.join 0= [if] fs.include wifi.frt [then]

5 constant ip.task#
$400B0028 constant ip.timer       \ TIMER0 of the RP2350, microseconds

\ --- state ---

variable ip.addr                  \ 0: none
variable ip.mask
variable ip.router
variable ip.dns
variable ip.server                \ the DHCP server
variable ip.offer                 \ the address it offers
variable ip.lease                 \ seconds
variable ip.since                 \ ip.sec when the lease was asked for
variable ip.asked                 \ ip.sec of the last request
variable ip.state                 \ ip.s.*
variable ip.due                   \ ip.sec of the next step
variable ip.tries
variable ip.xid                   \ number of this DHCP exchange
variable ip.sec                   \ seconds counted
variable ip.us                    \ ip.timer at the last one
variable ip.pings                 \ answered
variable ip.bad                   \ packets with a wrong length or checksum
8 buffer: ip.me                   \ the board's hardware address
#1516 buffer: ip.tx               \ the frame being made
variable ip.p                     \ next byte in it
variable ip.ob                    \ DHCP options received: start, end
variable ip.oe
variable ip.tcp                   \ xt ( a n -- ) for TCP packets, 0: none (tcp.frt)
variable ip.poll                  \ xt ( -- ) run by the task at each turn, 0: none
variable ip.uin                   \ xt ( a n -- ) for UDP, n bytes of data at a + 42
variable ip.uturn                 \ as ip.poll, for who uses UDP (ntp.frt)
variable ip.hop                   \ where ip.route sends: the router or a neighbour
variable ip.hop?                  \ true: its hardware address is known
variable ip.asked-hop             \ ip.timer when we asked for it
8 buffer: ip.hopmac

0 constant ip.s.off
1 constant ip.s.discover
2 constant ip.s.request
3 constant ip.s.bound
4 constant ip.s.renew

: ip.tick ( -- )                  \ often enough: within 71 minutes
  begin ip.timer @ ip.us @ - #1000000 u< 0= while
    #1000000 ip.us +! 1 ip.sec +!
  repeat ;
: ip.due? ( -- f ) ip.sec @ ip.due @ - 0< 0= ;
: ip.in ( sec -- ) ip.sec @ + ip.due ! ;

\ --- bytes, high byte first, and the checksum ---

: ip.h! ( u a -- ) over 8 rshift over c! 1+ c! ;
: ip.b, ( c -- ) ip.p @ c! 1 ip.p +! ;
: ip.h, ( u -- ) ip.p @ ip.h! 2 ip.p +! ;
: ip.w, ( u -- ) dup #16 rshift ip.h, $FFFF and ip.h, ;
: ip.mac, ( a -- ) ip.p @ 6 move 6 ip.p +! ;
: ip.sum ( u a n -- u )           \ add n bytes as 16-bit numbers
  dup 1 and if 1- 2dup + c@ 8 lshift else 0 then >r
  over + swap ?do i cyw.wifi.bh@ + 2 +loop r> + ;
: ip.fold ( u -- u )
  dup #16 rshift swap $FFFF and + dup #16 rshift + $FFFF and ;
: ip.check ( a n -- u ) 0 -rot ip.sum ip.fold $FFFF xor ; \ 0: right

: ip.frame! ( mac type -- )       \ start a frame in ip.tx
  ip.tx #1516 0 fill ip.tx ip.p ! swap ip.mac, ip.me ip.mac, ip.h, ;
: ip.send ( -- ) ip.tx ip.p @ over - wifi.send drop ;
create ip.all $FF c, $FF c, $FF c, $FF c, $FF c, $FF c, 0 c, 0 c,

\ --- ARP: who has this address ---

: ip.arp! ( op mac ip -- )        \ an ARP frame to mac about ip
  over $0806 ip.frame! rot
  1 ip.h, $0800 ip.h, $0604 ip.h, ip.h,
  ip.me ip.mac, ip.addr @ ip.w, swap ip.mac, ip.w, ip.send ;
: ip.heard ( a -- )               \ an ARP answer from ip.hop?
  dup #20 + cyw.wifi.bh@ 2 = over #28 + cyw.wifi.b@ ip.hop @ = and if
    #22 + ip.hopmac 6 move true ip.hop? !
  else drop then ;
: ip.arp ( a n -- )
  drop dup ip.heard dup #20 + cyw.wifi.bh@ 1 = ip.addr @ 0<> and
  over #38 + cyw.wifi.b@ ip.addr @ = and if
    2 swap dup #22 + swap #28 + cyw.wifi.b@ ip.arp!
  else drop then ;

\ --- sending UDP, only in the ip task ---
\ dst ip.route if dst sport dport ip.udp< ip.b, ip.h, ip.w, ... ip.udp> then
: ip.route ( dst -- f )           \ true: ready; false: asked, try again later
  dup ip.addr @ xor ip.mask @ and if drop ip.router @ then
  dup ip.hop @ = if
    ip.hop? @ if drop true exit then
    ip.timer @ ip.asked-hop @ - #500000 u< if drop false exit then
  then
  dup ip.hop ! false ip.hop? ! ip.timer @ ip.asked-hop !
  1 ip.all rot ip.arp! false ;
: ip.udp< ( dst sport dport -- )
  ip.hopmac $0800 ip.frame!
  $4500 ip.h, 0 ip.h, ip.timer @ $FFFF and ip.h, $4000 ip.h, $4011 ip.h, 0 ip.h,
  ip.addr @ ip.w, rot ip.w, swap ip.h, ip.h, 0 ip.w, ;
: ip.udp> ( -- )                  \ lengths and checksums, send
  ip.p @ ip.tx #34 + - dup ip.tx #38 + ip.h! dup #20 + ip.tx #16 + ip.h!
  ip.tx #14 + #20 ip.check ip.tx #24 + ip.h!
  dup #17 + ip.tx #26 + 8 ip.sum ip.tx #34 + rot ip.sum
  ip.fold $FFFF xor ?dup 0= if $FFFF then ip.tx #40 + ip.h! ip.send ;

\ --- DHCP ---

: ip.dhcp! ( type -- )            \ ask: 1 discover, 3 request
  ip.all $0800 ip.frame!
  $4500 ip.h, #328 ip.h, ip.xid @ $FFFF and ip.h, 0 ip.h, $4011 ip.h, 0 ip.h,
  ip.addr @ ip.w, -1 ip.w,
  ip.tx #14 + #20 ip.check ip.tx #24 + ip.h!
  #68 ip.h, #67 ip.h, #308 ip.h, 0 ip.h,
  $01010600 ip.w, ip.xid @ ip.w, 0 ip.w, ip.addr @ ip.w,
  #12 ip.p +! ip.me ip.mac, #202 ip.p +! $63825363 ip.w,
  #53 ip.b, 1 ip.b, ip.b,
  ip.state @ ip.s.request = if
    #50 ip.b, 4 ip.b, ip.offer @ ip.w, #54 ip.b, 4 ip.b, ip.server @ ip.w,
  then
  #55 ip.b, 4 ip.b, $01030633 ip.w,
  #12 ip.b, 6 ip.b, s" pico2w" ip.p @ swap move 6 ip.p +! #255 ip.b,
  ip.tx #342 + ip.p ! ip.sec @ ip.asked ! ip.send ;
: ip.restart ( -- )               \ no address: start from the beginning
  0 ip.addr ! false ip.hop? ! ip.s.discover ip.state ! ip.sec @ ip.due !
  ip.timer @ ip.me 2 + cyw.wifi.b@ xor ip.xid ! ;

: ip.opt ( code -- a n | 0 )      \ find an option in the answer
  >r ip.ob @ begin dup ip.oe @ u< while
    dup c@ dup #255 = if 2drop r> drop 0 exit then
    0= if 1+ else
      dup 1+ c@ over + 2 + ip.oe @ u> if drop r> drop 0 exit then
      dup c@ r@ = if
        r> drop dup 2 + swap 1+ c@ ?dup 0= if drop 0 then exit
      then
      dup 1+ c@ + 2 +
    then
  repeat drop r> drop 0 ;
: ip.opt@ ( code -- u )           \ its first 4 bytes, 0 if not there
  ip.opt dup 0= if exit then 4 < if drop 0 else cyw.wifi.b@ then ;

: ip.offered ( a -- )
  #16 + cyw.wifi.b@ dup 0= if drop exit then
  ip.offer ! #54 ip.opt@ ip.server ! 0 ip.tries !
  ip.s.request ip.state ! ip.sec @ ip.due ! ;
: ip.given ( a -- )
  #16 + cyw.wifi.b@ dup 0= if drop exit then ip.addr !
  1 ip.opt@ ip.mask ! 3 ip.opt@ ip.router ! 6 ip.opt@ ip.dns !
  #51 ip.opt@ ip.lease ! ip.asked @ ip.since !
  ip.s.bound ip.state ! 1 ip.all ip.addr @ ip.arp! ;
: ip.waiting? ( -- f )
  ip.state @ dup ip.s.request = swap ip.s.renew = or ;
: ip.dhcp ( a n -- )              \ a message from a DHCP server
  dup #244 < if 2drop exit then
  over + ip.oe ! dup #240 + ip.ob !
  dup c@ 2 = over 4 + cyw.wifi.b@ ip.xid @ = and
  over #236 + cyw.wifi.b@ $63825363 = and
  over #28 + 6 ip.me 6 compare 0= and 0= if drop exit then
  #53 ip.opt dup if drop c@ then
  case
    2 of ip.state @ ip.s.discover = if ip.offered else drop then endof
    5 of ip.waiting? if ip.given else drop then endof
    6 of drop ip.waiting? if ip.restart then endof
    nip
  endcase ;

: ip.expired? ( n -- f )          \ 1/n of the lease is over
  ip.lease @ swap rshift ip.sec @ ip.since @ - u> 0= ;
: ip.timers ( -- )
  ip.state @ case
    ip.s.discover of
      ip.due? if 1 ip.dhcp! 3 ip.in then
    endof
    ip.s.request of
      ip.due? if
        1 ip.tries +! ip.tries @ 4 > if ip.restart else 3 ip.dhcp! 3 ip.in then
      then
    endof
    ip.s.bound of
      1 ip.expired? if ip.s.renew ip.state ! ip.sec @ ip.due ! then
    endof
    ip.s.renew of
      0 ip.expired? if ip.restart else ip.due? if 3 ip.dhcp! #30 ip.in then then
    endof
  endcase ;

\ --- IPv4 ---

: ip.echo ( a n -- )              \ a: frame, n: its length; answer a ping
  over #34 + c@ 8 <> if 2drop exit then
  over #34 + over #34 - ip.check if 2drop 1 ip.bad +! exit then
  dup >r over 6 + $0800 ip.frame! ( a n )
  #14 - swap #14 + swap ip.tx #14 + swap move
  ip.tx #26 + ip.tx #30 + 4 move ip.addr @ ip.tx #26 + ip.p ! ip.w,
  $4001 ip.tx #22 + ip.h! 0 ip.tx #24 + ip.h!
  ip.tx #14 + #20 ip.check ip.tx #24 + ip.h!
  0 ip.tx #34 + ip.h! 0 ip.tx #36 + ip.h!
  ip.tx #34 + r@ #34 - ip.check ip.tx #36 + ip.h!
  ip.tx r> + ip.p ! ip.send 1 ip.pings +! ;
: ip.dhcp? ( a -- f )             \ from a DHCP server to us
  dup #34 + cyw.wifi.bh@ #67 = swap #36 + cyw.wifi.bh@ #68 = and ;
: ip.udp? ( a n -- a u f )        \ u: bytes of data; false: damaged
  over #38 + cyw.wifi.bh@ ( a n u ) \ UDP length
  swap #34 - over < over 8 < or if drop 0 false exit then
  over #40 + cyw.wifi.bh@ if
    2dup dup #17 + 2 pick #26 + 8 ip.sum -rot swap #34 + swap ip.sum
    ip.fold $FFFF <> if drop 0 false exit then
  then 8 - true ;
: ip.udp ( a n -- )               \ DHCP, or whoever set ip.uin
  dup #42 < if 2drop exit then
  over #30 + cyw.wifi.b@ ip.addr @ = ip.uin @ 0<> and 2 pick ip.dhcp? or 0= if
    2drop exit
  then
  ip.udp? 0= if 2drop 1 ip.bad +! exit then
  over ip.dhcp? if swap #42 + swap ip.dhcp else
    ip.uin @ ?dup if execute else 2drop then
  then ;
: ip.v4 ( a n -- )
  over #14 + c@ $45 <> if 2drop exit then
  over #20 + cyw.wifi.bh@ $3FFF and if 2drop exit then
  over #14 + #20 ip.check if 2drop 1 ip.bad +! exit then
  over #16 + cyw.wifi.bh@ #14 + ( a n len )
  2dup < over #42 < or if drop 2drop 1 ip.bad +! exit then nip
  over #23 + c@ case
    1 of
      over #30 + cyw.wifi.b@ ip.addr @ = ip.addr @ 0<> and
      if ip.echo else 2drop then
    endof
    6 of
      over #30 + cyw.wifi.b@ ip.addr @ = ip.addr @ 0<> and ip.tcp @ 0<> and
      if ip.tcp @ execute else 2drop then
    endof
    #17 of ip.udp endof
    >r 2drop r>
  endcase ;

\ --- the task ---

: ip.frame ( a n -- )
  over #12 + cyw.wifi.bh@ $0806 = if ip.arp else ip.v4 then ;
: ip.step ( -- )
  ip.tick
  wifi.linked @ 0= if ip.state @ ip.s.discover <> if ip.restart then exit then
  4 0 do
    wifi.recv ?dup 0= if leave then
    ['] ip.frame catch if 2drop then wifi.next
  loop ip.timers ip.uturn @ ?dup if execute then ip.poll @ ?dup if execute then ;
: ip.task ( -- ) begin ['] ip.step catch drop 5 ms again ; \ silent

\ --- words to type ---

: ip.n ( u -- ) 0 u.r ;
: ip.type ( ip -- )               \ as 192.168.0.1
  base @ >r decimal
  dup #24 rshift ip.n ." ." dup #16 rshift $FF and ip.n ." ."
  dup 8 rshift $FF and ip.n ." ." $FF and ip.n r> base ! ;
: ip. ( -- )
  ip.addr @ 0= if ." no address" cr exit then
  ." address " ip.addr @ ip.type ."  mask " ip.mask @ ip.type
  ."  router " ip.router @ ip.type cr
  ." lease " ip.lease @ u. ." s, " ip.sec @ ip.since @ - u. ." s old, pings "
  ip.pings @ u. ." bad " ip.bad @ u. cr ;
: ip.down ( -- )
  ip.task# task.active? if ip.task# cyw.-task then
  0 ip.addr ! ip.s.off ip.state ! ;
: ip.up ( -- )                    \ get an address, wait up to 15 s for it
  wifi.linked @ 0= if ." not joined (wifi.join)" cr exit then
  ip.down s" cur_etheraddr" 6 cyw.wifi.iovar@ cyw.wl.ok ip.me 6 move
  begin wifi.recv while drop wifi.next repeat
  ip.timer @ ip.us ! ip.restart
  ['] ip.task ip.task# task! ip.task# +task multi
  #1500 0 do ip.addr @ if leave then #10 ms loop ip. ;

\ tcp.frt: the Forth prompt over the network (Pico 2 W), TCP port 23.
\ Needs ip.frt: loaded from the board's file system if it is not there.
\
\   fs.include tcp.frt
\   wifi.join ip.up    as in ip.frt
\   tcp.up             the prompt is on the network too
\   tcp.               connected or not
\   tcp.down           no more; USB and UART stay as they are
\
\ On the Mac, with the address ip. shows:
\   stty raw -echo; nc 192.168.0.1 23; stty sane
\ and to leave, close the window, or type tcp.down.
\
\ NO PASSWORD AND NO CHECK OF WHO CONNECTS: anyone on the network gets the
\ prompt, and all of it is sent in the clear. Only for a network you trust.
\
\ One connection; a new one takes the place of the old. Output goes to all
\ of UART, USB and network, keys are taken from any. A terminal that stops
\ reading holds the prompt up for 5 s, then its output is dropped.
\ The ip task (5) sends and receives; the prompt only fills and empties
\ two ring buffers. Loaded in RAM: tcp.down before empty.ram.

\ loaded again: the copy before off first
[defined] tcp.down [if] tcp.down [then]

[defined] ip.up 0= [if] fs.include ip.frt [then]

#23 constant tcp.port
#2048 constant tcp.size           \ each ring, a power of 2
tcp.size buffer: tcp.tb           \ to send
tcp.size buffer: tcp.rb           \ received

\ --- state ---

0 constant tcp.s.listen
1 constant tcp.s.syn              \ answered a SYN, waiting for the ACK
2 constant tcp.s.open

variable tcp.state
8 buffer: tcp.mac                 \ the other side: hardware address
variable tcp.peer                 \ its address
variable tcp.pport                \ its port
variable tcp.mss                  \ the most data it takes in one segment
variable tcp.wnd                  \ how much it has room for
variable tcp.irs                  \ its first sequence number
variable tcp.iss                  \ ours
variable tcp.rcv                  \ the next one expected from it
variable tcp.adv                  \ the end of the room we told it about

\ bytes counted since the start: byte n has sequence number iss + 1 + n
variable tcp.ti                   \ put in tcp.tb
variable tcp.ts                   \ sent
variable tcp.ta                   \ acknowledged
variable tcp.ri                   \ put in tcp.rb
variable tcp.ro                   \ taken out

variable tcp.fin                  \ true: close when all is sent
variable tcp.fout                 \ true: our FIN is sent
variable tcp.pfin                 \ true: the other side has finished
variable tcp.ackdue               \ true: an ACK is owed
variable tcp.t0                   \ ip.timer when the wait for an ACK began
variable tcp.rto                  \ how long to wait, microseconds
variable tcp.tries
variable tcp.busy                 \ ip.timer at the last byte in or out
variable tcp.last                 \ ip.timer when data was last sent
variable tcp.stuck                \ true: output dropped, the ring is full
variable tcp.resent               \ timeouts, all connections

\ another server on other ports (http.frt), 0: none
variable tcp.more                 \ xt ( -- ), a segment is in tcp.a tcp.d ...
variable tcp.more-turn            \ xt ( -- ), at each turn of the ip task
variable tcp.prompt               \ true: the prompt is on port 23

: tcp.min ( n n -- n ) min 0 max ;
: tcp.free ( -- n ) tcp.size tcp.ri @ tcp.ro @ - - ;
: tcp.late? ( t us -- f ) ip.timer @ rot - u< ; \ more than us since t
: tcp.calm ( -- ) ip.timer @ tcp.t0 ! #300000 tcp.rto ! 0 tcp.tries ! ;
: tcp.close ( -- ) tcp.s.listen tcp.state ! 0 tcp.fin ! 0 tcp.fout ! ;

\ --- sending a segment ---

: tcp.head ( mac ip n -- )        \ Ethernet and IPv4, n bytes of TCP
  rot $0800 ip.frame!
  $4500 ip.h, #20 + ip.h, ip.timer @ $FFFF and ip.h, $4000 ip.h,
  $4006 ip.h, 0 ip.h, ip.addr @ ip.w, ip.w,
  ip.tx #14 + #20 ip.check ip.tx #24 + ip.h! ;
: tcp.psum ( a n -- u )           \ checksum of the TCP part; 0: right
  dup 6 + 2 pick 8 - 8 ip.sum -rot ip.sum ip.fold $FFFF xor ;
: tcp.tail ( -- )                 \ fill the checksum in, send
  ip.tx #34 + ip.p @ over - tcp.psum ip.tx #50 + ip.h! ip.send ;

: tcp.copy ( from n -- )          \ bytes of tcp.tb to the frame
  0 ?do dup i + tcp.size 1- and tcp.tb + c@ ip.b, loop drop ;
: tcp.out ( from n flags -- )     \ from: count of the first byte, -1: SYN
  >r tcp.mac tcp.peer @ 2 pick #20 + r@ 2 and if 4 + then tcp.head
  tcp.port ip.h, tcp.pport @ ip.h,
  over tcp.iss @ + 1+ ip.w, tcp.rcv @ ip.w,
  r@ r@ 2 and if $6000 else $5000 then or ip.h,
  tcp.free dup ip.h, tcp.rcv @ + tcp.adv ! 0 ip.w,
  r> 2 and if $02040400 ip.w, then \ at most 1024 bytes in a segment
  tcp.copy tcp.tail 0 tcp.ackdue ! ;
: tcp.ack ( -- ) tcp.ts @ tcp.fout @ if 1+ then 0 $10 tcp.out ;
: tcp.synack ( -- ) -1 0 $12 tcp.out ;

\ --- the segment received ---

variable tcp.a                    \ the frame
variable tcp.d                    \ its data: address
variable tcp.dn                   \ and length
variable tcp.f                    \ flags: 1 FIN, 2 SYN, 4 RST, 16 ACK
variable tcp.sq                   \ sequence number
variable tcp.ak                   \ acknowledge number

: tcp.parse ( a n -- f )          \ false: damaged
  dup #54 < if 2drop false exit then
  over #34 + over #34 - tcp.psum if 2drop false exit then
  over #46 + c@ 4 rshift cells ( a n h )
  dup #20 < if drop 2drop false exit then
  #34 + 2dup < if drop 2drop false exit then
  swap over - tcp.dn ! over + tcp.d ! dup tcp.a !
  dup #47 + c@ tcp.f ! dup #38 + cyw.wifi.b@ tcp.sq !
  #42 + cyw.wifi.b@ tcp.ak ! true ;
: tcp.flag? ( n -- f ) tcp.f @ and 0<> ;
: tcp.mine? ( -- f )              \ from the connection we have
  tcp.state @ tcp.s.listen <> tcp.a @ #26 + cyw.wifi.b@ tcp.peer @ = and
  tcp.a @ #34 + cyw.wifi.bh@ tcp.pport @ = and ;
: tcp.refuse ( -- )               \ answer with RST
  4 tcp.flag? if exit then
  tcp.a @ 6 + tcp.a @ #26 + cyw.wifi.b@ #20 tcp.head
  tcp.a @ #36 + cyw.wifi.bh@ ip.h, tcp.a @ #34 + cyw.wifi.bh@ ip.h,
  $10 tcp.flag? if tcp.ak @ else 0 then ip.w,
  tcp.sq @ tcp.dn @ + 1 tcp.flag? - 2 tcp.flag? - ip.w,
  $5014 ip.h, 0 ip.h, 0 ip.w, tcp.tail ;

: tcp.mss? ( -- u )               \ the MSS option of a SYN, 536 without
  tcp.a @ #54 + begin dup tcp.d @ u< while
    dup c@ dup 0= if 2drop #536 exit then
    1 = if 1+ else
      dup c@ 2 = if 2 + cyw.wifi.bh@ exit then
      dup 1+ c@ 2 max +
    then
  repeat drop #536 ;
: tcp.syn ( -- )                  \ a SYN: a copy of the last, or a new one
  tcp.mine? tcp.sq @ tcp.irs @ = and if
    tcp.state @ tcp.s.syn = if tcp.synack else tcp.ack then exit
  then
  tcp.close tcp.a @ 6 + tcp.mac 6 move
  tcp.a @ #26 + cyw.wifi.b@ tcp.peer ! tcp.a @ #34 + cyw.wifi.bh@ tcp.pport !
  tcp.mss? #64 max #1024 min tcp.mss ! tcp.a @ #48 + cyw.wifi.bh@ tcp.wnd !
  tcp.sq @ dup tcp.irs ! 1+ tcp.rcv ! ip.timer @ tcp.iss !
  0 tcp.ti ! 0 tcp.ts ! 0 tcp.ta ! 0 tcp.ri ! 0 tcp.ro !
  0 tcp.pfin ! 0 tcp.stuck ! tcp.calm
  tcp.s.syn tcp.state ! tcp.synack ;

: tcp.put ( c -- )                \ a byte into tcp.tb, there is room
  tcp.ti @ tcp.size 1- and tcp.tb + c! 1 tcp.ti +! ip.timer @ tcp.busy ! ;
: tcp.hello ( -- )
  s" AmForth, press Return" 0 ?do dup i + c@ tcp.put loop drop
  #13 tcp.put #10 tcp.put ;
: tcp.acked ( -- )                \ what its acknowledge number covers
  tcp.a @ #48 + cyw.wifi.bh@ tcp.wnd ! 0 tcp.tries !
  tcp.ak @ tcp.iss @ - 1- ( c )
  dup tcp.ta @ - 1 < if drop exit then
  dup tcp.ti @ - tcp.fin @ if 1- then 0> if drop exit then
  dup tcp.ti @ - 0> if drop tcp.close exit then \ our FIN too: the end
  dup tcp.ta ! dup tcp.ts @ - 0> if tcp.ts ! else drop then tcp.calm ;
: tcp.store ( a n -- )
  dup tcp.rcv +! 0 ?do
    dup i + c@ tcp.ri @ tcp.size 1- and tcp.rb + c! 1 tcp.ri +!
  loop drop ip.timer @ tcp.busy ! ;
: tcp.data ( -- )
  tcp.rcv @ tcp.sq @ - ( off )    \ bytes of it we have already
  tcp.dn @ 0= 1 tcp.flag? 0= and if
    if true tcp.ackdue ! then exit
  then
  true tcp.ackdue !
  dup 0< if drop exit then        \ some are missing before it
  tcp.dn @ over - ( off new )
  dup 0< if 2drop exit then
  dup tcp.free min ( off new take )
  2dup > >r nip tcp.d @ rot + swap tcp.store
  r> 0= 1 tcp.flag? and if 1 tcp.rcv +! true tcp.pfin ! then ;

: tcp.in ( a n -- )               \ a TCP packet for us
  tcp.parse 0= if 1 ip.bad +! exit then
  tcp.a @ #36 + cyw.wifi.bh@ tcp.port <> if
    tcp.more @ ?dup if execute else tcp.refuse then exit
  then
  tcp.prompt @ 0= if tcp.refuse exit then
  2 tcp.flag? if $14 tcp.flag? 0= if tcp.syn then exit then
  tcp.mine? 0= if tcp.refuse exit then
  4 tcp.flag? if tcp.sq @ tcp.rcv @ = if tcp.close then exit then
  $10 tcp.flag? 0= if exit then
  tcp.state @ tcp.s.syn = if
    tcp.ak @ tcp.iss @ 1+ <> if tcp.refuse exit then
    tcp.s.open tcp.state ! tcp.calm tcp.hello
  then
  tcp.acked tcp.state @ tcp.s.open = if tcp.data then ;

\ --- at each turn of the ip task ---

: tcp.timeout ( -- )              \ no ACK in time: send again
  tcp.t0 @ tcp.rto @ tcp.late? 0= if exit then
  1 tcp.tries +! 1 tcp.resent +! tcp.tries @ #12 > if tcp.close exit then
  ip.timer @ tcp.t0 ! tcp.rto @ 2* #4000000 min tcp.rto !
  tcp.state @ tcp.s.syn = if tcp.synack exit then
  tcp.ta @ tcp.ts ! 0 tcp.fout ! tcp.wnd @ 1 max tcp.wnd ! ;
: tcp.worth? ( n -- f )            \ send n bytes now, or gather more?
  tcp.mss @ = tcp.busy @ #2000 tcp.late? or tcp.last @ #20000 tcp.late? or ;
: tcp.push ( -- )                 \ send what there is and it has room for
  4 0 do
    tcp.ti @ tcp.ts @ - tcp.wnd @ tcp.ts @ tcp.ta @ - - min
    tcp.mss @ tcp.min ?dup 0= if leave then
    dup tcp.worth? 0= if drop leave then
    tcp.ts @ over $18 tcp.out tcp.ts +! ip.timer @ tcp.last !
  loop
  tcp.fin @ tcp.fout @ 0= and tcp.ts @ tcp.ti @ = and if
    tcp.ti @ 0 $11 tcp.out true tcp.fout !
  then ;
: tcp.turn ( -- )
  tcp.state @ tcp.s.listen = if exit then
  ip.addr @ 0= if tcp.close exit then
  tcp.state @ tcp.s.syn = if tcp.timeout exit then
  tcp.ti @ tcp.ta @ <> tcp.fout @ or if tcp.timeout else tcp.calm then
  tcp.state @ tcp.s.listen = if exit then
  \ the other side has finished: close when the prompt is quiet for 1 s
  tcp.pfin @ tcp.ri @ tcp.ro @ = and tcp.ti @ tcp.ta @ = and if
    tcp.busy @ #1000000 tcp.late? if true tcp.fin ! then
  then
  tcp.push
  tcp.free tcp.adv @ tcp.rcv @ - - tcp.size 2/ < 0= if true tcp.ackdue ! then
  tcp.ackdue @ if tcp.ack then ;
: tcp.step ( -- ) tcp.turn tcp.more-turn @ ?dup if execute then ;
: tcp.hook ( -- )                 \ on the ip task while somebody needs it
  tcp.prompt @ tcp.more @ or if
    ['] tcp.in ip.tcp ! ['] tcp.step ip.poll !
  else 0 ip.tcp ! 0 ip.poll ! then ;

\ --- the prompt ---

: tcp.live? ( -- f )
  tcp.state @ tcp.s.open = tcp.fin @ 0= and ip.addr @ 0<> and ;
: tcp.full? ( -- f ) tcp.ti @ tcp.ta @ - tcp.size < 0= ;
: tcp-key? ( -- f ) tcp.ri @ tcp.ro @ <> ;
: tcp-key ( -- c )                \ only when there is one
  tcp.ro @ tcp.size 1- and tcp.rb + c@ 1 tcp.ro +! ;
: tcp-emit ( c -- )
  tcp.live? 0= if drop exit then
  tcp.full? if
    tcp.stuck @ if drop exit then
    ip.timer @ begin tcp.full? tcp.live? and while
      dup #5000000 tcp.late? if 2drop true tcp.stuck ! exit then pause
    repeat drop
    tcp.live? 0= if drop exit then
  then
  false tcp.stuck ! tcp.put ;

variable tcp.s-key?               \ the actions before tcp.up
variable tcp.s-key
variable tcp.s-emit
: tcp.op-key? ( -- f ) tcp.s-key? @ execute tcp-key? or ;
: tcp.op-key ( -- c )
  begin
    tcp-key? if tcp-key exit then
    tcp.s-key? @ execute if tcp.s-key @ execute exit then pause
  again ;
: tcp.op-emit ( c -- ) dup tcp.s-emit @ execute tcp-emit ;
: tcp.on? ( -- f ) ['] key defer@ ['] tcp.op-key = ;
: tcp. ( -- )
  tcp.on? 0= if ." tcp is off" cr exit then
  tcp.state @ tcp.s.open = if
    ." connected from " tcp.peer @ ip.type
  else ." waiting on port " tcp.port . then
  ."  sent again " tcp.resent @ . cr ;
: tcp.up ( -- )
  tcp.on? if tcp. exit then
  tcp.close
  ['] key? defer@ tcp.s-key? ! ['] key defer@ tcp.s-key !
  ['] emit defer@ tcp.s-emit !
  true tcp.prompt ! tcp.hook
  ['] tcp.op-key? is key? ['] tcp.op-key is key ['] tcp.op-emit is emit tcp. ;
: tcp.down ( -- )
  tcp.on? 0= if exit then
  tcp.live? if
    true tcp.fin ! #200 0 do tcp.state @ tcp.s.listen = if leave then #10 ms loop
  then
  tcp.s-emit @ is emit tcp.s-key @ is key tcp.s-key? @ is key?
  false tcp.prompt ! tcp.hook tcp.close ;

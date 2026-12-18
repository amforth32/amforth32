\ ntp.frt: the date and time from the internet (Pico 2 W), by NTP.
\ Needs ip.frt: loaded from the board's file system if it is not there.
\
\   fs.include ntp.frt
\   wifi.join ip.up    as in ip.frt
\   ntp.up             sets the clock, and again every hour
\   time.              2026-12-17 14:05:09 UTC
\   now                ( -- u ) seconds since 1970, 0: not set
\   ntp.down           no more questions; the clock runs on
\
\ Always UTC: no time zone, no summer time. The clock is TIMER0 (64 bits,
\ microseconds) and the moment 1970 would have been on it. A reset clears it.
\ The name of the server is looked up (DNS) each time. NTP is not secured:
\ somebody on the path can give a wrong time.

\ loaded again: the copy before off first
[defined] ntp.down [if] ntp.down [then]
[defined] ip.uin 0= [if] fs.include ip.frt [then]

#3600 constant ntp.hour           \ seconds between questions
#300 constant ntp.again           \ and after a failure
#53021 constant ntp.port          \ our side

\ --- the clock ---

2 cells buffer: ntp.zero          \ the timer at second ntp.base, double
variable ntp.base                 \ a second since 1970; 0: the clock is not set

: ntp.us ( -- ud )                \ the 64-bit timer
  begin $400B0024 @ ip.timer @ over $400B0024 @ <> while 2drop repeat swap ;
: ntp.d- ( d d -- d ) rot swap - >r 2dup u< >r - r> r> + ;
: now ( -- u )
  ntp.base @ dup 0= if exit then
  ntp.us ntp.zero 2@ ntp.d- #1000000 um/mod nip + ;

: ntp.u/ ( u u -- r q ) 0 swap um/mod ;
: ntp.date ( days -- d m y )      \ days since 1970-01-01
  #719468 + #146097 ntp.u/ >r     ( doe  r: era ) \ from 1 March of year 0
  dup dup #1460 / - over #36524 / + over #146096 / - #365 / ( doe yoe )
  dup r> #400 * + >r              ( doe yoe  r: year )
  dup #365 * over 4 / + swap #100 / - - ( doy )
  dup 5 * 2 + #153 /              ( doy mp )
  swap over #153 * 2 + 5 / - 1+ swap ( d mp )
  dup #10 < if 3 + else 9 - then  ( d m )
  dup 3 < if r> 1+ else r> then ;
: ntp.2 ( u -- ) 0 <# # # #> type ;
: time.of ( u -- )                \ print a number of seconds since 1970
  base @ >r decimal
  #86400 ntp.u/ ntp.date 0 u.r ." -" ntp.2 ." -" ntp.2 space
  #3600 ntp.u/ ntp.2 ." :" #60 ntp.u/ ntp.2 ." :" ntp.2 r> base ! ;
: time. ( -- ) now ?dup if time.of ."  UTC" else ." the clock is not set" then cr ;

\ --- state ---

0 constant ntp.s.idle
1 constant ntp.s.name             \ looking the name up
2 constant ntp.s.time             \ asking the time
variable ntp.state
variable ntp.on                   \ true: ask every hour
variable ntp.due                  \ ip.sec of the next time
variable ntp.start                \ ip.sec when this one began
variable ntp.t0                   \ ip.timer when the last question left
variable ntp.asked                \ questions sent in this state
variable ntp.id                   \ of the question; in the answer too
variable ntp.ip                   \ the server
variable ntp.good                 \ times set
variable ntp.bad                  \ times given up

: ntp.name ( -- c-addr u ) s" pool.ntp.org" ;
: ntp.dns ( -- ip ) ip.dns @ ?dup 0= if ip.router @ then ;
: ntp.enter ( state -- ) ntp.state ! 0 ntp.asked ! ;
: ntp.stop ( sec -- ) ip.sec @ + ntp.due ! ntp.s.idle ntp.enter ;

\ --- DNS: the address of ntp.name ---

: ntp.label, ( a n -- ) dup ip.b, 0 ?do dup i + c@ ip.b, loop drop ;
: ntp.name, ( a n -- )            \ a.b.c as 1 a 1 b 1 c 0
  begin dup while
    2dup begin dup if over c@ [char] . <> else false then while 1 /string repeat
    ( a n a' n' ) 2swap 2 pick - ( a' n' a k ) ntp.label,
    dup if 1 /string then
  repeat 2drop 0 ip.b, ;
: ntp.ask-name ( -- )
  ntp.dns ntp.port #53 ip.udp<
  ntp.id @ $FFFF and ip.h, $0100 ip.h, 1 ip.h, 0 ip.w, 0 ip.h,
  ntp.name ntp.name, 1 ip.h, 1 ip.h, ip.udp> ;

variable ntp.end                  \ of the answer
: ntp.skip ( a -- a' )            \ past a name
  begin dup ntp.end @ u< while
    dup c@ dup 0= if drop 1+ exit then
    dup $C0 and if drop 2 + exit then + 1+
  repeat ;
: ntp.record ( a -- a' ip | a' 0 ) \ one answer; its address if it is one
  ntp.skip dup #14 + ntp.end @ u> if drop ntp.end @ 0 exit then
  dup cyw.wifi.bh@ 1 = over 8 + cyw.wifi.bh@ 4 = and if
    dup #14 + swap #10 + cyw.wifi.b@ exit
  then dup 8 + cyw.wifi.bh@ + #10 + 0 ;
: ntp.named ( a n -- )            \ a DNS message
  dup #12 < if 2drop exit then over + ntp.end !
  dup cyw.wifi.bh@ ntp.id @ $FFFF and <> if drop exit then
  dup 2 + cyw.wifi.bh@ $800F and $8000 <> if drop exit then
  dup 6 + cyw.wifi.bh@ swap #12 + ntp.skip 4 + swap ( a answers )
  #16 min 0 ?do
    dup ntp.end @ u< 0= if leave then
    ntp.record ?dup if ntp.ip ! ntp.s.time ntp.enter leave then
  loop drop ;

\ --- NTP ---

: ntp.ask-time ( -- )             \ version 4, client; our id as the time sent
  ntp.ip @ ntp.port #123 ip.udp<
  $23000000 ip.w, #36 ip.p +! ntp.id @ dup ip.w, invert ip.w, ip.udp> ;
: ntp.set ( a -- )                \ the server's time sent is at a + 40
  dup #40 + cyw.wifi.b@ #2208988800 - ntp.base ! \ from 1900 to 1970
  #44 + cyw.wifi.b@ #1000000 um* nip ( us ) \ its part of a second
  ip.timer @ ntp.t0 @ - 2/ + >r    \ and half the way there and back
  ntp.us r> 0 ntp.d- ntp.zero 2! 1 ntp.good +! ;
: ntp.timed ( a n -- )            \ an NTP message: the answer to ours?
  #48 < if drop exit then
  dup c@ 7 and 4 = over c@ $C0 and $C0 <> and
  over 1+ c@ 1 #16 within and
  over #24 + cyw.wifi.b@ ntp.id @ = and
  over #28 + cyw.wifi.b@ ntp.id @ invert = and 0= if drop exit then
  ntp.set ntp.hour ntp.stop ;

\ --- in the ip task ---

: ntp.in ( a n -- )               \ a UDP packet for us, n bytes of data
  over #36 + cyw.wifi.bh@ ntp.port <> if 2drop exit then
  over #26 + cyw.wifi.b@ 2 pick #34 + cyw.wifi.bh@ ( a n from port )
  ntp.state @ case
    ntp.s.name of #53 = swap ntp.dns = and if
      swap #42 + swap ntp.named else 2drop then endof
    ntp.s.time of #123 = swap ntp.ip @ = and if
      swap #42 + swap ntp.timed else 2drop then endof
    >r 2drop 2drop r>
  endcase ;
: ntp.turn ( -- )
  ip.addr @ 0= if exit then
  ntp.state @ ntp.s.idle = if
    ntp.on @ ip.sec @ ntp.due @ - 0< 0= and if
      ip.sec @ ntp.start ! false ip.hop? ! ntp.s.name ntp.enter
    then exit
  then
  ip.sec @ ntp.start @ - #10 > if 1 ntp.bad +! ntp.again ntp.stop exit then
  ntp.asked @ if ip.timer @ ntp.t0 @ - #2000000 u< if exit then then
  ntp.state @ ntp.s.name = if ntp.dns else ntp.ip @ then
  ip.route 0= if exit then
  ip.timer @ dup ntp.t0 ! ip.me 2 + cyw.wifi.b@ xor ntp.id ! 1 ntp.asked +!
  ntp.state @ ntp.s.name = if ntp.ask-name else ntp.ask-time then ;

\ --- words to type ---

: ntp. ( -- )
  time. ." set " ntp.good @ . ." failed " ntp.bad @ .
  ntp.on @ if ." next in " ntp.due @ ip.sec @ - 0 max . ." s" else ." off" then cr ;
: ntp.down ( -- )
  false ntp.on ! 0 ip.uin ! 0 ip.uturn ! ntp.s.idle ntp.enter ;
: ntp.up ( -- )                   \ ask now, wait up to 12 s
  ntp.down ip.addr @ 0= if ." no address (ip.up)" cr exit then
  ntp.good @ ntp.bad @ + ip.sec @ ntp.due ! true ntp.on !
  ['] ntp.in ip.uin ! ['] ntp.turn ip.uturn !
  #1200 0 do dup ntp.good @ ntp.bad @ + <> if leave then #10 ms loop drop ntp. ;

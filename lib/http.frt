\ http.frt: a web server for files on the board (Pico 2 W), port 80.
\ Needs tcp.frt: loaded from the board's file system if it is not there.
\
\   fs.include http.frt
\   wifi.join ip.up    as in ip.frt; tcp.up is not needed
\   http.up            http://ADDRESS/ is index.htm, /name another file
\   http.              pages served
\   http.down
\
\ Only names that end in a web type are served (web.type): the Forth files
\ are not. GET only, HTTP/1.0, one file for each connection, web.max at a
\ time. No password, not encrypted: anyone on the network can read them.
\ A file is sent from where it lies in flash: one that is replaced while it
\ is being sent arrives mixed. Runs in the ip task, silent.

\ loaded again: the copy before off first
[defined] http.down [if] http.down [then]
[defined] tcp.more 0= [if] fs.include tcp.frt [then]

#80 constant web.port
6 constant web.max
#240 constant web.size            \ bytes for one connection
web.max web.size * buffer: web.b
variable w.cur                    \ the connection being worked on
variable web.pages                \ files sent
variable web.missing              \ requests answered with an error

\ The answer is one stream: the header, the file, and the FIN as one byte
\ more. Byte n of it has sequence number iss + 1 + n.
: w.st ( -- a ) w.cur @ ;             \ 0 free, 1 SYN answered, 2 open, 3 done
: w.peer ( -- a ) w.cur @ 4 + ;       \ the other side: address
: w.pport ( -- a ) w.cur @ 8 + ;      \ and port
: w.rcv ( -- a ) w.cur @ #12 + ;      \ next sequence number from it
: w.iss ( -- a ) w.cur @ #16 + ;      \ our first one
: w.ts ( -- a ) w.cur @ #20 + ;       \ bytes sent
: w.ta ( -- a ) w.cur @ #24 + ;       \ and acknowledged
: w.wnd ( -- a ) w.cur @ #28 + ;      \ room on the other side
: w.mss ( -- a ) w.cur @ #32 + ;      \ most data in a segment
: w.t0 ( -- a ) w.cur @ #36 + ;       \ ip.timer when the wait began
: w.tries ( -- a ) w.cur @ #40 + ;
: w.due ( -- a ) w.cur @ #44 + ;      \ true: an ACK is owed
: w.hn ( -- a ) w.cur @ #48 + ;       \ length of the header, 0: no request yet
: w.ba ( -- a ) w.cur @ #52 + ;       \ the file: address
: w.bn ( -- a ) w.cur @ #56 + ;       \ and length
: w.mac ( -- a ) w.cur @ #60 + ;      \ hardware address
: w.hdr ( -- a ) w.cur @ #68 + ;      \ the header, 172 bytes at most
: w.total ( -- n ) w.hn @ w.bn @ + ;
: web.th ( n -- ) web.size * web.b + w.cur ! ;
: web.calm ( -- ) ip.timer @ w.t0 ! 0 w.tries ! ;

\ --- sending ---

: web.part ( o n -- a k )         \ bytes o.. of the stream, k of them in one piece
  over w.hn @ < if
    over w.hn @ swap - min swap w.hdr + swap
  else swap w.hn @ - w.ba @ + swap then ;
: web.copy ( o n -- )
  begin dup while
    2dup web.part tuck ip.p @ swap move dup ip.p +! tuck - >r + r>
  repeat 2drop ;
: web.out ( o n flags -- )        \ a segment; o = -1: SYN
  >r w.mac w.peer @ 2 pick #20 + r@ 2 and if 4 + then tcp.head
  web.port ip.h, w.pport @ ip.h,
  over w.iss @ + 1+ ip.w, w.rcv @ ip.w,
  r@ r@ 2 and if $6000 else $5000 then or ip.h, #2048 ip.h, 0 ip.w,
  r> 2 and if $02040400 ip.w, then
  web.copy tcp.tail false w.due ! ;
: web.synack ( -- ) -1 0 $12 web.out ;

\ --- the answer ---

: web.+ ( c-addr u -- ) w.hdr w.hn @ + swap dup w.hn +! move ;
: web.crlf ( -- ) #13 w.hdr w.hn @ + c! #10 w.hdr w.hn @ + 1+ c! 2 w.hn +! ;
: web.n ( u -- ) base @ >r decimal 0 <# #s #> web.+ r> base ! ;
: web.answer ( a n type u status u -- ) \ a n: the file
  0 w.hn ! s" HTTP/1.0 " web.+ web.+ web.crlf
  s" Content-Type: " web.+ web.+ web.crlf
  dup w.bn ! swap w.ba !
  s" Content-Length: " web.+ web.n web.crlf
  s" Connection: close" web.+ web.crlf web.crlf web.calm ;
: web.error ( status u -- )       \ the status is the page too
  1 web.missing +! 2dup 2>r s" text/plain" 2r> web.answer ;

: web.ends ( a n c-addr u -- f )  \ does a n end in c-addr u?
  2 pick over < if 2drop 2drop false exit then
  dup >r 2swap r@ - + r> compare 0= ;
: web.type ( a n -- type u | 0 )
  2dup s" .htm" web.ends >r 2dup s" .html" web.ends r> or if
    2drop s" text/html" exit
  then
  2dup s" .css" web.ends if 2drop s" text/css" exit then
  2dup s" .js" web.ends if 2drop s" text/javascript" exit then
  2dup s" .txt" web.ends if 2drop s" text/plain" exit then
  2dup s" .png" web.ends if 2drop s" image/png" exit then
  2dup s" .jpg" web.ends if 2drop s" image/jpeg" exit then
  2dup s" .svg" web.ends if 2drop s" image/svg+xml" exit then
  s" .ico" web.ends if s" image/x-icon" exit then 0 ;
: web.path ( a n -- a k )         \ up to a blank or ?
  over swap 0 ?do ( a p )
    dup c@ dup bl > 0= swap [char] ? = or if leave then 1+
  loop over - ;
: web.file ( a n -- )             \ answer with the file of that name
  2dup web.type dup 0= if drop 2drop s" 404 Not Found" web.error exit then
  2swap fs.file? 0= if 2drop s" 404 Not Found" web.error exit then
  2swap s" 200 OK" web.answer 1 web.pages +! ;
: web.request ( -- )
  tcp.d @ tcp.dn @ dup 5 < if 2drop s" 400 Bad Request" web.error exit then
  over 5 s" GET /" compare if 2drop s" 501 Not Implemented" web.error exit then
  5 /string web.path dup 0= if 2drop s" index.htm" then web.file ;

\ --- a segment for port 80 ---

: web.known? ( -- f )             \ w.cur: the connection it belongs to
  web.max 0 do
    i web.th w.st @ if
      w.peer @ tcp.a @ #26 + cyw.wifi.b@ =
      w.pport @ tcp.a @ #34 + cyw.wifi.bh@ = and if unloop true exit then
    then
  loop false ;
: web.find ( state -- f )         \ w.cur: the first in that state
  web.max 0 do i web.th w.st @ over = if drop unloop true exit then loop
  drop false ;
: web.free? ( -- f ) 0 web.find if true else 3 web.find then ;
: web.syn ( -- )
  web.known? if
    w.rcv @ tcp.sq @ 1+ = if w.st @ 1 = if web.synack then exit then
  else web.free? 0= if exit then then \ none free: it will ask again
  w.cur @ web.size 0 fill 1 w.st !
  tcp.a @ 6 + w.mac 6 move tcp.a @ #26 + cyw.wifi.b@ w.peer !
  tcp.a @ #34 + cyw.wifi.bh@ w.pport ! tcp.a @ #48 + cyw.wifi.bh@ w.wnd !
  tcp.mss? #64 max #1024 min w.mss ! tcp.sq @ 1+ w.rcv !
  ip.timer @ w.iss ! web.calm web.synack ;
: web.acked ( -- )
  tcp.a @ #48 + cyw.wifi.bh@ w.wnd !
  tcp.ak @ w.iss @ - 1- ( c )
  w.hn @ 0= if drop exit then
  dup w.ta @ - 1 < if drop exit then
  dup w.total - 1 > if drop exit then
  dup w.total - 1 = if            \ all of it, and the FIN
    drop w.st @ 2 = if 3 w.st ! web.calm then exit
  then
  dup w.ta ! w.ts @ max w.ts ! web.calm ;
: web.data ( -- )
  tcp.dn @ 0= 1 tcp.flag? 0= and if exit then
  true w.due ! tcp.sq @ w.rcv @ <> if exit then
  tcp.dn @ 1 tcp.flag? - w.rcv +!
  w.hn @ 0= if
    tcp.dn @ if web.request else 0 w.st ! then \ left without asking
  then ;
: web.in ( -- )
  tcp.a @ #36 + cyw.wifi.bh@ web.port <> if tcp.refuse exit then
  2 tcp.flag? if $14 tcp.flag? 0= if web.syn then exit then
  web.known? 0= if tcp.refuse exit then
  4 tcp.flag? if tcp.sq @ w.rcv @ = if 0 w.st ! then exit then
  $10 tcp.flag? 0= if exit then
  w.st @ 1 = if
    tcp.ak @ w.iss @ 1+ <> if tcp.refuse exit then
    2 w.st ! web.calm
  then
  web.acked w.st @ if web.data then ;

\ --- at each turn of the ip task ---

: web.timeout ( -- )              \ 0.3 s, doubling; 8 tries
  w.t0 @ #300000 w.tries @ lshift tcp.late? 0= if exit then
  1 w.tries +! w.tries @ 8 > if 0 w.st ! exit then
  ip.timer @ w.t0 ! w.ta @ w.ts ! w.wnd @ 1 max w.wnd !
  w.st @ 1 = if web.synack then ;
: web.push ( -- )
  4 0 do
    w.ts @ w.total > if leave then  \ the FIN has gone too
    w.total w.ts @ - w.wnd @ w.ts @ w.ta @ - - min w.mss @ min 0 max ( n )
    dup w.ts @ + w.total = if
      w.ts @ over $19 web.out 1+ w.ts +! leave
    then
    dup 0= if drop leave then
    w.ts @ over $18 web.out w.ts +!
  loop ;
: web.serve ( -- )                \ one connection
  w.st @ 0= if exit then
  ip.addr @ 0= if 0 w.st ! exit then
  w.st @ 1 = if web.timeout exit then
  w.st @ 3 = if                   \ answer late copies for 3 s, then forget it
    w.due @ if w.ts @ 0 $10 web.out then
    w.t0 @ #3000000 tcp.late? if 0 w.st ! then exit
  then
  w.hn @ 0= if
    w.t0 @ #10000000 tcp.late? if 0 w.st ! exit then \ asks for nothing
  else web.timeout w.st @ 0= if exit then web.push then
  w.due @ if w.ts @ 0 $10 web.out then ;
: web.turn ( -- ) web.max 0 do i web.th web.serve loop ;

\ --- words to type ---

: http. ( -- )
  tcp.more @ 0= if ." http is off" cr exit then
  ." http://" ip.addr @ ip.type ." /  pages " web.pages @ .
  ." errors " web.missing @ . cr ;
: http.up ( -- )
  web.b web.max web.size * 0 fill
  ['] web.turn tcp.more-turn ! ['] web.in tcp.more ! tcp.hook http. ;
: http.down ( -- ) 0 tcp.more ! 0 tcp.more-turn ! tcp.hook ;

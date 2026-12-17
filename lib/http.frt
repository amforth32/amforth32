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
\ are not. HTTP/1.0, one file for each connection, web.max at a time. No
\ password, not encrypted: anyone on the network can read them. A file is
\ sent from where it lies in flash: one that is replaced while it is being
\ sent arrives mixed. Runs in the ip task, silent.
\
\   +http.files        file transfer on: any file, both ways
\   -http.files        off again, as after a reset and http.down
\ Then, on the Mac:
\   http://ADDRESS/files                      what is on the board
\   curl -O http://ADDRESS/boot.frt           a copy to the Mac
\   curl -T pio.frt http://ADDRESS/pio.frt    a file to the board
\ While it is on, ANYONE ON THE NETWORK can read and replace every file,
\ boot.frt too, which runs at power-up. One upload at a time. It goes to
\ free space and takes the place of the old file at the end, so one that
\ breaks off changes nothing. Uploads go to the FAT.

\ loaded again: the copy before off first
[defined] http.down [if] http.down [then]
[defined] tcp.more 0= [if] fs.include tcp.frt [then]

#80 constant web.port
6 constant web.max
#244 constant web.size            \ bytes for one connection
web.max web.size * buffer: web.b
variable w.cur                    \ the connection being worked on
variable web.pages                \ files sent
variable web.missing              \ requests answered with an error
variable web.any                  \ true: any file, and uploads (+http.files)
variable web.puts                 \ files received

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
: w.irs ( -- a ) w.cur @ #240 + ;      \ the other side's first sequence number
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
  2dup s" .ico" web.ends if 2drop s" image/x-icon" exit then
  web.any @ 0= if 2drop 0 exit then
  2dup s" .frt" web.ends >r s" .md" web.ends r> or
  if s" text/plain" else s" application/octet-stream" then ;
: web.path ( a n -- a k )         \ up to a blank or ?
  over swap 0 ?do ( a p )
    dup c@ dup bl > 0= swap [char] ? = or if leave then 1+
  loop over - ;
: web.file ( a n -- )             \ answer with the file of that name
  2dup web.type dup 0= if drop 2drop s" 404 Not Found" web.error exit then
  2swap fs.file? 0= if 2drop s" 404 Not Found" web.error exit then
  2swap s" 200 OK" web.answer 1 web.pages +! ;

\ --- /files, the list ---

#12288 constant web.lsize
web.lsize buffer: web.lb
variable web.ln
: web.l+ ( c-addr u -- ) web.lb web.ln @ + swap dup web.ln +! move ;
: web.list ( -- )                 \ the page into web.lb
  0 web.ln !
  s" <!DOCTYPE html><title>Files on the board</title><pre>" web.l+
  fs.first begin ?dup while
    web.ln @ web.lsize #600 - > if drop s" ... and more" web.l+ 0 else
      dup fs.data nip base @ >r decimal 0 <# bl hold #s #> r> base !
      #10 over - 0 max 0 ?do s"  " web.l+ loop web.l+
      dup fs.name over c@ [char] . = if 2drop s" (hidden)" web.l+ else
        s" <a href='/" web.l+ 2dup web.l+ s" '>" web.l+ web.l+ s" </a>" web.l+
      then s" <br>" web.l+ fs.next
    then
  repeat s" </pre>" web.l+ ;

\ --- an upload (PUT) ---
\ The head of the request is read line by line, then put.left bytes go to
\ the FAT through fat.open fat.sput fat.close. All checks come before
\ them: their abort" would print.

variable put.w                    \ the connection it comes on, 0: none
#256 buffer: put.name
variable put.nn
#80 buffer: put.line              \ a line of the head, lower case
variable put.ln
variable put.len                  \ Content-Length, -1: not seen
variable put.body                 \ true: past the head, the file is open
variable put.left                 \ bytes still to come

: put.mine? ( -- f )              \ is the open file ours? (not #fsappend's)
  fat.son 0<> fat.slen put.len @ = and fat.sleft put.left @ = and ;
: put.drop ( -- )                 \ forget it
  put.w @ 0= if exit then
  put.body @ put.mine? and if fat.recover then
  false put.body ! 0 put.w ! ;
: put.error ( status u -- ) put.drop web.error ;
: put.free? ( -- f )              \ did nobody else take the space meanwhile?
  put.mine? 0= if false exit then
  fat.mark fat.slen fat.ncl 0 ?do
    fat.sc i + fat.map + c@ if unloop false exit then
  loop true ;
: put.digits ( a n -- u )         \ after the blanks; -1: not a number
  begin dup if over c@ bl = else false then while 1 /string repeat
  dup 0= if 2drop -1 exit then
  dup 9 > if 2drop $7FFFFFFF exit then \ more than there can be room for
  0 -rot bounds do ( u )
    i c@ [char] 0 - dup #10 u< 0= if 2drop -1 unloop exit then swap #10 * +
  loop ;
: put.head ( -- )                 \ a whole line of the head
  put.line put.ln @ dup #15 < if 2drop exit then
  over #15 s" content-length:" compare if 2drop exit then
  #15 /string put.digits put.len ! ;
: put.done ( -- )
  put.free? 0= if s" 500 Space Taken" put.error exit then
  ['] fat.close catch if s" 500 Write Failed" put.error exit then
  false put.body ! 0 put.w ! 1 web.puts +!
  s" 201 Created" 2dup 2>r s" text/plain" 2r> web.answer ;
: put.start ( -- )                \ the head is complete
  put.len @ 0< if s" 411 Length Required" put.error exit then
  fat.son if s" 503 Busy" put.error exit then
  put.len @ fat.free u> fat.slots #22 < or if
    s" 507 Insufficient Storage" put.error exit
  then
  put.len @ dup put.left ! put.name put.nn @ ['] fat.open catch if
    2drop drop s" 500 Write Failed" put.error exit
  then
  true put.body ! put.left @ 0= if put.done then ;
: put.char ( c -- )               \ a character of the head
  dup #10 = if
    drop put.ln @ 0= if put.start exit then put.head 0 put.ln ! exit
  then
  dup #13 = put.ln @ #79 > or if drop exit then
  dup [char] A [char] Z 1+ within if bl or then
  put.line put.ln @ + c! 1 put.ln +! ;
: put.feed ( a n -- )             \ the next n bytes of the request
  web.calm
  begin dup put.w @ 0<> and put.body @ 0= and while
    over c@ put.char 1 /string
  repeat
  put.w @ 0= put.left @ 0= or if 2drop exit then
  put.free? 0= if 2drop s" 500 Space Taken" put.error exit then
  put.left @ min dup negate put.left +!
  fat.sleft over - to fat.sleft   \ fat.close checks it
  0 ?do dup i + c@ fat.sput loop drop
  put.left @ 0= if put.done then ;
: put.name? ( a n -- f )          \ may a file be called that?
  dup 1 #96 within 0= if 2drop false exit then \ fs.delete takes #95 at most
  over c@ [char] . = if 2drop false exit then
  2dup [char] % cscan nip over < if 2drop false exit then fat.lname? ;
: put.begin ( a n -- )            \ a n: the request, from the name on
  web.any @ 0= if 2drop s" 403 Forbidden" web.error exit then
  put.w @ if 2drop s" 503 Busy" web.error exit then
  2dup web.path 2over nip over > >r 2dup put.name? r> and 0= if \ cut short: no
    2drop 2drop s" 400 Bad Name" web.error exit
  then
  dup put.nn ! put.name swap move
  fat.valid? 0= if 2drop s" 500 No File System" web.error exit then
  w.cur @ put.w ! false put.body ! -1 put.len ! 0 put.left ! 0 put.ln ! put.feed ;

: web.request ( -- )
  tcp.d @ tcp.dn @ dup 5 < if 2drop s" 400 Bad Request" web.error exit then
  over 5 s" PUT /" compare 0= if 5 /string put.begin exit then
  over 5 s" GET /" compare if 2drop s" 501 Not Implemented" web.error exit then
  5 /string web.path dup 0= if 2drop s" index.htm" then
  web.any @ if 2dup s" files" compare 0= if
    2drop web.list web.lb web.ln @ s" text/html" s" 200 OK" web.answer exit
  then then web.file ;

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
: web.free? ( -- f )              \ w.cur: a free one, or the one finished longest ago
  0 web.find if true exit then
  0 0 web.max 0 do ( c age )
    i web.th w.st @ 3 = if
      ip.timer @ w.t0 @ - 1 max 2dup < if nip nip w.cur @ swap else drop then
    then
  loop drop ?dup if w.cur ! true else false then ;
: web.syn ( -- )
  web.known? if
    w.irs @ tcp.sq @ = if w.st @ 1 = if web.synack then exit then \ a late copy
  else web.free? 0= if exit then then \ none free: it will ask again
  put.w @ w.cur @ = if put.drop then
  w.cur @ web.size 0 fill 1 w.st !
  tcp.a @ 6 + w.mac 6 move tcp.a @ #26 + cyw.wifi.b@ w.peer !
  tcp.a @ #34 + cyw.wifi.bh@ w.pport ! tcp.a @ #48 + cyw.wifi.bh@ w.wnd !
  tcp.mss? #64 max #1024 min w.mss ! tcp.sq @ dup w.irs ! 1+ w.rcv !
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
    tcp.dn @ 0= if 0 w.st ! exit then \ left without asking
    put.w @ w.cur @ = if tcp.d @ tcp.dn @ put.feed else web.request then
    1 tcp.flag? put.w @ w.cur @ = and if 0 w.st ! then \ broke off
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
: web.turn ( -- )
  web.max 0 do i web.th web.serve loop
  put.w @ ?dup if @ 2 <> if put.drop then then ; \ its connection is gone

\ --- words to type ---

: http. ( -- )
  tcp.more @ 0= if ." http is off" cr exit then
  ." http://" ip.addr @ ip.type ." /  pages " web.pages @ .
  ." errors " web.missing @ . ." received " web.puts @ .
  web.any @ if ." FILE TRANSFER ON" then cr ;
: +http.files ( -- ) true web.any ! http. ;
: -http.files ( -- ) false web.any ! http. ;
: http.up ( -- )
  put.drop web.b web.max web.size * 0 fill
  ['] web.turn tcp.more-turn ! ['] web.in tcp.more ! tcp.hook http. ;
: http.down ( -- )
  put.drop false web.any ! 0 tcp.more ! 0 tcp.more-turn ! tcp.hook ;

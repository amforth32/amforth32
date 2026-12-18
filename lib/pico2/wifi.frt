\ wifi.frt: join a WPA2 network as a client (Pico 2 W), and send and
\ receive Ethernet frames on it. No IP here.
\ Needs cyw.frt (compiled in, or fs.include cyw.frt first).
\
\   fs.include wifi.frt
\   wifi.join          asks for the network and its password, then joins
\   wifi.              joined or not, and how well it is received
\   wifi.leave
\
\ For programs: wifi.send a frame; wifi.recv the oldest frame waiting, then
\ wifi.next to let it go. Frames start with the Ethernet header (to, from,
\ type). Only IPv4 and ARP are kept, up to 4; more are counted as dropped.
\
\ THE PASSWORD IS NEVER STORED, AND NEVER BELONGS IN A FILE. No word here
\ takes it as a string, so no source, boot.frt or history can hold it.
\ wifi.join reads it key by key without echo and gives it to the radio
\ chip, then wipes it from the board's RAM (wifi.wipe). The chip keeps it
\ while it has power, so a lost network is joined again without it
\ (wifi.retry); type it again after a power-up. Type it in a terminal
\ (screen, minicom), not through amforth-shell, which keeps a history.
\
\ Joining follows embassy-rs cyw43 control.rs (join, wait_for_join).
\ Uses task 3 as the access point does: one of the two at a time.

[defined] cyw.wl.up 0= [if] fs.include cyw.frt [then]

\ --- state ---

#36 buffer: wifi.name             \ the network: length, 32 characters
#68 buffer: wifi.pw               \ u16 length, u16 1 = passphrase, 64 characters
#28 buffer: wifi.evb              \ the event mask
variable wifi.result              \ of the join: 0 waiting, else wifi.r.*
variable wifi.status              \ status and reason of the event that set it
variable wifi.reason
variable wifi.linked              \ joined now
variable wifi.lost                \ times the network was lost
variable wifi.auto                \ true: join again when lost; wifi.leave: false
variable wifi.tried               \ wifi.us at the last try
variable wifi.gap                 \ from there to the next, microseconds
variable wifi.tries               \ tries to join again, in all
variable wifi.frames              \ data frames received, of any type
variable wifi.sent                \ data frames sent
variable wifi.dropped             \ IPv4 / ARP frames that found the queue full
#1536 constant wifi.fsize         \ a queue slot: length, frame (1514 at most)
#6144 buffer: wifi.fq             \ 4 slots
variable wifi.fin                 \ frames put in the queue
variable wifi.fout                \ and taken out
variable wifi.held                \ turns of the task with the queue full
variable wifi.sa                  \ the frame to send: address
variable wifi.sn                  \ and length

$400B0028 constant wifi.us         \ TIMER0 of the RP2350, microseconds

1 constant wifi.r.ok
2 constant wifi.r.none
3 constant wifi.r.auth
4 constant wifi.r.fail

#20 constant cyw.wlc.set-infra
#23 constant cyw.wlc.get-bssid
#26 constant cyw.wlc.set-ssid
#52 constant cyw.wlc.disassoc
#127 constant cyw.wlc.get-rssi
#134 constant cyw.wlc.set-wsec
#165 constant cyw.wlc.set-wpa-auth

\ --- typing the name and the password ---

: wifi.rub ( -- ) 8 emit space 8 emit ;
: wifi.ask ( addr max echo -- n ) \ one line to addr; C-u starts again, C-g: 0
  >r >r 0 begin key dup #13 <> over #10 <> and while ( addr n c )
    dup 7 = if 2drop drop r> r> 2drop 0 exit then
    dup 8 = over $7F = or if
      drop dup if 1- r> r@ swap >r if wifi.rub then then
    else dup $15 = if
      drop r> r@ swap >r if dup 0 ?do wifi.rub loop then drop 0
    else
      2dup bl $7F within swap r@ < and if
        r> r@ swap >r if dup emit then
        >r 2dup + r> swap c! 1+
      else drop then
    then then
  repeat drop nip r> r> 2drop ;

: wifi.usb-wipe ( -- )            \ typed characters left in the USB buffers
  #256 usb.rx# - 0 ?do 0 usb.rx.out @ 1- i - $FF and usb.rx + c! loop
  usb.rx# 0= if #64 0 do 0 usb.dpram usb.ep2-out-off + i + c! loop then ;
: wifi.wipe ( -- )                \ with cyw.lock held, or the chip idle
  wifi.pw #68 0 fill
  cyw.wifi.tx cyw.wifi.max cell+ 0 fill
  cyw.wifi.rx cyw.wifi.max 0 fill wifi.usb-wipe ;

\ --- events ---
\ wifi.frame runs on every frame received that is not an answer, in any
\ task, cyw.lock held: no output, no chip words.

: wifi.done ( n -- ) wifi.result @ 0= if wifi.result ! else drop then ;
: wifi.gone ( -- )
  wifi.linked @ if false wifi.linked ! 1 wifi.lost +! then ;
: wifi.joined? ( ev -- )          \ the end of a join
  wifi.result @ if drop exit then
  case
    0 of wifi.status @ dup 3 = if drop wifi.r.none wifi.done
      else if wifi.r.fail wifi.done then then endof
    3 of wifi.status @ 1 = if wifi.r.auth wifi.done then endof
    #46 of
      wifi.status @ 6 = if wifi.r.ok wifi.done else
      wifi.status @ 4 = wifi.reason @ 0= and 0= if wifi.r.auth wifi.done then
      then endof
  endcase ;
: wifi.event ( a -- )             \ a: the event frame
  dup #28 + cyw.wifi.b@ >r
  wifi.result @ 0= if
    dup #32 + cyw.wifi.b@ wifi.status ! dup #36 + cyw.wifi.b@ wifi.reason !
  then
  r@ wifi.joined?
  r@ #46 = over #32 + cyw.wifi.b@ 6 = and if true wifi.linked ! then
  r@ 5 = r@ 6 = or r@ #11 = or r@ #12 = or if wifi.gone then
  r> #16 = swap #26 + cyw.wifi.bh@ 1 and 0= and if wifi.gone then ;
: wifi.slot ( n -- a ) 3 and wifi.fsize * wifi.fq + ;
: wifi.take ( -- )                \ the data frame received, to the queue
  1 wifi.frames +!
  cyw.wifi.event cyw.wifi.rx# @ over cyw.wifi.rx - - ( a n )
  dup #42 #1515 within 0= if 2drop exit then
  over #12 + cyw.wifi.bh@ dup $0800 = swap $0806 = or 0= if 2drop exit then
  wifi.fin @ wifi.fout @ - 3 > if 2drop 1 wifi.dropped +! exit then
  wifi.fin @ wifi.slot 2dup ! cell+ swap move 1 wifi.fin +! ;
: wifi.frame ( -- )
  cyw.wifi.chan 2 = if wifi.take exit then
  cyw.wifi.chan 1 <> if exit then
  cyw.wifi.event dup #12 + cyw.wifi.bh@ $886C = if wifi.event else drop then ;
: wifi.events ( -- )              \ 0 3 5 6 11 12 16 46, see embassy events.rs
  wifi.evb #28 0 fill
  $69 wifi.evb 4 + c!
  $18 wifi.evb 5 + c!
  $01 wifi.evb 6 + c!
  $40 wifi.evb 9 + c!
  wifi.evb #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;

: wifi.hold? ( -- f )            \ queue full: leave the rest in the chip
  wifi.fin @ wifi.fout @ - 3 > wifi.held @ #20 < and ;
\ Read the frames waiting, as long as the queue has room. Nobody takes them
\ (no ip.frt): after 20 turns read all and drop them, for the events.
: (wifi.poll) ( -- )
  cyw.up? 0= if exit then
  wifi.fin @ wifi.fout @ - 3 > if 1 wifi.held +! else 0 wifi.held ! then
  begin wifi.hold? if exit then cyw.wifi.recv while wifi.frame repeat ;
: wifi.ask-in ( -- f )            \ ask the chip to join wifi.name
  0 wifi.result ! 0 wifi.status ! 0 wifi.reason !
  wifi.name #36 cyw.wlc.set-ssid cyw.wifi.set cyw.wifi.ioctl ;
: wifi.retry ( -- )               \ lost: try after 1 s, then 8, 16, 32, 60 s apart
  wifi.auto @ 0= wifi.linked @ or if
    wifi.us @ wifi.tried ! #1000000 wifi.gap ! exit
  then
  wifi.us @ wifi.tried @ - wifi.gap @ u< if exit then
  wifi.us @ wifi.tried ! wifi.gap @ 2* #8000000 max #60000000 min wifi.gap !
  1 wifi.tries +! wifi.ask-in drop ;
: wifi.task ( -- )                \ task 3, silent
  begin
    ['] (wifi.poll) ['] cyw.locked catch if drop then
    ['] wifi.retry catch drop 5 ms
  again ;
: wifi.task.on ( -- )
  ['] wifi.frame cyw.wifi.hook ! wifi.fin @ wifi.fout !
  cyw.wl.task# task.active? if exit then
  ['] wifi.task cyw.wl.task# task! cyw.wl.task# +task multi ;

\ --- frames in and out ---

: wifi.recv ( -- a n | 0 )        \ the oldest frame waiting
  wifi.fin @ wifi.fout @ = if 0 exit then
  wifi.fout @ wifi.slot dup cell+ swap @ ;
: wifi.next ( -- )                \ done with it
  wifi.fin @ wifi.fout @ <> if 1 wifi.fout +! then ;
: wifi.credit ( -- f )            \ as cyw.wifi.get-credit, but no frame is lost
  #100 0 do
    cyw.wifi.credit? if unloop true exit then
    cyw.wifi.recv if wifi.frame then 1 ms
  loop cyw.wifi.credit? ;
\ SDPCM header (12 bytes, channel 2, data at 14), BDC header (4 bytes,
\ version 2), the frame: embassy-rs cyw43 runner.rs
: (wifi.send) ( -- f )
  wifi.credit 0= if false exit then
  wifi.sn @ #18 + >r
  cyw.wifi.frame r@ 3 + -4 and 0 fill
  r@ 0 cyw.wifi.h! r@ invert $FFFF and 2 cyw.wifi.h!
  cyw.wifi.seq @ 4 cyw.wifi.c! 2 5 cyw.wifi.c! #14 7 cyw.wifi.c!
  $20 #14 cyw.wifi.c!
  wifi.sa @ cyw.wifi.frame #18 + wifi.sn @ move
  cyw.wifi.seq @ 1+ $FF and cyw.wifi.seq !
  r> 3 + -4 and >r true cyw.spi.f-wlan 0 r@ cyw.spi.cmd cyw.wifi.tx !
  cyw.wifi.tx r> 2 rshift 1+ cyw.spi.tx cyw.spi.status !
  1 wifi.sent +! true ;
: wifi.send ( a n -- f )          \ 14 to 1514 bytes; false: not sent
  wifi.linked @ 0= over #14 #1515 within 0= or if 2drop false exit then
  wifi.sn ! wifi.sa ! ['] (wifi.send) cyw.locked ;

\ --- join and leave ---

: wifi.radio ( -- )               \ chip and radio up, no access point
  cyw.up? 0= if cyw.lock release cyw.up cyw.wifi.drain then
  cyw.wl.ap? abort" wifi: the access point is on (cyw.wl.ap.off)"
  cyw.wl.up ;
: wifi.leave ( -- )
  false wifi.auto ! cyw.wl.up? 0= if exit then
  false wifi.linked ! cyw.wlc.disassoc cyw.wl.cmd ;
: (wifi.key) ( -- f )             \ the password to the chip, then wiped
  wifi.pw #68 cyw.wlc.set-wsec-pmk cyw.wifi.set (cyw.wifi.ioctl) wifi.wipe ;
: wifi.setup ( -- )               \ WPA2, AES; the chip does the handshake
  8 s" ampdu_ba_wsize" cyw.wl.u32!
  4 cyw.wlc.set-wsec cyw.wl.cmd!
  0 1 s" bsscfg:sup_wpa" cyw.wl.2u32!
  0 -1 s" bsscfg:sup_wpa2_eapver" cyw.wl.2u32!
  0 #2500 s" bsscfg:sup_wpa_tmo" cyw.wl.2u32!
  #100 ms ['] (wifi.key) cyw.locked cyw.wl.ok
  1 cyw.wlc.set-infra cyw.wl.cmd!
  0 cyw.wlc.set-auth cyw.wl.cmd!
  1 s" mfp" cyw.wl.u32!
  $80 cyw.wlc.set-wpa-auth cyw.wl.cmd! ;
: wifi.go ( -- )                  \ start, and wait up to 15 s for the result
  wifi.leave wifi.setup wifi.events wifi.task.on wifi.ask-in cyw.wl.ok
  #1500 0 do wifi.result @ if leave then #10 ms loop ;
: wifi.why ( -- )
  wifi.result @ case
    wifi.r.ok of ." joined" endof
    wifi.r.none of ." network not found" endof
    wifi.r.auth of ." refused: wrong password?" endof
    wifi.r.fail of ." failed" endof
    ." no answer"
  endcase
  wifi.result @ wifi.r.ok <> if
    ."  (status " wifi.status @ 0 u.r ." , reason " wifi.reason @ 0 u.r ." )"
  then cr ;
: wifi.typed ( -- f )             \ name and password; false: cancelled
  wifi.name #36 0 fill wifi.pw #68 0 fill
  cr ." network: " wifi.name cell+ #32 true wifi.ask dup wifi.name ! 0= if
    false exit
  then
  cr ." password (not shown): " wifi.pw 4 + #63 false wifi.ask
  dup wifi.pw c! 1 wifi.pw 2 + c! cr
  dup 0= if drop false exit then
  8 < if ." a password has 8 to 63 characters" cr false exit then true ;
: (wifi.join) ( -- )
  wifi.radio wifi.typed 0= if ." not joined" cr exit then
  wifi.go wifi.why
  wifi.result @ wifi.r.ok = if true wifi.auto ! else wifi.leave then ;
: wifi.join ( -- )                \ ask for network and password, join
  ['] (wifi.join) catch ['] wifi.wipe cyw.locked throw ;

: wifi.rssi ( -- n ) cyw.wlc.get-rssi cyw.wl.cmd@ ; \ dBm, -30 strong, -80 weak
: wifi. ( -- )
  wifi.linked @ 0= if
    ." not joined" wifi.auto @ if ." , trying again, " wifi.tries @ . ." tries" then
    cr exit
  then
  ." joined " wifi.name cell+ wifi.name @ type
  ." , signal " wifi.rssi . ." dBm, frames in " wifi.frames @ . ." out " wifi.sent @ .
  ." dropped " wifi.dropped @ . ." , network lost " wifi.lost @ . ." times" cr ;

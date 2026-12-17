\ wifi.frt: join a WPA2 network as a client (Pico 2 W). No IP yet.
\ Needs cyw.frt (compiled in, or fs.include cyw.frt first).
\
\   fs.include wifi.frt
\   wifi.join          asks for the network and its password, then joins
\   wifi.              joined or not, and how well it is received
\   wifi.leave
\
\ THE PASSWORD IS NEVER STORED, AND NEVER BELONGS IN A FILE. No word here
\ takes it as a string, so no source, boot.frt or history can hold it.
\ wifi.join reads it key by key without echo and gives it to the radio
\ chip, then wipes it from the board's RAM (wifi.wipe). The chip keeps it
\ while it has power; type it again after a power-up. Type it in a terminal
\ (screen, minicom), not through amforth-shell, which keeps a history.
\
\ Joining follows embassy-rs cyw43 control.rs (join, wait_for_join).
\ Uses task 3 as the access point does: one of the two at a time.

\ --- state ---

#36 buffer: wifi.name             \ the network: length, 32 characters
#68 buffer: wifi.pw               \ u16 length, u16 1 = passphrase, 64 characters
#28 buffer: wifi.evb              \ the event mask
variable wifi.result              \ of the join: 0 waiting, else wifi.r.*
variable wifi.status              \ status and reason of the event that set it
variable wifi.reason
variable wifi.linked              \ joined now
variable wifi.lost                \ times the network was lost
variable wifi.frames              \ data frames received (dropped: no IP)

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
: wifi.frame ( -- )
  cyw.wifi.chan 2 = if 1 wifi.frames +! exit then
  cyw.wifi.chan 1 <> if exit then
  cyw.wifi.event dup #12 + cyw.wifi.bh@ $886C = if wifi.event else drop then ;
: wifi.events ( -- )              \ 0 3 5 6 11 12 16 46, see embassy events.rs
  wifi.evb #28 0 fill
  $69 wifi.evb 4 + c!
  $18 wifi.evb 5 + c!
  $01 wifi.evb 6 + c!
  $40 wifi.evb 9 + c!
  wifi.evb #28 s" bsscfg:event_msgs" cyw.wifi.iovar! cyw.wl.ok ;

: (wifi.poll) ( -- )              \ read every frame waiting
  cyw.up? 0= if exit then begin cyw.wifi.recv while wifi.frame repeat ;
: wifi.task ( -- )                \ task 3, silent
  begin ['] (wifi.poll) ['] cyw.locked catch if drop then #20 ms again ;
: wifi.task.on ( -- )
  ['] wifi.frame cyw.wifi.hook !
  cyw.wl.task# task.active? if exit then
  ['] wifi.task cyw.wl.task# task! cyw.wl.task# +task multi ;

\ --- join and leave ---

: wifi.radio ( -- )               \ chip and radio up, no access point
  cyw.up? 0= if cyw.lock release cyw.up cyw.wifi.drain then
  cyw.wl.ap? abort" wifi: the access point is on (cyw.wl.ap.off)"
  cyw.wl.up ;
: wifi.leave ( -- )
  cyw.wl.up? 0= if exit then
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
  wifi.leave wifi.setup wifi.events
  0 wifi.result ! 0 wifi.status ! 0 wifi.reason ! wifi.task.on
  wifi.name #36 cyw.wlc.set-ssid cyw.wifi.set cyw.wifi.ioctl cyw.wl.ok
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
  wifi.go wifi.why wifi.result @ wifi.r.ok <> if wifi.leave then ;
: wifi.join ( -- )                \ ask for network and password, join
  ['] (wifi.join) catch ['] wifi.wipe cyw.locked throw ;

: wifi.rssi ( -- n ) cyw.wlc.get-rssi cyw.wl.cmd@ ; \ dBm, -30 strong, -80 weak
: wifi. ( -- )
  wifi.linked @ 0= if ." not joined" cr exit then
  ." joined " wifi.name cell+ wifi.name @ type
  ." , signal " wifi.rssi . ." dBm, frames " wifi.frames @ .
  ." , lost " wifi.lost @ . cr ;

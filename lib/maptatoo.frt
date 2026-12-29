\ SPDX-License-Identifier: GPL-3.0-only
\ MAPTATTOO BLE GATT server over HCI ACL + ATT (Water Depth + §7 required PGNs).
\ Acronyms used below:
\   BLE    Bluetooth Low Energy
\   LE     Low Energy
\   GAP    Generic Access Profile (advertising and connections)
\   GATT   Generic Attribute Profile (services and characteristics)
\   ATT    Attribute Protocol (GATT requests, responses and notifications)
\   HCI    Host Controller Interface (host/controller packet boundary)
\   ACL    Asynchronous Connection-Less data packet (HCI transport packet)
\   L2CAP  Logical Link Control and Adaptation Protocol (carries ATT)
\   CID    Channel Identifier (L2CAP uses fixed ATT channel 0x0004)
\   PDU    Protocol Data Unit (one ATT request/response/notification)
\   PB     Packet Boundary flag in the HCI ACL header
\   UUID   Universally Unique Identifier
\   CCCD   Client Characteristic Configuration Descriptor (subscription)
\   MTU    Maximum Transmission Unit for an ATT PDU
\   NMEA   National Marine Electronics Association
\   N2K    NMEA 2000 (marine instrument network protocol)
\   PGN    NMEA 2000 Parameter Group Number
\   SID    NMEA 2000 Sequence ID
\   AD     Advertising Data (the local name is a Complete Local Name AD item)
\   ADV_IND Connectable undirected legacy advertising packet type
\
\ BLE architecture: the CYW43439 provides the radio/controller. This Forth
\ code is the host-side GAP/GATT server: it receives ATT requests as HCI ACL
\ data, responds on L2CAP fixed CID 0x0004, and sends notifications itself.
\ Exposes the 6 required MAPTATTOO characteristics (§7: five AIS PGNs plus
\ PGN 65281 Gateway Link Status at 5 s) and optional PGN 128267 Water Depth
\ (synthetic 1 Hz sequence), with ATT MTU exchange up to 247.
\
\ Load cyw.frt first, then load this file into RAM, for example:
\   ../../../tools/amforth-shell.py --port <MODEM> --speed 115200 \
\       -I ../../.. ../../../lib/maptatoo.frt
\ At the prompt:
\   mtt.log-on        optional one-line BLE event/sample logging
\   mtt.start         advertise and start the server task
\   mtt.stop          stop the server task
\   mtt.status        summarize connection, MTU, RSSI, subscriptions, depth
\ Logging is off by default. This file is not in the filesystem image;
\ reload after reset.
\ Unless noted as a byte buffer, each `variable` below stores one 32-bit
\ Forth cell on this target. Buffer counts are bytes.

decimal

\ --- MAPTATTOO attribute database ---------------------------------------

$0001 constant mtt.service-h   \ ATT handle for the primary service declaration
7 constant mtt.char#           \ 6 required PGNs (§7) + Water Depth (§8)
$0016 constant mtt.end-h       \ Last ATT handle (1 + 7 * 3 = 22)
5 constant mtt.status-idx      \ Characteristic index: PGN 65281 Link Status
6 constant mtt.depth-idx       \ Characteristic index: PGN 128267 Water Depth
#247 constant mtt.max-mtu      \ Server ATT MTU (spec §4: 247 rec, min 80)

\ ATT uses 16-bit handles to address attributes in the GATT database.
\ Service declaration is handle 1. Each characteristic i (0..6) uses three
\ consecutive handles: declaration 2+3i, value 3+3i, CCCD 4+3i.
\ Characteristic properties $12 means Read ($02) plus Notify ($10).

\ UUID bytes on the ATT wire are little-endian relative to the canonical
\ UUID text 8f00XXXX-1a12-4a86-9e26-9f1c9f0e1234.
create mtt.uuid-base
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c,
  $86 c, $4A c, $12 c, $1A c,

create mtt.service-uuid                         \ 16-byte service UUID, ATT byte order
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c,
  $86 c, $4A c, $12 c, $1A c, $FF c, $FF c, $00 c, $8F c,

\ Full PGNs in handle order (indices 0..6); low 16 bits form the UUID:
\   0: 129038 AIS Class A Position          ($F80E)  handles $02..$04
\   1: 129039 AIS Class B Position          ($F80F)  handles $05..$07
\   2: 129794 AIS Class A Static & Voyage   ($FB02)  handles $08..$0A
\   3: 129809 AIS Class B Static Part A     ($FB11)  handles $0B..$0D
\   4: 129810 AIS Class B Static Part B     ($FB12)  handles $0E..$10
\   5:  65281 Gateway Link Status           ($FF01)  handles $11..$13
\   6: 128267 Water Depth                   ($F50B)  handles $14..$16
create mtt.pgns
  #129038 , #129039 , #129794 , #129809 , #129810 , #65281 , #128267 ,

: mtt.pgn ( idx -- pgn )    cells mtt.pgns + @ ;
: mtt.pgn16 ( idx -- u16 )  mtt.pgn $FFFF and ;
: mtt.decl-h ( idx -- h )  3 * 2 + ;
: mtt.val-h ( idx -- h )   3 * 3 + ;
: mtt.cccd-h ( idx -- h )  3 * 4 + ;

variable mtt.conn       \ Cell: 12-bit HCI handle; may be zero even while connected
variable mtt.connected  \ Cell flag: true after successful LE Connection Complete
variable mtt.peer       cell allot  \ 8 bytes (6 used): peer BD_ADDR, LSB first
variable mtt.peer-type  \ Cell: peer address type (0 public, 1 random)
variable mtt.interval   \ Cell: LE connection interval (1.25 ms units)
variable mtt.latency    \ Cell: LE peripheral latency (connection events)
variable mtt.timeout    \ Cell: LE supervision timeout (10 ms units)
variable mtt.cccds      mtt.char# cells cell- allot \ 7 cells: CCCD bit 0 (0 or 1)
variable mtt.att.mtu    \ Cell, bytes: negotiated ATT MTU (default 23, up to 247)
variable mtt.log        \ Cell flag: optional console logging, false by default
variable mtt.seq        \ Cell counter; low 8-bit SID is seq mod 253
variable mtt.sample     \ Cell, centimetres: most recently selected demo depth
variable mtt.frame      2 cells allot \ 12 bytes (9 used): source + PGN 128267 payload
variable mtt.status.frame             \ 4 bytes (2 used): PGN 65281 [source, rssi]

\ Single outgoing packet buffer: 4-byte HCI ACL + 4-byte L2CAP + ATT PDU (<= 247).
variable mtt.tx         #256 cell- allot \ Outgoing HCI ACL + L2CAP + ATT buffer
variable mtt.tx.n                        \ Cell, bytes: packet length (8 + ATT len)
variable mtt.req.addr                    \ Cell, address of ATT request in cyw.bt.rx
variable mtt.req.len                     \ Cell, bytes: ATT request length (excludes L2CAP)
variable mtt.req.op                      \ Cell: ATT request opcode byte
\ Pending event codes: 1 CCCD on, 2 CCCD off, 3 connected, 4 disconnected,
\ 5 malformed ACL/L2CAP, 6 MTU exchange, 7 connection failed.
variable mtt.log.pending                 \ Cell event code: 0 none, 1-7 mtt.log.flush cases
variable mtt.log.idx                     \ Cell: characteristic index for CCCD log events
variable mtt.period                      \ Cell, ms remaining to next depth sample
variable mtt.status.period               \ Cell, ms remaining to next link status sample
variable mtt.notify.ok                   \ Cell flag: CYW ring accepted last notification

: mtt.cccd@ ( idx -- u )  cells mtt.cccds + @ ;
: mtt.cccd! ( u idx -- )  cells mtt.cccds + ! ;
: mtt.cccds.clear ( -- )  mtt.cccds mtt.char# cells 0 fill ;

: mtt.log-on ( -- )  true mtt.log ! ;
: mtt.log-off ( -- )  false mtt.log ! ;
: mtt.log-line ( c-addr u -- )  mtt.log @ if type cr else 2drop then ;

\ Append one byte / one little-endian 16-bit field to the ATT PDU payload.
: mtt.att, ( b -- )
  mtt.tx mtt.tx.n @ + c!  1 mtt.tx.n +! ;
: mtt.att16, ( u -- )  dup mtt.att, 8 rshift mtt.att, ;
: mtt.att.reset ( -- )  8 mtt.tx.n ! ;

\ Append 16-byte MAPTATTOO UUID 8f00<pgn16>-1a12-4a86-9e26-9f1c9f0e1234.
: mtt.uuid, ( pgn16 -- )
  mtt.uuid-base #12 0 do dup i + c@ mtt.att, loop drop
  mtt.att16,  $00 mtt.att,  $8F mtt.att, ;

: mtt.tx16! ( u off -- )
  mtt.tx +  2dup c!  swap 8 rshift swap 1+ c! ;

:~ (mtt.att.send) ( -- f )
  mtt.conn @ $0FFF and  0 mtt.tx16!    \ handle, PB=00 (first non-flushable LE ACL)
  mtt.tx.n @ 4 -        2 mtt.tx16!    \ ACL data length (4 + ATT len)
  mtt.tx.n @ 8 -        4 mtt.tx16!    \ L2CAP payload length (ATT len)
  4                     6 mtt.tx16!    \ fixed ATT CID
  mtt.tx mtt.tx.n @ 2 cyw.bt.send ;    \ HCI packet type 2 = ACL

\ Send the buffered ATT PDU inside an L2CAP PDU on fixed CID 0x0004, then
\ wrap it as an HCI ACL packet. Lengths/CID are little-endian. PB=00 marks
\ the first non-automatically-flushable LE-U ACL fragment; HCI packet type 2
\ is ACL. The CYW gSPI ring adds its own framing. cyw.lock is held during
\ access; true means the controller ring accepted the outgoing packet.
: mtt.att.send ( -- f )  ['] (mtt.att.send) cyw.locked ;

: mtt.req.c@ ( offset -- b )  mtt.req.addr @ + c@ ;
: mtt.req.u16 ( offset -- u )  dup mtt.req.c@ swap 1+ mtt.req.c@ 8 lshift or ;
: mtt.req.handle ( -- u )
  mtt.req.len @ 3 >= if 1 mtt.req.u16 else 0 then ;
\ ATT Error Response (opcode 0x01): echo request opcode and handle, then
\ return the ATT error code (e.g. 0x01 invalid handle, 0x0A not found).
: mtt.att.error ( error -- )
  mtt.att.reset  $01 mtt.att,  mtt.req.op @ mtt.att,
  mtt.req.handle mtt.att16,  mtt.att,  (mtt.att.send) drop ;

: mtt.range-ok? ( start end -- f )  over 0> rot rot <= and ;
: mtt.in-range? ( start end handle -- f )
  >r  over 0>  rot r@ <= and  swap r> >= and ;

: mtt.find-decl ( start end -- idx true | false )
  mtt.char# 0 do
    2dup i mtt.decl-h mtt.in-range? if 2drop i true unloop exit then
  loop 2drop false ;

: mtt.find-cccd ( start end -- idx true | false )
  mtt.char# 0 do
    2dup i mtt.cccd-h mtt.in-range? if 2drop i true unloop exit then
  loop 2drop false ;

\ Map handle h to characteristic index for offset 0=decl, 1=val, 2=cccd.
: mtt.handle>idx ( h offset -- idx true | false )
  swap 2 - swap - dup 0< if drop false exit then
  dup 3 mod if drop false exit then
  3 / dup mtt.char# < if true else drop false then ;

\ ATT Read By Group Type (0x10) asks for primary services using type 0x2800.
\ Response 0x11 has one entry: entry length 20, start handle, end handle,
\ then the 128-bit service UUID. The client repeats discovery by handle.
: mtt.att.group ( start end -- )
  2dup mtt.range-ok? 0= if 2drop $01 mtt.att.error exit then
  mtt.service-h mtt.in-range? if
    mtt.att.reset  $11 mtt.att, #20 mtt.att,
    mtt.service-h mtt.att16,  mtt.end-h mtt.att16,
    $FFFF mtt.uuid,
    (mtt.att.send) drop
  else $0A mtt.att.error then ;

\ ATT Read By Type (0x08), type 0x2803: return one characteristic
\ declaration. Entry length 21 covers declaration handle plus its 19-byte
\ value: properties, value handle, then the 128-bit characteristic UUID.
: mtt.att.characteristic ( idx -- )
  mtt.att.reset  $09 mtt.att, #21 mtt.att,
  dup mtt.decl-h mtt.att16,  $12 mtt.att,  dup mtt.val-h mtt.att16,
  mtt.pgn16 mtt.uuid,
  (mtt.att.send) drop ;

\ ATT Find Information (0x04) discovers descriptors. Format byte 1 means
\ 16-bit UUIDs follow (CCCD 0x2902).
: mtt.att.find-info ( idx -- )
  mtt.att.reset  $05 mtt.att, 1 mtt.att,  mtt.cccd-h mtt.att16,
  $2902 mtt.att16,  (mtt.att.send) drop ;

\ ATT Find By Type Value (0x06) response gives the matching service range.
: mtt.att.find-service ( -- )
  mtt.att.reset  $07 mtt.att,  mtt.service-h mtt.att16,
  mtt.end-h mtt.att16,  (mtt.att.send) drop ;

\ CCCD value 0x0001 enables notifications, 0x0000 disables them. The
\ server replies to Write Request (0x12) with Write Response (0x13).
: mtt.att.write-cccd ( value idx -- )
  swap 1 and swap 2dup mtt.cccd!
  mtt.att.reset  $13 mtt.att,  (mtt.att.send) drop
  mtt.log.idx !  if 1 else 2 then mtt.log.pending ! ;

\ ATT Read By Type (0x08), type 0x2902: expose the current CCCD value.
: mtt.att.cccd-by-type ( idx -- )
  mtt.att.reset  $09 mtt.att, 4 mtt.att,
  dup mtt.cccd-h mtt.att16,  mtt.cccd@ mtt.att16,
  (mtt.att.send) drop ;

\ ATT Read Request (0x0A): serve service, declarations, values, or CCCDs.
: mtt.att.read ( handle -- )
  dup mtt.service-h = if
    drop mtt.att.reset  $0B mtt.att,  $FFFF mtt.uuid,
    (mtt.att.send) drop exit
  then
  dup 0 mtt.handle>idx if
    nip mtt.att.reset  $0B mtt.att,  $12 mtt.att,
    dup mtt.val-h mtt.att16,  mtt.pgn16 mtt.uuid,
    (mtt.att.send) drop exit
  then
  dup 1 mtt.handle>idx if
    nip mtt.att.reset  $0B mtt.att,
    dup mtt.depth-idx = if
      drop mtt.frame 9 0 do dup i + c@ mtt.att, loop drop
    else mtt.status-idx = if
      mtt.status.frame c@ mtt.att,  mtt.status.frame 1+ c@ mtt.att,
    then then
    (mtt.att.send) drop exit
  then
  dup 2 mtt.handle>idx if
    nip mtt.att.reset  $0B mtt.att,  mtt.cccd@ mtt.att16,
    (mtt.att.send) drop exit
  then
  drop $01 mtt.att.error ;

\ Used inside the CYW lock after a disconnect: enqueue LE Set Advertising
\ Enable (opcode 0x200A) without recursively acquiring the lock.
: mtt.adv-enable-raw ( -- )
  $200A 1 cyw.hci.cmd 1 cyw.hci.b,
  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send drop ;

\ Enqueue HCI Read RSSI (opcode 0x1405) for the active connection handle.
: mtt.rssi-req-raw ( -- )
  $1405 2 cyw.hci.cmd  mtt.conn @ $0FFF and cyw.hci.w,
  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send drop ;
: mtt.rssi.req ( -- )  ['] mtt.rssi-req-raw cyw.locked ;

\ HCI Set Event Mask: enable Disconnection Complete, Command Complete /
\ Status, and LE Meta events. LE-specific subevents are masked separately.
: mtt.hci.events ( -- f )
  \ Mask bytes, least-significant first: event 0x05, 0x0E/0x0F and 0x3E.
  $0C01 8 cyw.hci.cmd
  $10 cyw.hci.b,  $60 cyw.hci.b,  5 cyw.hci.zeros,  $20 cyw.hci.b,
  cyw.hci.send ;

:~ (mtt.hci.wait) ( ms -- status )
  0 do
    cyw.bt.recv if
      cyw.bt.rxtype @ 4 = cyw.bt.rx# @ 6 >= and
      cyw.bt.rx c@ $0E = and if
        cyw.bt.rx 5 + c@ unloop exit
      then
    then
    1 ms
  loop  $FF ;

\ Wait up to ms for HCI Command Complete (0x0E); return its status byte or
\ $FF on timeout. Used during setup before asynchronous connection events.
: mtt.hci.wait ( ms -- status )  ['] (mtt.hci.wait) cyw.locked ;
: mtt.hci.done ( sent? -- f )
  if #500 mtt.hci.wait 0= else false then ;

\ A disabled advertiser may report HCI status 0x0C (Command Disallowed);
\ treat that as success because the requested end state is already true.
: mtt.adv-disable ( -- )
  false cyw.le.adv-enable 0= abort" mtt.adv-off: send"
  #500 mtt.hci.wait dup 0= swap $0C = or 0= abort" mtt.adv-off: status" ;

\ Handle the ATT PDU after HCI ACL (4-byte) and L2CAP (4-byte) headers.
\ Unknown requests receive ATT Error Response (or are ignored for commands).
: mtt.att.handle ( addr len -- )
  swap >r mtt.req.len !  r> mtt.req.addr !
  0 mtt.req.op !  mtt.req.len @ if 0 mtt.req.c@ mtt.req.op ! then
  mtt.req.op @
  case
    $02 of                                     \ Exchange MTU Request; negotiate up to 247
      mtt.req.len @ 3 = if
        1 mtt.req.u16 mtt.max-mtu min #23 max mtt.att.mtu !
        mtt.att.reset  $03 mtt.att,  mtt.max-mtu mtt.att16,
        (mtt.att.send) drop
        6 mtt.log.pending !
      else $04 mtt.att.error then
    endof
    $04 of                                     \ Find Information: return first CCCD in range
      mtt.req.len @ 5 = if
        1 mtt.req.u16 3 mtt.req.u16 2dup mtt.range-ok? if
          mtt.find-cccd if mtt.att.find-info else $0A mtt.att.error then
        else 2drop $01 mtt.att.error then
      else $04 mtt.att.error then
    endof
    $06 of                                     \ Find By Type Value: primary-service lookup
      mtt.req.len @ 7 >= if
        1 mtt.req.u16 3 mtt.req.u16 2dup mtt.range-ok? 0= if
          2drop $01 mtt.att.error
        else
          mtt.service-h mtt.in-range?
          5 mtt.req.u16 $2800 = and
          mtt.req.len @ #23 = and if
            mtt.req.addr @ 7 + #16 mtt.service-uuid #16 compare 0= if
              mtt.att.find-service
            else $0A mtt.att.error then
          else $0A mtt.att.error then
        then
      else $04 mtt.att.error then
    endof
    $08 of                                     \ Read By Type: characteristic declarations or CCCDs
      mtt.req.len @ 7 = if
        1 mtt.req.u16 3 mtt.req.u16 mtt.range-ok? 0= if
          $01 mtt.att.error
        else
          5 mtt.req.u16 dup $2803 = if
            drop 1 mtt.req.u16 3 mtt.req.u16 mtt.find-decl if
              mtt.att.characteristic
            else $0A mtt.att.error then
          else $2902 = if
            1 mtt.req.u16 3 mtt.req.u16 mtt.find-cccd if
              mtt.att.cccd-by-type
            else $0A mtt.att.error then
          else $0A mtt.att.error then then
        then
      else mtt.req.len @ #21 = if
        $0A mtt.att.error
      else $04 mtt.att.error then then
    endof
    $0A of                                     \ Read Request
      mtt.req.len @ 3 = if mtt.req.handle mtt.att.read
      else $04 mtt.att.error then
    endof
    $12 of                                     \ Write Request: CCCD update, then Write Response
      mtt.req.len @ 5 = if
        mtt.req.handle 2 mtt.handle>idx if
          3 mtt.req.u16 swap mtt.att.write-cccd
        else $03 mtt.att.error then
      else $04 mtt.att.error then
    endof
    $52 of                                     \ Write Command: CCCD update, with no ATT response
      mtt.req.len @ 5 = if
        mtt.req.handle 2 mtt.handle>idx if
          3 mtt.req.u16 1 and over mtt.cccd!
          mtt.log.idx !
          mtt.log.idx @ mtt.cccd@ if 1 else 2 then mtt.log.pending !
        then
      then
    endof
    $10 of                                     \ Read By Group Type: primary/secondary services
      mtt.req.len @ 7 = if
        5 mtt.req.u16 dup $2800 = if
          drop 1 mtt.req.u16 3 mtt.req.u16 mtt.att.group
        else $2801 = if
          1 mtt.req.u16 3 mtt.req.u16 mtt.range-ok?
          if $0A else $01 then mtt.att.error
        else $06 mtt.att.error then then
      else $04 mtt.att.error then
    endof
    ( default ) $06 mtt.att.error
  endcase ;

\ HCI Event packets use type 4. LE Meta Event (0x3E), subevent 0x01 is
\ LE Connection Complete; status is byte 3 and the little-endian handle is
\ bytes 4-5. Disconnection Complete is event 0x05.
: mtt.hci.event ( -- )
  cyw.bt.rx# @ 1 < if exit then
  cyw.bt.rx c@ case
    $3E of                                    \ LE Meta Event
      cyw.bt.rx# @ 6 >= cyw.bt.rx 2 + c@ $01 = and if \ LE Connection Complete
        cyw.bt.rx 3 + c@ 0= if
          cyw.bt.rx 4 + c@ cyw.bt.rx 5 + c@ 8 lshift or $0FFF and mtt.conn !
          cyw.bt.rx# @ #20 >= if
            cyw.bt.rx 7 + c@ mtt.peer-type !
            cyw.bt.rx 8 + mtt.peer 6 move
            cyw.bt.rx #14 + c@ cyw.bt.rx #15 + c@ 8 lshift or mtt.interval !
            cyw.bt.rx #16 + c@ cyw.bt.rx #17 + c@ 8 lshift or mtt.latency !
            cyw.bt.rx #18 + c@ cyw.bt.rx #19 + c@ 8 lshift or mtt.timeout !
          then
          \ A connection handle may be zero, so track connection state apart.
          \ CCCD values are per connection and must be enabled again by client.
          true mtt.connected !  mtt.cccds.clear  #23 mtt.att.mtu !
          #500 mtt.status.period !  #1000 mtt.period !
          mtt.rssi-req-raw
          3 mtt.log.pending !
        else 7 mtt.log.pending !
        then
      then
    endof
    $0E of                                    \ Command Complete: HCI Read RSSI ($1405)
      cyw.bt.rx# @ 9 >= if
        cyw.bt.rx 3 + c@ cyw.bt.rx 4 + c@ 8 lshift or $1405 =
        cyw.bt.rx 5 + c@ 0= and if
          cyw.bt.rx 8 + c@ mtt.status.frame 1+ c!
        then
      then
    endof
    $05 of                                    \ Disconnection Complete
      cyw.bt.rx# @ 6 >= cyw.bt.rx 2 + c@ 0= and if
        0 mtt.conn !  false mtt.connected !
        mtt.cccds.clear  #23 mtt.att.mtu !
        4 mtt.log.pending !  mtt.adv-enable-raw
      then
    endof
  endcase ;

\ HCI ACL packets use type 2. Validate HCI data length, L2CAP length, fixed
\ ATT CID 4, and connection handle before passing the ATT PDU to the parser.
: mtt.hci.acl ( -- )
  cyw.bt.rx# @ 8 >= if
    cyw.bt.rx c@ cyw.bt.rx 1+ c@ 8 lshift or $0FFF and
    mtt.conn @ = mtt.connected @ and if
    cyw.bt.rx 2 + c@ cyw.bt.rx 3 + c@ 8 lshift or
    cyw.bt.rx# @ 4 - = if
      cyw.bt.rx 4 + c@ cyw.bt.rx 5 + c@ 8 lshift or
      cyw.bt.rx# @ 8 - = if
        cyw.bt.rx 6 + c@ cyw.bt.rx 7 + c@ 8 lshift or 4 = if
          cyw.bt.rx 8 + cyw.bt.rx# @ 8 - mtt.att.handle
        else 5 mtt.log.pending ! then
      else 5 mtt.log.pending ! then
    else 5 mtt.log.pending !
    then
    then
  then ;

:~ (mtt.poll) ( -- got? )
  cyw.bt.recv if
    cyw.bt.rxtype @ 4 = if mtt.hci.event then
    cyw.bt.rxtype @ 2 = if mtt.hci.acl then
    true
  else false then ;

\ Poll and dispatch one CYW HCI event or ACL packet. CYW access is serialized
\ by cyw.lock; event details are printed later by mtt.log.flush.
: mtt.poll ( -- got? )  ['] (mtt.poll) cyw.locked ;

: mtt.pgn$ ( idx -- c-addr u )
  case
    0 of s" AISA" endof
    1 of s" AISB" endof
    2 of s" AISA-S" endof
    3 of s" AISB-A" endof
    4 of s" AISB-B" endof
    5 of s" LINK" endof
    6 of s" DPT" endof
    s" ?" rot
  endcase ;

: mtt.log.cccd ( c-addr u -- )
  mtt.log @ if
    type space mtt.log.idx @ mtt.pgn$ type cr
  else 2drop then ;

: mtt.log.flush ( -- )
  \ Event IDs are recorded under cyw.lock and formatted only after release.
  mtt.log.pending @ dup if
    0 mtt.log.pending !
    case
      1 of s" MAPTATTOO CCCD enabled" mtt.log.cccd endof
      2 of s" MAPTATTOO CCCD disabled" mtt.log.cccd endof
      3 of s" MAPTATTOO connected" mtt.log-line endof
      4 of s" MAPTATTOO disconnected" mtt.log-line endof
      5 of s" MAPTATTOO ignored malformed BLE packet" mtt.log-line endof
      6 of mtt.log @ if
        s" MAPTATTOO MTU exchange; mtu " type mtt.att.mtu @ . cr
      then endof
      7 of s" MAPTATTOO connection failed" mtt.log-line endof
    endcase
  else drop then ;

\ Legacy LE Advertising Parameters: 0x00 is connectable undirected ADV_IND,
\ own-address type 0x01 uses the static random address; $00A0 = 100 ms
\ (0.625 ms units), channels 37-39, no peer filter.
: mtt.adv-params ( -- f )
  $2006 #15 cyw.hci.cmd
  $00A0 cyw.hci.w,  $00A0 cyw.hci.w,  $00 cyw.hci.b,  $01 cyw.hci.b,
  $00 cyw.hci.b,  6 cyw.hci.zeros,  $07 cyw.hci.b,  $00 cyw.hci.b,
  cyw.hci.send ;

\ Enable LE Connection Complete (LE Set Event Mask bit 0).
: mtt.le.events ( -- f )
  $2001 8 cyw.hci.cmd 1 cyw.hci.b, 7 cyw.hci.zeros, cyw.hci.send ;

: mtt.adv-on ( -- )
  \ The AD data comes from cyw.le.update; name is a Complete Local Name.
  \ No pairing/security is configured, so the ATT attributes are open.
  mtt.adv-disable
  cyw.le.random-addr mtt.hci.done 0= abort" mtt.adv-on: address"
  mtt.adv-params mtt.hci.done 0= abort" mtt.adv-on: params"
  0 cyw.le.mfr c!  s" MAPTATTOO-GW" cyw.le.name!
  cyw.le.update 0= abort" mtt.adv-on: data"
  true cyw.le.adv-enable mtt.hci.done 0= abort" mtt.adv-on: enable"
  s" MAPTATTOO advertising" mtt.log-line ;

\ PGN 65281 Gateway Link Status (§9): [source address][signed int8 RSSI dBm].
: mtt.status.init ( -- )
  #42 mtt.status.frame c!
  #-50 $FF and mtt.status.frame 1+ c! ;

: mtt.status.notify ( -- )
  mtt.connected @ mtt.status-idx mtt.cccd@ and if
    mtt.att.reset  $1B mtt.att,  mtt.status-idx mtt.val-h mtt.att16,
    mtt.status.frame c@ mtt.att,  mtt.status.frame 1+ c@ mtt.att,
    mtt.att.send
    mtt.rssi.req
    mtt.log @ if
      s" MAPTATTOO link status; notify " type
      if s" queued" else s" failed" then type cr
    else drop then
  then ;

\ PGN 128267 is 8 bytes: SID (1), depth (u32, 0.01 m), offset (s16,
\ 0.001 m), range (u8, 10 m). mtt.frame prefixes the NMEA source address,
\ so the BLE characteristic value is [source][8-byte PGN payload].
\ Demo depths are stored in centimetres; offset and range are zero here.
: mtt.depth! ( centimetres -- )
  mtt.frame #42 swap c!                      \ N2K source address
  mtt.seq @ #253 mod mtt.frame 1+ c!         \ SID
  dup mtt.frame 2 + c!  dup 8 rshift mtt.frame 3 + c!
  dup #16 rshift mtt.frame 4 + c! #24 rshift mtt.frame 5 + c!
  0 mtt.frame 6 + c!  0 mtt.frame 7 + c!
  0 mtt.frame 8 + c!
  1 mtt.seq +! ;

\ ATT Handle Value Notification is opcode 0x1B and contains no fragment
\ header: one complete [source address][PGN payload] value per notification.
: mtt.depth.notify ( -- )
  false mtt.notify.ok !
  mtt.connected @ mtt.depth-idx mtt.cccd@ and if
    mtt.att.reset  $1B mtt.att,  mtt.depth-idx mtt.val-h mtt.att16,
    mtt.frame 9 0 do dup i + c@ mtt.att, loop drop
    mtt.att.send mtt.notify.ok !
  then ;

\ Six 32-bit cells, centimetres: repeating synthetic depths
\ 10.00, 12.50, 15.00, 17.50, 20.00, 12.50 metres.
create mtt.depths 1000 , 1250 , 1500 , 1750 , 2000 , 1250 ,

: mtt.depth.once ( -- )
  mtt.seq @ 6 mod cells mtt.depths + @ dup mtt.sample ! mtt.depth!
  mtt.depth.notify
  mtt.log @ if
    s" MAPTATTOO depth #" type mtt.seq @ 1- .
    s"  value " type mtt.sample @ . s" cm; notify " type
    mtt.notify.ok @ if s" queued" else s" failed" then type cr
  then ;

5 constant mtt.task# \ task slot 5; free in the Pico 2 W demo layout

:~ (mtt.bt.up?) ( -- f )
  cyw.bt.ring @ 0= if false exit then
  cyw.bt.hc @ cyw.bt.sw-rdy and 0= if false exit then
  cyw.bt.ctrl 4 cyw.bp@ cyw.bt.fw-rdy and 0<>
  cyw.bt.host-ctrl 4 cyw.bp@ cyw.bt.sw-rdy and 0<> and ;
\ True when the CYW Bluetooth core and rings are already initialized
\ (for example by demo's chip.on); re-running cyw.bt.up without a chip
\ power-cycle overwrites live BT firmware RAM and zeroes the ring pointers.
: mtt.bt.up? ( -- f )  ['] (mtt.bt.up?) cyw.locked ;

:~ (mtt.bt.drain) ( -- )  begin cyw.bt.recv while repeat ;
: mtt.bt.drain ( -- )  ['] (mtt.bt.drain) cyw.locked ;

: mtt.server ( -- )
  \ Drain incoming packets without delay; when idle wait 10 ms and tick
  \ the 5 s Gateway Link Status and 1 s Water Depth notification timers.
  begin
    mtt.poll  mtt.log.flush
    0= if
      #10 ms
      mtt.connected @ if
        mtt.status-idx mtt.cccd@ if
          mtt.status.period @ #10 - mtt.status.period !
          mtt.status.period @ 0 <= if
            #5000 mtt.status.period ! mtt.status.notify
          then
        then
        mtt.depth-idx mtt.cccd@ if
          mtt.period @ #10 - mtt.period !
          mtt.period @ 0 <= if #1000 mtt.period ! mtt.depth.once then
        then
      then
    else pause then
  again ;

\ Start the radio if needed, initialize the HCI event masks, then run the
\ single poller task. That task serializes CYW access and sends periodic
\ link-status (5 s) and depth (1 s) notifications while subscribed.
: mtt.start ( -- )
  mtt.task# task.active? if exit then
  cyw.up? 0= if cyw.lock release cyw.up cyw.wifi.drain then
  mtt.bt.up? 0= if cyw.bt.up then
  mtt.bt.drain
  s" MAPTATTOO starting" mtt.log-line
  cyw.hci.reset mtt.hci.done 0= abort" mtt: HCI reset"
  mtt.hci.events mtt.hci.done 0= abort" mtt: HCI events"
  mtt.le.events mtt.hci.done 0= abort" mtt: LE events"
  0 mtt.conn !  false mtt.connected !  mtt.cccds.clear
  #23 mtt.att.mtu !  0 mtt.seq !  #1000 mtt.period !  #500 mtt.status.period !
  mtt.status.init  #1000 mtt.depth!  0 mtt.seq !
  mtt.adv-on
  ['] mtt.server mtt.task# task!  mtt.task# +task  multi ;

: mtt.stop ( -- )
  mtt.task# task.active? if mtt.task# cyw.-task then ;

: mtt.rssi@ ( -- n )
  mtt.status.frame 1+ c@ dup $80 and if #-256 or then ;

: mtt.peer. ( -- )
  base @ >r hex
  6 0 do
    mtt.peer 5 i - + c@ 0 <# # # #> type
    i 5 < if [char] : emit then
  loop
  r> base ! ;

\ Print a summary of server state, connection parameters, RSSI, MTU,
\ active PGN subscriptions, and latest Water Depth sample (no CYW I/O).
: mtt.status ( -- )
  ." server: " mtt.task# task.active? if
    ." active (task " mtt.task# . ." )"
  else ." stopped" then
  ." , log " mtt.log @ if ." on" else ." off" then cr
  ." link:   " mtt.connected @ if
    ." connected, handle $" base @ hex mtt.conn @ . base !
    ." peer " mtt.peer.
    mtt.peer-type @ if ."  (random)" else ."  (public)" then cr
    ." params: mtu " mtt.att.mtu @ .
    ." rssi " mtt.rssi@ . ." dBm, interval "
    mtt.interval @ 5 * 4 / . ." ms, lat " mtt.latency @ .
    ." timeout " mtt.timeout @ #10 * . ." ms" cr
  else
    mtt.task# task.active? if ." advertising" else ." disconnected" then cr
  then
  ." subs:   " 0
  mtt.char# 0 do
    i mtt.cccd@ if i mtt.pgn$ type space 1+ then
  loop
  0= if ." none" then cr
  ." depth:  #" mtt.seq @ . mtt.sample @ . ." cm, last notify "
  mtt.notify.ok @ if ." ok" else ." none/fail" then cr ;

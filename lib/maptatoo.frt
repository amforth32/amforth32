\ SPDX-License-Identifier: GPL-3.0-only
\ Minimal MAPTATTOO Water Depth GATT server over HCI ACL + ATT.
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
\ Experimental first pass for Pico 2 W: one connection, one service,
\ one characteristic, no pairing, ATT MTU 23, unfragmented ACL packets.
\ Only Water Depth PGN 128267 is exposed; AIS, Link Status and full
\ protocol compliance are deferred. Not yet validated against a display.
\
\ Load cyw.frt first, then load this file into RAM, for example:
\   ../../../tools/amforth-shell.py --port <MODEM> --speed 115200 \
\       -I ../../.. ../../../lib/maptatoo.frt
\ At the prompt:
\   mtt.log-on        optional one-line BLE event/sample logging
\   mtt.start         advertise and start the server task
\   mtt.stop          stop the server task
\ Logging is off by default. This file is not in the filesystem image;
\ reload after reset. Verify ACL/ATT behavior with a BLE client and display.
\ Unless noted as a byte buffer, each `variable` below stores one 32-bit
\ Forth cell on this target. Buffer counts are bytes.

decimal

\ --- MAPTATTOO attribute database ---------------------------------------

$0001 constant mtt.service-h \ ATT handle for the primary service declaration
$0002 constant mtt.char-h    \ ATT handle for the characteristic declaration
$0003 constant mtt.value-h   \ ATT handle used for Read and notifications
$0004 constant mtt.cccd-h    \ ATT handle for the client configuration descriptor

\ ATT uses 16-bit handles to address attributes in the GATT database.
\ This minimal database uses fixed handles: service 1, characteristic
\ declaration 2, value 3, and CCCD 4. Characteristic properties $12 means
\ Read ($02) plus Notify ($10).

\ UUID bytes on the ATT wire are little-endian relative to the canonical
\ UUID text, so each 128-bit UUID below is stored in reverse byte order.
create mtt.service-uuid                         \ 16-byte service UUID, ATT byte order
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c,
  $86 c, $4A c, $12 c, $1A c, $FF c, $FF c, $00 c, $8F c,
create mtt.depth-uuid                           \ 16-byte PGN 128267 characteristic UUID
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c,
  $86 c, $4A c, $12 c, $1A c, $0B c, $F5 c, $00 c, $8F c,

variable mtt.conn       \ Cell: 12-bit HCI handle; may be zero even while connected
variable mtt.connected \ Cell flag: true after successful LE Connection Complete
variable mtt.cccd       \ Cell: CCCD notify bit 0 (0 or 1) for current link
variable mtt.att.mtu    \ Cell, bytes: server ATT MTU (fixed at 23 in this prototype)
variable mtt.log        \ Cell flag: optional console logging, false by default
variable mtt.seq        \ Cell counter; low 8-bit SID is seq mod 253
variable mtt.sample     \ Cell, centimetres: most recently selected demo depth
variable mtt.frame      2 cells allot \ 12 bytes (9 used): source address + 8-byte PGN 128267 payload

\ Separate ATT and HCI ACL buffers. The current requests/replies fit these
\ sizes and the CYW receive buffer; this prototype does not reassemble ACL
\ continuation fragments or larger L2CAP PDUs.
variable mtt.att.tx     40 allot \ Byte buffer: outgoing ATT PDU (max used size 23)
variable mtt.att.n                   \ Cell, bytes: current ATT PDU length
variable mtt.acl.tx     64 allot \ Byte buffer: HCI ACL header + L2CAP + ATT PDU
variable mtt.acl.n                   \ Cell, bytes: current outgoing HCI ACL length
variable mtt.req.addr                \ Cell, address of ATT request in cyw.bt.rx
variable mtt.req.len                 \ Cell, bytes: ATT request length (excludes L2CAP)
variable mtt.req.op                  \ Cell: ATT request opcode byte
\ Pending event codes: 1 CCCD on, 2 CCCD off, 3 connected, 4 disconnected,
\ 5 malformed ACL/L2CAP, 6 MTU exchange, 7 connection failed.
variable mtt.log.pending             \ Cell event code: 0 none, 1-7 mtt.log.flush cases
variable mtt.period                  \ Cell, milliseconds remaining to next depth sample
variable mtt.notify.ok               \ Cell flag: CYW ring accepted last notification packet

: mtt.log-on ( -- )  true mtt.log ! ;
: mtt.log-off ( -- )  false mtt.log ! ;
: mtt.log-line ( c-addr u -- )  mtt.log @ if type cr else 2drop then ;

\ Append one byte / one little-endian 16-bit field to the ATT PDU buffer.
: mtt.att, ( b -- )
  mtt.att.tx mtt.att.n @ + c!  1 mtt.att.n +! ;
: mtt.att16, ( u -- )  dup mtt.att, 8 rshift mtt.att, ;
: mtt.att.reset ( -- )  0 mtt.att.n ! ;

: mtt.acl, ( b -- )
  mtt.acl.tx mtt.acl.n @ + c!  1 mtt.acl.n +! ;
: mtt.acl16, ( u -- )  dup mtt.acl, 8 rshift mtt.acl, ;

:~ (mtt.att.send) ( -- f )
  0 mtt.acl.n !
  mtt.conn @ $0FFF and mtt.acl16,      \ handle, PB=00 (first non-flushable LE ACL)
  mtt.att.n @ 4 + mtt.acl16,           \ ACL data length
  mtt.att.n @ mtt.acl16,               \ L2CAP payload length
  4 mtt.acl16,                         \ fixed ATT CID
  mtt.att.tx mtt.acl.tx mtt.acl.n @ + mtt.att.n @ move
  mtt.att.n @ mtt.acl.n +!
  mtt.acl.tx mtt.acl.n @ 2 cyw.bt.send ; \ HCI packet type 2 = ACL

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

: mtt.in-range? ( start end handle -- f )
  >r  over 0>  rot r@ <= and  swap r> >= and ;

\ ATT Read By Group Type (0x10) asks for primary services using type 0x2800.
\ Response 0x11 has one entry: entry length 20, start handle, end handle,
\ then the 128-bit service UUID. The client repeats discovery by handle.
: mtt.att.group ( start end -- )
  mtt.service-h mtt.in-range? if
  mtt.att.reset  $11 mtt.att, 20 mtt.att,
  mtt.service-h mtt.att16,  mtt.cccd-h mtt.att16,
  mtt.service-uuid 16 0 do dup i + c@ mtt.att, loop drop
  (mtt.att.send) drop
  else $0A mtt.att.error then ;

\ ATT Read By Type (0x08), type 0x2803: return one characteristic
\ declaration. Entry length 21 covers declaration handle plus its 19-byte
\ value: properties, value handle, then the 128-bit characteristic UUID.
: mtt.att.characteristic ( -- )
  mtt.att.reset  $09 mtt.att, 21 mtt.att,
  mtt.char-h mtt.att16,  $12 mtt.att,  mtt.value-h mtt.att16,
  mtt.depth-uuid 16 0 do dup i + c@ mtt.att, loop drop
  (mtt.att.send) drop ;

\ ATT Find Information (0x04) discovers descriptors. Handle 4 is the
\ 16-bit CCCD UUID 0x2902; format byte 1 means 16-bit UUIDs follow.
: mtt.att.find-info ( -- )
  mtt.att.reset  $05 mtt.att, 1 mtt.att,  mtt.cccd-h mtt.att16,
  $2902 mtt.att16,  (mtt.att.send) drop ;

\ ATT Find By Type Value (0x06) response gives the matching service range.
: mtt.att.find-service ( -- )
  mtt.att.reset  $07 mtt.att, mtt.service-h mtt.att16,
  mtt.cccd-h mtt.att16, (mtt.att.send) drop ;

\ CCCD value 0x0001 enables notifications, 0x0000 disables them. The
\ server replies to Write Request (0x12) with Write Response (0x13).
: mtt.att.write-cccd ( value -- )
  1 and mtt.cccd !
  mtt.att.reset  $13 mtt.att,  (mtt.att.send) drop
  mtt.cccd @ if 1 else 2 then mtt.log.pending ! ;

\ ATT Read By Type (0x08), type 0x2902: expose the current CCCD value.
: mtt.att.cccd-by-type ( -- )
  mtt.att.reset  $09 mtt.att, 4 mtt.att,
  mtt.cccd-h mtt.att16, mtt.cccd @ mtt.att16,
  (mtt.att.send) drop ;

\ Used inside the CYW lock after a disconnect: enqueue LE Set Advertising
\ Enable (opcode 0x200A) without recursively acquiring the lock.
: mtt.adv-enable-raw ( -- )
  $200A 1 cyw.hci.cmd 1 cyw.hci.b,
  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send drop ;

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
\ Implement only discovery, read, write/CCCD and MTU exchange needed here.
\ Unknown requests receive ATT Error Response (or are ignored for commands).
: mtt.att.handle ( addr len -- )
  swap >r mtt.req.len !  r> mtt.req.addr !
  0 mtt.req.op !  mtt.req.len @ if 0 mtt.req.c@ mtt.req.op ! then
  mtt.req.op @
  case
    $02 of                                     \ Exchange MTU Request; reply with server MTU 23
      mtt.req.len @ 3 = if
        mtt.att.reset  $03 mtt.att, 23 mtt.att16, (mtt.att.send) drop
        6 mtt.log.pending !
      else $04 mtt.att.error then
    endof
    $04 of                                     \ Find Information: return CCCD descriptor if in range
      mtt.req.len @ 5 = if
        1 mtt.req.u16 3 mtt.req.u16 mtt.cccd-h mtt.in-range? if
          mtt.att.find-info
        else $0A mtt.att.error then
      else $04 mtt.att.error then
    endof
    $06 of                                     \ Find By Type Value: primary-service lookup
      mtt.req.len @ 7 >= if
        1 mtt.req.u16 3 mtt.req.u16 mtt.service-h mtt.in-range?
        5 mtt.req.u16 $2800 = and
        mtt.req.len @ 23 = and if
          mtt.req.addr @ 7 + 16 mtt.service-uuid 16 compare 0= if
            mtt.att.find-service
          else $0A mtt.att.error then
        else $0A mtt.att.error then
      else $04 mtt.att.error then
    endof
    $08 of                                     \ Read By Type: characteristic declaration or CCCD
      mtt.req.len @ 7 = if
        5 mtt.req.u16 dup $2803 = if
          drop 1 mtt.req.u16 3 mtt.req.u16 mtt.char-h mtt.in-range? if
            mtt.att.characteristic
          else $0A mtt.att.error then
        else dup $2902 = if
          drop 1 mtt.req.u16 3 mtt.req.u16 mtt.cccd-h mtt.in-range? if
            mtt.att.cccd-by-type
          else $0A mtt.att.error then
        else drop $0A mtt.att.error then then
      else mtt.req.len @ 21 = if
        $0A mtt.att.error
      else $04 mtt.att.error then then
    endof
    $0A of                                     \ Read Request: latest Water Depth frame or CCCD state
      mtt.req.handle dup mtt.value-h = if
        drop mtt.att.reset  $0B mtt.att,
        mtt.frame 9 0 do dup i + c@ mtt.att, loop drop
        (mtt.att.send) drop
      else dup mtt.cccd-h = if
        drop mtt.att.reset $0B mtt.att, mtt.cccd @ mtt.att16,
        (mtt.att.send) drop
      else drop $01 mtt.att.error then then
    endof
    $12 of                                     \ Write Request: CCCD update, then Write Response
      mtt.req.handle mtt.cccd-h = mtt.req.len @ 5 = and if
        3 mtt.req.u16 mtt.att.write-cccd
      else $01 mtt.att.error then
    endof
    $52 of                                     \ Write Command: CCCD update, with no ATT response
      mtt.req.handle mtt.cccd-h = mtt.req.len @ 5 = and if
        3 mtt.req.u16 1 and mtt.cccd !
        mtt.cccd @ if 1 else 2 then mtt.log.pending !
      then
    endof
    $10 of                                     \ Read By Group Type: primary-service discovery
      mtt.req.len @ 7 >= if
        5 mtt.req.u16 $2800 = if
          1 mtt.req.u16 3 mtt.req.u16 mtt.att.group
        else $06 mtt.att.error then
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
          \ A connection handle may be zero, so track connection state apart.
          \ CCCD values are per connection and must be enabled again by client.
          true mtt.connected !  0 mtt.cccd !
          3 mtt.log.pending !
        else 7 mtt.log.pending !
        then
      then
    endof
    $05 of                                    \ Disconnection Complete
      cyw.bt.rx# @ 6 >= cyw.bt.rx 2 + c@ 0= and if
        0 mtt.conn !  false mtt.connected !  0 mtt.cccd !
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

:~ (mtt.poll) ( -- )
  cyw.bt.recv if
    cyw.bt.rxtype @ 4 = if mtt.hci.event then
    cyw.bt.rxtype @ 2 = if mtt.hci.acl then
  then ;

\ Poll and dispatch one CYW HCI event or ACL packet. CYW access is serialized
\ by cyw.lock; event details are printed later by mtt.log.flush.
: mtt.poll ( -- )  ['] (mtt.poll) cyw.locked ;

: mtt.log.flush ( -- )
  \ Event IDs are recorded under cyw.lock and formatted only after release.
  mtt.log.pending @ dup if
    0 mtt.log.pending !
    case
      1 of s" MAPTATTOO CCCD enabled" mtt.log-line endof
      2 of s" MAPTATTOO CCCD disabled" mtt.log-line endof
      3 of s" MAPTATTOO connected" mtt.log-line endof
      4 of s" MAPTATTOO disconnected" mtt.log-line endof
      5 of s" MAPTATTOO ignored malformed BLE packet" mtt.log-line endof
      6 of s" MAPTATTOO MTU exchange; server MTU 23" mtt.log-line endof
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

\ PGN 128267 is 8 bytes: SID (1), depth (u32, 0.01 m), offset (s16,
\ 0.001 m), range (u8, 10 m). mtt.frame prefixes the NMEA source address,
\ so the BLE characteristic value is [source][8-byte PGN payload].
\ Demo depths are stored in centimetres; offset and range are zero here.
: mtt.depth! ( centimetres -- )
  mtt.frame 42 swap c!                       \ N2K source address
  mtt.seq @ 253 mod mtt.frame 1+ c!          \ SID
  dup mtt.frame 2 + c!  dup 8 rshift mtt.frame 3 + c!
  dup 16 rshift mtt.frame 4 + c! 24 rshift mtt.frame 5 + c!
  0 mtt.frame 6 + c!  0 mtt.frame 7 + c!
  0 mtt.frame 8 + c!
  1 mtt.seq +! ;

\ ATT Handle Value Notification is opcode 0x1B and contains no fragment
\ header: one complete [source address][PGN payload] value per notification.
: mtt.depth.notify ( -- )
  false mtt.notify.ok !
  mtt.cccd @ mtt.connected @ and if
    mtt.att.reset  $1B mtt.att,  mtt.value-h mtt.att16,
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
  \ Poll at 100 Hz; count those intervals while subscribed to publish at 1 Hz.
  begin
    mtt.poll
    mtt.log.flush
    mtt.connected @ mtt.cccd @ and if
      10 ms mtt.period @ #10 - mtt.period !
      mtt.period @ 0 <= if #1000 mtt.period ! mtt.depth.once then
    else 10 ms then
  again ;

\ Start the radio if needed, initialize the HCI event masks, then run the
\ single poller task. That task serializes CYW access and sends at 1 Hz only
\ while connected and subscribed.
: mtt.start ( -- )
  mtt.task# task.active? if exit then
  cyw.up? 0= if cyw.lock release cyw.up cyw.wifi.drain then
  mtt.bt.up? 0= if cyw.bt.up then
  mtt.bt.drain
  s" MAPTATTOO starting" mtt.log-line
  cyw.hci.reset mtt.hci.done 0= abort" maptatoo: HCI reset"
  mtt.hci.events mtt.hci.done 0= abort" maptatoo: HCI events"
  mtt.le.events mtt.hci.done 0= abort" maptatoo: LE events"
  0 mtt.conn !  false mtt.connected !  0 mtt.cccd !
  23 mtt.att.mtu !  0 mtt.seq !  #1000 mtt.period !
  mtt.adv-on
  ['] mtt.server mtt.task# task!  mtt.task# +task  multi ;

: mtt.stop ( -- )
  mtt.task# task.active? if mtt.task# cyw.-task then ;

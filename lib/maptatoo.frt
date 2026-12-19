\\ SPDX-License-Identifier: GPL-3.0-only
\\ Minimal MAPTATTOO Water Depth GATT server over HCI ACL + ATT.
\\ Acronyms used below:
\\   BLE    Bluetooth Low Energy
\\   LE     Low Energy
\\   GAP    Generic Access Profile (advertising and connections)
\\   GATT   Generic Attribute Profile (services and characteristics)
\\   ATT    Attribute Protocol (GATT requests, responses and notifications)
\\   HCI    Host Controller Interface (host/controller packet boundary)
\\   ACL    Asynchronous Connection-Less data packet (HCI transport packet)
\\   L2CAP  Logical Link Control and Adaptation Protocol (carries ATT)
\\   CID    Channel Identifier (L2CAP uses fixed ATT channel 0x0004)
\\   PDU    Protocol Data Unit (one ATT request/response/notification)
\\   PB     Packet Boundary flag in the HCI ACL header
\\   UUID   Universally Unique Identifier
\\   CCCD   Client Characteristic Configuration Descriptor (subscription)
\\   MTU    Maximum Transmission Unit for an ATT PDU
\\   NMEA   National Marine Electronics Association
\\   N2K    NMEA 2000 (marine instrument network protocol)
\\   PGN    NMEA 2000 Parameter Group Number
\\   SID    NMEA 2000 Sequence ID
\\   AD     Advertising Data (the local name is a Complete Local Name AD item)
\\   ADV_IND Connectable undirected legacy advertising packet type
\\
\\ BLE architecture: the CYW43439 provides the radio/controller. This Forth
\\ code is the host-side GAP/GATT server: it receives ATT requests as HCI ACL
\\ data, responds on L2CAP fixed CID 0x0004, and sends notifications itself.
\\ Experimental first pass for Pico 2 W: one connection, one service,
\\ one characteristic, no pairing, ATT MTU 23, unfragmented ACL packets.
\\ Only Water Depth PGN 128267 is exposed; AIS, Link Status and full
\\ protocol compliance are deferred. Not yet validated against a display.
\\
\\ Load cyw.frt first, then load this file into RAM, for example:
\\   ../../../tools/amforth-shell.py --port <MODEM> --speed 115200 \\
\\       -I ../../.. ../../../lib/maptatoo.frt
\\ At the prompt:
\\   maptatoo.log-on   optional one-line BLE event/sample logging
\\   maptatoo.start    advertise and start the server task
\\   maptatoo.stop     stop the server task
\\ Logging is off by default. This file is not in the filesystem image;
\\ reload after reset. Verify ACL/ATT behavior with a BLE client and display.
\\ Unless noted as a byte buffer, each `variable` below stores one 32-bit
\\ Forth cell on this target. Buffer counts are bytes.

decimal

\\ --- MAPTATTOO attribute database ---------------------------------------

$0001 constant map.service-h \\ ATT handle for the primary service declaration
$0002 constant map.char-h    \\ ATT handle for the characteristic declaration
$0003 constant map.value-h   \\ ATT handle used for Read and notifications
$0004 constant map.cccd-h    \\ ATT handle for the client configuration descriptor

\\ ATT uses 16-bit handles to address attributes in the GATT database.
\\ This minimal database uses fixed handles: service 1, characteristic
\\ declaration 2, value 3, and CCCD 4. Characteristic properties $12 means
\\ Read ($02) plus Notify ($10).

\\ UUID bytes on the ATT wire are little-endian relative to the canonical
\\ UUID text, so each 128-bit UUID below is stored in reverse byte order.
create map.service-uuid                         \\ 16-byte service UUID, ATT byte order
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c
  $86 c, $4A c, $12 c, $1A c, $FF c, $FF c, $00 c, $8F c
create map.depth-uuid                           \\ 16-byte PGN 128267 characteristic UUID
  $34 c, $12 c, $0E c, $9F c, $1C c, $9F c, $26 c, $9E c
  $86 c, $4A c, $12 c, $1A c, $0B c, $F5 c, $00 c, $8F c

variable map.conn       \\ Cell: 12-bit HCI handle; may be zero even while connected
variable map.connected \\ Cell flag: true after successful LE Connection Complete
variable map.cccd       \\ Cell flag: CCCD notify bit 0 enabled for current link
variable map.att.mtu    \\ Cell, bytes: server ATT MTU (fixed at 23 in this prototype)
variable map.log        \\ Cell flag: optional console logging, false by default
variable map.seq        \\ Cell counter; low 8-bit SID is seq mod 253
variable map.sample     \\ Cell, centimetres: most recently selected demo depth
variable map.frame      9 allot \\ 9 bytes: source address + 8-byte PGN 128267 payload

\\ Separate ATT and HCI ACL buffers. The current requests/replies fit these
\\ sizes and the CYW receive buffer; this prototype does not reassemble ACL
\\ continuation fragments or larger L2CAP PDUs.
variable map.att.tx     40 allot \\ Byte buffer: outgoing ATT PDU (max used size 23)
variable map.att.n                   \\ Cell, bytes: current ATT PDU length
variable map.acl.tx     64 allot \\ Byte buffer: HCI ACL header + L2CAP + ATT PDU
variable map.acl.n                   \\ Cell, bytes: current outgoing HCI ACL length
variable map.req.addr                \\ Cell, address of ATT request in cyw.bt.rx
variable map.req.len                 \\ Cell, bytes: ATT request length (excludes L2CAP)
variable map.req.op                  \\ Cell: ATT request opcode byte
\\ Pending event codes: 1 CCCD on, 2 CCCD off, 3 connected, 4 disconnected,
\\ 5 malformed ACL/L2CAP, 6 MTU exchange, 7 connection failed.
variable map.log.pending             \\ Cell event code: 0 none, 1-7 map.log.flush cases
variable map.period                  \\ Cell, milliseconds remaining to next depth sample
variable map.notify.ok               \\ Cell flag: CYW ring accepted last notification packet
variable map.bt.initialized          \\ Cell flag: cyw.bt.up has initialized BT rings

: maptatoo.log-on ( -- )  true map.log ! ;
: maptatoo.log-off ( -- )  false map.log ! ;
: map.log-line ( c-addr u -- )  map.log @ if type cr else 2drop then ;

\\ Append one byte / one little-endian 16-bit field to the ATT PDU buffer.
: map.att, ( b -- )
  map.att.tx map.att.n @ + c!  1 map.att.n +! ;
: map.att16, ( u -- )  dup map.att, 8 rshift map.att, ;
: map.att.reset ( -- )  0 map.att.n ! ;

: map.acl, ( b -- )
  map.acl.tx map.acl.n @ + c!  1 map.acl.n +! ;
: map.acl16, ( u -- )  dup map.acl, 8 rshift map.acl, ;

:~ (map.att.send) ( -- f )
  0 map.acl.n !
  map.conn @ $2000 or map.acl16,       \\ handle, first auto-flushable ACL
  map.att.n @ 4 + map.acl16,          \\ ACL data length
  map.att.n @ map.acl16,              \\ L2CAP payload length
  4 map.acl16,                         \\ fixed ATT CID
  map.att.tx map.acl.tx map.acl.n @ + map.att.n @ move
  map.att.n @ map.acl.n +!
  map.acl.tx map.acl.n @ 2 cyw.bt.send ; \\ HCI packet type 2 = ACL

\\ Send the buffered ATT PDU inside an L2CAP PDU on fixed CID 0x0004, then
\\ wrap it as an HCI ACL packet. Lengths/CID are little-endian. PB=10 marks
\\ the first automatically-flushable ACL fragment; HCI packet type 2 is ACL.
\\ The CYW gSPI ring adds its own framing. cyw.lock is held during access;
\\ true means the controller ring accepted the outgoing packet.
: map.att.send ( -- f )  ['] (map.att.send) cyw.locked ;

: map.req.c@ ( offset -- b )  map.req.addr @ + c@ ;
: map.req.u16 ( offset -- u )  dup map.req.c@ swap 1+ map.req.c@ 8 lshift or ;
: map.req.handle ( -- u )
  map.req.len @ 3 >= if 1 map.req.u16 else 0 then ;
\\ ATT Error Response (opcode 0x01): echo request opcode and handle, then
\\ return the ATT error code (e.g. 0x01 invalid handle, 0x0A not found).
: map.att.error ( error -- )
  map.att.reset  $01 map.att,  map.req.op @ map.att,
  map.req.handle map.att16,  map.att,  (map.att.send) drop ;

\\ ATT Read By Group Type (0x10) asks for primary services using type 0x2800.
\\ Response 0x11 has one entry: entry length 20, start handle, end handle,
\\ then the 128-bit service UUID. The client repeats discovery by handle.
: map.att.group ( start end -- )
  2dup map.service-h >= swap map.service-h <= and if
  2drop  map.att.reset  $11 map.att, 20 map.att,
  map.service-h map.att16,  map.cccd-h map.att16,
  map.service-uuid 16 0 do dup i + c@ map.att, loop drop
  (map.att.send) drop
  else 2drop $0A map.att.error then ;

\\ ATT Read By Type (0x08), type 0x2803: return one characteristic
\\ declaration. Entry length 21 covers declaration handle plus its 19-byte
\\ value: properties, value handle, then the 128-bit characteristic UUID.
: map.att.characteristic ( -- )
  map.att.reset  $09 map.att, 21 map.att,
  map.char-h map.att16,  $12 map.att,  map.value-h map.att16,
  map.depth-uuid 16 0 do dup i + c@ map.att, loop drop
  (map.att.send) drop ;

\\ ATT Find Information (0x04) discovers descriptors. Handle 4 is the
\\ 16-bit CCCD UUID 0x2902; format byte 1 means 16-bit UUIDs follow.
: map.att.find-info ( -- )
  map.att.reset  $05 map.att, 1 map.att,  map.cccd-h map.att16,
  $2902 map.att16,  (map.att.send) drop ;

\\ ATT Find By Type Value (0x06) response gives the matching service range.
: map.att.find-service ( -- )
  map.att.reset  $07 map.att, map.service-h map.att16,
  map.cccd-h map.att16, (map.att.send) drop ;

\\ CCCD value 0x0001 enables notifications, 0x0000 disables them. The
\\ server replies to Write Request (0x12) with Write Response (0x13).
: map.att.write-cccd ( value -- )
  1 and 0<> map.cccd !
  map.att.reset  $13 map.att,  (map.att.send) drop
  map.cccd @ if 1 else 2 then map.log.pending ! ;

\\ ATT Read By Type (0x08), type 0x2902: expose the current CCCD value.
: map.att.cccd-by-type ( -- )
  map.att.reset  $09 map.att, 4 map.att,
  map.cccd-h map.att16, map.cccd @ map.att16,
  (map.att.send) drop ;

\\ Used inside the CYW lock after a disconnect: enqueue LE Set Advertising
\\ Enable (opcode 0x200A) without recursively acquiring the lock.
: map.adv-enable-raw ( -- )
  $200A 1 cyw.hci.cmd 1 cyw.hci.b,
  cyw.hci.pkt cyw.hci.n @ 1 cyw.bt.send drop ;

\\ HCI Set Event Mask: enable Disconnection Complete, Command Complete /
\\ Status, and LE Meta events. LE-specific subevents are masked separately.
: map.hci.events ( -- f )
  \\ Mask bytes, least-significant first: event 0x05, 0x0E/0x0F and 0x3E.
  $0C01 8 cyw.hci.cmd
  $10 cyw.hci.b,  $60 cyw.hci.b,  5 cyw.hci.zeros,  $20 cyw.hci.b,
  cyw.hci.send ;

:~ (map.hci.wait) ( ms -- status )
  0 do
    cyw.bt.recv if
      cyw.bt.rxtype @ 4 = cyw.bt.rx# @ 6 >= and
      cyw.bt.rx c@ $0E = and if
        cyw.bt.rx 5 + c@ unloop exit
      then
    then
    1 ms
  loop  $FF ;

\\ Wait up to ms for HCI Command Complete (0x0E); return its status byte or
\\ $FF on timeout. Used during setup before asynchronous connection events.
: map.hci.wait ( ms -- status )  ['] (map.hci.wait) cyw.locked ;
: map.hci.done ( sent? -- f )
  if #500 map.hci.wait 0= else false then ;

\\ A disabled advertiser may report HCI status 0x0C (Command Disallowed);
\\ treat that as success because the requested end state is already true.
: map.adv-disable ( -- )
  false cyw.le.adv-enable 0= abort" map.adv-off: send"
  #500 map.hci.wait dup 0= swap $0C = or 0= abort" map.adv-off: status" ;

\\ Handle the ATT PDU after HCI ACL (4-byte) and L2CAP (4-byte) headers.
\\ Implement only discovery, read, write/CCCD and MTU exchange needed here.
\\ Unknown requests receive ATT Error Response (or are ignored for commands).
: map.att.handle ( addr len -- )
  swap >r map.req.len !  r> map.req.addr !
  0 map.req.op !  map.req.len @ if 0 map.req.c@ map.req.op ! then
  map.req.op @
  case
    $02 of                                     \\ Exchange MTU Request; reply with server MTU 23
      map.req.len @ 3 = if
        map.att.reset  $03 map.att, 23 map.att16, (map.att.send) drop
        6 map.log.pending !
      else $04 map.att.error then
    endof
    $04 of                                     \\ Find Information: return CCCD descriptor if in range
      map.req.len @ 5 >= if
        1 map.req.u16 map.cccd-h <= 3 map.req.u16 map.cccd-h >= and if
          map.att.find-info
        else $01 map.att.error then
      else $04 map.att.error then
    endof
    $06 of                                     \\ Find By Type Value: primary-service lookup
      map.req.len @ 7 >= if
        5 map.req.u16 $2800 = if map.att.find-service
        else $0A map.att.error then
      else $04 map.att.error then
    endof
    $08 of                                     \\ Read By Type: characteristic declaration or CCCD
      map.req.len @ 7 >= if
        5 map.req.u16 dup $2803 = if
          drop map.att.characteristic
        else dup $2902 = if
          drop map.att.cccd-by-type
        else drop $0A map.att.error then then
      else $04 map.att.error then
    endof
    $0A of                                     \\ Read Request: latest Water Depth frame or CCCD state
      map.req.handle dup map.value-h = if
        drop map.att.reset  $0B map.att,
        map.frame 9 0 do dup i + c@ map.att, loop drop
        (map.att.send) drop
      else dup map.cccd-h = if
        drop map.att.reset $0B map.att, map.cccd @ map.att16,
        (map.att.send) drop
      else drop $01 map.att.error then then
    endof
    $12 of                                     \\ Write Request: CCCD update, then Write Response
      map.req.handle map.cccd-h = map.req.len @ 5 = and if
        3 map.req.u16 map.att.write-cccd
      else $01 map.att.error then
    endof
    $52 of                                     \\ Write Command: CCCD update, with no ATT response
      map.req.handle map.cccd-h = map.req.len @ 5 = and if
        3 map.req.u16 1 and 0<> map.cccd !
        map.cccd @ if 1 else 2 then map.log.pending !
      then
    endof
    $10 of                                     \\ Read By Group Type: primary-service discovery
      map.req.len @ 7 >= if
        5 map.req.u16 $2800 = if
          1 map.req.u16 3 map.req.u16 map.att.group
        else $06 map.att.error then
      else $04 map.att.error then
    endof
    ( default ) drop $06 map.att.error
  endcase ;

\\ HCI Event packets use type 4. LE Meta Event (0x3E), subevent 0x01 is
\\ LE Connection Complete; status is byte 3 and the little-endian handle is
\\ bytes 4-5. Disconnection Complete is event 0x05.
: map.hci.event ( -- )
  cyw.bt.rx# @ 1 < if exit then
  cyw.bt.rx c@ case
    $3E of                                    \\ LE Meta Event
      cyw.bt.rx# @ 6 >= cyw.bt.rx 2 + c@ $01 = and if \\ LE Connection Complete
        cyw.bt.rx 3 + c@ 0= if
          cyw.bt.rx 4 + c@ cyw.bt.rx 5 + c@ 8 lshift or map.conn !
          \\ A connection handle may be zero, so track connection state apart.
          \\ CCCD values are per connection and must be enabled again by client.
          true map.connected !  0 map.cccd !
          3 map.log.pending !
        else 7 map.log.pending !
        then
      then
    endof
    $05 of                                    \\ Disconnection Complete
      cyw.bt.rx# @ 6 >= cyw.bt.rx 2 + c@ 0= and if
        0 map.conn !  false map.connected !  0 map.cccd !
        4 map.log.pending !  map.adv-enable-raw
      then
    endof
  endcase ;

\\ HCI ACL packets use type 2. Validate HCI data length, L2CAP length, fixed
\\ ATT CID 4, and connection handle before passing the ATT PDU to the parser.
: map.hci.acl ( -- )
  cyw.bt.rx# @ 8 >= if
    cyw.bt.rx c@ cyw.bt.rx 1+ c@ 8 lshift or $0FFF and
    map.conn @ = map.connected @ and if
    cyw.bt.rx 2 + c@ cyw.bt.rx 3 + c@ 8 lshift or
    cyw.bt.rx# @ 4 - = if
      cyw.bt.rx 4 + c@ cyw.bt.rx 5 + c@ 8 lshift or
      cyw.bt.rx# @ 8 - = if
        cyw.bt.rx 6 + c@ cyw.bt.rx 7 + c@ 8 lshift or 4 = if
          cyw.bt.rx 8 + cyw.bt.rx# @ 8 - map.att.handle
        else 5 map.log.pending ! then
      else 5 map.log.pending ! then
    else 5 map.log.pending !
    then
    then
  then ;

:~ (map.poll) ( -- )
  cyw.bt.recv if
    cyw.bt.rxtype @ 4 = if map.hci.event then
    cyw.bt.rxtype @ 2 = if map.hci.acl then
  then ;

\\ Poll and dispatch one CYW HCI event or ACL packet. CYW access is serialized
\\ by cyw.lock; event details are printed later by map.log.flush.
: map.poll ( -- )  ['] (map.poll) cyw.locked ;

: map.log.flush ( -- )
  \\ Event IDs are recorded under cyw.lock and formatted only after release.
  map.log.pending @ dup if
    0 map.log.pending !
    case
      1 of s" MAPTATTOO CCCD enabled" map.log-line endof
      2 of s" MAPTATTOO CCCD disabled" map.log-line endof
      3 of s" MAPTATTOO connected" map.log-line endof
      4 of s" MAPTATTOO disconnected" map.log-line endof
      5 of s" MAPTATTOO ignored malformed BLE packet" map.log-line endof
      6 of s" MAPTATTOO MTU exchange; server MTU 23" map.log-line endof
      7 of s" MAPTATTOO connection failed" map.log-line endof
    endcase
  else drop then ;

\\ Legacy LE Advertising Parameters: 0x00 is connectable undirected ADV_IND,
\\ own-address type 0x01 uses the static random address; $00A0 = 100 ms
\\ (0.625 ms units), channels 37-39, no peer filter.
: map.adv-params ( -- f )
  $2006 #15 cyw.hci.cmd
  $00A0 cyw.hci.w,  $00A0 cyw.hci.w,  $00 cyw.hci.b,  $01 cyw.hci.b,
  $00 cyw.hci.b,  6 cyw.hci.zeros,  $07 cyw.hci.b,  $00 cyw.hci.b,
  cyw.hci.send ;

\\ Enable LE Connection Complete (LE Set Event Mask bit 0).
: map.le.events ( -- f )
  $2001 8 cyw.hci.cmd 1 cyw.hci.b, 7 cyw.hci.zeros, cyw.hci.send ;

: map.adv-on ( -- )
  \\ The AD data comes from cyw.le.update; name is a Complete Local Name.
  \\ No pairing/security is configured, so the ATT attributes are open.
  map.adv-disable
  cyw.le.random-addr map.hci.done 0= abort" map.adv-on: address"
  map.adv-params map.hci.done 0= abort" map.adv-on: params"
  s" MAPTATTOO-GW" cyw.le.name!
  cyw.le.update 0= abort" map.adv-on: data"
  true cyw.le.adv-enable map.hci.done 0= abort" map.adv-on: enable"
  s" MAPTATTOO advertising" map.log-line ;

\\ PGN 128267 is 8 bytes: SID (1), depth (u32, 0.01 m), offset (s16,
\\ 0.001 m), range (u8, 10 m). map.frame prefixes the NMEA source address,
\\ so the BLE characteristic value is [source][8-byte PGN payload].
\\ Demo depths are stored in centimetres; offset and range are zero here.
: map.depth! ( centimetres -- )
  map.frame 42 swap c!                       \\ N2K source address
  map.seq @ 253 mod map.frame 1+ c!          \\ SID
  dup map.frame 2 + c!  dup 8 rshift map.frame 3 + c!
  dup 16 rshift map.frame 4 + c! 24 rshift map.frame 5 + c!
  0 map.frame 6 + c!  0 map.frame 7 + c!
  0 map.frame 8 + c!
  1 map.seq +! ;

\\ ATT Handle Value Notification is opcode 0x1B and contains no fragment
\\ header: one complete [source address][PGN payload] value per notification.
: map.depth.notify ( -- )
  false map.notify.ok !
  map.cccd @ map.connected @ and if
    map.att.reset  $1B map.att,  map.value-h map.att16,
    map.frame 9 0 do dup i + c@ map.att, loop drop
    map.att.send map.notify.ok !
  then ;

\\ Six 32-bit cells, centimetres: repeating synthetic depths
\\ 10.00, 12.50, 15.00, 17.50, 20.00, 12.50 metres.
create map.depths 1000 , 1250 , 1500 , 1750 , 2000 , 1250 ,

: map.depth.once ( -- )
  map.seq @ 6 mod cells map.depths + @ dup map.sample ! map.depth!
  map.depth.notify
  map.log @ if
    s" MAPTATTOO depth #" type map.seq @ 1- .
    s"  value " type map.sample @ . s" cm; notify " type
    map.notify.ok @ if s" queued" else s" failed" then type cr
  then ;

5 constant map.task# \\ task slot 5; free in the Pico 2 W demo layout

: map.server ( -- )
  \\ Poll at 100 Hz; count those intervals while subscribed to publish at 1 Hz.
  map.adv-on
  begin
    map.poll
    map.log.flush
    map.connected @ map.cccd @ and if
      10 ms map.period @ #10 - map.period !
      map.period @ 0<= if #1000 map.period ! map.depth.once then
    else 10 ms then
  again ;

\\ Start the radio if needed, initialize the HCI event masks, then run the
\\ single poller task. That task serializes CYW access and sends at 1 Hz only
\\ while connected and subscribed.
: maptatoo.start ( -- )
  map.task# task.active? if exit then
  cyw.up? 0= if cyw.lock release cyw.up cyw.wifi.drain then
  map.bt.initialized @ 0= if cyw.bt.up true map.bt.initialized ! then
  s" MAPTATTOO starting" map.log-line
  cyw.hci.reset map.hci.done 0= abort" maptatoo: HCI reset"
  map.hci.events map.hci.done 0= abort" maptatoo: HCI events"
  map.le.events map.hci.done 0= abort" maptatoo: LE events"
  0 map.conn !  false map.connected !  0 map.cccd !
  23 map.att.mtu !  0 map.seq !  #1000 map.period !
  ['] map.server map.task# task!  map.task# +task  multi ;

: maptatoo.stop ( -- )
  map.task# task.active? if map.task# cyw.-task then ;

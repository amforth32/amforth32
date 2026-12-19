# MAPTATTOO BLE gateway implementation plan

## Goal and first milestone

Implement the smallest end-to-end BLE peripheral on the Pico 2 W's CYW43439
that a MAPTATTOO display can find, connect to, and use to receive Water Depth
(PGN 128267) notifications from a periodic hardcoded sequence. This is a
development demonstrator, not a compliant gateway: the first milestone
contains only the Water Depth characteristic and the BLE behavior needed to
exercise it. Add the required AIS characteristics, Gateway Link Status, other
PGNs, and broader reconnect/compliance behavior in later stages.

## Design

### Runtime and source organization

Keep the radio implementation in Forth, building on `lib/cyw.frt` and the
existing `cyw.bt.*`, `cyw.hci.*`, and `cyw.le.*` layers. Put the minimal
MAPTATTOO service in `lib/maptatoo.frt`, loaded after `cyw.frt`. The current
prototype keeps its hardcoded sequence in that file for a simple first run;
split the producer into `examples/maptatoo-demo.frt` when the ATT transport
has been validated, preserving a transport-neutral publisher interface.

Provide optional runtime-controlled logging, off by default. When enabled,
write one concise console line for every significant event, with a timestamp
when available and useful context such as connection handle, PGN, payload
length, and result. Include one line per transmitted sample with its sequence
index and depth value. Logging must not perform CYW I/O, print while holding
`cyw.lock`, or block the BLE event loop: capture event details during BLE
processing, release the radio lock, then print. Do not log polling iterations.

Use the existing HCI transport and add only the GAP and GATT server operations
needed for the demo: connectable advertising, connection events, one service
and one characteristic, CCCD writes, and notifications. Add Read only if the
display needs it to recognize or use the characteristic. Handle MTU exchange
if required by the display/stack; the initial 9-byte Water Depth frame fits
the default ATT payload limit. Represent packets in bounded buffers and
validate packet lengths, command results, and connection handles. Preserve the
existing `cyw.locked` rule so only one task accesses the chip at a time. Keep
the first event loop small and single-purpose; defer generalized event
demultiplexing and full recovery behavior until the minimal path works.

The GAP device name is `MAPTATTOO-GW` in the complete local name field. Set
connectable undirected LE advertising, no pairing/bonding/encryption, and an
advertising interval no longer than 500 ms. Advertise continuously while
disconnected and restart advertising after disconnect. Do not make advertising
depend on a remembered peer.

Expose one custom 128-bit service containing a single Water Depth
characteristic. Construct the UUID as
`8f00{PGN & 0xffff:04x}-1a12-4a86-9e26-9f1c9f0e1234`:

| PGN | Characteristic UUID | Properties | Initial behavior |
|---:|---|---|---|
| 128267 | `8f00f50b-1a12-4a86-9e26-9f1c9f0e1234` | Notify, Read | Latest Water Depth frame |

Track the Water Depth CCCD state for the current connection and send no
notifications before the display enables it. Reset subscription state on
connect/disconnect. The prototype also supports Read so the latest frame can
be inspected during bring-up. Do not add other PGN characteristics in this
milestone.

Encode a notification as exactly `[source-address][NMEA 2000 payload]`, with
no padding or framing bytes. Water Depth payload is the standard 8-byte
PGN 128267 layout: SID, depth below transducer (unsigned 32-bit, 0.01 m),
offset (signed 16-bit, 0.001 m), and range (unsigned 8-bit, 10 m), in
little-endian order. The notification is therefore 9 bytes including source
address. Keep latest frame bytes and length per PGN for Read and Notify.
Validate payload length and maximum ATT notification size before sending; the
initial 9-byte frame fits even at the default ATT MTU. Still support MTU
exchange and negotiate/accept up to 247 where firmware permits.

The current prototype cycles through a handful of hardcoded depths at 1 Hz
and publishes each frame directly to the Water Depth attribute. Use a fixed
demo source address (42) and label readings as synthetic in the code and
console output. Once the BLE path works, separate the producer behind a
transport-neutral `maptatoo.pgn!` interface. Defer link status and RSSI.

### Lifecycle

The minimal startup sequence is: initialize CYW firmware (`cyw.up`), start
Bluetooth (`cyw.bt.up`), reset HCI, configure the name and connectable
advertising, initialize the local attribute table, then process connection and
CCCD events. Once connected and subscribed, publish one hardcoded Water Depth
frame each second. For the first milestone, report startup errors and allow a
manual restart; defer autonomous backoff/recovery and extensive lifecycle
handling. The one required lifecycle behavior is clearing connection and
subscription state and advertising again after a disconnect if needed for
repeatable demo runs.

With logging enabled, significant events are startup begin/success/failure by
stage; advertising start/stop; connection/disconnection (handle and reason
when available); CCCD enable/disable; MTU change if handled; each Water Depth
sample and notification result; rejected or malformed HCI/ATT events; and
manual demo/radio restart. Emit exactly one line per event and include an HCI
status or stage for failures where available.

### Target integration

Keep deployment manual, matching the current CYW workflow: upload
`lib/cyw.frt`, then `lib/maptatoo.frt`, then run `maptatoo.start`. Do not
integrate it into boot/filesystem packaging yet.
Avoid changing the RISC-V copy or general CYW behavior unless the shared Forth
layer needs a cross-target fix; both Pico 2 W targets share `lib/cyw.frt` but
have separate SPI assembly layers.

## Implementation plan

## BLE protocol mechanics and gateway responsibilities

The display is the BLE central and GATT client; the Pico is the peripheral
and GATT server. The CYW43439 provides the radio/controller functions, while
the Forth program acts as the host: it configures advertising, tracks the
connection, serves the attribute table, and sends application data. The
controller does not provide the MAPTATTOO GATT service by itself. This is why
the native Forth route must exchange HCI events and ACL data and implement
the relevant GAP, L2CAP, ATT, and GATT behavior.

### Discovery and connection (GAP)

Before a connection exists, the gateway sends connectable, undirected
advertising packets containing the complete local name `MAPTATTOO-GW`. The
display scans for that advertisement and initiates a connection. The gateway
must configure the advertising data and interval, start advertising after
radio initialization, and process the controller's asynchronous connection
event. It records the connection handle and stops advertising while connected.
After disconnect, it clears per-connection state and advertises again. These
steps make the gateway discoverable without relying on a previously paired
peer and allow repeat demo runs.

For legacy advertising, the HCI LE Set Advertising Data command supplies up
to 31 bytes of Advertising Data (AD) structures. Each structure begins with a
length byte (counting its type and data), then a type byte, then its data. The
controller adds the Link Layer advertising packet header and radio address;
those bytes are not part of the Advertising Data below.

| AD data offset | Bytes | Structure | Meaning |
|---:|---|---|---|
| 0 | `02 01 06` | Flags | Length `02`, Flags type `01`, value `06`: LE General Discoverable Mode and BR/EDR Not Supported |
| 3 | `0D 09 4D 41 50 54 41 54 54 4F 4F 2D 47 57` | Complete Local Name | Length `0D`, type `09`, UTF-8/ASCII name `MAPTATTOO-GW` |

The meaningful Advertising Data is 17 bytes total; the HCI command's fixed
31-byte data field is zero-padded after these structures. The ADV_IND PDU
type and configured interval (at most 500 ms) are selected separately through
advertising parameters.

The gateway consumes controller-to-host HCI events, not raw over-the-air
connection packets. The initial connection is reported as LE Connection
Complete inside an LE Meta Event; a later link termination is reported as
Disconnection Complete. These event fields are shown below with offsets from
the start of the HCI Event packet (the HCI transport packet-type indicator is
excluded).

| Event | HCI Event packet fields | Gateway action |
|---|---|---|
| Successful LE Connection Complete | `0x3E` event code, parameter length `0x13`, subevent `0x01`, status `0x00`, 16-bit connection handle, then role, peer address type/address, connection interval, peripheral latency, supervision timeout, and clock accuracy | Store the connection handle; mark connected; clear CCCD subscription state; stop advertising |
| Failed LE Connection Complete | Same event/subevent, with nonzero status | Do not mark connected; report the status and remain available to advertise |
| Disconnection Complete | `0x05` event code, parameter length `0x04`, status, 16-bit connection handle, reason | Clear connection and CCCD state; restart advertising so another demo connection can be made |

In the current minimal parser, the connection path uses the status and handle;
the disconnect path validates the status and event length, then clears state.
The peer details and disconnect reason are useful for diagnostics and logging,
even though the first demo does not need them to send Water Depth.

### GATT attributes and discovery

GATT represents a service as an attribute table. Each attribute has four
parts:

- **Handle:** a 16-bit address that identifies this attribute within this
  server's table. The server chooses the handles and keeps them stable while
  the table is in use. ATT discovery returns handles so the client can later
  read, write, or subscribe to the right attribute. A handle is not the
  attribute's UUID and does not identify the same attribute on every device.
- **Type:** a UUID describing what the attribute is. Standard types identify
  structures such as a Primary Service, Characteristic Declaration, or CCCD;
  the service and Water Depth characteristic use their custom UUIDs. Clients
  discover attributes by querying for types, while the UUID tells them the
  attribute's meaning.
- **Permissions:** server-side rules controlling which ATT operations are
  allowed, such as read or write, and whether security is required. These are
  enforced when the client accesses an attribute. They are distinct from a
  characteristic's properties, which advertise supported operations to the
  client. For this open demonstrator, the service and declaration metadata
  are readable, the Water Depth value is readable, and its CCCD is writable;
  no pairing or encryption is required.
- **Value:** the bytes associated with the attribute. For a service attribute
  this contains the service UUID; a characteristic declaration's value
  contains its properties, value handle, and characteristic UUID; the Water
  Depth value contains the latest 9-byte source-address-prefixed PGN frame.
  The CCCD value contains the client's notification configuration.

The server assigns handles to the custom MAPTATTOO service, the Water Depth
characteristic declaration, the characteristic value, and its Client
Characteristic Configuration Descriptor (CCCD). The characteristic
declaration is metadata that lets the client discover the characteristic and
its value handle; the value is a separate attribute so it can be read or
notified directly.

The CCCD is a standard, per-client descriptor associated with a characteristic.
Its 16-bit value is initially `0x0000` (notifications disabled); the client
writes `0x0001` to enable notifications. The gateway tracks that setting for
the active connection and resets it when the connection ends. This descriptor
is how the client opts in to updates; the characteristic's Notify property
alone only advertises that notifications are supported.

The demo uses this four-attribute table. The handles are fixed in the Forth
prototype; the service range is handles 1 through 4.

| Handle | Attribute type / UUID | Value and role | Access in demo |
|---:|---|---|---|
| `0x0001` | Primary Service (`0x2800`) | Service UUID `8f00ffff-1a12-4a86-9e26-9f1c9f0e1234`; groups the demo characteristic | Discoverable/readable |
| `0x0002` | Characteristic Declaration (`0x2803`) | Properties `0x12` (Read + Notify), value handle `0x0003`, characteristic UUID `8f00f50b-1a12-4a86-9e26-9f1c9f0e1234` | Discoverable/readable |
| `0x0003` | Water Depth characteristic value (`8f00f50b-1a12-4a86-9e26-9f1c9f0e1234`) | Latest source-address-prefixed PGN 128267 frame (9 bytes) | Read; Notify when subscribed |
| `0x0004` | Client Characteristic Configuration Descriptor (`0x2902`) | `0x0000` disabled or `0x0001` notifications enabled | Read/write |

The display discovers these entries using ATT requests such as Read By Group
Type for the primary service, Read By Type for characteristics, and Find
Information for descriptors. The Forth server must parse each request, return
correctly shaped responses with the assigned handles and UUIDs, and reject
unsupported or malformed requests safely. Otherwise the display cannot find
the characteristic even if the gateway can construct its data.

### HCI, ACL, L2CAP, and ATT data path

The controller reports connection lifecycle and other control information as
HCI Events. ATT requests and responses travel separately as HCI ACL data. For
this connection, the host carries each ATT PDU in an L2CAP Basic frame on the
fixed ATT channel (CID `0x0004`), then in an HCI ACL packet addressed to the
connection handle. The gateway must distinguish HCI Event packets from ACL
packets, validate their declared lengths and handle, strip and construct the
L2CAP header, and dispatch the contained ATT opcode. This framing is the
reason HCI command support alone cannot implement a GATT server: commands
configure the controller, while ACL data carries the actual GATT/ATT exchange.

The outgoing Water Depth notification is nested in these layers. The table
shows the HCI ACL packet bytes; multi-byte integers are little-endian. The
connection handle is assigned by the controller, so its value varies at run
time.

| Offset | Size | Field | Demo value / meaning |
|---:|---:|---|---|
| 0 | 2 | Connection handle and packet-boundary/broadcast flags | `handle OR 0x2000`; PB=`10` means first automatically-flushable ACL fragment, BC=`00` |
| 2 | 2 | ACL data length | `0x0010` (16 bytes: 4-byte L2CAP header + 12-byte ATT PDU) |
| 4 | 2 | L2CAP payload length | `0x000c` (12-byte ATT PDU) |
| 6 | 2 | L2CAP channel ID (CID) | `0x0004`, fixed ATT channel |
| 8 | 1 | ATT opcode | `0x1b`, Handle Value Notification |
| 9 | 2 | ATT attribute handle | `0x0003`, Water Depth characteristic value handle |
| 11 | 9 | ATT notification value | One source-address byte followed by the 8-byte PGN 128267 payload |

Thus the HCI ACL header's data length counts everything after its four bytes,
including the L2CAP header. The L2CAP length counts only the ATT PDU. The
ATT value is the application frame; it does not include the HCI or L2CAP
headers. `cyw.bt.send` receives HCI packet type 2 (ACL) separately from these
packet bytes, and the CYW ring transport adds its own framing around them.

### CCCD subscription and notifications

The characteristic's Notify property advertises that the server can push
updates; it does not mean the client has requested them. The display writes
`0x0001` to the characteristic's CCCD to enable notifications. The gateway
must accept and acknowledge that ATT write, retain the enabled state for the
current connection, and clear it on disconnect (and initialize it disabled
on every new connection). Only then should it send an ATT Handle Value
Notification (opcode `0x1b`) on the characteristic's value handle. For this
milestone, the notification value is exactly one source-address byte followed
by the 8-byte Water Depth PGN payload. This prevents unsolicited data before
subscription and gives the display the framing it expects.

### MTU, security, and scope

ATT's default MTU is 23 bytes, leaving at most 20 bytes for a notification
value after the ATT opcode and handle. The demo value is 9 bytes, so it fits
without MTU exchange; the server should still answer an MTU Exchange Request
consistently and respect the negotiated limit. Larger values and the guide's
recommended MTU of 247 belong to a later compliance stage. The first
demonstrator uses open attributes with no pairing, bonding, or encryption, as
specified for the target display workflow. It implements only the required
Water Depth service path; AIS characteristics, Link Status, optional PGNs,
and broader protocol compliance remain later-stage work.

1. **Prove the native Forth ACL path.** Use the existing CYW ring transport
   with HCI ACL packet type 2 and implement a bounded fixed-channel L2CAP/ATT
   server in Forth. The initial prototype is in `lib/maptatoo.frt`; verify
   packet framing and flow behavior on hardware, then complete a physical
   display/client exchange: advertising, connection, service discovery, CCCD
   enable, and one notification. If the controller's flow-control behavior
   or packet transport blocks this, revisit a BTstack host integration.
2. **Complete and validate the event/data path.** The prototype decodes HCI
   connection/disconnection events and HCI ACL data, and handles ATT service
   and characteristic discovery, CCCD writes, reads, MTU exchange, and
   notifications. Review the fixed-buffer parsing and test the exact packet
   layouts on hardware. Runtime-controlled event/sample logging is present;
   keep printing outside the CYW lock and add one line for each significant
   event without polling noise.
3. **Advertise and connect.** Set the complete local name to
   `MAPTATTOO-GW`, configure connectable undirected advertising at an interval
   of 500 ms or less, and verify that the display can see and connect to the
   Pico without pairing.
4. **Expose Water Depth.** Serve the minimal custom service and PGN 128267
   characteristic from the fixed ATT handle table with Read, Notify, and the
   CCCD. Confirm the display discovers and subscribes to it; do not add Gateway
   Link Status or AIS characteristics yet.
5. **Send the periodic demo sequence.** Implement the 8-byte PGN 128267
   payload encoder and 9-byte source-address-prefixed frame. Cycle a short
   hardcoded depth sequence at 1 Hz, store the latest frame, and notify only
   when the connection is active and CCCD is enabled. Keep the producer
   separate from the ATT parser; after the hardware path is validated, move it
   behind the planned publisher interface. Log each sample and notification
   outcome when logging is enabled.
6. **Make repeat runs usable.** Clear connection/CCCD state on disconnect,
   resume advertising, and provide a simple manual restart for startup errors.
   Document upload/run steps and the observed display behavior. Defer
   filesystem/boot integration.
7. **Later protocol stage: compliance expansion.** Add the four required AIS
   characteristics, PGN 65281 Link Status with its 5-second cadence, MTU 247
   support where available, full reconnect robustness, and optional PGNs as
   data sources become available. Add fast-packet reassembly only alongside
   an NMEA 2000 receiver.

## Verification plan

- Build the Arm Pico 2 W firmware from `arm/mcu/pico2` to catch dictionary,
  buffer, and target integration issues.
- On hardware, confirm the display discovers `MAPTATTOO-GW`, connects without
  pairing, discovers the Water Depth characteristic, and enables its CCCD.
- Observe the characteristic with a BLE client and the display: confirm each
  notification is exactly 9 bytes, source address is the selected demo value,
  payload fields are little-endian, and the sequence advances once per second.
- Confirm no notification is sent before CCCD enable, and verify a disconnect
  clears subscription state and advertising resumes for another demo run.
- With logging disabled, confirm there is no event output; with it enabled,
  confirm one concise line per significant event and sample, without polling
  noise or noticeable notification delay.
- Defer MTU 247, Link Status cadence, AIS/optional characteristics, long-run
  recovery, and full protocol compliance checks to later stages.
- Do not use a hardware flash/upload operation as a verification step unless
  explicitly requested; run non-destructive build checks first.

## Risks and open technical questions

- Research indicates the CYW43439 provides the controller while the Pico host
  runs the Bluetooth host stack. The Pico SDK integrates BTstack with the
  CYW43 HCI transport and its examples provide a custom GATT server. The
  present Forth implementation has custom HCI command/ring handling but no
  BTstack and no general ACL/ATT/GATT server. A Forth server therefore needs
  HCI ACL transport plus L2CAP/ATT request handling, or a host-stack
  integration; HCI advertising commands alone are insufficient.
- The current `cyw.le.*` layer only implements legacy advertising, and
  `cyw.hci.recv` prints packets and is oriented around a single reply. The
  server must handle asynchronous HCI events as well as ACL data while
  maintaining the shared CYW lock discipline.
- CANboat's reverse-engineered PGN reference confirms the Water Depth field
  widths/scaling used by the prototype; compare one emitted payload against a
  second decoder during hardware validation.
- The guide's full compliance set includes six required PGNs, whereas the
  initial deliverable intentionally exposes only Water Depth. Keep this scope
  distinction visible in documentation. Link Status and its RSSI source are
  deferred to the compliance stage.

## Minimal ATT prototype status

`lib/maptatoo.frt` contains the first native Forth server pass. It uses fixed
attribute handles for the custom service, Water Depth characteristic, and
CCCD; handles MTU exchange, primary-service/characteristic discovery,
descriptor discovery, characteristic reads, CCCD writes, connection events,
and Water Depth notifications. It advertises connectably as `MAPTATTOO-GW`
and has optional event/sample logging. This source has not yet been loaded on
a Pico or validated against a display. The first hardware run must verify ACL
framing, ATT request coverage, HCI event offsets, and reconnect behavior
before treating it as functional.

## Research notes

- Raspberry Pi's Pico SDK provides `pico_btstack_cyw43`, which links BTstack
  with the CYW43 HCI transport and a host-side asynchronous run loop. Its
  transport wraps HCI packets for CYW43 over the shared bus and forwards
  received packets into BTstack: [Pico SDK CYW43 BTstack integration](https://github.com/raspberrypi/pico-sdk/blob/master/src/rp2_common/pico_cyw43_driver/CMakeLists.txt), [CYW43 HCI transport](https://github.com/raspberrypi/pico-sdk/blob/master/src/rp2_common/pico_cyw43_driver/btstack_hci_transport_cyw43.c).
- Raspberry Pi's `ble_wifi_provisioner` example explicitly exposes a custom
  GATT service on Pico W, confirming the platform can act as a GATT server
  when the host stack provides that role: [Pico W BLE GATT server example](https://github.com/raspberrypi/pico-examples/tree/master/bluetooth/ble_wifi_provisioner).
- The CYW43439 product information identifies Bluetooth and its UART/PCM/SDIO
  interfaces, while the Pico SDK transport shows how Raspberry Pi uses the
  shared CYW43 bus. Neither source documents a CYW43439 vendor command for
  installing a GATT database. This supports treating GATT as host-stack work,
  rather than assuming controller firmware owns the database: [Infineon
  CYW43439 product page](https://www.infineon.com/part/CYW43439).
- These sources establish platform feasibility through BTstack, not that the
  current `lib/cyw.frt` firmware blob and packet path already support the
  required server. The first implementation spike must verify HCI ACL packet
  send/receive and the ATT exchange against an actual display or BLE client.
- CANboat defines PGN 128267 as an 8-byte single-frame payload: SID (8 bits),
  depth (32 bits at 0.01 m), offset (signed 16-bit at 0.001 m), and range
  (8 bits at 10 m). The BLE frame adds the source-address byte:
  [CANboat PGN 128267 reference](https://canboat.github.io/canboat/canboat.html#0x1f50b).
- Repository inspection shows `cyw.bt.send` accepts a packet-type argument
  and `cyw.bt.recv` returns a packet type and payload, so the ring wrappers
  are not inherently command-only. However, current HCI helpers always send
  type 1 (command), print received packets as one-shot replies, and cap the
  receive buffer at 256 bytes. Reuse of the transport for type 2 (ACL) is
  plausible but still requires validating the CYW ring packet format, ACL
  fragmentation/flow control, buffer bounds, and asynchronous event handling.

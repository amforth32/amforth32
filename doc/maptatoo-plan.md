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

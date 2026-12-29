# MAPTATTOO BLE gateway for Pico 2 W

A native Forth Bluetooth Low Energy (BLE) peripheral and GATT server for the
Raspberry Pi Pico 2 W (CYW43439) that implements the MAPTATTOO NMEA 2000
gateway protocol ([maptatoo.md](maptatoo.md)). It allows a MAPTATTOO display
to discover the Pico (`MAPTATTOO-GW`), connect without pairing, negotiate
ATT MTU 247, subscribe to the required gateway/AIS characteristics and Water
Depth (PGN 128267), and receive periodic notifications.

The current implementation is a working development demonstrator: it exposes
all six required characteristics from the protocol guide (with live BLE RSSI
in Gateway Link Status) plus a synthetic 1 Hz Water Depth sequence. Real
NMEA 2000 bus ingestion and additional optional PGNs are deferred to later
stages.

## Files

| File           | Purpose                                                                 |
| -------------- | ----------------------------------------------------------------------- |
| `maptatoo.frt` | Forth GAP/GATT/ATT server (`mtt.*` words), built on `lib/pico2/cyw.frt` |
| `maptatoo.md`  | MAPTATTOO BLE Gateway Protocol Guide (specification reference)          |
| `cyw-mock.frt` | Minimal CYW43439 mock layer for running unit tests on QEMU              |
| `tests.fr`     | QEMU unit test suite (109 assertions) for `maptatoo.frt`                |
| `Makefile`     | Runs the QEMU unit test suite on ARM and RV32 (`make test`)             |

## How to use

### Prerequisites

- A Raspberry Pi Pico 2 W running AmForth 32 (`arm/mcu/pico2` or
  `rv/mcu/pico2`) with `lib/pico2/cyw.frt` loaded (loaded automatically at
  boot by `boot.frt`).
- If the full power-up demo (`pico2w-demo-full.frt`) is running, stop the
  BLE temperature advertiser first so it does not overwrite the advertising
  data while the gateway runs:

  ```forth
  temp.off
  ```

### Loading and running

`maptatoo.frt` is loaded into RAM over the console (it is not packaged in
the flash filesystem image yet; reload after a reset). From the repository
root:

```sh
python3 tools/amforth-shell.py --port <MODEM> --speed 115200 \
    examples/pico2/maptatoo/maptatoo.frt
```

At the Forth prompt:

```forth
mtt.start      \ configure HCI/advertising and start task 5 (mtt.server)
mtt.status     \ print task, link, peer, MTU, RSSI, subscriptions, and depth
mtt.log-on     \ enable one-line console logging for events and samples
mtt.log-off    \ disable console logging (default)
mtt.stop       \ stop task 5 safely (under cyw.lock)
```

`mtt.start` checks `cyw.up?` and `mtt.bt.up?` before bringing up the radio,
so it works whether Bluetooth was already started by `demo`/`chip.on`,
started with `demo-lite` (Wi-Fi/LED only), or not started yet.

Example `mtt.status` output while a MAPTATTOO display is connected:

```text
server: active (task 5), log on
link:   connected, handle $40 peer 48:23:35:61:55:E8 (public)
params: mtu 247 rssi -62 dBm, interval 50 ms, lat 0 timeout 5000 ms
subs:   AISA AISB AISA-S AISB-A AISB-B LINK DPT
depth:  #42 1500 cm, last notify ok
```

On the MAPTATTOO display, scan for Bluetooth gateways and select
`MAPTATTOO-GW`. No pairing or passkey is required. Once subscribed, the
display receives PGN 65281 Gateway Link Status every 5 s and synthetic Water
Depth readings cycling through `10.00, 12.50, 15.00, 17.50, 20.00, 12.50` m
at 1 Hz (source address `42`). Disconnecting clears connection/subscription
state and automatically resumes advertising for repeat runs.

### Observing and capturing logs

Console output (`usb.op-emit`) is mirrored to both the Pico USB CDC port
and the Debug Probe UART. Because `amforth-shell.py` only reads in response
to commands you send, use a plain serial monitor on the secondary port to
watch `mtt.log-on` output live while keeping your interactive prompt open:

```sh
python3 -m serial.tools.miniterm /dev/cu.usbmodem<UART> 115200
```

To log live output to a file on macOS (with host timestamps):

```sh
python3 -u -c 'import serial, time; s = serial.Serial("/dev/cu.usbmodem<UART>", 115200); [print(time.strftime("%H:%M:%S"), l.decode("latin1", "replace").rstrip(), flush=True) for l in s]' | tee maptatoo.log
```

Turn logging off (`mtt.log-off`) before uploading files with
`amforth-shell.py`, as asynchronous background output from task 5 will
interleave with the shell's echo synchronization.

## How to run the tests

The protocol, state-machine, HCI framing, ATT discovery, NMEA 2000 encoding,
and `mtt.status` formatting are unit-tested on QEMU (both ARM and RV32)
without hardware by loading `cyw-mock.frt` before `maptatoo.frt`.

Ensure the QEMU images are built (`WANT_IGNORECASE=1 make all` in
`arm/mcu/qemu` and/or `rv/mcu/qemu`), then run from this directory:

```sh
cd examples/pico2/maptatoo
make test       # run on both ARM and RV32 QEMU
make test-arm   # ARM QEMU only
make test-rv    # RV32 QEMU only
```

The test suite runs 109 assertions covering:

- PGN table, handle arithmetic (`mtt.find-decl`, `mtt.find-cccd`,
  `mtt.handle>idx`), range checks, and NMEA acronyms (`mtt.pgn$`).
- `mtt.bt.up?` across cold boot, warm BT (already initialized), and stale
  RAM variables after a chip power-cycle, plus `mtt.bt.drain`.
- HCI setup commands (`mtt.hci.events`, `mtt.le.events`, `mtt.adv-params`,
  `mtt.adv-disable`, `mtt.adv-on`).
- HCI events: real captured MAPTATTOO `LE Connection Complete` packet,
  automatic `HCI_Read_RSSI` (`0x1405`), signed negative/positive RSSI
  `Command Complete`, and `Disconnection Complete` cleanup + re-advertising.
- Full ATT/GATT exchange and single-buffer ACL framing (`PB=00`): MTU
  exchange (up to 247, clamped to 23), Primary (`0x2800`) and Secondary
  (`0x2801` → `0x0A`) service discovery, 7-characteristic discovery walk,
  `Find Information`, `Find By Type Value`, CCCD `Write Request`/`Write
  Command`/`Read` (`0x0001`, not `0xFFFF`), unknown ATT opcode stack safety,
  and malformed ACL rejection.
- PGN 128267 depth encoding (including SID wrap at 253), notification
  gating, `mtt.status` output capture, and non-recursive `cyw.locked`
  discipline.

Hardware-only behavior (CYW43439 gSPI timing, firmware download, real ring
pointer sync, `cyw.lock` contention with `led-task`/`cyw.wl.task`, and
over-the-air display interop) must still be verified on a physical Pico 2 W.

## Design and implementation

### Runtime and source organization

The radio host stack is written in Forth on top of `lib/pico2/cyw.frt`
(`cyw.bt.*`, `cyw.hci.*`, `cyw.le.*`). All public and internal words use the
`mtt.` prefix (with `:~` headerless helpers `(mtt.*)` for locked inner
bodies). Both Pico 2 W targets (`arm/mcu/pico2` and `rv/mcu/pico2`) share
`lib/pico2/cyw.frt` and can load `maptatoo.frt` unchanged.

- **Task and locking:** `mtt.server` runs in task slot `5` (`mtt.task#`,
  free in the Pico 2 W demo layout where tasks `0..4` are operator, USB,
  LED, Wi-Fi, and temperature). All CYW43439 accesses go through
  `cyw.locked` (non-reentrant); internal helpers invoked while already
  holding `cyw.lock` use raw `cyw.bt.send` (`(mtt.att.send)`,
  `mtt.adv-enable-raw`, `mtt.rssi-req-raw`). `mtt.stop` uses `cyw.-task` so
  task 5 is never frozen while holding `cyw.lock`.
- **Single outgoing buffer:** A single 256-byte buffer (`mtt.tx`, `mtt.tx.n`)
  holds the 4-byte HCI ACL header, 4-byte L2CAP header, and ATT PDU (up to
  247 bytes). `mtt.att.reset` sets `mtt.tx.n` to `8`; `mtt.att,` appends ATT
  bytes starting at offset `8`; `(mtt.att.send)` backfills offsets `0..7` in
  place via `mtt.tx16!` and passes `mtt.tx` directly to `cyw.bt.send` with
  no intermediate copy.
- **Polling and timers:** `mtt.server` drains incoming HCI packets without
  artificial delay (calling `pause` after each packet so cooperative tasks
  are not starved). When the BT→host ring is idle, it sleeps `10 ms` and
  ticks the 5 s Gateway Link Status timer (`mtt.status.period`, initialized
  to `500 ms` on connect so the first heartbeat goes out promptly) and 1 s
  Water Depth timer (`mtt.period`).
- **Logging and inspection:** Logging is off by default (`mtt.log`). Event
  codes (`1..7`) and CCCD indices are recorded under `cyw.lock` in
  `mtt.log.pending` / `mtt.log.idx`, and formatted/printed by `mtt.log.flush`
  only after the lock is released. `mtt.status` reads only RAM variables and
  never performs CYW I/O.

### Lifecycle

1. `mtt.start` returns immediately if task 5 is already active.
2. If `cyw.up?` is false, it releases `cyw.lock`, runs `cyw.up`, and drains
   initial Wi-Fi frames (`cyw.wifi.drain`).
3. `mtt.bt.up?` checks both Forth ring state (`cyw.bt.ring`, `cyw.bt.hc`
   `sw-rdy`) and CYW chip registers (`cyw.bt.ctrl` `fw-rdy`,
   `cyw.bt.host-ctrl` `sw-rdy`) under `cyw.locked`. `cyw.bt.up` is called
   only when BT is not already initialized, avoiding overwriting live BT
   firmware RAM or zeroing active ring pointers when `demo`'s `chip.on` has
   already brought BT up.
4. `mtt.bt.drain` discards any unread BT→host packets, then `mtt.start`
   runs `cyw.hci.reset`, `mtt.hci.events`, `mtt.le.events`, initializes
   connection/CCCD/MTU/sample state, and runs `mtt.adv-on` synchronously in
   the operator task so any HCI setup error aborts visibly at the prompt.
5. Finally, `mtt.start` installs and activates `mtt.server` in task 5. On
   disconnect, `mtt.hci.event` clears connection/CCCD/MTU state and enqueues
   `LE Set Advertising Enable` (`0x200A`) so another connection can be made.

## BLE protocol mechanics and gateway responsibilities

The MAPTATTOO display is the BLE central and GATT client; the Pico is the
peripheral and GATT server. The CYW43439 provides the radio/controller
functions, while `maptatoo.frt` acts as the host: it configures advertising,
tracks the connection, serves the attribute table, and sends application
data. The controller does not provide the MAPTATTOO GATT service by itself.
This is why the native Forth implementation must exchange HCI events and ACL
data and implement the relevant GAP, L2CAP, ATT, and GATT behavior.

### Discovery and connection (GAP)

Before a connection exists, the gateway sends connectable, undirected
advertising packets (`ADV_IND`, type `0x00`, every `100 ms` = `0x00A0` ×
0.625 ms on channels 37–39 using static random address `C0:FF:EE:A3:F0:42`)
containing the complete local name `MAPTATTOO-GW`. The display scans for
that advertisement and initiates a connection. The gateway configures the
advertising data and interval, starts advertising after radio
initialization, and processes the controller's asynchronous connection
event. It records the connection handle and stops advertising while
connected. After disconnect, it clears per-connection state and advertises
again. These steps make the gateway discoverable without relying on a
previously paired peer and allow repeat demo runs.

For legacy advertising, the HCI LE Set Advertising Data command (`0x2008`)
supplies up to 31 bytes of Advertising Data (AD) structures. Each structure
begins with a length byte (counting its type and data), then a type byte,
then its data. The controller adds the Link Layer advertising packet header
and radio address; those bytes are not part of the Advertising Data below.
`mtt.adv-on` clears any leftover manufacturer data (`cyw.le.mfr`), sets the
name to `MAPTATTOO-GW`, and calls `cyw.le.update`:

| Offset | Structure           | Bytes                                       |
| -----: | ------------------- | ------------------------------------------- |
|      0 | Flags (`0x01`)      | `02 01 06`                                  |
|      3 | Local Name (`0x09`) | `0D 09 4D 41 50 54 41 54 54 4F 4F 2D 47 57` |

- Offset `0` (`02 01 06`): length `02`, Flags type `01`, value `06` (LE
  General Discoverable Mode and BR/EDR Not Supported).
- Offset `3` (`0D 09 ...`): length `0D`, Complete Local Name type `09`,
  UTF-8/ASCII `MAPTATTOO-GW`.

The meaningful Advertising Data is 17 bytes total; the HCI command's fixed
31-byte data field is zero-padded after these structures. The `ADV_IND` PDU
type and configured interval (`100 ms`, well under the 500 ms limit) are
selected separately through `HCI LE Set Advertising Parameters` (`0x2006`).

The gateway consumes controller-to-host HCI Event packets (transport type
`4`), not raw over-the-air connection packets. The initial connection is
reported as LE Connection Complete inside an LE Meta Event; live RSSI
replies arrive as Command Complete for `HCI_Read_RSSI`; a later link
termination is reported as Disconnection Complete. These event fields are
shown below with offsets from the start of the HCI Event packet (the HCI
transport packet-type indicator is excluded).

| Event                              | Code / Sub    | Len    | Key fields             |
| ---------------------------------- | ------------- | ------ | ---------------------- |
| LE Connection Complete             | `0x3E` / `01` | `0x13` | status, handle, peer   |
| Command Complete (`HCI_Read_RSSI`) | `0x0E`        | `0x07` | opcode `0x1405`, RSSI  |
| Disconnection Complete             | `0x05`        | `0x04` | status, handle, reason |

Gateway actions per event:

- **Successful LE Connection Complete** (`0x3E`, len `0x13`, subevent
  `0x01`, status `0x00`): bytes 4–5 carry the 16-bit connection handle
  (masked `& 0x0FFF`), followed by role, peer address type/address,
  connection interval, peripheral latency, supervision timeout, and clock
  accuracy. The gateway stores handle, peer MAC/type, interval, latency,
  and timeout; marks connected; clears all 7 CCCDs; resets MTU to `23`;
  primes Link Status (`500 ms`) and Depth (`1000 ms`) timers; and enqueues
  `HCI_Read_RSSI` (`0x1405`).
- **Failed LE Connection Complete** (same event/subevent, nonzero status):
  does not mark connected; logs failure and remains available to advertise.
- **Command Complete for `HCI_Read_RSSI`** (`0x0E`, len `0x07`, num_cmd,
  opcode `0x1405`, status `0x00`, 16-bit handle, signed `int8` RSSI):
  updates the live RSSI byte in `mtt.status.frame` (offset 1) for PGN
  `65281` notifications and `mtt.status`.
- **Disconnection Complete** (`0x05`, len `0x04`, status `0x00`, 16-bit
  handle, reason): clears handle, connected flag, all CCCDs, and MTU, then
  enqueues `LE Set Advertising Enable` (`0x200A`) so another connection can
  be made.

### GATT attributes and discovery

GATT represents a service as an attribute table. Each attribute has four
parts:

- **Handle:** a 16-bit address that identifies this attribute within this
  server's table. The server chooses the handles and keeps them stable while
  the table is in use. ATT discovery returns handles so the client can later
  read, write, or subscribe to the right attribute. A handle is not the
  attribute's UUID and does not identify the same attribute on every device.
- **Type:** a UUID describing what the attribute is. Standard types identify
  structures such as a Primary Service (`0x2800`), Characteristic
  Declaration (`0x2803`), or CCCD (`0x2902`); the MAPTATTOO service and PGN
  characteristics use custom 128-bit UUIDs. Clients discover attributes by
  querying for types, while the UUID tells them the attribute's meaning.
- **Permissions:** server-side rules controlling which ATT operations are
  allowed, such as read or write, and whether security is required. These
  are enforced when the client accesses an attribute. They are distinct from
  a characteristic's properties, which advertise supported operations to the
  client. For this open gateway, the service, declarations, and values are
  readable, and each CCCD is readable and writable; non-CCCD writes are
  rejected with `0x03` (Write Not Permitted); no pairing or encryption is
  required.
- **Value:** the bytes associated with the attribute. For a service
  attribute this contains the service UUID; a characteristic declaration's
  value contains its properties byte, value handle, and characteristic UUID;
  a characteristic value attribute contains the latest source-address-
  prefixed PGN frame (2 bytes for Gateway Link Status, 9 bytes for Water
  Depth, empty for unpopulated AIS characteristics); a CCCD value contains
  the client's 16-bit notification configuration.

The server assigns fixed handles to the custom MAPTATTOO service and to each
characteristic's declaration, value, and Client Characteristic Configuration
Descriptor (CCCD). The characteristic declaration is metadata that lets the
client discover the characteristic and its value handle; the value is a
separate attribute so it can be read or notified directly.

The CCCD is a standard, per-client descriptor associated with a
characteristic. Its 16-bit value is initially `0x0000` (notifications
disabled); the client writes `0x0001` to enable notifications. The gateway
tracks one CCCD cell per characteristic (`mtt.cccds`) for the active
connection and resets all of them on connect and disconnect. This descriptor
is how the client opts in to updates; the characteristic's Notify property
alone only advertises that notifications are supported.

The server uses a fixed 22-attribute table (`0x0001..0x0016`): handle
`0x0001` is the Primary Service, followed by seven characteristics (`i =
0..6`) with three consecutive handles each — declaration `2 + 3i`, value
`3 + 3i`, and CCCD `4 + 3i`. Every characteristic declaration advertises
properties `0x12` (Read `0x02` + Notify `0x10`) and a 128-bit UUID
`8f00<PGN & 0xFFFF>-1a12-4a86-9e26-9f1c9f0e1234` (little-endian on the ATT
wire):

| Handles          |      PGN | UUID prefix | Acronym  | Role and behavior             |
| ---------------- | -------: | ----------- | -------- | ----------------------------- |
| `0x0001`         |        — | `8f00ffff`  | —        | Primary Service (`0x01..16`)  |
| `0x0002..0x0004` | `129038` | `8f00f80e`  | `AISA`   | AIS Class A pos (§7, idle)    |
| `0x0005..0x0007` | `129039` | `8f00f80f`  | `AISB`   | AIS Class B pos (§7, idle)    |
| `0x0008..0x000A` | `129794` | `8f00fb02`  | `AISA-S` | AIS Class A static (§7, idle) |
| `0x000B..0x000D` | `129809` | `8f00fb11`  | `AISB-A` | AIS Class B part A (§7, idle) |
| `0x000E..0x0010` | `129810` | `8f00fb12`  | `AISB-B` | AIS Class B part B (§7, idle) |
| `0x0011..0x0013` |  `65281` | `8f00ff01`  | `LINK`   | Link Status `[src,rssi]` 5 s  |
| `0x0014..0x0016` | `128267` | `8f00f50b`  | `DPT`    | Water Depth (9 B) every 1 s   |

In each 3-handle block (`decl..cccd`), the first handle is the Characteristic
Declaration (`0x2803`, properties `0x12`), the second is the Characteristic
Value (Read; Notify when subscribed), and the third is the CCCD (`0x2902`,
Read/Write). The five AIS characteristics are exposed per §7 and never
notify when no AIS receiver is attached.

The display discovers these entries using ATT requests such as Read By Group
Type for primary and secondary services, Read By Type for characteristics,
and Find Information for descriptors. The Forth server parses each request,
returns correctly shaped responses with the assigned handles and UUIDs, and
rejects unsupported or malformed requests safely — otherwise the display
cannot find or accept the service even if the gateway can construct its
data.

Supported ATT opcodes in `mtt.att.handle`:

- `0x02` **Exchange MTU Request** → `0x03` Response with server MTU `247`;
  stores `clamp(min(client_mtu, 247), 23, 247)` in `mtt.att.mtu`.
- `0x10` **Read By Group Type** → `0x11` for `0x2800` Primary Service
  (`0x0001..0x0016`); returns `0x0A` (Attribute Not Found) for `0x2801`
  Secondary Services and past-end ranges (required by the MAPTATTOO
  display's discovery sequence), `0x01` (Invalid Handle) for invalid
  ranges, and `0x06` (Unsupported Group Type) for other types.
- `0x08` **Read By Type** → `0x09` iterating one `0x2803` characteristic
  declaration or `0x2902` CCCD per request across `[start, end]`, returning
  `0x0A` when exhausted or for other UUIDs (such as `0x2B3A` Server
  Supported Features or 128-bit UUIDs).
- `0x04` **Find Information** → `0x05` (format `1`, 16-bit UUID `0x2902`)
  for the first CCCD in `[start, end]`, or `0x0A` when none match.
- `0x06` **Find By Type Value** → `0x07` (`0x0001..0x0016`) when `0x2800`
  and the full 16-byte service UUID match in range.
- `0x0A` **Read Request** → `0x0B` for service UUID, declarations, values
  (empty for AIS, 2 B for Link Status, 9 B for Water Depth), and CCCDs
  (`0x0000` or `0x0001`).
- `0x12` **Write Request** (`0x13` Response) / `0x52` **Write Command** →
  updates per-characteristic CCCD bit 0 (`0` or `1`); non-CCCD Write
  Requests return `0x03` (Write Not Permitted).
- Unsupported ATT opcodes return `0x01` Error Response (`0x06` Request Not
  Supported).

### HCI, ACL, L2CAP, and ATT data path

The controller reports connection lifecycle and other control information as
HCI Events. ATT requests and responses travel separately as HCI ACL data.
For this connection, the host carries each ATT PDU in an L2CAP Basic frame
on the fixed ATT channel (CID `0x0004`), then in an HCI ACL packet addressed
to the connection handle. The gateway must distinguish HCI Event packets
from ACL packets, validate their declared lengths and handle, strip and
construct the L2CAP header, and dispatch the contained ATT opcode. This
framing is the reason HCI command support alone cannot implement a GATT
server: commands configure the controller, while ACL data carries the actual
GATT/ATT exchange.

The outgoing Water Depth notification is nested in these layers. The table
shows the HCI ACL packet bytes; multi-byte integers are little-endian. The
connection handle is assigned by the controller, so its value varies at run
time.

| Offset | Size | Field                | Value / meaning                        |
| -----: | ---: | -------------------- | -------------------------------------- |
|      0 |    2 | Handle + PB/BC flags | `handle AND 0x0FFF` (PB=`00`, BC=`00`) |
|      2 |    2 | ACL data length      | `0x0010` (4 B L2CAP + 12 B ATT)        |
|      4 |    2 | L2CAP payload length | `0x000c` (12 B ATT PDU)                |
|      6 |    2 | L2CAP channel ID     | `0x0004` (fixed ATT CID)               |
|      8 |    1 | ATT opcode           | `0x1b` (Handle Value Notification)     |
|      9 |    2 | ATT attribute handle | `0x0015` (Water Depth value handle)    |
|     11 |    9 | ATT value            | `[source (42)][8 B PGN 128267]`        |

At offset `0`, PB=`00` marks the first non-automatically-flushable LE-U ACL
fragment (Bluetooth Core Spec Vol 4, Part E, §5.4.2) and BC=`00` is
point-to-point. Thus the HCI ACL header's data length counts everything
after its four bytes, including the L2CAP header. The L2CAP length counts
only the ATT PDU. The ATT value is the application frame; it does not
include the HCI or L2CAP headers. `cyw.bt.send` receives HCI packet type `2`
(ACL) separately from these packet bytes, and the CYW ring transport adds
its own framing around them.

### CCCD subscription and notifications

The characteristic's Notify property advertises that the server can push
updates; it does not mean the client has requested them. The display writes
`0x0001` to a characteristic's CCCD to enable notifications. The gateway
accepts and acknowledges that ATT write, retains the enabled state for the
current connection, and clears it on disconnect (and initializes every CCCD
disabled on every new connection). Only then does it send an ATT Handle
Value Notification (opcode `0x1b`) on that characteristic's value handle.
Every notification carries `[source-address][PGN payload]` with no extra
framing or padding:

- **PGN 65281 — Gateway Link Status (handle `0x0012`, 2 bytes):**
  `[source_addr (42)][rssi]`, where `rssi` is a signed 8-bit dBm value
  refreshed via `HCI_Read_RSSI` (`0x1405`, defaulting to `-50` dBm before
  the first controller reply). Notified every 5 s while subscribed; also
  satisfies the display's `< 90 s` keep-alive requirement.
- **PGN 128267 — Water Depth (handle `0x0015`, 9 bytes):**
  `[source_addr (42)][SID (seq mod 253)][depth u32 LE, 0.01 m][offset s16
  LE, 0.001 m = 0][range u8, 10 m = 0]`. Notified every 1 s while
  subscribed.

This prevents unsolicited data before subscription and gives the display the
exact framing it expects.

### MTU, security, and scope

ATT's default MTU is 23 bytes, leaving at most 20 bytes for a notification
value after the 1-byte ATT opcode and 2-byte handle. Although the 2-byte
Link Status and 9-byte Water Depth frames fit within the default MTU,
[maptatoo.md §4](maptatoo.md) requires ATT MTU exchange with a minimum
usable value of **80** and recommends **247** (so multi-frame PGNs such as
38-byte AIS Static & Voyage Data fit in a single notification). The server
therefore answers `Exchange MTU Request` (`0x02`) with server MTU `247`
(`mtt.max-mtu`), and sizes `mtt.tx` to 256 bytes (matching `cyw.bt.rx`'s
256-byte limit: 8-byte HCI+L2CAP header + 247-byte ATT PDU = 255 bytes).

All attributes are open with no pairing, bonding, passkey, or encryption, as
required by [maptatoo.md §3](maptatoo.md). The current implementation covers
the six required §7 characteristics plus synthetic Water Depth (PGN 128267);
real NMEA 2000 bus ingestion, fast-packet reassembly, and additional
optional PGNs remain future work.

## Current status

- **Hardware-validated on Pico 2 W (ARM Cortex-M33) against a MAPTATTOO
  display:** `MAPTATTOO-GW` discovery, connection without pairing, MTU 247
  negotiation, full service/characteristic/CCCD discovery, 5 s Gateway Link
  Status notifications, and 1 Hz synthetic Water Depth notifications have
  all been verified live.
- **Unit-tested on QEMU:** 109/109 assertions pass on both `arm/mcu/qemu`
  and `rv/mcu/qemu` with zero Forth errors.
- **Key bring-up findings resolved during hardware validation:**
  - Calling `cyw.bt.up` on an already-initialized BT core (after `demo`'s
    `chip.on`) overwrote live BT firmware RAM and zeroed the ring pointers,
    causing `HCI_Reset` timeouts — fixed by `mtt.bt.up?` + `mtt.bt.drain`.
  - The MAPTATTOO display rejects gateways whose MTU is `< 80`, whose
    `0x2801` (Secondary Services) query returns `0x06` instead of `0x0A`, or
    that omit the required §7 characteristics.

## Open questions and next steps

- **Publisher interface & NMEA 2000 input:** Split the synthetic depth
  producer out of `maptatoo.frt` behind a transport-neutral `mtt.pgn!`
  interface once an NMEA 2000 / CAN receiver is connected, and add
  fast-packet reassembly for multi-frame PGNs (e.g. AIS Static Data PGNs
  129794, 129809, 129810).
- **Optional PGNs:** Expose additional PGNs from [maptatoo.md §8](maptatoo.md)
  (Wind 130306, Speed 128259, Heading 127250, Battery 127508, etc.) as data
  sources become available.
- **ACL flow control & fragmentation:** All current outgoing PDUs are ≤ 23
  bytes (discovery sends one entry per response; notifications are 5 B and
  12 B), so unfragmented single-buffer ACL writes work without checking
  `HCI_LE_Read_Buffer_Size` or tracking `Number of Completed Packets`
  (`0x13`). Larger fast-packet notifications or high-rate bus forwarding
  should track controller ACL credits and validate payload lengths against
  both `mtt.att.mtu` and controller ACL buffer size.
- **Non-intrusive logging:** `mtt.log-on` currently prints directly from
  task 5, which can interleave with `amforth-shell.py`. Replacing or
  complementing it with an in-memory ring buffer inspected on demand (like
  `cyw.wl.log.` in `lib/pico2/cyw.frt`) would avoid prompt interference.
- **RISC-V hardware & packaging:** Validate on Pico 2 W RISC-V
  (`rv/mcu/pico2`) hardware (RV32 QEMU tests already pass), and decide when
  to package `maptatoo.frt` into the Pico 2 W filesystem image.

## Research notes

- Raspberry Pi's Pico SDK provides `pico_btstack_cyw43`, which links BTstack
  with the CYW43 HCI transport and a host-side asynchronous run loop:
  [Pico SDK CYW43 BTstack integration](https://github.com/raspberrypi/pico-sdk/blob/master/src/rp2_common/pico_cyw43_driver/CMakeLists.txt),
  [CYW43 HCI transport](https://github.com/raspberrypi/pico-sdk/blob/master/src/rp2_common/pico_cyw43_driver/btstack_hci_transport_cyw43.c).
- Raspberry Pi's `ble_wifi_provisioner` example exposes a custom GATT
  service on Pico W, confirming the CYW43439 acts as a BLE controller while
  the host owns the GATT database:
  [Pico W BLE GATT server example](https://github.com/raspberrypi/pico-examples/tree/master/bluetooth/ble_wifi_provisioner),
  [Infineon CYW43439 product page](https://www.infineon.com/part/CYW43439).
- Hardware validation on the Pico 2 W confirmed that `lib/pico2/cyw.frt`'s
  existing `cyw.bt.send` / `cyw.bt.recv` ring transport carries HCI ACL
  packets (type `2`) cleanly without needing BTstack, with the 256-byte
  `cyw.bt.rx` buffer fitting a full 247-byte ATT PDU plus 8-byte HCI+L2CAP
  header (`255` bytes).
- CANboat defines PGN 128267 as an 8-byte single-frame payload (SID 8-bit,
  depth 32-bit at 0.01 m, offset signed 16-bit at 0.001 m, range 8-bit at
  10 m), prefixed with the 1-byte source address in MAPTATTOO notifications:
  [CANboat PGN 128267 reference](https://canboat.github.io/canboat/canboat.html#0x1f50b).

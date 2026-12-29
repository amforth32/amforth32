# MAPTATTOO Gateway Protocol Guide

## 1. Overview

This document defines the Bluetooth Low Energy (BLE) interface a third-party
NMEA 2000 gateway must implement to be recognized by a MAPTATTOO display,
connect to it, and stream data.

- The gateway acts as a BLE peripheral (GATT server).
- The MAPTATTOO display acts as the central (GATT client).
- Data flows from the gateway to the display only, using GATT notifications.

## 2. Advertising

| Requirement          | Value                                                  |
| -------------------- | ------------------------------------------------------ |
| Role                 | Connectable BLE peripheral (LE only, legacy `ADV_IND`) |
| Device address       | Public or static random BLE address                    |
| Device name          | Must contain `MAPTATTOO` (case-insensitive)            |
| Name location        | Complete (`0x09`) or Shortened (`0x08`) Local Name     |
| Advertising interval | ≤ 500 ms recommended (found within a 10-second scan)   |

- Include the local name in the advertising packet or the scan response
  (e.g. `MAPTATTOO-GW-1234`).
- Devices whose name does not contain `MAPTATTOO` are not shown to the user.
- Do not include the words `CALYPSO` or `ULTRASONIC` in the name; those are
  reserved for other device classes.
- Legacy connectable undirected advertising (`ADV_IND`) ensures discovery
  without requiring BLE 5 Extended Advertising support.

## 3. Security

- No pairing, bonding, passkey, or encryption may be required.
- All characteristics and their CCCDs must be accessible on an
  unauthenticated, unencrypted link.

## 4. Connection

- The gateway must accept a connection at any time and must allow repeated
  disconnects and reconnects.
- ATT MTU exchange (`0x02`/`0x03`) must be supported. An MTU of `247` is
  recommended; the minimum usable value is `80`. Because an ATT Handle Value
  Notification uses 3 bytes of header (`opcode` + 16-bit `handle`), an MTU
  of `80` carries up to 77-byte frames and an MTU of `247` carries up to
  244-byte frames (enough for the longest reassembled NMEA 2000 fast-packet
  payloads, up to 223 bytes + 1-byte source address). Negotiating an MTU
  below `80` causes the display to reject/disconnect the gateway.
- GATT services must be discoverable within 8 seconds of the connection
  being established.
- During discovery, the display issues standard GATT discovery requests in
  sequence: `Exchange MTU (0x02)`, `Read By Type (0x08)` for `0x2B3A`
  (Server Supported Features), `Read By Group Type (0x10)` for Primary
  Services (`0x2800`), `Read By Group Type (0x10)` for Secondary Services
  (`0x2801`), `Read By Type (0x08)` for Characteristic Declarations
  (`0x2803`), and `Find Information (0x04)` for descriptors (`0x2902`).
  Custom ATT servers that have no Secondary Services must answer `0x2801`
  with `0x0A` (`Attribute Not Found`), not `0x06` (`Request Not Supported`),
  or discovery will abort.
- Up to two BLE peripherals may be connected to a display at once. The
  gateway must not assume it is the only device.
- After every new connection, the display rediscovers services and
  re-enables notifications by writing `0x0001` to each subscribed
  characteristic's CCCD (`0x2902`) and disables them by writing `0x0000`
  (notifications only; indications `0x0002` are not used). Supporting both
  ATT `Write Request (0x12)` and `Write Command (0x52)` on CCCDs is
  recommended. The gateway must not rely on CCCD state kept from a previous
  connection, and must not start notifying before the client enables the
  CCCD.

## 5. GATT Structure

### 5.1 Services

The gateway may group characteristics into one or more services, using any
custom 128-bit service UUID(s). The display examines every service.

### 5.2 Characteristics: one per PGN

Each NMEA 2000 PGN the gateway provides is exposed as its own
characteristic.

#### UUID format

```text
8f00XXXX-1a12-4a86-9e26-9f1c9f0e1234
```

`XXXX` is the lower 16 bits of the PGN, in hexadecimal (lowercase
recommended):

- PGN `129038` = `0x1F80E` → `8f00f80e-1a12-4a86-9e26-9f1c9f0e1234`
- PGN `65281` = `0xFF01` → `8f00ff01-1a12-4a86-9e26-9f1c9f0e1234`

On the ATT wire, 128-bit UUIDs are transmitted in little-endian (reversed)
byte order:

```text
34 12 0E 9F 1C 9F 26 9E 86 4A 12 1A <PGN_LO> <PGN_HI> 00 8F
```

For example, PGN `128267` (`0x1F50B`, low 16 bits `0xF50B`) ends with
`0B F5 00 8F`.

#### Properties

- **Notify** (mandatory; the display streams all data via notifications).
- **Read** (recommended; returns the most recent frame, or a 0-byte empty
  value before any frame has been received, such as on unpopulated AIS
  characteristics).

#### Restrictions

- Do not expose more than one characteristic for the same PGN.
- Do not expose characteristics with the standard Bluetooth SIG UUIDs
  `0x2A72` (Apparent Wind Speed) or `0x2A73` (Apparent Wind Direction);
  those are used to identify Calypso/ultrasonic wind instruments rather than
  an NMEA 2000 gateway.

## 6. Notification Frame Format

Every notification on every PGN characteristic uses this frame:

| Offset  | Size     | Field                                            |
| ------- | -------- | ------------------------------------------------ |
| `0`     | 1 byte   | Originating NMEA 2000 source address (`0`–`253`) |
| `1 … N` | variable | Complete NMEA 2000 PGN payload (little-endian)   |

Rules:

- The payload is the complete NMEA 2000 data field exactly as defined by
  the NMEA 2000 standard, with fast-packet messages fully reassembled.

- One PGN instance per notification. Never split one message across several
  notifications, and never combine several messages in one notification.
- No padding and no extra headers or trailers. The frame length is `1` plus
  the PGN payload length. Minimum frame length is 2 bytes.
- Use the real source address. Messages with different source addresses are
  treated as different instruments.
- Forward fields exactly as received from the bus, including "not available"
  values (`0xFF`, `0xFFFF`, `0x7FFF`, …).

## 7. Required PGNs (always subscribed)

The gateway must expose all six characteristics below. The display always
enables notifications on them, and may reject a gateway if any required
characteristic is missing. The **Minimum frame length** column includes the
leading 1-byte source address (shorter frames are invalid and may be
dropped).

|      PGN | Description                               | UUID prefix | Minimum frame length |
| -------: | ----------------------------------------- | ----------- | -------------------: |
| `129038` | AIS Class A Position Report               | `8f00f80e`  |                   19 |
| `129039` | AIS Class B Position Report               | `8f00f80f`  |                   19 |
| `129794` | AIS Class A Static & Voyage Data          | `8f00fb02`  |                   38 |
| `129809` | AIS Class B Static Data, Part A           | `8f00fb11`  |                   26 |
| `129810` | AIS Class B Static Data, Part B           | `8f00fb12`  |                    7 |
|  `65281` | Gateway Link Status (proprietary, see §9) | `8f00ff01`  |                    2 |

If no AIS receiver is on the bus, the five AIS characteristics must still be
exposed; they simply never notify (and return an empty value if read).

## 8. Optional PGNs (subscribed on demand)

The display enables notifications on the following PGNs only when its
current configuration needs them, and may enable or disable them at any time
during a connection. Expose every PGN you can supply.

|      PGN | Description                     | UUID prefix |
| -------: | ------------------------------- | ----------- |
| `130306` | Wind Data                       | `8f00fd02`  |
| `128259` | Speed (Water Referenced)        | `8f00f503`  |
| `128267` | Water Depth                     | `8f00f50b`  |
| `130310` | Environmental Parameters        | `8f00fd06`  |
| `130311` | Environmental Parameters        | `8f00fd07`  |
| `130312` | Temperature                     | `8f00fd08`  |
| `127250` | Vessel Heading                  | `8f00f112`  |
| `127251` | Rate of Turn                    | `8f00f113`  |
| `127257` | Attitude                        | `8f00f119`  |
| `127508` | Battery Status                  | `8f00f214`  |
| `127488` | Engine Parameters, Rapid Update | `8f00f200`  |
| `127489` | Engine Parameters, Dynamic      | `8f00f201`  |
| `127505` | Fluid Level                     | `8f00f211`  |
| `127245` | Rudder                          | `8f00f10d`  |
| `130576` | Small Craft Status (Trim Tabs)  | `8f00fe10`  |

Notes:

- Position, COG/SOG, and time PGNs (`129025`, `129026`, `129029`, `126992`,
  …) are not needed, because the display has its own GPS. Exposing them is
  harmless.
- For PGN `130306`, the Wind Reference field must be set correctly: `2` =
  Apparent, `3` = True (boat), `4` = True (water). The gateway may forward
  both apparent and true wind instances.
- Other PGNs may also be exposed using the same UUID rule. The display
  ignores PGNs it does not use.

## 9. Gateway Link Status (PGN 65281, proprietary)

| Offset | Size   | Field                                               |
| ------ | ------ | --------------------------------------------------- |
| `0`    | 1 byte | Gateway's N2K source address (`0`–`253`), or `0`    |
| `1`    | 1 byte | BLE connection RSSI as measured by gateway (`int8`) |

- Use `0` for offset `0` if the gateway has no N2K source address of its
  own.
- Offset `1` is a signed `int8` RSSI in dBm (e.g. `-50` = `0xCE`); use
  `0x7F` (`127`) or a nominal fallback if the controller cannot report RSSI.
- Notify every 5 seconds while a client is subscribed. Sending the first
  notification shortly after CCCD enable (rather than waiting a full 5 s)
  lets the display confirm link health immediately.
- This message also serves as the link keep-alive (see §10).

## 10. Timing Requirements

| Item                            | Target     | Notes                                     |
| ------------------------------- | ---------- | ----------------------------------------- |
| Keep-alive                      | `< 90 s`   | Any subscribed notify (PGN `65281` at 5s) |
| Navigation and environment data | `≥ 1 Hz`   | Wind, speed, depth, heading; forward live |
| Wind freshness                  | `20 s`     | Older values treated as unavailable       |
| AIS freshness                   | `60 s`     | Targets aged out without updates          |
| Notification latency            | `< 250 ms` | Bus reception to BLE notify (recommended) |

If `90 s` pass with no notification on any subscribed characteristic, the
display drops and re-establishes the connection. The PGN `65281` heartbeat
every `5 s` satisfies this keep-alive.

## 11. Worked Example: AIS Class A Position (PGN 129038)

This is a notification from source address `0x23`. The payload is the
standard 28-byte PGN `129038` data field (total frame length: 29 bytes, sent
as one notification):

| Offset        | Field                     | Type / Notes            |
| ------------- | ------------------------- | ----------------------- |
| Byte `0`      | Source address            | `0x23`                  |
| Byte `1`      | Message ID / Repeat       | N2K byte 0              |
| Bytes `2–5`   | MMSI                      | `uint32` LE             |
| Bytes `6–9`   | Longitude                 | `int32` LE, `1e-7` deg  |
| Bytes `10–13` | Latitude                  | `int32` LE, `1e-7` deg  |
| Byte `14`     | Accuracy / RAIM / Seconds | —                       |
| Bytes `15–16` | COG                       | `uint16` LE, `1e-4` rad |
| Bytes `17–18` | SOG                       | `uint16` LE, `0.01` m/s |
| Bytes `19–28` | Remaining standard fields | 10 bytes                |

## 12. Compliance Checklist

- [ ] Advertised name contains `MAPTATTOO`; connectable; no pairing or encryption
- [ ] MTU exchange supported (`247` recommended, at least `80`)
- [ ] One Notify (+ Read) characteristic per PGN, UUID `8f00<PGN & 0xFFFF>-1a12-4a86-9e26-9f1c9f0e1234`
- [ ] All six required PGN characteristics present (§7)
- [ ] Frame = `[source address][full standard N2K payload]`, one message per notification, no padding
- [ ] Fast-packet PGNs fully reassembled before sending
- [ ] PGN `65281` link status sent every `5 s`
- [ ] GATT discoverable within `8 s` of connecting
- [ ] Notifications re-armed cleanly on every reconnect
- [ ] Handles notifications being enabled or disabled at any time during a connection

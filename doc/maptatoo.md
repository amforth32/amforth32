cyw.frt implements access to the ble/wifi chip on Raspbery Pi Pico 2W. cyw.le words show how to implement BLE advertising. Use this foundation to implement a subset of the Maptattoo gateway protocol described below. The implementation should allow connecting to the Maptattoo device and send it Water Depth measurements. The source of the measurements will be implemented separately. For now just send some hardcoded sequence of measurements that can be manually observed on the device.

# Gateway Protocol Guide

# 1. Overview

This document defines the Bluetooth Low Energy (BLE) interface a third-party NMEA 2000 gateway must implement to be recognized by a MAPTATTOO display, connect to it, and stream data.

The gateway acts as a BLE peripheral (GATT server).
The MAPTATTOO display acts as the central (GATT client).
Data flows from the gateway to the display only, using GATT notifications.

# 2. Advertising

Requirement | Value
Role        | Connectable BLE peripheral (LE only)
Device name | Must contain the string MAPTATTOO (case-insensitive), e.g. MAPTATTOO-GW-1234
Name location | Complete or Shortened Local Name in the advertising packet or the scan response

Advertising interval ≤ 500 ms recommended, so the device is found within a 10-second scan
Devices whose name does not contain MAPTATTOO are not shown to the user.
Do not include the words CALYPSO or ULTRASONIC in the name; those are reserved for other device classes.

# 3. Security

No pairing, bonding, passkey or encryption may be required.
All characteristics and their CCCDs must be accessible on an unauthenticated, unencrypted link.

# 4. Connection

The gateway must accept a connection at any time and must allow repeated disconnects and reconnects.
ATT MTU exchange must be supported.
An MTU of 247 is recommended; the minimum usable value is 80. Some payloads exceed the default 20-byte notification size.

GATT services must be discoverable within 8 seconds of the connection being established.
Up to two BLE peripherals may be connected to a display at once. The gateway must not assume it is the only device.
After every new connection the display rediscovers services and re-enables notifications.
The gateway must not rely on CCCD state kept from a previous connection, and must not start notifying before the client enables the CCCD.

# 5. GATT Structure

## 5.1 Services

The gateway may group characteristics into one or more services, using any custom 128-bit service UUID(s). The display examines every service.

## 5.2 Characteristics: one per PGN

Each NMEA 2000 PGN the gateway provides is exposed as its own characteristic.

### UUID format:

8f00XXXX-1a12-4a86-9e26-9f1c9f0e1234
XXXX is the lower 16 bits of the PGN, in hexadecimal (lowercase recommended).
Example: PGN 129038 = 0x1F80E, so the UUID is 8f00f80e-1a12-4a86-9e26-9f1c9f0e1234.
Example: PGN 65281 = 0xFF01, so the UUID is 8f00ff01-1a12-4a86-9e26-9f1c9f0e1234.

Properties:
* Notify (mandatory).
* Read (recommended; returns the most recent frame).

Restrictions:
* Do not expose more than one characteristic for the same PGN.
* Do not expose characteristics with the standard Bluetooth SIG UUIDs 0x2A72 or 0x2A73.


# 6. Notification Frame Format

Every notification on every PGN characteristic uses this frame:

Offset  | Size        | Field
0       | 1 byte      | Source address: the NMEA 2000 source address (0–253) of the device that originated the message
1 … N   | variable    | PGN payload: the complete NMEA 2000 data field, exactly as defined by the NMEA 2000 standard (little-endian; fast-packet messages fully reassembled)

Rules:
* One PGN instance per notification. Never split one message across several notifications, and never combine several messages in one notification.
* No padding and no extra headers or trailers. The frame length is 1 plus the PGN payload length. Minimum frame length is 2 bytes.
* Use the real source address. Messages with different source addresses are treated as different instruments.
* Forward fields exactly as received from the bus, including "not available" values (0xFF / 0xFFFF / 0x7FFF…).

# 7. Required PGNs (always subscribed)

The gateway must expose these characteristics. The display always enables notifications on them.

PGN     | Description                       | UUID prefix   | Minimum frame length
129038  AIS Class A Position Report         8f00f80e        19
129039  AIS Class B Position Report         8f00f80f        19
129794  AIS Class A Static & Voyage Data    8f00fb02        38
129809  AIS Class B Static Data, Part A     8f00fb11        26
129810  AIS Class B Static Data, Part B     8f00fb12        7
65281   Gateway Link Status (proprietary, see §9) 8f00ff01  2

If no AIS receiver is on the bus, the AIS characteristics must still be exposed; they simply never notify.

# 8. Optional PGNs (subscribed on demand)
The display enables notifications on the following PGNs only when its current configuration needs them, and may enable or disable them at any time during a connection. Expose every PGN you can supply.

PGN     Description                 UUID prefix
130306  Wind Data                   8f00fd02
128259  Speed (Water Referenced)    8f00f503
128267  Water Depth                 8f00f50b
130310  Environmental Parameters    8f00fd06
130311  Environmental Parameters    8f00fd07
130312  Temperature                 8f00fd08
127250  Vessel Heading              8f00f112
127251  Rate of Turn                8f00f113
127257  Attitude                    8f00f119
127508  Battery Status              8f00f214
127488  Engine Parameters, Rapid Update 8f00f200
127489  Engine Parameters, Dynamic  8f00f201
127505  Fluid Level                 8f00f211
127245  Rudder                      8f00f10d
130576  Small Craft Status (Trim Tabs) 8f00fe10

Notes:

* Position, COG/SOG and time PGNs (129025, 129026, 129029, 126992…) are not needed, because the display has its own GPS. Exposing them is harmless.
* For PGN 130306, the Wind Reference field must be set correctly: 2 = Apparent, 3 = True (boat), 4 = True (water). The gateway may forward both apparent and true wind instances.
* Other PGNs may also be exposed using the same UUID rule. The display ignores PGNs it does not use.

# 9. Gateway Link Status (PGN 65281, proprietary)

Offset  Size     Field
0       1 byte  Gateway's own N2K source address, or 0 if it has none
1       1 byte  Signed int8: RSSI of the BLE connection as measured by the gateway, in dBm

Notify every 5 seconds while a client is subscribed.
This message also serves as the link keep-alive (see §10).

# 10. Timing Requirements

Item            | Requirement
Keep-alive      | At least one notification on a subscribed characteristic every < 90 s. The PGN 65281 message at 5 s satisfies this. If 90 s pass with no notification, the display drops and re-establishes the connection.
Navigation and environment data | Forward each message as it is received; at least 1 Hz for wind, speed, depth and heading
Wind freshness  | Wind values not refreshed within 20 s are treated as unavailable
AIS freshness   | AIS data is aged out after 60 s without an update for that target

Notification latency < 250 ms from bus reception to BLE notification recommended

# 11. Worked Example: AIS Class A Position (PGN 129038)

This is a notification from source address 0x23. The payload is the standard 28-byte PGN 129038 data field.

Byte  0      : 0x23                 Source address
Byte  1      : Message ID / Repeat  (N2K byte 0)
Bytes 2-5    : MMSI                 (uint32 LE)
Bytes 6-9    : Longitude            (int32 LE, 1e-7 deg)
Bytes 10-13  : Latitude             (int32 LE, 1e-7 deg)
Byte  14     : Accuracy/RAIM/Seconds
Bytes 15-16  : COG                  (uint16 LE, 1e-4 rad)
Bytes 17-18  : SOG                  (uint16 LE, 0.01 m/s)
Bytes 19-28  : remaining standard fields
Total frame length is 29 bytes, sent as one notification.

# 12. Compliance Checklist

* Advertised name contains MAPTATTOO; connectable; no pairing or encryption
* MTU exchange supported (247 recommended, at least 80)
* One Notify (+ Read) characteristic per PGN, UUID 8f00<PGN & 0xFFFF>-1a12-4a86-9e26-9f1c9f0e1234
* All six required PGN characteristics present (§7)
* Frame = [source address][full standard N2K payload], one message per notification, no padding
* Fast-packet PGNs fully reassembled before sending
* PGN 65281 link status sent every 5 s
* GATT discoverable within 8 s of connecting
* Notifications re-armed cleanly on every reconnect
* Handles notifications being enabled or disabled at any time during a connection

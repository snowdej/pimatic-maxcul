# MAX! radio protocol: what this plugin sends and what we confirmed

This covers the facts confirmed on real eQ-3 MAX! radiator thermostats (TRVs) in
December 2026. The CUL was an eQ-3 Cube reflashed with culfw, at base address `115587`.
Layouts follow FHEM's `10_MAX.pm` and `14_CUL_MAX.pm`. "Confirmed" means a TRV
acknowledged the packet and its display or behaviour matched.

## Frame
```
Zs <len> <cnt> <flag> <cmd> <src:3> <dst:3> <grp> <payload...>      (hex; len = bytes after len)
```
A received line is `Z...` followed by one RSSI byte. The RSSI in dBm is `(b >= 128 ? (b-256)/2 : b/2) - 74`.

* **flag:**
  * `00` = to one device
  * `04` = to a group (with `grp` set), or a broadcast or time packet
* **cnt:** the message counter. This plugin always sends `01` (see DEVELOPMENT.md); TRVs accept it.
* **culfw setup sent on connect:**
  * `X21` (or `X20`): report received packets
  * `Zr`: MAX! receive mode
  * `Za115587`: culfw then **acknowledges packets addressed to 115587 by itself**. The plugin never sends ACKs.
* **One TCP client at a time.** A culfw on TCP (port 2323) serves one client. Stop pimatic before any other tool connects to the CUL.

## Commands

| cmd | Name | Direction | Payload | Notes |
|---|---|---|---|---|
| `00` | PairPing | TRV → | firmware, type, test, serial (10 ASCII) | dst `000000` = new or factory reset; dst = our address = re-pair |
| `01` | PairPong | → TRV | `00` | Only while pair mode is open (30 s after Discover). The TRV ACKs it |
| `02` | Ack | both | `01` = OK, then for a TRV: flags, valve %, setpoint*2 | anything else is logged as "ACK Error (Invalid command/argument)" |
| `03` | TimeInformation | both | **request:** empty, sent to us. **set:** 5 bytes, flag `04` | See Time below |
| `10` | ConfigWeekProfile | → TRV | `<part><day>` + up to 7 points | **Confirmed**; see Week profile |
| `11` | ConfigTemperatures | → TRV | comfort, eco, max, min, offset, window temp, window time | **Confirmed** |
| `12` | ConfigValve | → TRV | boost, decalc, max valve, valve offset | **Confirmed** |
| `20` | AddLinkPartner | → TRV | partner addr + type | Sent by the config button for each `pairIds` entry |
| `21` | RemoveLinkPartner | → TRV | partner addr + type | **Confirmed**: cleared old Cube partners without a reset |
| `22` | SetGroupId | → TRV | group id | |
| `23` | RemoveGroupId | → TRV | `00` | **Confirmed** (the config button with groupId `00`) |
| `40` | SetTemperature | → TRV | mode<<6 \| temp*2 | **Confirmed** for all modes |
| `60` | ThermostatState | TRV → | flags, valve, setpoint, ... | Broadcast after local changes |
| `F0` | Reset | → TRV | — | Exists in code (`sendFactoryReset`). **Never used**; reset by hand instead |
| `F1` | WakeUp | TRV → | | Sent to stored link partners after a dial change. An unanswered one means a dead partner |

Partner/device types: `1` HeatingThermostat, `2` HeatingThermostatPlus, `3` WallMountedThermostat,
`4` ShutterContact, `5` PushButton (`0` Cube).

### 0x40 SetTemperature
One byte: mode in bits 7-6, temperature*2 in bits 5-0.
* **Modes:**
  * `00` auto. Temperature 0 means "follow the program"; `0x00` is a clean switch to auto.
  * `01` manu
  * `10` temporary (not implemented here; rejected)
  * `11` boost
* **Examples:**
  * manu 22 = `6c`
  * boost = `ec`
  * auto = `00`
  * auto with 25 = `32`. This was the old "Manu" bug: unknown modes became auto.
* **Groups:** with a group id other than `00` the plugin sends `grp=<id>`, flag `04`. Every TRV in that group reacts.

### 0x11 ConfigTemperatures (confirmed)
Seven bytes:
1. comfort*2
2. eco*2
3. max*2
4. min*2
5. (offset+3.5)*2
6. windowOpenTemp*2
7. windowOpenTime/5

Example: comfort 19, eco 13.5, max 30.5, min 4.5, offset -1, window 4.5 for 30 min = `26 1b 3d 09 05 09 06`.
After this, the TRV's sun/moon button shows 19 / 13.5.

### 0x12 ConfigValve (confirmed)
Four bytes:
1. `boostIdx<<5 | valve%/5`. Boost minutes index 0..7 = 0, 5, 10, 15, 20, 25, 30, 60.
2. `decalcDay<<5 | hour`. Days are Sat=0 .. Fri=6.
3. `maxValve*255/100`
4. `valveOffset*255/100`

Example: boost 60 min at 80 %, descaling Sat 12:00 = `f0 0c ff 00`. The display then counts boost down from 60.

### 0x10 Week profile (confirmed)
* **Points:** each point is 2 bytes, `(temp*2)<<9 | minutes/5`, meaning "this temperature until this time".
* **Slots:** a day has 13 slots, and unused slots are `4520` (17 °C until 24:00).
* **Packets:** packet 1 is `0<day>` + slots 1-7; packet 2 (only when there are more than 7 points) is `1<day>` + slots 8-13.
* **Days:** Sat=0 … Fri=6.
* **Confirmed behaviour:**
  * The switch points run on the TRV by itself: 21 at 09:05 and back to 13.5 at 09:15, with nothing sent at those times.
  * A flat day `13.5` is `3720` + padding. Seven such packets "blank" the week.
  * **A factory reset does not blank the program:** it restores eQ-3's default 17/21 (FHEM `$defaultWeekProfile`), comfort/eco 21/17 and boost 5.
  * There is **no read-back.** A TRV can't report its program, links or group.

### Time (0x03)
* **Payload:** 5 bytes.
  1. year-2000
  2. day
  3. hour
  4. `min | (month & 0x0C) << 4`
  5. `sec | (month & 0x03) << 6`
* **Example:** `1a 02 11 d9 1d` = 2026-12-02 17:25:29.
* **TRV clock:** it runs on the time it is sent. The containers here run `TZ=UTC`.
* **A TRV with no time, or whose time request goes unanswered, flashes its antenna.**
* **When the plugin sends time (since `b8168f2`):**
  * every hour
  * on every request addressed to us, from configured devices or not
  * straight after a pairing is ACKed
  * on `transferTimeToDevice`
* **Before `b8168f2`:** requests from devices that weren't in config.json were ignored. A just-moved TRV kept flashing until its config entry was fixed.

### Status flags (Ack / ThermostatState first byte)
| Bit | Meaning |
|---|---|
| `0x03` | mode: 00 auto, 01 manu, 10 temporary, 11 boost |
| `0x08` | DST setting |
| `0x10` | gateway known |
| `0x20` | panel locked |
| `0x40` | **radio error**, i.e. a flashing antenna. **Confirmed:** `0x59` became `0x19` when the flashing stopped (Dining, Basement) |
| `0x80` | battery low |

For example, `01 19 64 31` = OK, manu, valve 100 %, setpoint 24.5.

## Pairing, as seen on the TRV display
1. **Factory reset:** batteries out, hold all three buttons while inserting them, the display shows `rES`, press OK.
2. In pimatic, click Discover devices. Pair mode is open for 30 s (it was 20 s before `54e6ecd`).
3. On the TRV, hold Boost until `LRN` counts down. The TRV sends a PairPing; a reset TRV sends it to `000000`.
4. pimatic answers with a PairPong, and the TRV shows **`AC`**. **Packets sent while it still shows `LRN` are ignored.** Wait for `AC` before sending settings.
5. Then send the time (automatic since `b8168f2`), temperatures, valve config and week profile.

Valve adaptation (`ins` → `ada`) doesn't wipe settings sent before it.

## Link partners and cross-talk
* **What links are:** a Cube setup stores link partners (other TRVs, wall thermostats) and a group in each TRV. A TRV passes changes to its partners peer-to-peer, and wakes them with `F1`.
* **The symptoms:** links left over from an old setup cause cross-talk (one TRV changes another), and constant antenna flashing when the partners no longer exist.
* **The fix, confirmed on 3 TRVs:** `0x21` RemoveLinkPartner for each partner seen in `F1` WakeUps, then `0x23` RemoveGroup. Afterwards a dial turn gives a plain `0x60` broadcast, with no WakeUp, and the antenna stops flashing.

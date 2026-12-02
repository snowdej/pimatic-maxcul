# TRV configuration work: how we got here and how to continue

Branch: `feature/trv-config` (based on `master` 3d1537d). Written 2026-12-02.

This branch adds the things the original plugin never had: sending week programs,
boost and valve settings, and comfort/eco temperatures to MAX! radiator thermostats
(TRVs). It also fixes the mode bug behind the "living room drops to 13.5 °C at 19:30"
problem. Nothing from this branch is deployed yet; production still runs the code
from commit `c2bf5ea`.

## 1. The setup

| Part | Where | Notes |
|---|---|---|
| Production pimatic | Docker container `pimatic` on the host **xm** (x86_64) | Started from `/home/snowdej/docker-compose.yaml`, `network_mode: host` |
| Its plugin code | `snowdej/pimatic-docker`, branch `docker`, `plugins/pimatic-maxcul` | Plain committed files, not a submodule. Copied into `node_modules` **at image build time** |
| Image | `pimatic-docker_pimatic:latest`, linux/amd64, Node 12.22.12, serialport 10.5.0, built 2025-10-03 | id `sha256:67a0230fe771…` |
| CUL | eQ-3 Cube reflashed to `V 1.26.04_nocredits a-culfw CUBe`, TCP at `192.168.220.94:2323` | No 1 % credit budget, never sends `LOVF`. Probably only one TCP client at a time |
| This repo | `snowdej/pimatic-maxcul` fork | Was behind production (no TCP support) until `c2bf5ea` |
| Old npm copy | `F:\pimatic-maxcul` | Untracked copy of `pimatic-maxcul@1.1.1` from the old Pi. Leave alone |
| Local test rig | `F:\pimatic-test` on the Windows PC | See section 5 |

## 2. How we got here

### The symptoms
1. The living room TRV dropped to 13.5 °C at about 19:30 every day.
2. Setting one TRV sometimes seemed to change a second one.

### What the logs showed
The production container logs every raw CUL line (`debug: true`), so the analysis
was done on about 10 months of radio traffic (about 158,000 sends).

* **The 19:30 drop was a rule typo plus a plugin bug.** Rules used
  `set mode … to "Manu"`. `sendDesiredTemperature` only matched lowercase `manu`, so
  the mode bits became `undefined`. `parseInt("undefined…", 2)` is `NaN`, and
  `sprintf('%02x', NaN)` gives `00`, which means **auto**. The wire showed `…112a800000`
  and then `…112a800032` (auto + 25 °C) at 07:45. The TRV then followed the week
  program the old Cube had stored in it: 19.0 °C at 06:00 and 13.5 °C at 19:30. The
  rules were changed to `"manu"` on xm (pimatic-docker `c3ab4aa`), and this branch
  makes the plugin case-insensitive.
* **The TRVs were never factory reset.** The October "reset" PairPings were addressed
  to `115587` (pimatic). A factory-reset TRV pairs to `000000`. So the old week
  programs, link partners and group IDs are still in the TRVs.
* **Cross-talk:** no pimatic transmission ever moved two TRVs. The candidates:
  * The `Desk` device entry uses `112a80`, the **living room TRV's** address, with
    `groupId 09`. Anything sent to Desk reaches the living room TRV, and it gets every
    time-info packet twice.
  * Harry Den (`113740`) has `groupId 01`, so its setpoints go out as group broadcasts
    (flag `04`). No other TRV followed them.
  * Three TRVs still send `F1` WakeUp to old link partners pimatic doesn't know.
    Living `112a80` wakes `0F470F`, Master `113575` wakes `113B91`, and Dining
    `11376d` wakes `0F442A`. Living did this right after a manual dial change. These
    are links stored in the TRVs, so they can pass changes on peer-to-peer.
* **Devices that don't answer:** DressingRoom `113573` (needs batteries), Call for heat
  `0e09e5` (never heard at all), and Harry Den `113740` (no batteries since about May).
  Living `112a80` and Master `113575` ACK reliably.
* **The spare "Desk" TRV is probably `11355d`.** It sent one PairPing to `115587` on
  the day the container was set up (2026-01-29): type HeatingThermostat, serial
  **LEQ1339153**. It hasn't been heard since. Check the serial on the TRV's label.

### What the plugin could and couldn't do before
| Setting | Command | Before this branch |
|---|---|---|
| Comfort/eco/min/max/offset/window | `0x11` | Only via "Transfer config", which also sends group/link commands. No validation: a missing value became 0 °C |
| Week program | `0x10` | Not implemented |
| Boost duration/valve, descaling, max valve, valve offset | `0x12` | Not implemented |
| Remove group / link | `0x23` / `0x21` | Group removal via Transfer config. Link removal existed but was never called |
| Reading settings back | none | Not possible: MAX! has no read-back. pimatic's config is the only record |

## 3. What this branch changes

| Commit | Change |
|---|---|
| `c2bf5ea` | Exact copy of the production plugin from pimatic-docker (TCP CUL support, serialport 10, init fixes). All later commits are on top of what's really running |
| `9fc3dbb` | Modes are case-insensitive. Unknown modes (including the unimplemented `temporary`) are **rejected** instead of silently sent as auto. Switching to auto from pimatic now works (`00`) |
| `d17ffe4` | `test/fake-cul.js`: a fake CUL for offline testing |
| `4930e81` | Week profile (`0x10`) and valve config (`0x12`) sending, with config fields and actions |
| `70cdd55` | Dropped the send-limit warning (the CUL has no credit limit) |
| `920e2db` | `transferTemperaturesToDevice` (`0x11` only, no group/link side effects). `sendConfig` validates its input and returns the ACK promise |
| `6463cb9`, `43ae108` | Flat one-temperature days, and `weekProfile.all` |

### Config, per device in `config.json`
```json
{
  "id": "113740", "name": "Harry Den", "class": "MaxculHeatingThermostat",
  "deviceId": "113740", "groupId": "00",
  "comfyTemp": 19, "ecoTemp": 13.5,
  "boostDuration": 60, "boostValvePosition": 80,
  "decalcificationDay": "Sat", "decalcificationHour": 12,
  "maxValveSetting": 100, "valveOffset": 0,
  "weekProfile": { "all": "13.5", "mon": "13.5,16:00,19,20:00,13.5" }
}
```
* A day is `temp,HH:MM,temp,HH:MM,…,temp`. Each temperature applies until the time
  after it, and the last one runs to 24:00. Times are in 5-minute steps. Temperatures
  are 4.5–30.5 in 0.5 steps. Up to 13 points per day, and up to 7 fit in one packet.
* `"all"` covers every day without its own entry. **`{"all": "13.5"}` neutralises an old
  Cube program.** There's no way to erase a program, but a flat day holds one temperature.
* Omitted fields use defaults: boost 5 min / 80 %, descaling Sat 12:00, comfort 21, eco 17.

### Actions (nothing is ever sent automatically)
| Action | Sends |
|---|---|
| `transferTemperaturesToDevice` | `0x11` comfort, eco, min/max, offset, window-open |
| `transferValveConfigToDevice` | `0x12` boost, descaling, max valve, valve offset |
| `transferWeekProfileToDevice` | `0x10` every configured day, one packet per day (two if more than 7 points) |
| `transferWeekProfileDayToDevice?day=mon` | `0x10` one day |

Call them with `GET /api/device/<id>/<action>` (basic auth). Each day is validated
before anything is sent. Every packet waits for the TRV's ACK (3 s, 3 tries), and the
call fails if it isn't acknowledged. The TRV is often asleep or out of range, so
re-run the action.

### Encoding references
Payload layouts follow FHEM `10_MAX.pm` and `14_CUL_MAX.pm`:
* Week point = `(temp*2) << 9 | minutes/5`, 13 slots per day, unused = `4520`.
  The packet is `0<day>` + slots 1–7, then `1<day>` + slots 8–13. Days run Sat = 0 … Fri = 6.
* ConfigValve = `boostIdx<<5 | valve/5`, `dayIdx<<5 | hour`, `max*255/100`, `offset*255/100`.
* `test/config-test.js` checks against FHEM's `$defaultWeekProfile` and its ConfigValve
  and ConfigTemperatures examples.

## 4. Caveats
* **There's no read-back.** You can't verify a TRV's stored program over the radio.
  Verify by behaviour: put the TRV in auto and watch its reported setpoint change at a
  switch point. The TRV's clock is UTC (pimatic sends time-info and the container runs `TZ=UTC`).
* **Old links and groups are still in the TRVs.** A week program doesn't clear them. Only a
  real factory reset does: batteries out, hold boost while inserting until `rES`, confirm.
  After that the TRV must be paired again, and its config and schedule sent again.
* **The "Desk" entry points at the living room TRV (`112a80`).** Don't use it for tests
  until its `deviceId` is fixed.
* **Pimatic crashes on startup if the TCP CUL refuses the connection.** This is an
  existing bug in the TCP code from pimatic-docker, not fixed here. Use the fake CUL for
  offline runs, not a dead address.
* **Pimatic rewrites `config.json` on shutdown.** Stop it before editing the file by hand.
* `temporary` mode (with an end date) is still not implemented. It is rejected now.
* The auto button in the GUI is still disabled in the view (`ui-disabled`). Auto works
  from rules and the API.

## 5. Local test rig (no radio, no risk)
`F:\pimatic-test` runs the **exact production image**, copied from xm with
`docker save` / `docker load` (checksum verified), with this repo's `.coffee` files mounted
over the plugin. See `test/docker-compose.test.yml`. Its `config.json` is a copy of
production with **all 36 rules off** and `serialPortName: "fakecul:2323"`.

* UI: http://192.168.220.20:8090 (or localhost:8090), same admin login as production.
* `docker logs fakecul` shows every packet pimatic would transmit, decoded.
* Offline unit tests, run inside the image:
  ```
  docker run --rm --network none -v "F:/pimatic-maxcul-1:/plugin" --entrypoint node \
    pimatic-docker_pimatic:latest /plugin/test/config-test.js     # and mode-test.js
  ```
  In Git Bash on Windows, prefix with `MSYS_NO_PATHCONV=1`.

## 6. Deploying to xm: build concern
Getting serialport to build and load in this image took a lot of work: Node 12,
serialport 10's parser move, native compile with `--build-from-source`, copying the
bindings up to pimatic's `node_modules`, and stale `.js` caches. See
`pimatic-docker/DOCKERFILE-TECHNICAL-NOTES.md`. **Rebuilding the image is a risk in
itself.** The Dockerfile runs `npm install` with version ranges, so a rebuild today can
pull different dependencies than the working October 2025 build, even with no code change.

**A rebuild is acceptable only with a rollback point taken just before it.** If the
rebuilt image misbehaves, point the compose file back at `known-good` and recreate the
container; that takes seconds. Layering on top of the known-good image avoids the risk
altogether, so it's the first choice:
1. On xm, **always** take a rollback point first, whichever way you deploy:
   `docker tag pimatic-docker_pimatic:latest pimatic-docker_pimatic:known-good`
   (The October 2025 image is also saved as `F:\pimatic-test\image\pimatic-image-amd64-2026-12-01.tar.gz`
   on the PC, sha256 `105b7b0d…7d8e`.)
2. **Trial without changing the image:** `docker cp` the changed `.coffee` files into
   `/home/pimatic-app/node_modules/pimatic-maxcul/` and restart the container. coffee-cache
   recompiles them on start. Recreating the container from the image undoes it.
3. **Make it permanent with a thin layer.** No `npm install`, no native build:
   ```dockerfile
   FROM pimatic-docker_pimatic:known-good
   COPY max-driver.coffee maxcul.coffee maxcul-device-config-schema.coffee \
        /home/pimatic-app/node_modules/pimatic-maxcul/
   ```
   Tag it as the image the compose file uses, then `docker compose up -d --no-deps pimatic`.
   To roll back, point the compose file at `known-good`.
4. Copy the same files into `pimatic-docker/plugins/pimatic-maxcul` and commit there,
   so the repo matches what runs. Only `max-driver.coffee`, `maxcul.coffee` and
   `maxcul-device-config-schema.coffee` changed. `communication-layer.coffee`,
   `package.json` and the Dockerfile are untouched.
5. Stop pimatic before editing `config.json`, then add the new fields per device.

**If you rebuild instead:** take the `known-good` tag first (step 1). Copy the three files
into `pimatic-docker/plugins/pimatic-maxcul` and rebuild. Then check the build log for
"SerialPort loads successfully", and check the startup log for `CUL FW Version` before
trusting it. If anything is off, go back to `known-good`.

## 7. Next steps

### A. Live radio test on the "Desk" TRV (the next session starts here)
1. Check the serial on the desk TRV's label. **LEQ1339153** means it is `11355d`.
2. Put batteries in. Ask the xm session to look for new source addresses after that time.
   If the TRV stays silent, pair it: start device discovery in pimatic (30 s pairing
   window), then hold the TRV's boost button.
3. In the **local test config** (stop `pimatic-test` first), set Desk to
   `deviceId: "11355d"` and `groupId: "00"`, and give it a test profile with a switch
   point about 10 minutes ahead, in UTC.
4. Test window:
   - on xm: `docker stop pimatic`
   - locally: set `serialPortName` to `192.168.220.94:2323`, start `pimatic-test`, and
     check `CUL FW Version` in its log
   - send `transferTemperaturesToDevice`, `transferValveConfigToDevice` and
     `transferWeekProfileDayToDevice?day=<today>`, and check each is acknowledged
   - `changeModeTo?mode=auto`, then watch the setpoint change at the switch point
5. Restore:
   - stop `pimatic-test`
   - set `serialPortName` back to `fakecul:2323`
   - on xm: `docker start pimatic`

### B. Then
* Deploy to xm as in section 6.
* Production config:
  - fix Desk's `deviceId`
  - set Harry Den's `groupId` to `00` (then send `removeGroup` with Transfer config, or factory reset)
  - add `boostDuration: 60` and comfort/eco values per TRV
  - choose either real schedules or `{"all": "<eco>"}`
* Replace batteries in DressingRoom. Find out whether "Call for heat" `0e09e5` is a real device.
* Consider factory resetting each TRV to clear old links. Then pair, then send config.
* Fix the startup crash when the CUL is unreachable.
* Optional: a "send all settings" action, and GUI buttons for the new actions.

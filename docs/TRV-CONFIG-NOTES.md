# TRV configuration work: how we got here and how to continue

Branch: `feature/trv-config` (based on `master` 3d1537d). Written 2026-12-02.

This branch adds the things the original plugin never had: sending week programs,
boost and valve settings, and comfort/eco temperatures to MAX! radiator thermostats
(TRVs). It also fixes the mode bug behind the "living room drops to 13.5 °C at 19:30"
problem. Nothing from this branch is deployed yet; production still runs the code
from commit `c2bf5ea`.

The README's "What this fork adds" and "Working on it safely" sections summarise the
features and lessons. This file has the detail.

## 0. Current state (end of 2026-12-02)

**Deployed to xm 2026-12-02 18:05 UTC:** image `pimatic-docker_pimatic:trv-test`
(`sha256:2c54a12f…9021`, pimatic-docker `maxcul-trv-config` @ `f0d8210`, plugin @ `650f926`),
retagged `:latest`. Rollback: `known-good` = `sha256:67a0230f…3409`; backups
`config.json.bak-pre-trv-2026-12-02-1805` and `pimatic-database.sqlite.bak-pre-trv-2026-12-02-1805`.
Verified: clean start, CUL connected, a UI setpoint on Living ACKed (18:42), and the 19:06
hourly time ACKed first try by Living, Dining, Master, Basement and Harry Den (RSSI -76 to -84).
DressingRoom `113573` is suspended (removed from config.json, 21:26 UTC). Call for heat `0e09e5` doesn't answer and is kept, because the user may recommission it.
**Device ids now match locations:** the Basement TRV `11355d` is id `BasementRadiator` (it was `Desk`). Use that id in API calls.

The TRVs were fixed **over the radio from the local test rig** (section 5), during short
xm stops, before the deploy. So they already hold their new settings.

| TRV (pimatic name) | Address | Old links / group | Stored in the TRV | xm `config.json` |
|---|---|---|---|---|
| Living Radiator | `112a80` | link 0F470F removed, group removed | comfort 21, eco 13.5, boost 60 min/80 %, week all 13.5 | address OK; new values not recorded yet |
| Master Radiator | `113575` | link 113B91 removed, group removed | 19 / 13.5, boost 60/80, week all 13.5 | as above |
| Dining Radiator | `11376d` | link 0F442A removed, group removed | 19 / 13.5, boost 60/80, week all 13.5 | as above |
| Harry Den | `113740` | factory reset + paired | 19 / 13.5, boost 60/80, week all 13.5 | `groupId` fixed to `00` |
| Basement (id `BasementRadiator`, was `Desk`; ex-spare) | `11355d` | factory reset + paired | 19 / 13.5, boost 60/80, week all 13.5 | `deviceId` fixed (was `112a80`), group `00`, renamed; id renamed 21:26 (`ba2afb2`) |
| DressingRoom | `113573` | **suspended** 2026-12-02: never heard on the radio; which physical TRV it is must be established first | unknown (old Cube program) | entry removed from config.json (saved in pimatic-docker MAXCUL-TRV-DEPLOY-NOTES.md, "Suspended: DressingRoom") |
| Call for heat | `0e09e5` | never heard on the radio | | unchanged |

* No antenna is flashing on the five fixed TRVs (checked on each display).
* The cross-talk route is gone: no config entry shares an address, no TRV is in a group,
  and the dead link partners are removed.
* The 19:30 drop can't come back: no TRV holds the old Cube program any more.
* xm's rules still set `manu` + temperatures as before. They are untouched.
* **Not yet on xm:** this branch's code (new config fields, transfer actions, mode fix,
  pairing fix). Until then, xm can't send schedules or boost settings, and a TRV that is
  reset or replaced can only be set up from the test rig.

## 1. The setup

| Part | Where | Notes |
|---|---|---|
| Production pimatic | Docker container `pimatic` on the host **xm** (x86_64) | Started from `/home/snowdej/docker-compose.yaml`, `network_mode: host` |
| Its plugin code | `snowdej/pimatic-docker`, branch `docker`, `plugins/pimatic-maxcul` | Plain committed files, not a submodule. Copied into `node_modules` **at image build time** |
| Image | `pimatic-docker_pimatic:latest`, linux/amd64, Node 12.22.12, serialport 10.5.0, built 2025-10-03 | id `sha256:67a0230fe771…` |
| CUL | eQ-3 Cube reflashed to `V 1.26.04_nocredits a-culfw CUBe`, TCP at `192.168.220.94:2323` | No 1 % credit budget, never sends `LOVF`. Probably only one TCP client at a time |
| This repo | `snowdej/pimatic-maxcul` fork | Was behind production (no TCP support) until `c2bf5ea` |
| Old npm copy | `F:rchive\pimatic\pimatic-maxcul` | Untracked copy of `pimatic-maxcul@1.1.1` from the old Pi (archived 2026-12-06). Leave alone |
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
* **The spare "Desk" TRV is `11355d`** (serial **LEQ1339153**, confirmed by the user's
  note). It sent one PairPing to `115587` on 2026-01-29 and nothing since. It is now
  fitted to the basement radiator.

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
| `54e6ecd` | Pair mode really stays open 30 s (it closed after 20 s), and re-opening it replaces the old timer |
| `dd8f6df` | `test/cul-listen.js`: holds the CUL, decodes every packet, sends raw `Zs` lines from a file |
| `b8168f2` | Time fixes: the driver answers every time request addressed to us, configured device or not, and sends the time as soon as a pairing is ACKed. New actions `transferTimeToDevice` and `removeLinkPartner`. `test/time-pair-test.js` |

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
| `transferTimeToDevice` | `0x03` current date and time |
| `removeLinkPartner?partnerId=0e09e5&partnerType=WallMountedThermostat` | `0x21` the TRV forgets that partner. `partnerType`: `HeatingThermostat`, `HeatingThermostatPlus`, `WallMountedThermostat`, `ShutterContact`, `PushButton` or `1`-`5`. The TRV can't list its partners, so take the id from WakeUps or the old setup; an unknown id is ACKed and ignored |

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
* **Old links and groups:** a week program doesn't clear them. Two ways do:
  * **by radio, no visit:** RemoveLinkPartner (0x21) for each partner seen in WakeUps, and
    RemoveGroup (0x23, sent by Transfer config when `groupId` is `00`). Used on Living,
    Master, Dining (section 7 A2).
  * **factory reset:** batteries out, hold all three buttons while inserting until `rES`,
    OK. Then pair again, send the time, and send config and schedule again. A reset
    restores eQ-3's 17/21 program, not a blank one. Used on Desk and Harry Den.
* **Time requests from TRVs pimatic doesn't know:** the old code ignored them, so the antenna
  flashed (section 7 A4). Now any request addressed to us is answered. Still add the TRV to
  the config before moving or re-pairing it, so pimatic shows and controls it.
* **After pairing, wait for `AC`** before sending anything; packets sent during `LRN` are ignored.
* **Time is sent** hourly, whenever a TRV asks, straight after a pairing is ACKed, and by
  `transferTimeToDevice`. (The old code only did the first two, and only for known TRVs.)
* **Status bit 0x40 = radio error = flashing antenna.** Visible in the logs (section 7 A4).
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
    pimatic-docker_pimatic:latest /plugin/test/config-test.js     # and mode-test.js, time-pair-test.js
  ```
  In Git Bash on Windows, prefix with `MSYS_NO_PATHCONV=1`.

## 6. Deploying to xm: runbook

### The build concern
Getting serialport to build and load in this image took a lot of work: Node 12,
serialport 10's parser move, native compile with `--build-from-source`, copying the
bindings up to pimatic's `node_modules`, and stale `.js` caches. See
`pimatic-docker/DOCKERFILE-TECHNICAL-NOTES.md`. The Dockerfile runs `npm install` with
version ranges, so a rebuild today can pull different dependencies than the working
October 2025 build, even with no code change.

So: **get a proper rebuild working, proven on the PC first, under a new tag, with a
rollback point taken on xm first.** If the build drifts or fails, fix the build (pin the
versions known-good has, below) rather than patching around it. The thin layer on top
of known-good (step 7) is a last resort only.

**What known-good contains** (checked 2026-12-02, `npm ls` inside the image): Node
12.22.12, npm 6.14.16, serialport 10.5.0, @serialport/bindings-cpp 10.8.0,
@serialport/parser-readline 10.5.0, @serialport/stream 10.5.0, bindings-interface 1.2.2,
node-gyp-build 4.8.4, sqlite3 4.0.9, pimatic-mobile-frontend 0.9.16, pimatic-cron 0.8.8,
binary-parser 1.9.2, bitset 5.2.3, sprintf-js 1.1.3. Pimatic's own dependencies come from
its `package-lock.json`, so they don't drift. The drift risks are the plugin's `^` ranges
(its lock file is deleted in the build) and the unpinned mobile-frontend and cron
installs, whose failure `|| true` hides. Serialport and bindings-cpp are already the
newest in their `^10` ranges, so these should rebuild the same. If they ever don't, pin
the exact versions above in `plugins/pimatic-maxcul/package.json` and the Dockerfile's
`npm install pimatic-mobile-frontend@0.9.16 pimatic-cron@0.8.8`.

**Build on the PC, ship the image to xm** (decided 2026-12-02). The PC builds faster, and xm
then runs the very image that was checked, with no second build that could drift.

**Done 2026-12-02:** `pimatic-docker_pimatic:trv-test`, image id `sha256:2c54a12f2486…`,
built from pimatic-docker branch `maxcul-trv-config` commit `f0d8210` (local, in the
worktree `F:\pimatic-build-test`, **not pushed yet**). Saved as
`F:\pimatic-test\image\pimatic-image-trv-test-amd64-2026-12-02.tar.gz`
(sha256 `e0f28c36…fe5aa8`, in the `.sha256` file next to it). Checks passed:
* all 989 installed `node_modules` packages identical (name, version, path) to the running image
* the three plugin files inside it match this repo's `650f926`
* run as-is against the fake CUL (`F:\pimatic-test\docker-compose.trv-test.yml`): plugin loads,
  no exceptions, every action sends the expected packets

Two build problems found and fixed on the way:
* **Debian 11 left the normal mirrors** (LTS ended Aug 2026): `apt-get install` got 404s. The
  Dockerfile now points apt at `archive.debian.org`. A rebuild on xm would hit this too.
* **`bitset` drifted** to 5.3.0 (production has 5.2.3). The plugin's `package.json` now pins
  all five dependencies to production's versions.
* Building on Windows: check out with `core.autocrlf=false`. A CRLF `docker-entrypoint.sh`
  gives `exec … no such file or directory` at start-up.

### Before starting
* The live radio tests (section 7) have passed, and PR #1 is up to date.
* A PC test build of the exact commit has passed the step 4 checks (see "The build concern").
* Pick a quiet time. pimatic is only down for about a minute during the switch (step 5).

### Step 1: get the code into pimatic-docker (the record of what's in the image)
xm never reads this repo. It builds from its own clone of **`snowdej/pimatic-docker`**,
which holds a plain copy of the plugin in `plugins/pimatic-maxcul`. So the change goes
into that repo, on a branch, and xm pulls it like any other change.

**Recommended: commit from the PC, xm pulls.**
1. On the PC, in `F:\pimatic` (the local clone of pimatic-docker): `git switch docker`,
   `git pull`, then `git switch -c maxcul-trv-config`.
2. Copy the three tested files from this repo into `F:\pimatic\plugins\pimatic-maxcul\`:
   `max-driver.coffee`, `maxcul.coffee`, `maxcul-device-config-schema.coffee`.
3. Commit with the source in the message, for example
   `pimatic-maxcul from snowdej/pimatic-maxcul@<commit>`, then
   `git push -u origin maxcul-trv-config`.
4. On xm, in `/home/snowdej/pimatic-docker`: `git fetch` and `git switch maxcul-trv-config`.
   xm's saved HTTPS credential already pulls and pushes this repo.

Alternatives:
* **xm fetches from this repo.** Works while it's public, or through xm's classic PAT
  with `repo` scope if it's made private:
  ```bash
  git fetch https://github.com/snowdej/pimatic-maxcul feature/trv-config
  for f in max-driver.coffee maxcul.coffee maxcul-device-config-schema.coffee; do
    git show FETCH_HEAD:$f > plugins/pimatic-maxcul/$f
  done
  ```
* **The Samba share** (`\\xm.exit\share`). It's quick, but it isn't recorded until someone
  commits on xm.

**Check what arrived:** run `sha256sum` on the three files on xm and compare with the
tested commit here (`git show <commit>:<file> | sha256sum`). Only these three files may
differ from production. `communication-layer.coffee`, `package.json` and the
Dockerfile stay untouched.

### Step 2: rollback points (nothing changes yet)
First check that `:latest` is really the image the running container uses (it isn't if
someone rebuilt since the container started). These two IDs must match:
```bash
docker inspect pimatic --format '{{.Image}}'
docker image inspect pimatic-docker_pimatic:latest --format '{{.Id}}'
```
If they differ, tag the running one instead: `docker tag <id from the first> pimatic-docker_pimatic:known-good`.
```bash
docker tag pimatic-docker_pimatic:latest pimatic-docker_pimatic:known-good
cd /home/snowdej/pimatic-docker
cp config/config.json config/config.json.bak-$(date +%F)
cp data/pimatic-database.sqlite data/pimatic-database.sqlite.bak-$(date +%F)
```
The October 2025 image is also saved on the PC as
`F:\pimatic-test\image\pimatic-image-amd64-2026-12-01.tar.gz`, sha256 `105b7b0d…7d8e`.
**Don't run `docker image prune -a` on xm for a few weeks:** once no container uses
known-good, prune deletes it. If that happens, copy the tar.gz to xm and
`docker load < pimatic-image-amd64-2026-12-01.tar.gz` (it loads as `:latest`).

### Step 3: get the image onto xm
Shipping the PC-built image (recommended):
1. Copy `pimatic-image-trv-test-amd64-2026-12-02.tar.gz` to `\xm.exit\share`.
2. On xm: `sha256sum` it and compare with the `.sha256` file, then
   `gunzip -c pimatic-image-trv-test-amd64-2026-12-02.tar.gz | docker load`
   (loads as `pimatic-docker_pimatic:trv-test`, id `sha256:2c54a12f2486…`). This doesn't touch
   `:latest` or the running container.

Or build on xm instead:
```bash
cd /home/snowdej/pimatic-docker
docker build -t pimatic-docker_pimatic:trv-test .
```
* Use `docker build` with an explicit tag, **not `docker compose build`**. pimatic-docker's
  compose file has `build: .` with `image: …:latest`, so it would overwrite the image
  the running container uses.
* **If the build fails, stop.** Nothing has changed. Fix the build on the PC (see "The
  build concern") and try again.

### Step 4: check the new image before using it
* The build log shows "✅ SerialPort loads successfully". The Dockerfile fails the build otherwise.
* Dependency drift, compared with known-good:
  ```bash
  for t in known-good trv-test; do
    docker run --rm --network none --entrypoint sh pimatic-docker_pimatic:$t -c \
      'cd /home/pimatic-app && npm ls serialport @serialport/bindings-cpp @serialport/parser-readline 2>/dev/null'
  done
  ```
  If the versions differ, think twice. The layered fallback avoids any drift.
* Node and serialport load:
  ```bash
  docker run --rm --network none --entrypoint node pimatic-docker_pimatic:trv-test -e \
    "console.log(process.version, process.arch); require('/home/pimatic-app/node_modules/serialport'); console.log('ok')"
  ```
* The three files inside the image match step 1's checksums
  (`/home/pimatic-app/node_modules/pimatic-maxcul/`).
* Optional: run it against `test/fake-cul.js` on xm first, as in section 5.

### Step 5: switch over (the only downtime)
```bash
docker stop pimatic          # pimatic writes config.json on shutdown; stop before any edit
docker tag pimatic-docker_pimatic:trv-test pimatic-docker_pimatic:latest
cd /home/snowdej && docker compose up -d --no-deps pimatic
```
The xm compose file (`/home/snowdej/docker-compose.yaml`) stays as it is, because it
already uses `:latest`.

### Step 6: check it's healthy (about 5 minutes)
In `docker logs -f pimatic`, look for:
* `Loading plugin: "pimatic-maxcul"` and no "uncaught exception"
* `serialPort 192.168.220.94:2323 is open!` and `CUL FW Version: V 1.26.04_nocredits…`
* no "No plugin found for device" warnings
* live traffic: Living `112a80` and Master `113575` status reports, and OK-ACKs to the
  time-info round

### Step 7: fallback
* **The new container misbehaves:**
  ```bash
  docker tag pimatic-docker_pimatic:known-good pimatic-docker_pimatic:latest
  cd /home/snowdej && docker compose up -d --no-deps pimatic
  ```
  Restore the `config.json` backup only if it was damaged. Switch xm's pimatic-docker
  checkout back to `docker` (`git switch docker`), so a later rebuild doesn't pick up the
  new code by accident. The TRVs keep whatever settings were sent; the old code ignores
  the new config fields (it logs "not a valid property").
* **Last resort, only if a proper build can't be made to work:** a thin layer on top of
  known-good. No `npm install`, no native build:
  ```dockerfile
  FROM pimatic-docker_pimatic:known-good
  COPY plugins/pimatic-maxcul/max-driver.coffee \
       plugins/pimatic-maxcul/maxcul.coffee \
       plugins/pimatic-maxcul/maxcul-device-config-schema.coffee \
       /home/pimatic-app/node_modules/pimatic-maxcul/
  ```
  Build it from the pimatic-docker folder:
  `docker build -f Dockerfile.layer -t pimatic-docker_pimatic:trv-test .`
  Then repeat steps 4–6.

### Step 8: after it's running
1. Stop pimatic, edit `config.json` so it records what the TRVs already hold (section 0),
   and start it again. Desk's `deviceId` and Harry Den's `groupId` are already fixed.
   For Living, Master, Dining, Harry Den and Basement (id `Desk`) add:
   ```json
   "boostDuration": 60, "weekProfile": { "all": "13.5" }
   ```
   and set `comfyTemp` 21 (Living) / 19 (the others), `ecoTemp` 13.5. (Extra fields are
   safe even on the old code: it logs "not a valid property" and keeps them.)
2. Re-sending is **optional**: the TRVs already hold these values. Do it only for a TRV
   whose values change, one at a time: `transferTemperaturesToDevice`, then
   `transferValveConfigToDevice`, then `transferWeekProfileToDevice`. Check each is
   acknowledged in the log, and re-run any that weren't.
3. Merge PR #1 here, and merge `maxcul-trv-config` into `docker` in pimatic-docker.
   Keep the `:known-good` tag for a few weeks.
4. Later, optionally: make `plugins/pimatic-maxcul` a git submodule of this repo, so the
   two copies can't drift again. The Dockerfile's `COPY . .` would still pick it up.

## 7. Next steps

### A. Live radio test on the "Desk" TRV: passed (2026-12-02)
The spare Desk TRV is `11355d` (serial LEQ1339153; the address was also on the user's
paper note). Test run from the local rig on the real CUL, with xm's pimatic stopped
08:45 UTC until the test finished.

| Step (UTC) | Sent | Result |
|---|---|---|
| ~08:40 factory reset (batteries out, hold all 3 buttons, `rES`, OK) | | display `ins` |
| 08:46:46 pairing (Discover devices + hold Boost until `LRN`) | PairPong | TRV pinged **000000** (so the reset really cleared it), acknowledged |
| 08:48:51 temperatures | `261b3d09070906` | acknowledged; display: sun/moon button gives **19.0 / 13.5** (factory 21 / 17) |
| 08:48:58 valve config | `f00cff00` | acknowledged; boost counts down from **60**, valve **80 %** |
| 08:49:06 Wed profile `13.5,12:00,21,23:00,13.5` | `04 3690 5514 3720...` | acknowledged; auto shows **13.5** |
| 08:49:44 time | `1a0208f12c` | acknowledged |
| manu 22 / auto / boost | `0x6c` / `0x00` / `0xec` | display and ACK status matched each time |

Settings and schedule survived the valve adaptation (`ins` -> `ada`): they were sent while
the TRV still showed `ins` and were all present after fitting it to a radiator.

Findings:
* **Time sync is hourly only.** The plugin sends TimeInformation once an hour from start-up
  (`checkTimeIntervalFired`), not at start-up and not after pairing. A freshly paired TRV
  has no clock for up to an hour. In the test it was sent by hand
  (one-off script in the image calling `generateTimePayload`). Fix: send time after a
  pairing and add a `transferTimeToDevice` action. (Done, see section 3.)
* **`changeModeTo` skips the send if pimatic already thinks the TRV is in that mode**
  (existing behaviour). After a reset pimatic's idea can be wrong; switch via another mode.
* **Flashing antenna.** The other TRVs' antenna icons flash constantly; the freshly reset
  Desk TRV's doesn't. culfw auto-acknowledges packets to 115587 (the plugin sends
  `Za115587`), and status broadcasts go to 000000, so this is not pimatic failing to ACK.
  Most likely the old link partners stored in the other TRVs (0F470F, 113B91, 0F442A)
  never answer. A factory reset + pair + send config should clear both the flashing and
  the cross-talk risk.
* Valve position stays 0 until the TRV has adapted to a valve.
* **Schedule runs on its own.** 08:58 sent Wed `13.5,09:05,21,09:15,13.5`: the display went
  to 21 at 09:05 and back to 13.5 at 09:15, with nothing sent by pimatic at those times.
* **Blanking works.** 09:16:59 sent `{"all": "13.5"}` with `transferWeekProfileToDevice`:
  7 packets (`0<day>3720` + padding), all acknowledged by 09:17:10 (Tue was retried once by
  the send queue). The Desk TRV is left paired, in auto, on a flat 13.5 week.
* **A factory reset does not blank the schedule.** It restores eQ-3's default program
  (17/21, FHEM `$defaultWeekProfile`), comfort/eco 21/17 and boost 5 min. To clear a
  schedule, send `{"all": "<temp>"}` after pairing.

Restored afterwards: Desk in auto; local rig stopped, `serialPortName` back to
`fakecul:2323` (Desk stays `11355d` in the local config).

### A2. Old links removed and settings sent to Living, Master, Dining (2026-12-02)
xm's pimatic stopped 14:02 UTC. A small listener (`listen.js`: holds the CUL, sends
`X21`/`Zr`/`Za115587`, decodes packets) then the local rig.

**Old link partners: removed by radio, no factory reset needed.**
* Baseline: turning Living's dial produced `F1` WakeUp 112a80 -> 0F470F (twice, unanswered);
  its antenna was flashing.
* Sent RemoveLinkPartner (0x21) with partner type 3 (wall thermostat):
  `Zs0e<cnt>0021 115587 <trv> 00 <partner>03`. Acknowledged by all three:
  Living -> 0F470F, Master 113575 -> 113B91, Dining 11376d -> 0F442A.
* After: dial turns produce a normal ThermostatState broadcast and **no WakeUp**; the
  antennas on all three stopped flashing (checked by the user).
* The plugin has no action for this yet (`removePair` exists in max-driver).

**Settings sent with the rig** (all acknowledged; Living's 0x11 needed one resend):
* `transferConfigToDevice` with `groupId: "00"` (sends RemoveGroup 0x23, then 0x11)
* comfort/eco **21/13.5 Living**, **19/13.5 Master and Dining**
* `transferValveConfigToDevice`: boost 60 min, 80 %
* `transferWeekProfileToDevice` with `{"all": "13.5"}`: the Cube's old program is gone
Checked on Living's display: sun/moon 21.0 / 13.5, boost counts down from 60.

These values are in the local test config only. **xm's config.json must get the same values**
(comfyTemp, ecoTemp, groupId "00", boostDuration 60, weekProfile all 13.5) when this is
deployed, so config.json stays the record of what the TRVs hold.

### A3. Harry Den 113740: factory reset, paired, settings sent (2026-12-02)
xm stopped 14:17-14:28 UTC. The user factory reset Harry Den (serial LEQ1338615).
* **Pairing bug found and fixed.** `enablePairMode` closed pair mode after **20 s**
  although the UI says 30, and never cleared old timers. Harry Den's PairPing at 14:20:01
  arrived 25 s after the window opened and was ignored ("pairing is disabled").
  Fixed in `max-driver.coffee`: 30 s, and a restart replaces the old timer.
* Paired 14:21:58. Packets sent while the TRV was still counting down `LRN` got no answer;
  its LRN then timed out. Re-pressing LRN later showed `AC`, and from then it answered.
  **Wait for `AC` (or the end of LRN) before sending settings.**
* Sent, all acknowledged (several after resends: its link is weaker than the others):
  RemoveGroup (was 01), comfort/eco 19/13.5, boost 60 min/80 %, blank week 13.5, time.
* xm's config had Harry Den `groupId: "01"`, so pimatic sent its SetTemperature with group 01
  and flag 04 to a TRV now in no group. Fixed on xm at 14:33 (`"00"`).

### A4. Basement (ex-Desk) 11355d: flashing antenna after the move (2026-12-02)
After being refitted on the basement radiator it re-announced itself (PairPing to 115587,
14:29) and asked for the time (14:31), while xm's config had no device with `11355d`
(Desk still pointed at `112a80`). The plugin ignores requests from unknown devices, so
the request went unanswered and the antenna flashed. Once the entry was corrected,
two temperature changes from the UI were acknowledged, the TRV asked for the time
again (14:44:43), got it, and the antenna stopped flashing. RSSI -77, same as Living.

**The flashing antenna is visible in the logs.** The status flags byte (first payload byte
of a 0x60 ThermostatState or 0x02 Ack after `01`) has bit **0x40** set while the TRV shows
a radio error: `0x59` (manu + error) became `0x19` (manu, no error) on Dining at
14:04 -> 14:06 and on Basement at 14:42 -> 14:44. Worth exposing as a device attribute.
Lesson: correct the config entry **before** moving/re-pairing a TRV, so its first time
request is answered. (Fixed in code since: the driver now answers any time request
addressed to us.)

### B. Open items
**Done before deploying:** time after pairing, time for unknown TRVs,
`transferTimeToDevice` and `removeLinkPartner` (section 3). Tested offline
(`test/time-pair-test.js`) and through pimatic's API on the fake CUL; the 0x21 packet
matches the one that worked on Living, Master and Dining. Not yet tested over the radio.

**Optional:** expose the 0x40 radio-error bit as a device attribute.

**Not code:**
* ~~Deploy to xm~~ done 2026-12-02 18:05 (section 0). ~~Record the values in xm's
  `config.json`~~ done 19:32, committed as pimatic-docker `b8c8955` (backup
  `config.json.bak-pre-step8-2026-12-02-1932`). The new schema writes `weekProfile: {}` on
  devices without one; that's harmless (the action refuses an empty profile).
* Merge `maxcul-trv-config` into `docker` in pimatic-docker, and PR #1 here, after a few
  days of normal running. Keep `known-good` and don't prune images until then.
  Tracked in [pimatic-docker#1](https://github.com/snowdej/pimatic-docker/issues/1) (private).
* DressingRoom `113573`: **on hold.** It's suspended until we know which physical TRV it is (check the label in
  the battery compartment). Restore it under an id that matches its location, then: batteries, a dial turn while
  watching for WakeUps, `removeLinkPartner`, and the settings. Or factory reset and pair.
  Tracked in [pimatic-docker#2](https://github.com/snowdej/pimatic-docker/issues/2) (private).
* Find out whether "Call for heat" `0e09e5` is a real device.
* Harry Den's link is the weakest (RSSI about -84, resends needed). Watch it.

**Later:**
* Fix the startup crash when the CUL is unreachable.
* Sends to TRVs that never answer (DressingRoom, Call for heat) log "Unhandled rejection"
  every hour (existing behaviour, 1261 lines in the old log). Catch it in the hourly time loop.
* The message counter is always `01` (`sendMsg` uses `@msgCount + 1` but never increments
  it). Existing behaviour; TRVs accept it. Low priority.
* A "send all settings" action, and GUI buttons for the new actions.
* The GUI auto button is still disabled in the view.

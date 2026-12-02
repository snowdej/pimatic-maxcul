# Developing, testing and building pimatic-maxcul

The radio protocol is in [PROTOCOL.md](PROTOCOL.md). The history of the December 2026
work and the deploy runbook are in [TRV-CONFIG-NOTES.md](TRV-CONFIG-NOTES.md).

## Where things live

| Repo | Role |
|---|---|
| **snowdej/pimatic-maxcul** (this fork) | **The maintained source of the plugin.** Upstream fbeek/pimatic-maxcul is abandoned, so nothing is sent upstream. All code, tests, protocol docs and the changelog live here |
| snowdej/pimatic-docker (private) | Deployment only: the Dockerfile, a vendored copy in `plugins/pimatic-maxcul`, `config/config.json` and the deploy notes. The vendored copy is **never edited there**. It changes only through a commit that copies files from this repo and names the fork SHA in its message (e.g. `f0d8210`) |

## Tests without the radio
All of these run inside the production image, so they use the same Node 12 and the same modules:
```bash
# in Git Bash on Windows, prefix with MSYS_NO_PATHCONV=1
docker run --rm --network none -v "<repo>:/plugin" -w /home/pimatic-app/node_modules/pimatic-maxcul \
  --entrypoint node pimatic-docker_pimatic:latest /plugin/test/<name>.js
```
* `mode-test.js`: SetTemperature payloads, mode case-insensitivity, rejecting unknown modes
* `config-test.js`: week profile, ConfigValve and ConfigTemperatures encodings, checked against FHEM
* `time-pair-test.js`: time after pairing, time requests to us and to others, and the 0x21 payload

## Test rig with a fake CUL
* **What it runs:** `test/docker-compose.test.yml`, copied to a folder such as `F:\pimatic-test`.
  * `pimatic-test` runs the production image with this repo's `.coffee` files mounted over the plugin.
  * `fakecul` (`test/fake-cul.js`) plays the CUL on TCP 2323. It answers `V`, logs every packet pimatic would send (decoded), and ACKs it.
* **Config:** the rig's `config.json` is a copy of production with **every rule switched off** and `serialPortName: "fakecul:2323"`.
* **To test a finished image as-is,** use a compose file with `image: pimatic-docker_pimatic:<tag>` and no plugin mounts.
* **Calling actions:** `curl http://admin:<pw>@localhost:8090/api/device/<id>/<action>`, then `docker logs fakecul` to see what would have been sent.
* **When reading logs,** use `docker logs --since <container StartedAt>`. An older "@ready" line otherwise makes a not-yet-connected run look ready, and actions return "simulated (not connected)".

## Working on the real CUL from the PC
`test/cul-listen.js` holds the CUL, decodes every packet, and sends raw `Zs...` lines from a polled `cmd.txt`.
* **Only one client can hold the CUL,** so pimatic on xm must be stopped first, with the user's approval. Tell the xm session if the scope changes while it is stopped.
* **Prefer the plugin's actions through pimatic's API** where possible. Since `b8168f2`, removing links and sending time no longer need a separate tool or a stop.

## Building the image (pimatic-docker)
1. **Check out pimatic-docker with Linux line endings:** `git -c core.autocrlf=false worktree add ...`. A CRLF `docker-entrypoint.sh` gives `exec ... no such file or directory`.
2. **Copy the plugin files in** from a commit of this repo: `max-driver.coffee`, `maxcul.coffee` and `maxcul-device-config-schema.coffee`. Commit with the fork SHA in the message.
3. **Build:** `docker build -t pimatic-docker_pimatic:<tag> .`
   * Never use `docker compose build`. pimatic-docker's compose file would overwrite `:latest`, the tag the live container uses.
4. **Fixes already in the Dockerfile and package.json (2026-12-02):**
   * **apt:** Debian 11 (bullseye, the base of `node:12-bullseye`) left the normal mirrors when its LTS ended in Aug 2026. apt is pointed at `archive.debian.org` with `Check-Valid-Until false`.
   * **Plugin dependencies are pinned** to production's versions: binary-parser 1.9.2, bitset 5.2.3, serialport 10.5.0, @serialport/parser-readline 10.5.0, sprintf-js 1.1.3. Unpinned, bitset drifted to 5.3.0.
   * **Still floating:** `pimatic-mobile-frontend` and `pimatic-cron` are installed unpinned, and their failure is hidden by `|| true`. They currently resolve to 0.9.16 and 0.8.8.
5. **Compare with the running image** before shipping. The plugin's `npm ls`, and a list of every `node_modules/**/package.json` name@version, must match the known-good image. They did: 989 of 989.
6. **Ship it:** `docker save <tag> | gzip`, record its sha256, copy to `\\xm.exit\share`, then on xm `gunzip -c ... | docker load`. Don't rebuild on xm; ship the exact image that was tested. The deploy itself is in TRV-CONFIG-NOTES.md §6.

## Bugs

| Fixed | Commit |
|---|---|
| Modes were case-sensitive: `"Manu"` was silently sent as **auto** (the 19:30 drop) | `9fc3dbb` |
| `sendConfig` turned a missing value into 0 °C | `920e2db` |
| Pair mode closed after 20 s while the UI said 30, so a TRV's pairing request was ignored | `54e6ecd` |
| Time requests from devices not in config.json were ignored (flashing antenna) | `b8168f2` |
| No time after pairing (no clock for up to an hour) | `b8168f2` |
| No way to send week profiles, valve config or link removal, or to send temperatures alone | `4930e81`, `920e2db`, `b8168f2` |

**Not fixed:**
* The message counter is always `01`: `sendMsg` uses `@msgCount + 1` but never increments it. TRVs accept it.
* Hourly time sends to devices that never answer (Call for heat 0e09e5 today; DressingRoom 113573 until it was suspended) end in "send but no response!" plus an **Unhandled rejection**. The hourly loop doesn't catch it. This is harmless log noise; production had 1261 such lines.
* pimatic crashes at start-up if a TCP CUL refuses the connection. Use the fake CUL for offline runs, never a dead address.
* `changeModeTo` sends nothing if pimatic already thinks the TRV is in that mode, even when the TRV isn't (after a reset). Change the temperature, or go through another mode.
* `temporary` mode isn't implemented (it is rejected).
* There are no GUI buttons for the new actions, and the GUI's auto button is still disabled.

## What didn't work, or not to do again
* **Don't send to a TRV while it shows `LRN`:** it ignores the packets. Wait for `AC`.
* **Don't assume a factory reset blanks the week:** it restores eQ-3's 17/21 program. Send `{"all": "<temp>"}` afterwards.
* **Don't edit config.json while pimatic runs:** it rewrites the file on shutdown. Stop, edit with a JSON tool, then start.
* **Don't move or re-pair a TRV before its config entry is right.** The time handling no longer depends on this, but control and status do.
* **Don't run a second CUL client** (rig, listener) while xm's pimatic is connected.
* **Don't rebuild on the target, or with `docker compose build`.** Don't prune images while `known-good` may still be needed.
* **Don't use the `F0` reset command** or untested commands on the live TRVs. Reset by hand.
* **Device config keys are records until an action is called.** `weekProfile`, `boostDuration` and the valve fields are sent only by their `transfer…` actions. A restart, a device edit, the hourly timer and the config button never send them. The config button *does* send `pairIds` (adds links), the group, and comfort/eco/min/max/offset/window.

## Open device work (2026-12-02)
* **DressingRoom `113573`:** suspended (removed from config) until the physical TRV is identified. After that: batteries. Then watch for `F1` WakeUps to old partners, `removeLinkPartner` each one, and send its settings. Tracked in pimatic-docker issue #2.
* **Call for heat `0e09e5`:** a boiler control, never heard on the radio. **Kept** because the user may recommission it, so its hourly failures are expected noise. Boiler ideas: pimatic-docker issue #3.

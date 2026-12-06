pimatic-maxcul
=======================

***Width the release of Version 1.1.0 we have dropped Node 4 Support and added compitibility from Nodejs 8 to 10.16,
v12 should Work also but is not tested. If you use an older Version of NodeJs as v8 DO NOT UPDATE.  
It CAN work but is not tested !!!***

Pimatic plugin to control MAX! home heating devices with a Busware CUL868 usb wireless stick.

> **Maintained fork.** Upstream fbeek/pimatic-maxcul is abandoned; this fork is the maintained
> version and changes are not sent upstream. Protocol facts: [docs/PROTOCOL.md](docs/PROTOCOL.md).
> Tests, rig, image build and known bugs: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
>
> **This fork (snowdej/pimatic-maxcul)** is the plugin running in
> [pimatic-docker](https://github.com/snowdej/pimatic-docker): it adds a CUL over TCP
> (e.g. an eQ-3 Cube reflashed with culfw, `"serialPortName": "192.168.x.x:2323"`), week
> profiles, boost/valve settings, link removal and fixes to modes, time sync and pairing.
> See [What this fork adds](#what-this-fork-adds) and
> [Working on it safely](#working-on-it-safely). The full history, radio findings and deploy
> runbook are in [docs/TRV-CONFIG-NOTES.md](docs/TRV-CONFIG-NOTES.md).

## Which repo does what

There are two repos. One holds the plugin's code, the other builds and runs pimatic.

| | [snowdej/pimatic-maxcul](https://github.com/snowdej/pimatic-maxcul) | [snowdej/pimatic-docker](https://github.com/snowdej/pimatic-docker) (private) |
|---|---|---|
| Purpose | Source of the MAX! plugin (TRVs via the CUL). Maintained fork; upstream fbeek is abandoned | What xm runs: Dockerfile, xm's live `config.json`, and a copy of the plugin in `plugins/pimatic-maxcul` |
| Change here | Code, tests, protocol docs (`docs/PROTOCOL.md`, `docs/DEVELOPMENT.md`) | Temperatures, rules, devices (`config.json`), image build, deploy |
| Issues | Disabled | All follow-ups go here |
| Owner | The PC (code, tests, image builds) | xm (live config and deploys, each one confirmed with the user) |
| Local copy | `F:\pimatic-maxcul-1` | `F:\pimatic` (build worktree `F:\pimatic-build-test`) |

```
pimatic-maxcul (code) --copy plugin--> pimatic-docker (image + config) --build image--> xm runs it
```

* A code fix goes into pimatic-maxcul.
* A temperature or rule change goes into pimatic-docker's `config.json`, made by xm.
* To update the plugin on xm, copy its files from pimatic-maxcul into pimatic-docker
  `plugins/pimatic-maxcul` in a commit that names the source SHA. Then build the image on the PC
  and ship it to xm (runbook: `docs/TRV-CONFIG-NOTES.md` §6 in pimatic-maxcul).

Other local folders: `F:\pimatic-test` is the test rig. It uses a fake CUL and never transmits.
Old copies are in `F:\archive\pimatic`.

At the moment the software is at a stable stage but please use it with caution.

If you have questions have look at the Issue and Pull Request area on our Github repository or ask a question in the pimatic forum.

Information
---------

Because of the support ending for pimatic 0.8.x, we only support pimatic > 0.9.x !

Usage
---------

If device discovery is activated in the device section of pimatic,
the maxcul plugin automatically detects incoming pairing messages for 30 seconds and reacts accordingly.
A paired device gets the current time as soon as it acknowledges the pairing.
New paired devices are displayed in the discovery overview.

**Group support:**
All devices support groups. If a group is defined, the command is sent to the device but all devices in the same group react to it.

**Pairing support:**
Devices can be connected to each other. Pairing must be done reciprocally.
To revoke a pairing, call the `removeLinkPartner` action on the device (see below), or factory reset it.

**Fake devices:**
There are two types of fake devices.
- **Fake shutter device:**
  The shutter has a optional refContact parameter.
  You can define here a boolean variable expression.  

- **Fake wall thermostat device:**
  A reference temperature variable "refTemp" (expression) *must*
  be defined in the configuration.

**Config transfer button:**
All devices have a config tranfer button.
The general config but also the group ID and pair IDs are sent to the device using the config tranfer button.
After the configuration is finished, the button can be removed from the gui.
Note that it *adds* every pair ID in `pairIds` and sets (or, with `groupId` "00", removes) the group:
keep `pairIds` empty unless you really want devices to control each other.

What this fork adds
---------

**Heating thermostat config fields** (all optional; nothing is sent until you call an action):

| Field | Meaning | Default |
|---|---|---|
| `weekProfile` | Auto-mode program, one string per day `sat`..`fri`, FHEM format `"17,06:00,21,22:00,17"` (temp until time, temp until time, ..., last temp). `"all"` applies to every day without its own entry. `{"all": "13.5"}` = 13.5 all week (a "blank" program) | none |
| `boostDuration` | Boost minutes: 0, 5, 10, 15, 20, 25, 30 or 60 | 5 |
| `boostValvePosition` | Valve % during boost | 80 |
| `decalcificationDay` / `decalcificationHour` | Weekly descaling run | Sat / 12 |
| `maxValveSetting` / `valveOffset` | Valve limits in % | 100 / 0 |

**Device actions** (`GET /api/device/<id>/<action>` with basic auth, or from rules):

| Action | Sends |
|---|---|
| `transferWeekProfileToDevice` | every configured day of `weekProfile` |
| `transferWeekProfileDayToDevice?day=mon` | one day |
| `transferValveConfigToDevice` | boost, descaling, valve limits |
| `transferTemperaturesToDevice` | comfort, eco, min/max, offset, window-open (without the group/pair side effects of the config button) |
| `transferTimeToDevice` | current date and time |
| `removeLinkPartner?partnerId=0e09e5&partnerType=3` | makes the device forget a partner. `partnerType`: `HeatingThermostat`, `HeatingThermostatPlus`, `WallMountedThermostat`, `ShutterContact`, `PushButton` or 1-5 |

Every value is validated before anything is sent; each packet waits for the device's ACK
(3 tries) and the action fails if it doesn't come. Battery devices sleep, so just retry.

**Behaviour changes**
* Modes are case-insensitive (`"Manu"` works). Unknown modes, including the unimplemented
  `temporary`, are rejected instead of silently being sent as auto.
* Time requests addressed to the CUL are answered even from devices not (yet) in the config,
  and a newly paired device gets the time immediately. Before, such a device kept its
  antenna flashing until the next hourly update reached a configured device.
* Pair mode stays open the full 30 seconds the UI announces.

Example heating thermostat with the new fields:

    {
      "id": "living",
      "class": "MaxculHeatingThermostat",
      "name": "Living Radiator",
      "deviceId": "112a80",
      "groupId": "00",
      "pairIds": [],
      "comfyTemp": 21,
      "ecoTemp": 13.5,
      "boostDuration": 60,
      "weekProfile": { "all": "13.5" }
    }

Working on it safely
---------

Lessons from getting this onto a live heating system without breaking it:

* **The radio has no read-back.** You can't ask a TRV what program, links or group it
  holds. Check by behaviour (display, switch points, status reports) and keep
  `config.json` recording what was sent.
* **Old Cube setups leave links, groups and programs in the TRVs.** A TRV with an old link
  partner or group also changes when its partners change (cross-talk), and its old week
  program runs in auto mode. Remove links with `removeLinkPartner`, groups with groupId
  `"00"` + the config button, and send a week profile. A factory reset clears links and
  groups but restores eQ-3's 17/21 program, not a blank one.
* **A flashing antenna is a radio error**, visible as bit `0x40` in the status flags byte of
  a status or ACK packet. Usually the TRV is waiting for a time update or a lost partner.
* **After pairing, wait until the display shows `AC`** before sending anything; packets sent
  during `LRN` are ignored.
* **Put a device in `config.json` before moving or re-pairing it.** Stop pimatic before
  editing `config.json` by hand: it rewrites the file on shutdown.
* **Test without the radio first.** `test/fake-cul.js` with `test/docker-compose.test.yml`
  runs the real image against a fake CUL that logs every packet. `test/*-test.js` are
  offline encoder tests, and `test/cul-listen.js` watches and sends raw packets on a
  real CUL (only one client can hold a TCP CUL, so stop pimatic first).
* **Build once, ship the image.** Build on a fast machine and `docker save` / `docker load`
  the exact image you tested, rather than rebuilding on the target. Compare the
  installed `node_modules` with the running image. Pin dependency versions, because `^`
  ranges drift. Debian 11 images must use `archive.debian.org`. On Windows, check out with
  `core.autocrlf=false`, or the entrypoint script fails to start.
* **Keep a rollback.** Tag the running image `known-good` (after checking it really is the
  running one), back up `config.json` and the database, and don't prune images until
  the new one has run for a few days.

---------------

Example plugin configuration

    {
      "plugin": "maxcul",
      "serialPortName": "/dev/ttyACM0",
      "homebaseAddress": "123456",
      "baudrate": 9600
    }

---------------

Example device configuration shutter contact

    {
      "id": "shutter-1",
      "class": "MaxculShutterContact",
      "name": "Shutter Contact 1",
      "deviceId": "020BFF",
      "groupId": "02",
      "pairIds": [
         {
           "pairId": "0D0CF6",
           "type": "HeatingThermostat"
         },
         {
           "pairId": "178ab2",
           "type": "WallMountedThermostat"
         }
       ]
    }

---------------

Example device configuration fake shutter contact

    {
      "id": "fake-shutter-2",
      "name": "Fake shutter contact 2",
      "class": "MaxculFakeShutterContact",
      "deviceId": "232323",
      "groupId": "02",
      "pairIds": [
        {
          "pairId": "0D0CF6",
          "type": "HeatingThermostat"
        },
        {
          "pairId": "178ab2",
          "type": "WallMountedThermostat"
        }
      ],
      "refContact": "$contact-kitchen-door.contact"
    }

"$contact-kitchen-door.contact" is for example a HomeduinoRFContactSensor.

---------------

Example device configuration push button

    {
      "id": "button-1",
      "class": "MaxculPushButton",
      "name": "Push Button 1",
      "deviceId": "03f92a",
      "groupId": "03",
      "pairIds": []      
    }

---------------

Example device configuration wall thermostat

    {
      "id": "wallthermostat-01",
      "class": "MaxculWallThermostat",
      "name": "WallThermostat 1",
      "deviceId": "178ab2",
      "groupId": "02",
      "guiShowModeControl": true,
      "guiShowPresetControl": true,
      "guiShowTemperatureInput": true,
      "guiShowMeasuredTemperature": true,
      "guiShowBatteryState": true,
      "guiShowConfigButton": true,
      "ecoTemp": 17,
      "comfyTemp": 20,
      "minimumTemperature": 4.5,
      "maximumTemperature": 30.5,
      "measurementOffset": 0,
      "windowOpenTime": 60,
      "windowOpenTemperature": 4.5,
      "pairIds": [
        {
          "pairId": "232323",
          "type": "ShutterContact"
        },
        {
          "pairId": "0D0CF6",
          "type": "HeatingThermostat"
        }
      ]
    }

---------------

Example device configuration fake wall thermostat

    {
      "id": "fakewallthermostat-02",
      "class": "MaxculFakeWallThermostat",
      "name": "FakeWallThermostat 2",
      "deviceId": "343434",
      "groupId": "02",
      "guiShowModeControl": true,
      "guiShowPresetControl": true,
      "guiShowTemperatureInput": true,
      "guiShowMeasuredTemperature": true,
      "guiShowBatteryState": true,
      "guiShowConfigButton": true,
      "ecoTemp": 17,
      "comfyTemp": 20,
      "refTemp": "$tempsensor.temperature",
      "minimumTemperature": 4.5,
      "maximumTemperature": 30.5,
      "measurementOffset": 0,
      "windowOpenTime": 60,
      "windowOpenTemperature": 4.5,
      "pairIds": [
        {
          "pairId": "232323",
          "type": "ShutterContact"
        },
        {
          "pairId": "0D0CF6",
          "type": "HeatingThermostat"
        }
      ]
    }

"$tempsensor.temperature" is for example a room temperature variable.

---------------

Example device configuration heating thermostat

    {
      "id": "heatingthermostat-01",
      "class": "MaxculHeatingThermostat",
      "name": "Thermostat 1",
      "deviceId": "0D0CF6",
      "groupId": "02",
      "guiShowModeControl": true,
      "guiShowPresetControl": true,
      "guiShowTemperatureInput": true,
      "guiShowMeasuredTemperature": true,
      "guiShowBatteryState": true,
      "guiShowConfigButton": true,
      "guiShowValvePosition": true,
      "ecoTemp": 17,
      "comfyTemp": 20,
      "minimumTemperature": 4.5,
      "maximumTemperature": 30.5,
      "measurementOffset": 0,
      "windowOpenTime": 60,
      "windowOpenTemperature": 4.5,
      "pairIds": [
        {
          "pairId": "232323",
          "type": "ShutterContact"
        },
        {
          "pairId": "178ab2",
          "type": "WallMountedThermostat"
        }
      ],
    }

---------------


### Sponsoring

Do you like this plugin? Then please consider a donation to support the development.

<span class="badge-paypal"><a href="https://www.paypal.com/cgi-bin/webscr?cmd=_s-xclick&hosted_button_id=ZSZE2U9Z6J26U" title="Donate to this project using Paypal"><img src="https://img.shields.io/badge/paypal-donate-yellow.svg" alt="PayPal Donate Button" /></a></span>

Changelog
---------------

* v0.1.0

    This first Version enables the user to receive messages from the MAX! devices. It receives the
messages, decodes them and prints them to the console or log as debugging information.

* v0.2.0

    This version enables you to pair the max shutter contacts with the pimatic system and use them as
sensor. Also you can pair the heating thermostats so that they can get the time informations from the
pimatic system and set the mode (auto/boost/manuel) and switch between the comfy and eco temperature.

* v0.2.5

    This Version enables the user to use the thermostat heating elements. You can now set the desired temperature, the mode, show the battery state and the measured temperature in the pimatic frontend.

* v0.2.9

    Now you can disable or enable the pair feature. So you can lock your system against foreign devices.

* v0.3.0

    There is now an "off"-Button so that we can set the heating thermostat to off with one click. Also there is now a better input checking for the temperature input with an info message if the input is out of range. The input must be between 4.5 (off) and 30.5 (full on).

* v0.3.1

    Fixed a bug which prevents the shutter contacts from updating.

* v0.4.0

    You can now define some default values for each heating thermostat that can be written wirelessly to the device itself. So you can set a min and max temperature in the device. If this is set, a user can only set a value between these values if he is setting the temperature physically on the device itself. You can set this value in the device config and enable a transmit button in the frontend. If this is clicked the data where transferred to the device. Also this version fixed a bug which sets the shutter contact to a wrong value.

* v0.4.1

    Fixed a wrong type for an initial variable value.

* v0.5.0

    Added rewritten communication layer with retransmit, timeout and promise support for a better reliability. Also cleaned up the code.
    Disabled the "auto" mode button, because there is no support to config this mode at the moment.

* v0.5.1

    Added Missing Class file.

* v0.5.2

    Removed the HiPack dependency, this npm package is no longer developed and so we need to remove it for the further development of the pimatic 0.9 compatibility.
    We also changed the serial port timeouts and logging levels for a better user experience.

* v0.9.0

    First Version with pimatic 0.9 support. This Version is not compatible with 0.8 anymore because we raised the version of the node-serialport module, version 0.8 users use
    maxcul v0.5.2 please instead.

* v0.9.1

    Added debug flag to give the user the possibility to enable debugging messages. Also we hardened the plugin against crashes if there is problem with the serialport.

* v0.9.2

    Smaller Bugfixes and optimizations.

* v0.9.3

    Added a RSSI reporting of received pakages to the debugging messages to check the wireless connection quality. Also smaller bugfixes and optimizations.

* v0.9.4

    Added EcoButton support. Special THANKS to w3stbam for implementing this feature.

* v0.9.5

    Added support for displaying the valve position in the frontend. Also fixed a bug with the battery states of the heating thermostats. Special THANKS to treban for supporting this features.

* v0.9.6

    Major Bugfixes

* v0.9.7

    removed some typos (Rootie)

* v0.9.8

    Added LOVF handling (Rootie)

* v1.0.0

    Big Thanks to Treban for implementing device discovery, WallThermostat / Fake Wall-Thermostat Support, Fake Shutter-Device, support for pairing devices to each other, support for groupIds and fixing #22 and #12

* v1.0.1

    Updated Bitset module to fix Issue #31

* v1.0.2

    Fixed wrong module name. THX to mwittig for reporting an fixing.

* v1.0.3
  
    Fixed broken function call #33

* v1.0.4

    Fixed a bug in the mode handling #34 and added a default value for the battery state of the shutter contact

* v1.0.5

    Cleanup

* v1.0.6

    Fixed #36 by making the Wall-Thermostat WindowOpenTemperature configurable

* v1.0.7
   
   Little optimizations.

* v1.1.0

   Added support for NodeJs 8 and 10, v12 should also work
   Also added some optimizations in the communaction layer for the serial port / cul communication

* v1.1.1

   Added fix from Treban for the connection problems on newer Raspian version.

* snowdej fork (2026-12)

   CUL over TCP; week profiles, boost/valve config and per-device actions; removeLinkPartner
   and transferTimeToDevice; case-insensitive modes; time sent after pairing and to unknown
   devices; 30 s pair mode; offline tests and a fake CUL. Deployed on pimatic-docker.
	
THX for development Support:
-------
* Rootie
* Treban
* Mwittig

THX for donations:
-------
* L. Bellwald

ToDo
-------
* CUL Credit System support to respect the ISM Band 1% Rules
* `temporary` mode (until a date) is not implemented
* Pimatic crashes at start-up if a TCP CUL refuses the connection
* Hourly time updates to devices that never answer log "Unhandled rejection"
* The outgoing message counter is always 01
* GUI buttons for the new actions

// Offline check of the week profile (0x10) and valve config (0x12) encoders.
// Expected values come from FHEM's 10_MAX.pm ($defaultWeekProfile and its
// ConfigValve packing). Run inside the pimatic image:
//   docker run --rm --network none -v <repo>:/plugin --entrypoint node \
//     pimatic-docker_pimatic:latest /plugin/test/config-test.js
require('/home/pimatic-app/node_modules/coffee-script/register');
const Module = require('module');
const path = require('path');
const pluginDir = '/home/pimatic-app/node_modules/pimatic-maxcul';
const origResolve = Module._resolveFilename;
Module._resolveFilename = function (req, parent, ...rest) {
  try { return origResolve.call(this, req, parent, ...rest); }
  catch (e) { return origResolve.call(this, path.join(pluginDir, 'node_modules', req), parent, ...rest); }
};
const appRequire = (m) => require('/home/pimatic-app/node_modules/' + m);
const env = { require: appRequire, logger: { debug(){}, info(){}, warn(){}, error(){} } };
const MaxDriver = require('/plugin/max-driver.coffee')(env);
const d = MaxDriver.prototype;

let fail = 0;
const check = (name, got, want) => {
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (!ok) fail++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : `\n     got  ${JSON.stringify(got)}\n     want ${JSON.stringify(want)}`}`);
};
const throws = (name, fn) => {
  try { fn(); fail++; console.log(`FAIL ${name} (no error)`); }
  catch (e) { console.log(`ok   ${name} -> ${e.message}`); }
};
const day = (idx, text) => d.encodeWeekProfileDay(idx, d.parseWeekProfileDay(text));

// FHEM $defaultWeekProfile, day 0 (Sat) and day 2 (Mon), first 7 slots
const fhemDefault = '444855084520452045204520452045204520452045204520452044485508452045204520452045204520452045204520452045204448546c44cc55144520452045204520452045204520452045204448546c44cc55144520452045204520452045204520452045204448546c44cc55144520452045204520452045204520452045204448546c44cc55144520452045204520452045204520452045204448546c44cc5514452045204520452045204520452045204520';
check('Sat default 17-06:00-21-22:00-17', day(0, '17,06:00,21,22:00,17'), ['00' + fhemDefault.substr(0, 28)]);
check('Mon default (4 changes)', day(2, '17,06:00,21,09:00,17,17:00,21,23:00,17'), ['02' + fhemDefault.substr(2 * 52, 28)]);
check('FHEM example 10 until 06:00', day(2, '10,06:00,17'), ['02' + '2848' + '4520'.repeat(6)]);
check('spaces and 4.5/30.5', day(1, ' 4.5, 07:30 , 30.5 '), ['01' + '125a' + '7b20' + '4520'.repeat(5)]);
const thirteen = Array.from({ length: 12 }, (_, i) => `${17 + (i % 2) * 4},${String(i + 8).padStart(2, '0')}:00`).join(',') + ',17';
const p13 = day(6, thirteen);
check('13 points -> 2 packets', [p13.length, p13[0].substr(0, 2), p13[1].substr(0, 2), p13[0].length, p13[1].length], [2, '06', '16', 2 + 28, 2 + 24]);
check('flat day "13.5" (13.5 all day)', day(4, '13.5'), ['04' + ((27 << 9) | 288).toString(16) + '4520'.repeat(6)]);
check('7 points -> 1 packet', day(3, '17,06:00,21,08:00,17,12:00,21,13:00,17,17:00,21,22:00,17').length, 1);
check('8 points -> 2 packets', day(3, '17,06:00,21,08:00,17,12:00,21,13:00,17,17:00,21,22:00,18,23:00,17').length, 2);

throws('ends with a time', () => d.parseWeekProfileDay('17,06:00'));
throws('time not 5-minute step', () => d.parseWeekProfileDay('17,06:03,21'));
throws('times going backwards', () => d.parseWeekProfileDay('17,09:00,21,06:00,17'));
throws('temperature 31', () => d.parseWeekProfileDay('31,06:00,17'));
throws('temperature 20.3', () => d.parseWeekProfileDay('20.3,06:00,17'));
throws('14 points', () => d.parseWeekProfileDay(Array.from({ length: 13 }, (_, i) => `17,${String(i + 6).padStart(2, '0')}:00`).join(',') + ',17'));
throws('empty', () => d.parseWeekProfileDay(''));

const valve = (o) => d.encodeConfigValve(Object.assign({ boostDuration: 5, boostValvePosition: 80, decalcificationDay: 'Sat', decalcificationHour: 12, maxValveSetting: 100, valveOffset: 0 }, o));
check('valve defaults (FHEM 300cff00)', valve({}), '300cff00');
check('boost 30 min (FHEM d00cff00)', valve({ boostDuration: 30 }), 'd00cff00');
check('boost 60 min 100%, Mon 03:00', valve({ boostDuration: 60, boostValvePosition: 100, decalcificationDay: 'mon', decalcificationHour: 3 }), 'f443ff00');
check('max valve 50, offset 10', valve({ maxValveSetting: 50, valveOffset: 10 }), '300c7f19');
throws('boost 45 min', () => valve({ boostDuration: 45 }));
throws('valve 120 %', () => valve({ boostValvePosition: 120 }));
throws('decalc day Xyz', () => valve({ decalcificationDay: 'Xyz' }));
throws('decalc hour 24', () => valve({ decalcificationHour: 24 }));

// ConfigTemperatures (0x11). sendConfig(dest, comfort, eco, min, max, offset, windowOpenTime, windowOpenTemp)
(async () => {
  const fake = { baseAddress: '115587', sendMsg: (...a) => Promise.resolve(a) };
  const temps = (...v) => d.sendConfig.call(fake, '113740', ...v, 'HeatingThermostat').then((a) => `${a[0]}:${a[3]}`, (e) => `REJECT ${e}`);
  check('temperatures FHEM defaults (2a223d09071803)', await temps(21, 17, 4.5, 30.5, 0, 15, 12), '11:2a223d09071803');
  check('temperatures 19/13.5, offset -1, window 4.5 for 30', await temps(19, 13.5, 4.5, 30.5, -1, 30, 4.5), '11:261b3d09050906');
  for (const [name, args] of [['missing eco', [19, undefined, 4.5, 30.5, 0, 30, 4.5]], ['comfort 31', [31, 17, 4.5, 30.5, 0, 30, 4.5]], ['offset 4', [19, 17, 4.5, 30.5, 4, 30, 4.5]]]) {
    const r = await temps(...args);
    const ok = r.startsWith('REJECT'); if (!ok) fail++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${name} -> ${r}`);
  }
  console.log(fail ? `${fail} FAILED` : 'all passed');
  process.exit(fail ? 1 : 0);
})();

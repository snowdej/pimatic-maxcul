// Offline check of sendDesiredTemperature payloads. Run inside the pimatic image:
//   docker run --rm --network none -v <repo>:/plugin -w /home/pimatic-app/node_modules/pimatic-maxcul \
//     --entrypoint node pimatic-docker_pimatic:latest /plugin/test/mode-test.js
require('/home/pimatic-app/node_modules/coffee-script/register');
const Module = require('module');
const path = require('path');
const pluginDir = '/home/pimatic-app/node_modules/pimatic-maxcul';
// resolve plugin deps (sprintf-js, bitset, ...) from the installed plugin folder
const origResolve = Module._resolveFilename;
Module._resolveFilename = function (req, parent, ...rest) {
  try { return origResolve.call(this, req, parent, ...rest); }
  catch (e) { return origResolve.call(this, path.join(pluginDir, 'node_modules', req), parent, ...rest); }
};
const appRequire = (m) => require('/home/pimatic-app/node_modules/' + m);
const env = { require: appRequire, logger: { debug(){}, info(){}, warn(){}, error(){} } };
const MaxDriver = require('/plugin/max-driver.coffee')(env);
const send = MaxDriver.prototype.sendDesiredTemperature;
const fake = { baseAddress: '115587', sendMsg: (...a) => Promise.resolve(a) };

const cases = [
  ['manu', 25, '72'], ['Manu', 25, '72'], ['MANU', 19.5, '67'],
  ['auto', 25, '32'], ['auto', null, '00'], ['Auto', undefined, '00'],
  ['boost', 20, 'e8'], ['manu', 3, '49'], ['manu', 40, '7d'],
  ['temporary', 20, 'REJECT'], ['eco', 20, 'REJECT'], ['manu', null, 'REJECT'],
];
let fail = 0;
(async () => {
  for (const [mode, t, want] of cases) {
    let got;
    try { const a = await send.call(fake, '112a80', t, mode, '00', 'HeatingThermostat'); got = a[3]; }
    catch (e) { got = 'REJECT'; }
    const ok = got === want; if (!ok) fail++;
    console.log(`${ok ? 'ok  ' : 'FAIL'} ${mode} ${t} -> ${got} (want ${want})`);
  }
  // group send keeps flag 04
  const g = await send.call(fake, '113740', 14.5, 'manu', '01', 'HeatingThermostat');
  const gok = g[3] === '5d' && g[4] === '01' && g[5] === '04'; if (!gok) fail++;
  console.log(`${gok ? 'ok  ' : 'FAIL'} group 01 -> payload ${g[3]} grp ${g[4]} flag ${g[5]}`);
  console.log(fail ? `${fail} FAILED` : 'all passed');
  process.exit(fail ? 1 : 0);
})();

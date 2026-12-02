// Offline check: time is sent after pairing, and time requests addressed to us
// are answered by the driver. Run inside the pimatic image:
//   docker run --rm --network none -v <repo>:/plugin --entrypoint node \
//     pimatic-docker_pimatic:latest /plugin/test/time-pair-test.js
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
const { EventEmitter } = require('events');

let fail = 0;
const check = (name, got, want) => {
  const ok = JSON.stringify(got) === JSON.stringify(want);
  if (!ok) fail++;
  console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${ok ? '' : `\n     got  ${JSON.stringify(got)}\n     want ${JSON.stringify(want)}`}`);
};

// A driver without a CUL: sendMsg records cmd/dest/flag; ackPong decides if the PairPong is ACKed.
const makeDriver = (ackPong = true) => {
  const drv = Object.create(MaxDriver.prototype);
  EventEmitter.call(drv);
  drv.baseAddress = '115587';
  drv.sent = [];
  drv.sendMsg = (cmd, src, dest, payload, grp, flag) => {
    drv.sent.push(`${cmd}>${dest}/${flag}`);
    return (cmd === '01' && !ackPong) ? Promise.reject('no ACK') : Promise.resolve(true);
  };
  return drv;
};
const tick = () => new Promise((r) => setTimeout(r, 20));
const feed = (drv, raw) => drv.handleIncommingMessage(raw + 'E8'); // + RSSI byte
// PairPing: firmware 10, type 01, test 00, serial number in ASCII
const pairPing = (src, dest, serial) => {
  const body = '0004' + '00' + src + dest + '00' + '100100' + Buffer.from(serial).toString('hex');
  return 'Z' + (body.length / 2).toString(16).padStart(2, '0') + body;
};

(async () => {
  // PairPing from a reset TRV (dest 000000), firmware 10, type 01, test 00
  let drv = makeDriver(); let newDev = null;
  drv.on('NewDevice', (d) => { newDev = d; });
  drv.enablePairMode(1);
  feed(drv, pairPing('113740', '000000', 'LEQ1338615'));
  await tick();
  check('new pairing: PairPong then time', drv.sent, ['01>113740/00', '03>113740/04']);
  check('new pairing: NewDevice emitted', newDev, '113740');

  // Re-pair (PairPing addressed to us)
  drv = makeDriver(); drv.enablePairMode(1);
  feed(drv, pairPing('11355d', '115587', 'LEQ1339153'));
  await tick();
  check('re-pair: PairPong then time', drv.sent, ['01>11355d/00', '03>11355d/04']);

  // PairPong not ACKed -> no time
  drv = makeDriver(false); drv.enablePairMode(1);
  feed(drv, pairPing('113740', '000000', 'LEQ1338615'));
  await tick();
  check('PairPong not ACKed: no time sent', drv.sent, ['01>113740/00']);

  // Pair mode off -> nothing
  drv = makeDriver();
  feed(drv, pairPing('113740', '000000', 'LEQ1338615'));
  await tick();
  check('pair mode off: nothing sent', drv.sent, []);

  // Time request addressed to us, from a device pimatic doesn't know
  drv = makeDriver(); let ev = null;
  drv.on('deviceRequestTimeInformation', (d, forMe) => { ev = [d, forMe]; });
  feed(drv, 'Z0A01040311355d11558700');
  await tick();
  check('time request to us: answered by driver', drv.sent, ['03>11355d/04']);
  check('time request to us: event says forMe', ev, ['11355d', true]);

  // Time request to another address (e.g. the old Cube): driver stays quiet
  drv = makeDriver(); ev = null;
  drv.on('deviceRequestTimeInformation', (d, forMe) => { ev = [d, forMe]; });
  feed(drv, 'Z0A01040311355d0e123400');
  await tick();
  check('time request elsewhere: driver sends nothing', drv.sent, []);
  check('time request elsewhere: event says not forMe', ev, ['11355d', false]);

  // RemoveLinkPartner payload
  drv = makeDriver(); let args = null;
  drv.sendMsg = (...a) => { args = a; return Promise.resolve(true); };
  await drv.removePair('112a80', '0e09e5', 'WallMountedThermostat', 'HeatingThermostat');
  check('removePair 0e09e5 wall thermostat', [args[0], args[2], args[3], args[4], args[5]], ['21', '112a80', '0e09e503', '00', '00']);

  console.log(fail ? `${fail} FAILED` : 'all passed');
  process.exit(fail ? 1 : 0);
})();

// Usage (stop every other CUL client first):
//   docker run --rm -v <dir with cmd.txt>:/t -v <repo>/test:/x --entrypoint node pimatic-docker_pimatic:latest /x/cul-listen.js <host> <port>
// Hold the CUL, log every MAX! packet decoded, auto-ACK as 115587 (culfw Za),
// and send any Zs lines written to /t/cmd.txt (file is deleted after sending).
const net = require('net'), fs = require('fs');
const [host, port] = process.argv.slice(2);
const names = { '00':'PairPing','01':'PairPong','02':'Ack','03':'TimeInfo','10':'WeekProfile','11':'ConfigTemps','12':'ConfigValve','20':'AddLink','21':'RemoveLink','22':'SetGroup','23':'RemoveGroup','40':'SetTemp','42':'WallTemp','60':'ThermostatState','70':'WallState','F0':'Reset','F1':'WakeUp' };
const ts = () => new Date().toISOString().substr(11, 12);
const s = net.connect(+port, host, () => {
  console.log(ts(), 'connected');
  ['V', 'X21', 'Zr', 'Za115587'].forEach((c, i) => setTimeout(() => s.write(c + '\n'), 300 * i));
});
let buf = '';
s.on('data', (d) => {
  buf += d; const lines = buf.split('\n'); buf = lines.pop();
  for (let l of lines) {
    l = l.trim(); if (!l) continue;
    if (l[0] === 'Z' && l.length >= 22) {
      const cmd = l.substr(7, 2).toUpperCase();
      console.log(ts(), `${(names[cmd] || cmd).padEnd(15)} ${l.substr(9, 6)} -> ${l.substr(15, 6)} grp=${l.substr(21, 2)} flag=${l.substr(5, 2)} payload=${l.substr(23, l.length - 25)}  (${l})`);
    } else console.log(ts(), 'CUL:', l);
  }
});
s.on('close', () => { console.log(ts(), 'closed'); process.exit(0); });
setInterval(() => {
  try { const c = fs.readFileSync('/t/cmd.txt', 'utf8'); fs.unlinkSync('/t/cmd.txt');
    for (const line of c.split('\n').map((x) => x.trim()).filter(Boolean)) { console.log(ts(), 'SEND', line); s.write(line + '\n'); }
  } catch (e) {}
}, 500);

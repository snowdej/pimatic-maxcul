// Fake CUL for offline testing: a TCP server that behaves enough like a culfw
// CUL for pimatic-maxcul to start, and logs every line pimatic writes to it.
// Nothing is sent over the radio.
//
//   node test/fake-cul.js [port]        (default 2323)
//
// Point the plugin's serialPortName at <host>:<port>.
// For each "Zs" send, it replies with an OK ACK from the destination device,
// so the plugin's send queue moves on as if the TRV had answered.
const net = require('net');
const port = parseInt(process.argv[2] || '2323', 10);

const ts = () => new Date().toISOString().substr(11, 12);

function decode(hex) {
  // len cnt flag cmd src(3) dst(3) grp payload
  const b = hex.toLowerCase();
  return {
    cnt: b.substr(2, 2), flag: b.substr(4, 2), cmd: b.substr(6, 2),
    src: b.substr(8, 6), dst: b.substr(14, 6), grp: b.substr(20, 2),
    payload: b.substr(22),
  };
}

net.createServer((sock) => {
  console.log(`${ts()} client connected ${sock.remoteAddress}`);
  let buf = '';
  sock.setEncoding('ascii');
  sock.on('data', (chunk) => {
    buf += chunk;
    let i;
    while ((i = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, i).replace(/\r/g, '');
      buf = buf.slice(i + 1);
      if (!line) continue;
      if (line === 'V') {
        console.log(`${ts()} <- V (version query)`);
        sock.write('V 1.26.04 a-culfw Build: fake CUBe\r\n');
      } else if (line.startsWith('Zs')) {
        const p = decode(line.slice(2));
        console.log(`${ts()} <- SEND cmd=${p.cmd} flag=${p.flag} src=${p.src} dst=${p.dst} grp=${p.grp} payload=${p.payload}   (${line})`);
        // OK ACK from the destination: cmd 02, payload 01
        const ack = `0B${p.cnt}0202${p.dst}${p.src}0001`.toUpperCase();
        setTimeout(() => sock.write(`Z${ack}FA\r\n`), 50);
      } else {
        console.log(`${ts()} <- ${line}`);
      }
    }
  });
  sock.on('close', () => console.log(`${ts()} client disconnected`));
  sock.on('error', (e) => console.log(`${ts()} socket error ${e.message}`));
}).listen(port, () => console.log(`${ts()} fake CUL listening on ${port}`));

// The tour server's front door (scripts/native/tour-server.sh, TOUR_MEDIA_TLS=1): one local port that speaks both
// plain HTTP and HTTPS, in front of `next start` on an inner port.
//
// Why: the tour runs the server as a hosted environment, where APP_URL must be https, so every image the API returns
// is https://localhost:<port>/media/... The apps' own calls go over plain HTTP to the same port. Without TLS on that
// port every product photo in the tour drew as an empty tile. A connection whose first byte is a TLS handshake (0x16)
// is decrypted here with the run's own certificate (made by tour-server.sh, trusted only by the tour's simulator or
// emulator); any other connection is passed through untouched. Nothing here leaves the machine.
//
//   node scripts/native/tour-front.mjs <listen port> <inner port> <key.pem> <cert.pem>
import net from 'node:net';
import tls from 'node:tls';
import fs from 'node:fs';

const [listenPort, innerPort, keyFile, certFile] = process.argv.slice(2);
if (!listenPort || !innerPort || !keyFile || !certFile) {
  console.error('usage: tour-front.mjs <listen port> <inner port> <key.pem> <cert.pem>');
  process.exit(2);
}
const context = tls.createSecureContext({ key: fs.readFileSync(keyFile), cert: fs.readFileSync(certFile) });

function pipeToInner(client) {
  const inner = net.connect(Number(innerPort), '127.0.0.1');
  client.pipe(inner).pipe(client);
  const close = () => { client.destroy(); inner.destroy(); };
  client.on('error', close);
  inner.on('error', close);
}

net
  .createServer((socket) => {
    socket.once('readable', () => {
      const head = socket.read(1);
      if (!head) return socket.destroy();
      socket.unshift(head);
      if (head[0] === 0x16) {
        const secure = new tls.TLSSocket(socket, { isServer: true, secureContext: context });
        secure.on('error', () => socket.destroy());
        pipeToInner(secure);
      } else {
        pipeToInner(socket);
      }
    });
    socket.on('error', () => socket.destroy());
  })
  .listen(Number(listenPort), '127.0.0.1', () => console.log(`tour-front: ready on ${listenPort} -> ${innerPort}`));

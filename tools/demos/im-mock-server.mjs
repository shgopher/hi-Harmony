// 依赖为零的 Mock IM 服务端：node tools/demos/im-mock-server.mjs
import http from 'node:http';
import crypto from 'node:crypto';

const PORT = 18080;
const users = new Map();          // uid -> Set<socket>
const messages = new Map();       // convId -> Array<msg>
const seqOf = new Map();          // convId -> last seq
const dedupe = new Map();         // `${uid}:${clientMsgId}` -> msg
let msgSeq = 0;

function nextSeq(convId) {
  const n = (seqOf.get(convId) ?? 0) + 1;
  seqOf.set(convId, n);
  return n;
}

function frame(text) {
  const payload = Buffer.from(text);
  const len = payload.length;
  let head;
  if (len < 126) {
    head = Buffer.from([0x81, len]);
  } else if (len < 65536) {
    head = Buffer.alloc(4); head[0] = 0x81; head[1] = 126; head.writeUInt16BE(len, 2);
  } else {
    head = Buffer.alloc(10); head[0] = 0x81; head[1] = 127; head.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([head, payload]);
}

function send(ws, obj) {
  if (ws.destroyed) return;
  ws.write(frame(JSON.stringify(obj)));
}

// 极简解析：只处理客户端发来的带掩码文本帧
function parseFrames(buf, onText) {
  let off = 0;
  while (buf.length - off >= 2) {
    const b1 = buf[off + 1];
    let len = b1 & 0x7f;
    let p = off + 2;
    if (len === 126) { if (buf.length - p < 2) break; len = buf.readUInt16BE(p); p += 2; }
    else if (len === 127) { if (buf.length - p < 8) break; len = Number(buf.readBigUInt64BE(p)); p += 8; }
    if (buf.length - p < len + 4) break;
    const mask = buf.subarray(p, p + 4); p += 4;
    const data = Buffer.from(buf.subarray(p, p + len));
    for (let i = 0; i < data.length; i++) data[i] ^= mask[i % 4];
    onText(data.toString('utf8'));
    off = p + len;
  }
  return buf.subarray(off);
}

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'content-type': 'text/plain' });
  res.end('im mock server\n');
});

server.on('upgrade', (req, socket) => {
  const key = req.headers['sec-websocket-key'];
  const accept = crypto.createHash('sha1')
    .update(key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
  socket.write('HTTP/1.1 101 Switching Protocols\r\n' +
    'Upgrade: websocket\r\nConnection: Upgrade\r\n' +
    `Sec-WebSocket-Accept: ${accept}\r\n\r\n`);
  socket.setNoDelay(true);

  let uid = '';
  let rest = Buffer.alloc(0);
  socket.on('data', (chunk) => {
    rest = parseFrames(Buffer.concat([rest, chunk]), (text) => {
      let f;
      try { f = JSON.parse(text); } catch { return; }
      if (f.t === 'auth') {
        uid = f.uid;
        if (!users.has(uid)) users.set(uid, new Set());
        users.get(uid).add(socket);
        send(socket, { t: 'auth_ok', uid, serverTime: Date.now(), online: users.size });
        return;
      }
      if (f.t === 'msg') {
        const key = `${uid}:${f.clientMsgId}`;
        if (dedupe.has(key)) { send(socket, { t: 'ack', ...dedupe.get(key) }); return; }
        const msg = {
          msgId: `m_${++msgSeq}`, convId: f.convId, seq: nextSeq(f.convId),
          senderId: uid, clientMsgId: f.clientMsgId, body: f.body, ts: Date.now()
        };
        dedupe.set(key, msg);
        if (!messages.has(f.convId)) messages.set(f.convId, []);
        messages.get(f.convId).push(msg);
        send(socket, { t: 'ack', ...msg });
        const peer = f.convId.split(':').find((x) => x !== uid);
        for (const s of users.get(peer) ?? []) send(s, { t: 'msg', ...msg });
        return;
      }
      if (f.t === 'sync') {
        const out = [];
        for (const c of f.cursors ?? []) {
          for (const m of messages.get(c.convId) ?? []) if (m.seq > c.afterSeq) out.push(m);
        }
        out.sort((a, b) => a.ts - b.ts);
        send(socket, { t: 'sync_resp', requestId: f.requestId, messages: out.slice(0, 200), hasMore: out.length > 200 });
        return;
      }
      if (f.t === 'ping') { send(socket, { t: 'pong', ts: f.ts }); return; }
      if (f.t === 'read') {
        send(socket, { t: 'read_ok', convId: f.convId, readSeq: f.readSeq });
        const peer = f.convId.split(':').find((x) => x !== uid);
        for (const s of users.get(peer) ?? []) send(s, { t: 'read', convId: f.convId, readSeq: f.readSeq });
        return;
      }
    });
  });
  socket.on('close', () => { users.get(uid)?.delete(socket); });
  socket.on('error', () => {});
});

server.listen(PORT, '127.0.0.1', () => console.log(`listen ws://127.0.0.1:${PORT}`));

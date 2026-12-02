// 不变量仿真：丢包/重复/乱序各 20%，验证「不丢、不重、有序」
// 固定种子：同一份代码两次运行输出逐字节一致
let seed = 20261202;
function rnd() {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return seed / 4294967296;
}
const N = 2000, LOSS = 0.2, DUP = 0.2, SHUFFLE = 0.2;
const server = Array.from({ length: N }, (_, i) => ({ msgId: `m_${i + 1}`, seq: i + 1 }));
const wire = [];
for (const m of server) {
  if (rnd() < LOSS) continue;
  wire.push(m);
  if (rnd() < DUP) wire.push(m);
}
for (let i = 0; i < wire.length; i++) {
  if (rnd() < SHUFFLE) {
    const j = Math.min(wire.length - 1, i + 1 + Math.floor(rnd() * 5));
    [wire[i], wire[j]] = [wire[j], wire[i]];
  }
}
// 客户端：按 seq 去重、只推进连续前缀；缺口停下等补拉
const seen = new Set();
const buffer = new Map();
let cursor = 0, applied = 0, dupDrop = 0, orderErr = 0;

function accept(m) {
  if (m.seq <= cursor || seen.has(m.msgId)) { dupDrop++; return; }
  seen.add(m.msgId);
  buffer.set(m.seq, m);
  while (buffer.has(cursor + 1)) {
    const next = buffer.get(cursor + 1);
    if (next.seq !== cursor + 1) orderErr++;
    buffer.delete(cursor + 1);
    cursor++; applied++;
  }
}
for (const m of wire) accept(m);
// 补拉：服务端从 cursor 之后按 seq 重发（含已收到的，客户端照常去重）
let pulled = 0;
for (const m of server) if (m.seq > cursor) { pulled++; accept(m); }
const ok = cursor === N && applied === N && seen.size === N && orderErr === 0;
console.log(JSON.stringify({ N, wire: wire.length, applied, cursor, dupDrop, pulled, orderErr, ok }));

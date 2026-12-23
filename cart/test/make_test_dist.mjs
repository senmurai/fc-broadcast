// 시험용 dist 만들기: /tmp/m3/dist 에 dist/*.pg·manifest.bin 을 복사하고 p680ja1224.pg 를 p680ja.pg 로 덮은 뒤 실행 → manifest 의 680 항목(rev·크기·CRC)과 items_crc 를 고침
import { readFileSync, writeFileSync } from 'node:fs';
import { crc32 } from '/home/claude/fc-broadcast/scripts/build/broadcast.mjs';
const D = '/tmp/m3/dist/', m = readFileSync(D + 'manifest.bin');
const n = m[5];
for (let i = 0; i < n; i++) {
  const o = 32 + i * 32, name = m.subarray(o + 16, o + 32).toString('ascii').replace(/\0.*$/, '');
  if (name === 'p680ja.pg') { const f = readFileSync(D + name); m.writeUInt32LE(m.readUInt32LE(o + 4) + 1, o + 4); m.writeUInt32LE(f.length, o + 8); m.writeUInt32LE(crc32(f) >>> 0, o + 12); console.log('patched', name, f.length); }
}
m.writeUInt32LE(crc32(m.subarray(32, 32 + n * 32)) >>> 0, 16);
writeFileSync(D + 'manifest.bin', m);

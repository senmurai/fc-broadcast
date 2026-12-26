// 音楽室 곡 배포: content/music/songs.json + <file>.s (FamiStudio Music Code ca65) → 카트용
//   dist/music/mXXXX.sg   곡 하나(XXXX = 곡 번호 16진 4자리). 머리 16바이트 + 곡 이름 글 조각 + 곡 데이터($8000 에 놓이게 조립)
//   dist/music/today.bin  「きょうの曲」 = songs.json 의 마지막 곡(내장곡 제외)
// 카트는 today.bin 을 보고 아직 없는 곡이면 받아서 ESP 플래시 SAVE 경로에 저장한다(cart/src/song.s).
// 곡 이름 글자는 목업(renderer)의 글꼴로 그림. ca65/ld65(cc65) 필요.
// 형식 (.sg, 리틀 엔디언):
//   0  'FCSG'   4  판(1)   5  플래그(bit0 반복)   6  곡 번호 u16   8  CRC32(머리 뒤 전부)
//   12 글 조각 길이 u16    14 곡 데이터 길이 u16  16~ 글 조각(put_phrase 형식: 열 수, 열마다 16바이트) → 곡 데이터
// today.bin: 'FCTD' 판(1) 0 곡 번호 u16  CRC32(.sg 전체) u32  .sg 크기 u16   (곡이 없으면 곡 번호 0)
import { readFile, writeFile, mkdir, readdir, unlink, rm } from 'node:fs/promises';
import { existsSync, mkdtempSync, writeFileSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { crc32, openRenderer } from './broadcast.mjs';

const OUT = 'dist/music';
// 카트 엔진(cart/src/music.s)에 켜 둔 기능. 곡이 이것 말고 다른 것을 요구하면 넣지 않는다
const ENGINE = new Set(['FAMISTUDIO_EXP_VRC6', 'FAMISTUDIO_USE_RELEASE_NOTES', 'FAMISTUDIO_USE_VOLUME_TRACK', 'FAMISTUDIO_USE_PITCH_TRACK',
  'FAMISTUDIO_USE_SLIDE_NOTES', 'FAMISTUDIO_USE_VIBRATO', 'FAMISTUDIO_USE_ARPEGGIO', 'FAMISTUDIO_USE_DUTYCYCLE_EFFECT']);

export const songNo = id => (crc32(Buffer.from(String(id), 'utf8')) & 0xFFFF) || 1;

// .s 를 $8000 에 놓이게 조립 → 곡 데이터
export function assemble(src) {
  const req = [...src.matchAll(/^;\s*(FAMISTUDIO_\w+)\s*=\s*1/gm)].map(m => m[1]);
  const bad = req.filter(f => !ENGINE.has(f));
  if (bad.length) throw new Error(`카트 엔진에 없는 기능이 필요함: ${bad.join(', ')}`);
  const d = mkdtempSync(join(tmpdir(), 'fcsg-'));
  try {
    writeFileSync(join(d, 'song.s'), src);
    writeFileSync(join(d, 'wrap.s'), '.export FAMISTUDIO_DPCM_PTR\nFAMISTUDIO_DPCM_PTR = 0\n.segment "SONG"\n.include "song.s"\n');
    writeFileSync(join(d, 'song.cfg'), 'MEMORY { M: start = $8000, size = $2000, file = %O; }\nSEGMENTS { SONG: load = M, type = ro; }\n');
    execFileSync('ca65', ['wrap.s', '-o', 'wrap.o'], { cwd: d, stdio: 'pipe' });
    execFileSync('ld65', ['-C', 'song.cfg', 'wrap.o', '-o', 'song.bin'], { cwd: d, stdio: 'pipe' });
    return readFileSync(join(d, 'song.bin'));
  } catch (e) {
    throw new Error('조립 실패: ' + String(e.stderr || e.message).trim().split('\n').slice(0, 3).join(' / '));
  } finally { await_rm(d); }
}
function await_rm(d) { rm(d, { recursive: true, force: true }).catch(() => {}); }

export const TITLE_COLS = 18;
// 글 → put_phrase 조각 (최대 30열 = 240픽셀)
export function phrase(T) {
  const { w, L } = T;
  let x0 = w, x1 = -1;
  for (let y = 0; y < 16; y++) for (let x = 0; x < w; x++) if (L[y * w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
  if (x1 < 0) return Buffer.from([0]);
  x0 &= ~7; const cols = Math.min(30, ((x1 - x0) >> 3) + 1);
  const b = [cols];
  for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) {
    let v = 0; for (let x = 0; x < 8; x++) if (L[(r * 8 + y) * w + x0 + c * 8 + x]) v |= 0x80 >> x; b.push(v);
  }
  return Buffer.from(b);
}

export function packSong(no, loop, ph, data) {
  const body = Buffer.concat([ph, data]);
  const h = Buffer.alloc(16);
  h.write('FCSG', 0, 'ascii'); h[4] = 1; h[5] = loop ? 1 : 0; h.writeUInt16LE(no, 6); h.writeUInt32LE(crc32(body), 8);
  h.writeUInt16LE(ph.length, 12); h.writeUInt16LE(data.length, 14);
  return Buffer.concat([h, body]);
}

async function putIfChanged(path, buf) {
  try { if ((await readFile(path)).equals(buf)) return false; } catch {}
  await writeFile(path, buf); console.log('저장:', path, buf.length); return true;
}

async function main() {
  const sj = JSON.parse(await readFile('content/music/songs.json', 'utf8'));
  const songs = (sj.songs || []).filter(s => !s.builtin && s.file && existsSync(`content/music/${s.file}`));
  await mkdir(OUT, { recursive: true });
  const keep = new Set(['today.bin']);
  let today = null;
  if (songs.length) {
    const { browser, pg } = await openRenderer();
    try {
      for (const s of songs) {
        const no = songNo(s.id), name = `m${no.toString(16).toUpperCase().padStart(4, '0')}.sg`;
        let data;
        try { data = assemble(await readFile(`content/music/${s.file}`, 'utf8')); }
        catch (e) { console.error(`곡 ${s.id}: ${e.message} → 넣지 않음`); continue; }
        let title = (s.title && (s.title.ja || s.title.ko)) || s.id;
        // 660·661 에서 제목 자리는 18열(「きょう」·「けす？」 앞까지). 넘치면 끝을 줄이고 「…」
        let T = await pg.evaluate(t => FC_EXPORT.ticker(t, 7), title);
        for (let cut = [...title]; phrase(T)[0] > TITLE_COLS && cut.length > 1; ) {
          cut.pop(); title = cut.join('') + '…'; T = await pg.evaluate(t => FC_EXPORT.ticker(t, 7), title);
        }
        const sg = packSong(no, s.loop !== false, phrase(T), data);
        keep.add(name);
        await putIfChanged(`${OUT}/${name}`, sg);
        today = { no, sg };
        console.log(`곡 ${s.id} → ${name} (데이터 ${data.length}B, 제목 「${title}」)`);
      }
    } finally { await browser.close(); }
  }
  const t = Buffer.alloc(14);
  t.write('FCTD', 0, 'ascii'); t[4] = 1;
  if (today) { t.writeUInt16LE(today.no, 6); t.writeUInt32LE(crc32(today.sg), 8); t.writeUInt16LE(today.sg.length, 12); }
  await putIfChanged(`${OUT}/today.bin`, t);
  for (const f of await readdir(OUT)) if (!keep.has(f)) { await unlink(`${OUT}/${f}`); console.log('지움:', f); }
}
if (import.meta.url === `file://${process.argv[1]}`) main().catch(e => { console.error(e); process.exit(1); });

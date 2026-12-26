// 音楽室 곡 배포: content/music/songs.json + <file>.s (FamiStudio Music Code ca65) → 카트용
//   dist/music/mXXXX.sg   곡 하나(XXXX = 곡 번호 16진 4자리). 머리 16바이트 + 곡 이름 글 조각 + 곡 데이터($9000 에 놓이게 조립)
//   dist/music/today.bin  「새 곡」 = songs.json 의 마지막 곡(내장곡 제외)
// 카트는 today.bin(번호·길이·제목)만 받아 660 에 새 곡을 보이고, 사용자가 고르면 곡을 받아 ESP 플래시 SAVE 경로에 저장한다(cart/src/song.s).
// 곡 이름 글자는 목업(renderer)의 글꼴로 그림. ca65/ld65(cc65) 필요.
// 형식 (.sg, 리틀 엔디언):
//   0  'FCSG'   4  판(2)   5  플래그(bit0 반복)   6  곡 번호 u16   8  CRC32(머리 뒤 전부)
//   12 글 조각 길이 u16    14 곡 데이터 길이 u16  16~ 글 조각(put_phrase 형식: 열 수, 열마다 16바이트) → 곡 데이터
// today.bin 판 2: 'FCTD' 2 0 곡 번호 u16 · CRC32(.sg) u32 · .sg 크기 u16 · 길이(초) u16 · 제목 조각 길이 u16 · 제목 조각 (곡이 없으면 번호 0)
import { readFile, writeFile, mkdir, readdir, unlink, rm } from 'node:fs/promises';
import { existsSync, mkdtempSync, writeFileSync, readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { crc32, openRenderer } from './broadcast.mjs';
import { CPU } from './cpu6502.mjs';

const OUT = 'dist/music';
// 카트 엔진(cart/src/music.s)에 켜 둔 기능. 곡이 이것 말고 다른 것을 요구하면 넣지 않는다
const ENGINE = new Set(['FAMISTUDIO_EXP_VRC6', 'FAMISTUDIO_USE_RELEASE_NOTES', 'FAMISTUDIO_USE_VOLUME_TRACK', 'FAMISTUDIO_USE_PITCH_TRACK',
  'FAMISTUDIO_USE_SLIDE_NOTES', 'FAMISTUDIO_USE_VIBRATO', 'FAMISTUDIO_USE_ARPEGGIO', 'FAMISTUDIO_USE_DUTYCYCLE_EFFECT']);

export const songNo = id => (crc32(Buffer.from(String(id), 'utf8')) & 0xFFFF) || 1;

// .s 를 $8000 에 놓이게 조립 → 곡 데이터
export const SG_BASE = 0x9000, SG_SIZE = 0x3000;   // 카트 PRG-RAM 뱅크 15 의 $9000~$BFFF(앞 4K 는 작업 RAM)
export function assemble(src) {
  const req = [...src.matchAll(/^;\s*(FAMISTUDIO_\w+)\s*=\s*1/gm)].map(m => m[1]);
  const bad = req.filter(f => !ENGINE.has(f));
  if (bad.length) throw new Error(`카트 엔진에 없는 기능이 필요함: ${bad.join(', ')}`);
  const d = mkdtempSync(join(tmpdir(), 'fcsg-'));
  try {
    writeFileSync(join(d, 'song.s'), src);
    writeFileSync(join(d, 'wrap.s'), '.export FAMISTUDIO_DPCM_PTR\nFAMISTUDIO_DPCM_PTR = 0\n.segment "SONG"\n.include "song.s"\n');
    writeFileSync(join(d, 'song.cfg'), `MEMORY { M: start = $${SG_BASE.toString(16)}, size = $${SG_SIZE.toString(16)}, file = %O; }\nSEGMENTS { SONG: load = M, type = ro; }\n`);
    execFileSync('ca65', ['wrap.s', '-o', 'wrap.o'], { cwd: d, stdio: 'pipe' });
    execFileSync('ld65', ['-C', 'song.cfg', 'wrap.o', '-o', 'song.bin'], { cwd: d, stdio: 'pipe' });
    return readFileSync(join(d, 'song.bin'));
  } catch (e) {
    throw new Error('조립 실패: ' + String(e.stderr || e.message).trim().split('\n').slice(0, 3).join(' / '));
  } finally { await_rm(d); }
}
// 곡 길이(프레임): 카트와 같은 설정의 엔진을 6502 로 돌려, 0번 채널이 반복 지점으로 돌아가는(.word @song0ch0loop 를 읽는) 프레임까지 센다.
// 반복이 없으면 0. NTSC 60.0988 프레임/초.
const ENGINE_SRC = new URL('../../cart/src/snd/famistudio_ca65.s', import.meta.url).pathname;
const ENGINE_CFG = ['FAMISTUDIO_EXP_RAINBOW', 'FAMISTUDIO_CFG_NTSC_SUPPORT', ...[...ENGINE].filter(f => f.startsWith('FAMISTUDIO_USE_'))];
export function songFrames(src) {
  const label = (src.match(/^(music_data_\w+):/m) || [])[1];
  if (!label) return 0;
  const d = mkdtempSync(join(tmpdir(), 'fclen-'));
  try {
    writeFileSync(join(d, 'song.s'), src);
    writeFileSync(join(d, 'h.s'), [
      'FAMISTUDIO_CFG_EXTERNAL = 1',
      '.define FAMISTUDIO_CA65_ZP_SEGMENT ZEROPAGE', '.define FAMISTUDIO_CA65_RAM_SEGMENT BSS', '.define FAMISTUDIO_CA65_CODE_SEGMENT CODE',
      ...ENGINE_CFG.map(f => `${f} = 1`),
      '.include "famistudio_ca65.s"',
      '.segment "SONG"', 'fcsg_song_start:', '.include "song.s"',
      '.export fcsg_song_start, famistudio_init, famistudio_music_play, famistudio_update', ''].join('\n'));
    writeFileSync(join(d, 'h.cfg'), `MEMORY { ZP: start = $0, size = $100, type = rw; RAM: start = $300, size = $500, type = rw;
  SONG: start = $${SG_BASE.toString(16)}, size = $${SG_SIZE.toString(16)}, file = %O, fill = yes; CODE: start = $C000, size = $4000, file = %O, fill = yes; }
SEGMENTS { ZEROPAGE: load = ZP, type = zp; BSS: load = RAM, type = bss; SONG: load = SONG, type = ro; CODE: load = CODE, type = ro; }\n`);
    execFileSync('ca65', ['h.s', '-o', 'h.o', '-l', 'h.lst', '--list-bytes', '0', '-I', dirname(ENGINE_SRC), '--bin-include-dir', dirname(ENGINE_SRC)], { cwd: d, stdio: 'pipe' });
    execFileSync('ld65', ['-C', 'h.cfg', 'h.o', '-o', 'h.bin', '-Ln', 'h.lbl'], { cwd: d, stdio: 'pipe' });
    // 반복 점프의 주소 자리(.word @song0ch0loop) — 목록 파일에서 SONG 안 위치(fcsg_song_start 기준)
    const lst = readFileSync(join(d, 'h.lst'), 'utf8').split('\n');
    const at = name => { const l = lst.find(x => new RegExp(`^([0-9A-F]{6})r.*${name}`).test(x)); return l ? parseInt(l.slice(0, 6), 16) : -1; };
    const start = at('fcsg_song_start:'), jw = at('\\.word @song0ch0loop');
    if (start < 0 || jw < 0) return 0;
    const lbl = {}; for (const l of readFileSync(join(d, 'h.lbl'), 'utf8').split('\n')) { const m = l.match(/^al ([0-9A-F]+) \.(\w+)/); if (m) lbl[m[2]] = parseInt(m[1], 16); }
    const bin = readFileSync(join(d, 'h.bin'));
    const mem = new Uint8Array(0x10000);
    mem.set(bin.subarray(0, SG_SIZE), SG_BASE); mem.set(bin.subarray(SG_SIZE, SG_SIZE + 0x4000), 0xC000);
    const watch = SG_BASE + (jw - start);
    let hit = false;
    const cpu = new CPU(mem, a => { if (a === watch) hit = true; });
    const song = lbl.fcsg_song_start + 0;   // music_data 는 SONG 맨 앞
    const sa = lbl[label] ?? song;
    cpu.call(lbl.famistudio_init, 1, sa & 0xFF, sa >> 8);
    cpu.call(lbl.famistudio_music_play, 0);
    for (let f = 0; f < 60 * 60 * 15; f++) { cpu.call(lbl.famistudio_update); if (hit) return f; }
    return 0;
  } finally { await_rm(d); }
}
function await_rm(d) { rm(d, { recursive: true, force: true }).catch(() => {}); }

export const TITLE_COLS = 18;   // 660·661 제목 자리(길이·「けす？」 앞까지)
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
  h.write('FCSG', 0, 'ascii'); h[4] = 2; /* 판 2 = 데이터 $9000 기준(판 1 은 $8000, 카트가 버림) */ h[5] = loop ? 1 : 0; h.writeUInt16LE(no, 6); h.writeUInt32LE(crc32(body), 8);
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
        // 제목이 TITLE_COLS 를 넘으면 끝을 줄이고 「…」
        let T = await pg.evaluate(t => FC_EXPORT.ticker(t, 7), title);
        for (let cut = [...title]; phrase(T)[0] > TITLE_COLS && cut.length > 1; ) {
          cut.pop(); title = cut.join('') + '…'; T = await pg.evaluate(t => FC_EXPORT.ticker(t, 7), title);
        }
        let frames = 0;
        try { frames = songFrames(await readFile(`content/music/${s.file}`, 'utf8')); } catch (e) { console.error(`곡 ${s.id}: 길이를 못 잼(${e.message})`); }
        const sec = Math.round(frames / 60.0988);
        const ph = phrase(T);
        const sg = packSong(no, s.loop !== false, ph, data);
        keep.add(name);
        await putIfChanged(`${OUT}/${name}`, sg);
        today = { no, sg, sec, ph };
        console.log(`곡 ${s.id} → ${name} (데이터 ${data.length}B, 길이 ${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')} (${frames} 프레임), 제목 「${title}」)`);
      }
    } finally { await browser.close(); }
  }
  let t = Buffer.alloc(18);
  t.write('FCTD', 0, 'ascii'); t[4] = 2;
  if (today) {
    t.writeUInt16LE(today.no, 6); t.writeUInt32LE(crc32(today.sg), 8); t.writeUInt16LE(today.sg.length, 12);
    t.writeUInt16LE(today.sec, 14); t.writeUInt16LE(today.ph.length, 16); t = Buffer.concat([t, today.ph]);
  }
  await putIfChanged(`${OUT}/today.bin`, t);
  for (const f of await readdir(OUT)) if (!keep.has(f)) { await unlink(`${OUT}/${f}`); console.log('지움:', f); }
}
if (import.meta.url === `file://${process.argv[1]}`) main().catch(e => { console.error(e); process.exit(1); });

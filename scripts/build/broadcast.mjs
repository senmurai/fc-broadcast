// 방송국 변환기: content/ → dist/ (docs/format.md v1)
// 1) renderer/index.html(목업 사본)을 헤드리스 Chrome으로 열어 페이지의 논리 화면(색 번호)을 받는다
// 2) 본문(4~25행)만 잘라 팔레트·타일·배치로 묶어 .pg 를 만든다. 전광판 조각 .st, manifest.bin 도 만든다
// 3) 만든 .pg 를 다시 풀어 원래 화면과 한 점씩 비교한다(어긋나면 실패)
// 일본어판(lang 0) + 한국어판(lang 1, 12/27: 화면 언어만 한국어, 데이터는 일본).
import { readFile, writeFile, mkdir, readdir, unlink } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
import { chromium } from 'playwright-core';
import { PNG } from 'pngjs';

const DIST = 'dist';
const LANGS = [['ja', 0], ['ko', 1]];
const PAGES = [680, 681, 682, 683];
const TOPIC = new Set([680]);           // 바닥줄에 빨강(←이전 주제)이 나오는 페이지
const OVERLAY = { 681: 1 };
const COLS = { K: [0, 0, 0], B: [0, 88, 248], R: [248, 56, 0], M: [216, 0, 204], G: [0, 184, 0], C: [0, 232, 216], Y: [248, 216, 0], W: [252, 252, 252] };
const KEYS = 'KBRMGCYW';                // 색 번호 0~7 (목업 TT 순서)
const NES = [0x0F, 0x12, 0x16, 0x24, 0x2A, 0x2C, 0x28, 0x30];
const PAL0 = [1, 6, 7];                 // 카트 고정 팔레트 0 = 青·黄·白

// ---------- 공용 ----------
const CRC_T = new Uint32Array(256).map((_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
export const crc32 = buf => { let c = 0xFFFFFFFF; for (const b of buf) c = CRC_T[(c ^ b) & 255] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
const ascii = (s, n) => { const b = Buffer.alloc(n); b.write(s, 'ascii'); return b; };

function pngRows(buf) {   // 8색 PNG → 색 글자 줄
  const p = PNG.sync.read(buf), rows = [];
  for (let y = 0; y < p.height; y++) {
    let r = '';
    for (let x = 0; x < p.width; x++) {
      const i = (y * p.width + x) * 4, px = [p.data[i], p.data[i + 1], p.data[i + 2]];
      let best = 'K', bd = 1e9;
      for (const [k, c] of Object.entries(COLS)) { const d = (c[0] - px[0]) ** 2 + (c[1] - px[1]) ** 2 + (c[2] - px[2]) ** 2; if (d < bd) { bd = d; best = k; } }
      r += best;
    }
    rows.push(r);
  }
  return rows;
}

// ---------- 페이지 묶기 ----------
const pc = m => { let n = 0; while (m) { n += m & 1; m >>= 1; } return n; };
export function packPage(R, page, lang, extraMasks = []) {   // extraMasks: 카트가 나중에 얹을 조각의 색 조합(팔레트에 넣어 둠)
  const { W, L, bg } = R, row0 = 4, rows = 22, errs = [];
  const at = (x, y) => L[y * W + x];
  // 칸(8×8)마다 쓰는 색
  const masks = [];
  for (let ty = 0; ty < rows; ty++) for (let tx = 0; tx < 32; tx++) {
    let m = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const c = at(tx * 8 + x, (row0 + ty) * 8 + y); if (c !== bg) m |= 1 << c; }
    if (pc(m) > 3) errs.push(`칸 (${tx},${row0 + ty})에 색 ${pc(m)}개`);
    masks.push(m);
  }
  // 머리줄(2~3행, 날짜·시각 자리 제외)·바닥줄(26~27행)도 같은 팔레트로 그리므로 색 조합에 넣는다
  const band = [];
  for (const ty of [2, 3, 26, 27]) for (let tx = 0; tx < (ty < 4 ? 18 : 32); tx++) {
    let m = 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const c = at(tx * 8 + x, ty * 8 + y); if (c !== bg) m |= 1 << c; }
    if (m) band.push(m);
  }
  const m0 = PAL0.reduce((m, c) => m | 1 << c, 0);
  const pals = [];                         // 팔레트 1~3 (비트마스크)
  const need = [...new Set([...masks, ...band, ...extraMasks].filter(m => m && (m | m0) !== m0))].sort((a, b) => pc(b) - pc(a));
  for (const m of need) {
    if (pals.some(q => (q | m) === q)) continue;
    let best = -1, bc = 9;
    pals.forEach((q, j) => { const u = pc(q | m); if (u <= 3 && u < bc) { bc = u; best = j; } });
    if (best >= 0) pals[best] |= m; else if (pals.length < 3) pals.push(m); else errs.push(`팔레트가 모자람 (색 조합 ${m.toString(2)})`);
  }
  // 주제 페이지는 赤이 든 팔레트가 반드시 있어야 함
  const RB = 1 << 2;
  if (TOPIC.has(page) && !pals.some(q => q & RB)) {
    const j = pals.findIndex(q => pc(q) < 3);
    if (j >= 0) pals[j] |= RB; else if (pals.length < 3) pals.push(RB); else errs.push('赤을 넣을 팔레트 자리가 없음');
  }
  const slots = [PAL0, ...pals.map(q => [...Array(8).keys()].filter(c => q >> c & 1))];
  while (slots.length < 4) slots.push([]);
  const red_slot = slots.findIndex((s, i) => i > 0 && s.includes(2));
  // 타일
  const dict = new Map([['0'.repeat(32), 0]]), tiles = [Buffer.alloc(16)];
  const nt = Buffer.alloc(rows * 32), ext = Buffer.alloc(rows * 32);
  masks.forEach((m, i) => {
    const tx = i % 32, ty = (i / 32) | 0;
    let pi = slots.findIndex(s => [...Array(8).keys()].every(c => !(m >> c & 1) || s.includes(c)));
    if (pi < 0) { errs.push(`칸 (${tx},${row0 + ty})에 맞는 팔레트 없음`); pi = 0; }
    const s = slots[pi], t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
      const c = at(tx * 8 + x, (row0 + ty) * 8 + y), v = c === bg ? 0 : s.indexOf(c) + 1;
      if (v & 1) t[y] |= 0x80 >> x; if (v & 2) t[y + 8] |= 0x80 >> x;
    }
    const key = t.toString('hex');
    let id = dict.get(key); if (id == null) { id = tiles.length; dict.set(key, id); tiles.push(t); }
    const abs = 1024 + id;
    nt[i] = abs & 255; ext[i] = ((abs >> 8) & 63) | (pi << 6);
  });
  if (tiles.length > 1024) errs.push(`타일 ${tiles.length}개 > 1024`);
  const links = (R.links || []).slice(0, 16);
  const head = Buffer.alloc(16);
  head.write('FCPG', 0, 'ascii'); head[4] = 1; head.writeUInt16LE(page, 5); head[7] = lang; head.writeUInt16LE(tiles.length, 8);
  head[10] = row0; head[11] = rows; head[12] = links.length; head[13] = red_slot < 0 ? 0 : red_slot; head[14] = OVERLAY[page] || 0;
  const palb = Buffer.alloc(12);
  for (let i = 1; i <= 3; i++) { palb[(i - 1) * 4] = 0x0F; for (let j = 0; j < 3; j++) palb[(i - 1) * 4 + 1 + j] = slots[i][j] != null ? NES[slots[i][j]] : 0x0F; }
  const lk = Buffer.alloc(links.length * 4);
  links.forEach((l, i) => { lk[i * 4] = l.x; lk[i * 4 + 1] = l.y; lk.writeUInt16LE(l.to, i * 4 + 2); });
  return { buf: Buffer.concat([head, palb, nt, ext, lk, ...tiles]), errs, tiles: tiles.length, slots };
}

// .pg 를 풀어 본문 색 번호로 되돌림 (검사용, 카트가 하는 일과 같음)
export function unpackPage(buf) {
  const rows = buf[11], tiles = buf.readUInt16LE(8), links = buf[12];
  const pal = [PAL0.map(c => NES[c])];
  for (let i = 0; i < 3; i++) pal.push([...buf.subarray(16 + i * 4 + 1, 16 + i * 4 + 4)]);
  const nt = buf.subarray(28, 28 + rows * 32), ext = buf.subarray(28 + rows * 32, 28 + rows * 64);
  const t0 = 28 + rows * 64 + links * 4;
  const out = new Uint8Array(256 * rows * 8);
  for (let i = 0; i < rows * 32; i++) {
    const id = (nt[i] | ((ext[i] & 63) << 8)) - 1024, p = ext[i] >> 6, tx = i % 32, ty = (i / 32) | 0;
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
      const lo = buf[t0 + id * 16 + y] >> (7 - x) & 1, hi = buf[t0 + id * 16 + 8 + y] >> (7 - x) & 1, v = lo | hi << 1;
      out[(ty * 8 + y) * 256 + tx * 8 + x] = v ? NES.indexOf(pal[p][v - 1]) : 0;
    }
  }
  return { out, tiles };
}

// ---------- 전광판 조각 ----------
export function packStrip(T, kind, key, color) {
  const { w, L } = T;
  let x0 = w, x1 = -1;
  for (let y = 0; y < 16; y++) for (let x = 0; x < w; x++) if (L[y * w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
  if (x1 < 0) return null;
  x0 &= ~7; const cols = Math.min(128, ((x1 - x0) >> 3) + 1);
  const dict = new Map([['0'.repeat(32), 0]]), tiles = [Buffer.alloc(16)], lay = Buffer.alloc(cols * 2);
  for (let r = 0; r < 2; r++) for (let c = 0; c < cols; c++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) if (L[(r * 8 + y) * w + x0 + c * 8 + x]) t[y] |= 0x80 >> x;
    const k = t.toString('hex'); let id = dict.get(k); if (id == null) { id = tiles.length; dict.set(k, id); tiles.push(t); }
    lay[r * cols + c] = id;
  }
  const h = Buffer.alloc(16);
  h.write('FCST', 0, 'ascii'); h[4] = 1; h[5] = kind; h.writeUInt16LE(key, 6); h[8] = cols; h[9] = color; h.writeUInt16LE(tiles.length, 10);
  return Buffer.concat([h, lay, ...tiles]);
}

// ---------- manifest ----------
function buildManifest(items, meta) {
  const tab = Buffer.concat(items.map(it => { const b = Buffer.alloc(32); b[0] = it.type; b[1] = it.lang; b.writeUInt16LE(it.id, 2); b.writeUInt32LE(it.rev, 4); b.writeUInt32LE(it.size, 8); b.writeUInt32LE(it.crc, 12); ascii(it.name, 16).copy(b, 16); return b; }));
  const h = Buffer.alloc(32);
  h.write('FCMF', 0, 'ascii'); h[4] = 1; h[5] = items.length; h.writeUInt32LE(meta.generated, 6); h.writeUInt16LE(meta.issue, 10);
  meta.latest.forEach((v, i) => { h[12 + i] = v; }); h[15] = meta.flags; h.writeUInt32LE(crc32(tab), 16);
  return Buffer.concat([h, tab]);
}

async function main() {
  const ij = JSON.parse(await readFile('content/broadcast/issue.json', 'utf8'));
  // 681 「自動」 → dist/rt/ja/status.json (예약 실행이 판정). 자동 계통이 遅れ·停止면 이유 글도 자동 문구로
  try {
    const au = JSON.parse(await readFile('dist/rt/ja/status.json', 'utf8'));
    let autoBad = false;
    ij.notice.status = ij.notice.status.map(x => { if (x.s !== 'auto') return x; const v = au.status[x.k] || 'ok'; x = { ...x, auto: true }; if (v === 'late' || v === 'stop') autoBad = true; return { ...x, s: v }; });
    if (autoBad && au.reason) ij.notice.reason = { ja: au.reason, ko: ij.notice.reason?.ko || '' };
  } catch { ij.notice.status = ij.notice.status.map(x => x.s === 'auto' ? { ...x, s: 'ok' } : x); }
  const pic = existsSync('content/broadcast/picture.png') ? pngRows(await readFile('content/broadcast/picture.png')) : null;
  const ill = existsSync('content/broadcast/illust.png') ? pngRows(await readFile('content/broadcast/illust.png')) : null;
  const browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  const pg = await browser.newPage();
  const perr = []; pg.on('pageerror', e => perr.push(String(e)));
  await pg.goto(pathToFileURL(resolve('renderer/index.html')).href);
  await pg.waitForFunction(() => window.FC_EXPORT);
  await pg.evaluate(([a, b, c]) => FC_EXPORT.apply(a, b, c), [ij, pic, ill]);
  await mkdir(DIST, { recursive: true });
  const files = [], errors = [];
  for (const [lc, ln] of LANGS) {
    for (const no of PAGES) {
      const R = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l), [no, lc]);
      const P = packPage(R, no, ln);
      P.errs.forEach(e => errors.push(`p${no}${lc}: ${e}`));
      // 되풀어 비교
      const U = unpackPage(P.buf);
      let diff = 0;
      for (let y = 0; y < 176; y++) for (let x = 0; x < 256; x++) { const a = R.L[(32 + y) * 256 + x], b = U.out[y * 256 + x]; if ((a === R.bg ? 0 : a) !== b) diff++; }
      if (diff) errors.push(`p${no}${lc}: 되풀기 비교 ${diff}점 다름`);
      const name = `p${no}${lc}.pg`;
      files.push({ type: 1, lang: ln, id: no, name, buf: P.buf });
      console.log(`${name}: 타일 ${P.tiles}, ${P.buf.length}B, 팔레트 ${P.slots.slice(1).map(s => s.map(c => KEYS[c]).join('') || '-').join(' / ')}, 비교 ${diff ? diff + '점 다름' : '일치'}`);
    }
    // 기념일 날의 680·683 변형 (type 6, id = 월*100+일). 카트는 오늘 날짜와 id가 같은 항목이 있으면 그것을 씀
    let up = { days: [] }, spc = { pics: [] };
    try { up = JSON.parse(await readFile('dist/special/upcoming.json', 'utf8')); } catch {}
    try { spc = JSON.parse(await readFile('content/special/specials.json', 'utf8')); } catch {}
    for (const d of up.days) {
      const sp = d[lc];
      if (!sp || !existsSync(sp.file)) continue;
      const md = +d.date.slice(5, 7) * 100 + +d.date.slice(8, 10), tag = d.date.slice(5, 7) + d.date.slice(8, 10);
      const meta = (spc.pics || []).find(p => p.id === sp.pic) || {};
      await pg.evaluate(([o]) => FC_EXPORT.special(o), [{ name: sp.name, say: sp.say, rows: pngRows(await readFile(sp.file)), thumb: meta.thumb || null, md: `${+d.date.slice(5, 7)}/${+d.date.slice(8, 10)}` }]);
      for (const no of [680, 683]) {
        const R = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l), [no, lc]);
        const P = packPage(R, no, ln);
        P.errs.forEach(e => errors.push(`p${no}${lc}${tag}: ${e}`));
        const name = `p${no}${lc}${tag}.pg`;
        files.push({ type: 6, lang: ln, id: md, name, buf: P.buf });
        console.log(`${name}: 기념일 「${sp.name}」 타일 ${P.tiles}, ${P.buf.length}B`);
      }
      await pg.evaluate(() => FC_EXPORT.special(null));
    }
    // 전광판 조각: 4 새 호 도착, 5 한마디, 2 정지 공지
    const I = ij.issue, strips = [];
    const KO = lc === 'ko';
    strips.push([4, 0, 2, KO ? `◆[방송국 소식] 제${I.no}호가 도착했어요  P680` : `◆【放送局だより】第${I.no}号が届きました　P680`]);
    strips.push([5, 0, 2, (KO ? '◆[한마디] ' : '◆【ひとこと】') + ((KO ? I.hitokoto.ko : I.hitokoto.ja) || I.hitokoto.ja || []).filter(Boolean).join(' ')]);
    const NAME = KO ? { clock: '시계', cloud: '날씨', train: '교통', quake: '지진', tower: '방송', note: '음악' } : { clock: '時計', cloud: '天気', train: '交通', quake: '地震', tower: '放送', note: '音楽' };
    // 손으로 「停止」로 둔 계통만(자동 판정의 정지는 예약 실행의 dist/rt/<언어>/stop.st 가 맡음)
    ij.notice.status.forEach((s, i) => { if (s.s === 'stop' && !s.auto) strips.push([2, i, 0, KO ? `◆[공지] ${NAME[s.k] || s.k} 정지 중` : `◆【お知らせ】${NAME[s.k] || s.k} 停止中`]); });
    let sn = 1;
    for (const [kind, key, color, text] of strips) {
      const T = await pg.evaluate(([t, c]) => FC_EXPORT.ticker(t, c), [text, [2, 6, 5][color]]);
      const b = packStrip(T, kind, key, color);
      if (!b) continue;
      const name = `s${String(sn).padStart(3, '0')}${lc}.st`;
      files.push({ type: 2, lang: ln, id: sn++, name, buf: b });
      console.log(`${name}: kind ${kind}, ${b.length}B 「${text}」`);
    }
  }
  await browser.close();
  if (perr.length) errors.push(...perr.map(e => 'renderer: ' + e));
  if (errors.length) { console.error('변환 실패:\n- ' + errors.join('\n- ')); process.exit(1); }

  // rev: 이전 manifest.json 과 crc가 다르면 +1
  let old = { items: [] };
  try { old = JSON.parse(await readFile(`${DIST}/manifest.json`, 'utf8')); } catch {}
  const items = files.map(f => {
    const crc = crc32(f.buf), prev = old.items.find(x => x.name === f.name);
    return { type: f.type, lang: f.lang, id: f.id, name: f.name, size: f.buf.length, crc, rev: prev ? (prev.crc === crc ? prev.rev : prev.rev + 1) : 1 };
  });
  const same = JSON.stringify(items) === JSON.stringify(old.items) && old.issue === ij.issue.no && old.latest === ij.notice.latest;
  for (const f of files) await writeFile(`${DIST}/${f.name}`, f.buf);
  // 이번에 만들지 않은 옛 페이지·조각은 지운다(manifest와 맞추기)
  for (const n of await readdir(DIST)) if (/^[ps]\d{3}(ja|ko)(\d{4})?\.(pg|st)$/.test(n) && !files.some(f => f.name === n)) { await unlink(`${DIST}/${n}`); console.log(`지움: ${n}`); }
  if (same) { console.log('바뀐 항목 없음 → manifest 그대로'); return; }
  const meta = { generated: Math.floor(Date.now() / 1000), issue: ij.issue.no, latest: (ij.notice.latest || '0.0.0').split('.').map(n => +n || 0).slice(0, 3), flags: ij.notice.status.some(s => s.s === 'stop') ? 1 : 0 };
  await writeFile(`${DIST}/manifest.bin`, buildManifest(items, meta));
  await writeFile(`${DIST}/manifest.json`, JSON.stringify({ format: 1, note: 'manifest.bin 의 사람이 읽는 사본(카트는 쓰지 않음)', generated: meta.generated, issue: meta.issue, latest: ij.notice.latest, flags: meta.flags, items }, null, 1) + '\n');
  console.log(`manifest: 항목 ${items.length}개 (바뀐 것 ${items.filter(i => { const p = old.items.find(x => x.name === i.name); return !p || p.crc !== i.crc; }).length}개)`);
}
if (import.meta.url === pathToFileURL(process.argv[1]).href) main().catch(e => { console.error(e); process.exit(1); });

// 렌더러 열기 (다른 변환기도 씀)
export async function openRenderer() {
  const browser = await chromium.launch({ executablePath: process.env.CHROME_PATH || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  const pg = await browser.newPage();
  await pg.goto(pathToFileURL(resolve('renderer/index.html')).href);
  await pg.waitForFunction(() => window.FC_EXPORT);
  return { browser, pg };
}

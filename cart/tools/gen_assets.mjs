// 카트 뼈대용 자원 만들기 → cart/build/
//  - 본문: dist/p680~683ja.pg 를 그대로 ROM에 넣음(시험용. 실기에서는 받아 온 파일)
//  - 머리줄(2~3행)·바닥줄(26~27행): 목업 화면에서 잘라 2비트 타일로. 날짜·시각·전파 아이콘 자리는 비워 두고 카트가 씀
//  - 날짜·시각 숫자(노랑·흰, 파랑 바탕), 전파 아이콘 3가지, 머리줄 알림 글(受信中 등)
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { openRenderer } from '../../scripts/build/broadcast.mjs';

const OUT = 'cart/build';
const NES = [0x0F, 0x12, 0x16, 0x24, 0x2A, 0x2C, 0x28, 0x30];
const PAL0 = [1, 6, 7];                       // 青黄白 (색 번호)
const PAGES = [680, 681, 682, 683];
const LINKS = { 680: [681, 682, 683] };       // 680의 목록(커서 위치마다 바닥줄 A:번호가 다름)

function palettesOf(pg) { const p = [PAL0]; for (let i = 0; i < 3; i++) p.push([...pg.subarray(16 + i * 4 + 1, 16 + i * 4 + 4)].map(n => NES.indexOf(n))); return p; }

// 2행(16px) 띠를 팔레트에 맞춰 타일로. pals: [[c,c,c]×4], 반환 {map:[64], ext:[64] , tiles:[Buffer]}
function packBand(L, W, y0, pals, bg, pool) {
  const map = [], pal = [];
  for (let r = 0; r < 2; r++) for (let c = 0; c < 32; c++) {
    let m = new Set();
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const v = L[(y0 + r * 8 + y) * W + c * 8 + x]; if (v !== bg) m.add(v); }
    let pi = pals.findIndex(p => [...m].every(v => p.includes(v)));
    if (pi < 0) throw new Error(`띠 칸 (${c},${r}) 색 ${[...m]}에 맞는 팔레트 없음`);
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const v = L[(y0 + r * 8 + y) * W + c * 8 + x], k = v === bg ? 0 : pals[pi].indexOf(v) + 1; if (k & 1) t[y] |= 0x80 >> x; if (k & 2) t[y + 8] |= 0x80 >> x; }
    map.push(pool.add(t)); pal.push(pi);
  }
  return { map, pal };
}
class Pool { constructor() { this.t = [Buffer.alloc(16)]; this.d = new Map([['0'.repeat(32), 0]]); } add(t) { const k = t.toString('hex'); let i = this.d.get(k); if (i == null) { i = this.t.length; this.d.set(k, i); this.t.push(t); } return i; } }

async function main() {
  await mkdir(OUT, { recursive: true });
  const { browser, pg } = await openRenderer();
  const ij = JSON.parse(await readFile('content/broadcast/issue.json', 'utf8'));
  await pg.evaluate(([a]) => FC_EXPORT.apply(a, null, null), [ij]);   // 머리줄·바닥줄만 쓰므로 그림은 생략
  const asm = ['; gen_assets.mjs 가 만든 파일. 고치지 말 것', '.segment "RODATA"'];
  const BANK = { 680: 0, 681: 0, 682: 2, 683: 2 };   // 16K 데이터 뱅크(코드는 뱅크 1 고정)
  const pageAsm = [];
  const pagesTab = [];
  for (const no of PAGES) {
    const pgb = await readFile(`dist/p${no}ja.pg`);
    await writeFile(`${OUT}/p${no}.pg`, pgb);
    const pals = palettesOf(pgb);
    const pool = new Pool();
    const sels = LINKS[no] ? LINKS[no].map((_, i) => i) : [null];
    let head = null; const foots = [];
    for (const sel of sels) {
      const R = await pg.evaluate(([n, s]) => FC_EXPORT.raster(n, 'ja', s), [no, sel]);
      const L = R.L.slice();
      // 날짜·시각·아이콘 자리(x 144~255, 2~3행)는 파랑으로 비움
      for (let y = 16; y < 32; y++) for (let x = 144; x < 256; x++) L[y * 256 + x] = 1;
      if (!head) head = packBand(L, 256, 16, pals, R.bg, pool);
      foots.push(packBand(L, 256, 208, pals, R.bg, pool));
    }
    if (pool.t.length > 256) throw new Error(`p${no} 머리·바닥 타일 ${pool.t.length} > 256`);
    await writeFile(`${OUT}/f${no}.chr`, Buffer.concat(pool.t));
    const enc = b => b.map.map((m, i) => `$${m.toString(16).padStart(2, '0')}`).join(',');
    const encp = b => b.pal.map(p => p).join(',');
    asm.push(`frame${no}_chr: .incbin "f${no}.chr"`, `frame${no}_ntiles = ${pool.t.length}`,
      `frame${no}_head: .byte ${enc(head)}`, `frame${no}_headpal: .byte ${encp(head)}`);
    foots.forEach((f, i) => asm.push(`frame${no}_foot${i}: .byte ${enc(f)}`, `frame${no}_footpal${i}: .byte ${encp(f)}`));
    pageAsm.push(`.segment "DATA${BANK[no]}"`, `page${no}: .incbin "p${no}.pg"`);
    asm.push(`PAGE${no}_BANK = ${BANK[no]}`);
    pagesTab.push({ no, nfoot: foots.length });
    console.log(`p${no}: 머리·바닥 타일 ${pool.t.length}, 바닥줄 ${foots.length}가지, 본문 ${pgb.length}B`);
  }
  // 날짜·시각 글자: "0123456789/:" 반각 8×16. 노랑(값2)·흰(값3) 두 벌, 바탕 파랑(값1)
  const T = await pg.evaluate(() => FC_EXPORT.ticker('0123456789/: ', 7));
  let x0 = T.w; for (let y = 0; y < 16; y++) for (let x = 0; x < T.w; x++) if (T.L[y * T.w + x] && x < x0) x0 = x;
  x0 &= ~7;
  const glyph = [];
  for (const val of [2, 3]) for (let ch = 0; ch < 13; ch++) for (let r = 0; r < 2; r++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const on = T.L[(r * 8 + y) * T.w + x0 + ch * 8 + x]; const k = on ? val : 1; if (k & 1) t[y] |= 0x80 >> x; if (k & 2) t[y + 8] |= 0x80 >> x; }
    glyph.push(t);
  }
  // 전파 아이콘(목업과 같은 8×8, x 233 = 칸 29의 1px 오른쪽, y 20 = 2행 아래 4px부터). 0 정상 1 끊김 2 받는 중
  const ICONS = [["......W.", "......W.", "....W.W.", "....W.W.", "..W.W.W.", "..W.W.W.", "W.W.W.W.", "W.W.W.W."],
    ["W.....W.", ".W...W..", "..W.W...", "...W....", "..W.W...", ".W...W..", "W.....W.", "........"],
    ["...Y....", "..YYY...", ".Y.Y.Y..", "...Y....", "...Y....", ".Y.Y.Y..", "..YYY...", "...Y...."]];
  for (const ic of ICONS) for (let r = 0; r < 2; r++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) {
      const py = r * 8 + y - 4, px = x - 1, c = py >= 0 && py < 8 && px >= 0 ? ic[py][px] : '.';
      const k = c === 'W' ? 3 : c === 'Y' ? 2 : 1; if (k & 1) t[y] |= 0x80 >> x; if (k & 2) t[y + 8] |= 0x80 >> x;
    }
    glyph.push(t);
  }
  // 머리줄 알림 글(5~17열, 13칸): 노랑 글자, 파랑 바탕
  const NOTES = ['受信中…', '受信完了', '新しい号あり', '通信エラー', '最新です', '更新あり'];
  for (const n of NOTES) {
    const N = await pg.evaluate(([t]) => FC_EXPORT.ticker(t, 7), [n]);
    let a = N.w; for (let y = 0; y < 16; y++) for (let x = 0; x < N.w; x++) if (N.L[y * N.w + x] && x < a) a = x;
    a &= ~7;
    for (let r = 0; r < 2; r++) for (let c = 0; c < 13; c++) {
      const t = Buffer.alloc(16);
      for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const sx = a + c * 8 + x, on = sx < N.w && N.L[(r * 8 + y) * N.w + sx]; const k = on ? 2 : 1; if (k & 1) t[y] |= 0x80 >> x; if (k & 2) t[y + 8] |= 0x80 >> x; }
      glyph.push(t);
    }
  }
  await writeFile(`${OUT}/ui.chr`, Buffer.concat(glyph));
  asm.push(`ui_chr: .incbin "ui.chr"`, `ui_ntiles = ${glyph.length}`,
    `UI_DIGIT_Y = 0  ; 13글자 × 위/아래 2타일`, `UI_DIGIT_W = 26`, `UI_ICON = 52   ; 3가지 × 2타일`, `UI_NOTE = 58   ; 알림 ${NOTES.length}가지 × 26타일`, `UI_NOTE_N = ${NOTES.length}`);
  await writeFile(`${OUT}/assets.s`, [...asm, ...pageAsm].join('\n') + '\n');
  console.log(`UI 타일 ${glyph.length}개`);
  await browser.close();
}
main().catch(e => { console.error(e); process.exit(1); });

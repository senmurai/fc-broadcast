// 한국어판 伝言板 글꼴(12/27): 한글 11172자를 「조각 + 예외」로
//  Galmuri14(renderer/font.js, SIL OFL) 16×16 글자에서 초성·중성·종성 조각을 뽑는다(같은 모양 무리마다 겹치는 점을 다수결로 반복)
//  12/27 다듬기: 초성 = 중성 21가지 × 받침 유무, 중성 = 초성 꼴(ㄱㅋ·ㄴㄷㄹㅌ·그 밖) × 받침 유무, 종성 = 중성 21가지.
//  같은 모양 조각은 한 칸으로 합치고, 조각으로 다시 그려 한 점이라도 다른 글자(약 70자)는 통째로 넣음(예외) → 11172자 모두 Galmuri 그대로
import { readFileSync } from 'node:fs';
export const CHO = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ', JUNG = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ';
export const JONG = ['', 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', 'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ', 'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'];
const VT = v => [0, 1, 2, 3, 4, 5, 6, 7, 20].includes(v) ? 'A' : [8, 12, 18].includes(v) ? 'B' : [13, 17].includes(v) ? 'C' : [9, 10, 11, 19].includes(v) ? 'D' : 'E';
export const KCV = Array.from({ length: 21 }, (_, v) => ({ A: [4, 5, 6, 7].includes(v) ? 1 : 0, B: 2, C: 3, D: 4, E: 5 })[VT(v)]);   // + 6 받침
export const KVC = Array.from({ length: 19 }, (_, c) => [0, 1, 15].includes(c) ? 1 : [2, 3, 4, 5, 16].includes(c) ? 2 : 0);   // + 3 받침
export const KTV = Array.from({ length: 21 }, (_, v) => [0, 2, 9].includes(v) ? 0 : [4, 6, 11, 14, 16, 19, 20].includes(v) ? 1 : [1, 3, 5, 7, 10, 15].includes(v) ? 2 : 3);
const gid = s => { const c = Math.floor(s / 588), v = Math.floor((s % 588) / 28), t = s % 28, k = t ? 1 : 0;
  return [`c${(c * 21 + v) * 2 + k}`, `v${v * 6 + KVC[c] + k * 3}`, t ? `t${t * 21 + v}` : null]; };
export const NCP = 19 * 21 * 2, NVP = 21 * 6, NTP = 28 * 21;

export function build(fontJs = 'renderer/font.js', ksList) {
  const src = readFileSync(fontJs, 'utf8');
  const R = JSON.parse(src.match(/const FONT_FULL_R=(\[.*?\]);/s)[1]);
  const B = Buffer.from(src.match(/const FONT_FULL_B64='([^']*)'/)[1], 'base64');
  let idx = 0; const map = new Map(); for (const [a, b] of R) for (let c = a; c <= b; c++) map.set(c, idx++);
  const SY = Array.from({ length: 11172 }, (_, s) => { const i = map.get(0xAC00 + s), a = new Uint8Array(256);
    for (let y = 0; y < 16; y++) { const v = (B[i * 32 + y * 2] << 8) | B[i * 32 + y * 2 + 1]; for (let x = 0; x < 16; x++) a[y * 16 + x] = v & (0x8000 >> x) ? 1 : 0; } return a; });
  const groups = new Map(); for (let s = 0; s < 11172; s++) for (const g of gid(s)) if (g) { if (!groups.has(g)) groups.set(g, []); groups.get(g).push(s); }
  const P = new Map(); for (const [g, ss] of groups) { const a = new Uint8Array(256).fill(1); for (const s of ss) for (let i = 0; i < 256; i++) a[i] &= SY[s][i]; P.set(g, a); }
  for (let it = 0; it < 4; it++) for (const [g, ss] of groups) {
    const on = new Uint16Array(256), off = new Uint16Array(256);
    for (const s of ss) { const o = new Uint8Array(256); for (const h of gid(s)) if (h && h !== g) { const p = P.get(h); for (let i = 0; i < 256; i++) o[i] |= p[i]; }
      for (let i = 0; i < 256; i++) { if (SY[s][i] && !o[i]) on[i]++; if (!SY[s][i]) off[i]++; } }
    const a = new Uint8Array(256); for (let i = 0; i < 256; i++) a[i] = on[i] > off[i] ? 1 : 0; P.set(g, a);
  }
  for (let it = 0; it < 2; it++) for (const [g, ss] of groups) {   // 다른 조각이 이미 켠 점은 세지 않고 다시
    const on = new Uint16Array(256), off = new Uint16Array(256);
    for (const s of ss) { const o = new Uint8Array(256); for (const h of gid(s)) if (h && h !== g) { const p = P.get(h); for (let i = 0; i < 256; i++) o[i] |= p[i]; }
      for (let i = 0; i < 256; i++) { if (SY[s][i] && !o[i]) on[i]++; if (!SY[s][i] && !o[i]) off[i]++; } }
    const a = new Uint8Array(256); for (let i = 0; i < 256; i++) a[i] = on[i] > off[i] ? 1 : 0; P.set(g, a);
  }
  const recon = s => { const r = new Uint8Array(256); for (const g of gid(s)) if (g) { const p = P.get(g); for (let i = 0; i < 256; i++) r[i] |= p[i]; } return r; };
  const ex = []; for (let s = 0; s < 11172; s++) { const r = recon(s); for (let i = 0; i < 256; i++) if (r[i] !== SY[s][i]) { ex.push(s); break; } }
  // 같은 모양은 한 칸
  const uniq = new Map(), pslot = new Map(), pieces = [];
  for (const [g, a] of P) { const key = Buffer.from(a).toString('hex'); if (!uniq.has(key)) { uniq.set(key, pieces.length); pieces.push(a); } pslot.set(g, uniq.get(key)); }
  const col = a => { const b = []; for (let c = 0; c < 2; c++) for (let y = 0; y < 16; y++) { let v = 0; for (let x = 0; x < 8; x++) if (a[y * 16 + c * 8 + x]) v |= 0x80 >> x; b.push(v); } return b; };
  const glyphs = [...pieces.map(col), ...ex.map(s => col(SY[s]))];
  const tab = (pre, n) => Array.from({ length: n }, (_, i) => pslot.has(pre + i) ? pslot.get(pre + i) : 0);
  // 다시 그려 확인
  for (let s = 0; s < 11172; s++) if (!ex.includes(s)) { const r = recon(s); for (let i = 0; i < 256; i++) if (r[i] !== SY[s][i]) throw new Error('한글 조각 불일치 ' + s); }
  return { glyphs, np: pieces.length, ex, cp: tab('c', NCP), vp: tab('v', NVP), tp: tab('t', NTP) };
}

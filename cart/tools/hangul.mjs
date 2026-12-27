// 한국어판 伝言板 글꼴(12/27): 한글 11172자를 「조각 + 예외」로
//  Galmuri14(renderer/font.js, SIL OFL) 16×16 글자에서 초성·중성·종성 조각을 뽑는다(같은 모양 무리마다 겹치는 점을 다수결로 반복)
//  조각만으로 다시 그렸을 때 KS X 1001 완성형 2350자 중 5점 넘게 다른 글자는 통째로 넣는다(예외). 그 밖의 글자는 조각으로 그림
//  무리: 초성 = 중성 꼴(ㅏ류·ㅓ류·ㅗ류·ㅜ류·ㅘ류·ㅝ류) × 받침 유무(12), 중성 = 초성 꼴(ㄱㅋ·ㄴㄷㄹㅌ·그 밖) × 받침 유무(6), 종성 = 중성 꼴(4)
import { readFileSync } from 'node:fs';
export const CHO = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ', JUNG = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ';
export const JONG = ['', 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ', 'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ', 'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'];
const VT = v => [0, 1, 2, 3, 4, 5, 6, 7, 20].includes(v) ? 'A' : [8, 12, 18].includes(v) ? 'B' : [13, 17].includes(v) ? 'C' : [9, 10, 11, 19].includes(v) ? 'D' : 'E';
export const KCV = Array.from({ length: 21 }, (_, v) => ({ A: [4, 5, 6, 7].includes(v) ? 1 : 0, B: 2, C: 3, D: 4, E: 5 })[VT(v)]);   // + 6 받침
export const KVC = Array.from({ length: 19 }, (_, c) => [0, 1, 15].includes(c) ? 1 : [2, 3, 4, 5, 16].includes(c) ? 2 : 0);   // + 3 받침
export const KTV = Array.from({ length: 21 }, (_, v) => [0, 2, 9].includes(v) ? 0 : [4, 6, 11, 14, 16, 19, 20].includes(v) ? 1 : [1, 3, 5, 7, 10, 15].includes(v) ? 2 : 3);
const gid = s => { const c = Math.floor(s / 588), v = Math.floor((s % 588) / 28), t = s % 28;
  return [`c${c * 12 + KCV[v] + (t ? 6 : 0)}`, `v${v * 6 + KVC[c] + (t ? 3 : 0)}`, t ? `t${t * 4 + KTV[v]}` : null]; };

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
  const recon = s => { const r = new Uint8Array(256); for (const g of gid(s)) if (g) { const p = P.get(g); for (let i = 0; i < 256; i++) r[i] |= p[i]; } return r; };
  const names = [...P.keys()], slot = new Map(names.map((g, i) => [g, i]));
  const ex = []; for (const ch of ksList) { const s = ch.charCodeAt(0) - 0xAC00, r = recon(s); let e = 0; for (let i = 0; i < 256; i++) e += r[i] !== SY[s][i]; if (e > 4) ex.push(s); }
  ex.sort((a, b) => a - b);
  // 칸 모양(열마다 위 8줄 + 아래 8줄) 32바이트
  const col = a => { const b = []; for (let c = 0; c < 2; c++) for (let y = 0; y < 16; y++) { let v = 0; for (let x = 0; x < 8; x++) if (a[y * 16 + c * 8 + x]) v |= 0x80 >> x; b.push(v); } return b; };
  const glyphs = [...names.map(g => col(P.get(g))), ...ex.map(s => col(SY[s]))];
  const tab = (pre, n) => Array.from({ length: n }, (_, i) => slot.has(pre + i) ? slot.get(pre + i) : 0);
  return { glyphs, np: names.length, ex, cp: tab('c', 19 * 12), vp: tab('v', 21 * 6), tp: tab('t', 28 * 4) };
}

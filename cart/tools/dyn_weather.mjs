// 200 天気予報 — 카트가 받은 w<구역>.rt 값으로 얹는 「조각」 만들기
//  목업에 값을 바꿔 넣어(FC_EXPORT.wx) 그린 화면에서 칸을 잘라, 페이지 팔레트로 2비트 타일을 만든다.
//  카트는 값마다 조각 표를 찾아 네임테이블·확장 속성만 쓰면 된다(글꼴·그리기 계산 없음).
const ICONS = [null, 'sun', 'sunc', 'cloud', 'rain', 'snow'];   // .rt 아이콘 번호 → 목업 이름
const WD = '日月火水木金土';
const TMIN = -30, TMAX = 45, NT = TMAX - TMIN + 1;               // 기온 조각 범위(+ 없음 1개)
const colX = i => 2 + i * 4;                                       // 주간 칸 i 의 왼쪽 열

// 조각 종류: [이름, 열 수, 줄 수, (칸 i 기준) 왼쪽 열, 위 줄, 개수]
export const KINDS = [
  ['date', 2, 2, i => colX(i) + 1, 6, 31 + 1],
  ['wd', 2, 2, i => colX(i) + 1, 8, 7 + 1],
  ['icon', 2, 2, i => colX(i) + 1, 10, 6],
  ['hi', 3, 2, i => colX(i) + 1, 13, NT + 1],
  ['lo', 3, 2, i => colX(i) + 1, 15, NT + 1],
  ['pop', 4, 2, i => colX(i), 17, 11 + 1],
  ['nicon', 2, 2, () => 13, 21, 6],
  ['nt', 5, 2, () => 16, 21, NT + 1],
  ['npop', 8, 2, () => 22, 21, 11 + 1],
];

// 지울 칸(템플릿에서 비워 둘 곳): 주간 표 전체, 아래 띠의 값 자리
export function eraseTemplate(L, bg) {
  const fill = (x0, y0, w, h, v) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) L[y * 256 + x] = v; };
  fill(2, 6, 28, 13, bg);
  fill(11, 4, 19, 2, bg);                                          // 「週間予報　」 뒤 지역 이름(카트가 씀)
  fill(13, 21, 2, 2, 1); fill(16, 21, 5, 2, 1); fill(22, 21, 8, 2, 1);
}

// 값을 넣어 그리기 → 조각마다 칸 픽셀(색 번호 배열)
export async function renderPieces(pg, bgOf, lang = 'ja') {   // lang: 한국어판(12/27)
  const out = Object.fromEntries(KINDS.map(k => [k[0], []]));
  const cut = (R, x0, y0, w, h) => { const c = []; for (let cy = 0; cy < h; cy++) for (let cx = 0; cx < w; cx++) { const px = []; for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) px.push(R.L[((y0 + cy) * 8 + y) * 256 + (x0 + cx) * 8 + x]); c.push(px); } return c; };
  const draw = async (days, now) => { await pg.evaluate(([o]) => FC_EXPORT.wx(o), [{ days, now }]); return pg.evaluate(l => FC_EXPORT.raster(200, l, 0), lang); };
  // 7칸씩 값을 바꿔 가며
  const N = Math.max(32, NT + 1);
  for (let base = 0; base < N; base += 7) {
    const days = [], vals = [];
    for (let i = 0; i < 7; i++) {
      const v = base + i;
      vals.push(v);
      days.push([v < 31 ? String(v + 1) : '', v < 7 ? WD[v] : '', ICONS[v % 6] || 'cloud', v < NT ? TMIN + v : '', v < NT ? TMIN + v : '', v < 11 ? v * 10 : '']);
    }
    const now = { k: ICONS[(base % 6)] || 'cloud', t: base < NT ? TMIN + base : '', pop: base < 11 ? base * 10 : '' };
    const R = await draw(days, now);
    for (const [name, w, h, xf, y, n] of KINDS) {
      if (name.startsWith('n')) continue;
      for (let i = 0; i < 7; i++) { const v = vals[i]; if (v >= n) continue;
        // 마지막 번호는 「없음」(빈칸): 아래에서 따로
        let key = v; if (name === 'icon') { if (v >= 6) continue; } else if (v === n - 1) continue;
        if (name === 'icon' && v % 6 === 0) continue;
        out[name][key] = cut(R, xf(i), y, w, h);
      }
    }
    // 아래 띠는 한 번에 하나
    for (const [name, w, h, xf, y, n] of KINDS) {
      if (!name.startsWith('n')) continue;
      const v = name === 'nicon' ? base % 6 : base;
      if (name === 'nicon' && (v === 0 || base >= 6)) continue;
      if (name !== 'nicon' && v >= n - 1) continue;
      out[name][v] = cut(R, xf(0), y, w, h);
    }
  }
  // 아래 띠는 base 가 7씩이라 빠진 값 채우기
  for (const [name, w, h, xf, y, n] of KINDS) {
    if (!name.startsWith('n')) continue;
    for (let v = 0; v < n; v++) {
      if (out[name][v]) continue;
      const blank = name === 'nicon' ? v === 0 : v === n - 1;
      if (blank) continue;
      const now = { k: name === 'nicon' ? ICONS[v] : 'cloud', t: name === 'nt' ? TMIN + v : 0, pop: name === 'npop' ? v * 10 : 0 };
      const R = await draw([...Array(7)].map(() => ['', '', 'cloud', '', '', '']), now);
      out[name][v] = cut(R, xf(0), y, w, h);
    }
  }
  // 주간 아이콘 빠진 값
  for (let v = 1; v < 6; v++) if (!out.icon[v]) {
    const R = await draw([...Array(7)].map(() => ['', '', ICONS[v], '', '', '']), { k: 'cloud', t: '', pop: '' });
    out.icon[v] = cut(R, colX(0) + 1, 10, 2, 2);
  }
  // 빈칸 조각: 주간은 바탕색, 띠는 파랑
  for (const [name, w, h, , , n] of KINDS) {
    const fillv = name.startsWith('n') ? 1 : bgOf;
    const blank = [...Array(w * h)].map(() => Array(64).fill(fillv));
    if (name === 'icon' || name === 'nicon') out[name][0] = blank; else out[name][n - 1] = blank;
  }
  await pg.evaluate(() => FC_EXPORT.wx(null));
  return out;
}

export function maskOf(px, bg) { let m = 0; for (const v of px) if (v !== bg) m |= 1 << v; return m; }

// 페이지 팔레트(slots)로 타일 만들기. 반환: chr(Buffer), 조각 표 asm
export function packPieces(pieces, slots, bg, tileBase, label) {
  const dict = new Map([['0'.repeat(32), -1]]), tiles = [];
  const asm = [], errs = [];
  const tileOf = px => {
    const m = maskOf(px, bg);
    const pi = slots.findIndex(s => [...Array(8).keys()].every(c => !(m >> c & 1) || s.includes(c)));
    if (pi < 0) { errs.push(`색 ${m.toString(2)}`); return [0, 0]; }
    const t = Buffer.alloc(16);
    for (let i = 0; i < 64; i++) { const v = px[i] === bg ? 0 : slots[pi].indexOf(px[i]) + 1; const y = i >> 3, x = i & 7; if (v & 1) t[y] |= 0x80 >> x; if (v & 2) t[y + 8] |= 0x80 >> x; }
    const k = t.toString('hex');
    let id = dict.get(k);
    if (id == null) { id = tiles.length; dict.set(k, id); tiles.push(t); }
    if (id < 0) return [0, pi << 6];                      // 빈 타일 = 0번(바탕)
    const abs = tileBase + id;
    return [abs & 255, ((abs >> 8) & 63) | (pi << 6)];
  };
  for (const [name, w, h, , , n] of KINDS) {
    const lo = [], hi = [];
    for (let v = 0; v < n; v++) {
      const cells = pieces[name][v];
      if (!cells) { errs.push(`${name} ${v} 없음`); continue; }
      const nt = [], ex = [];
      for (const px of cells) { const [a, b] = tileOf(px); nt.push(a); ex.push(b); }
      asm.push(`${label}_${name}_${v}: .byte ${[...nt, ...ex].map(x => '$' + x.toString(16).padStart(2, '0')).join(',')}`);
      lo.push(`<${label}_${name}_${v}`); hi.push(`>${label}_${name}_${v}`);
    }
    asm.push(`${label}_${name}_lo: .byte ${lo.join(',')}`, `${label}_${name}_hi: .byte ${hi.join(',')}`);
  }
  return { chr: Buffer.concat(tiles), ntiles: tiles.length, asm, errs };
}

export const TEMP_MIN = TMIN, TEMP_N = NT;

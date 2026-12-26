// 실시간 데이터 → 카트용 바이너리 (docs/format.md 6장, type 5)
// dist/realtime/ja/*.json → dist/rt/ja/ + dist/rt/ko/(12/27 한국어판: 이름 글자 조각만 한국어. w*.rt 는 숫자뿐이라 ja 하나를 같이 씀)
//   wregions.rt  지역 목록(都道府県 → 구역) + 이름 글자 조각
//   w<코드>.rt   구역별 날씨(숫자·아이콘 번호만, 이름 없음)
//   quake.rt     최근 지진(진앙 이름·쓰나미 문구 글자 조각, 지도 좌표 포함)
//   quake.st     전광판 지진 조각(kind 1, 4장 형식)
// 글자는 renderer(목업 글꼴)로 그려 1비트 타일로 넣는다. 카트에 일본어 글꼴 전체가 없어도 이름을 띄울 수 있게.
import { readFile, writeFile, mkdir, readdir } from 'node:fs/promises';
import { crc32, packStrip, openRenderer } from './broadcast.mjs';
import { quakeAreaKo, unknown as koUnknown } from '../i18n/ko_names.mjs';

const SRC = 'dist/realtime/ja';
const ICON = { sun: 1, sunc: 2, cloud: 3, rain: 4, snow: 5 };
const INT = { '1': 1, '2': 2, '3': 3, '4': 4, '5-': 5, '5+': 6, '6-': 7, '6+': 8, '7': 9 };
const s8 = v => (v == null ? 0x80 : (v < 0 ? 256 + Math.max(-127, v) : Math.min(127, v)));
const u8p = v => (v == null ? 255 : v);
const jstParts = iso => { const d = new Date(new Date(iso).getTime() + 9 * 3600e3); return [d.getUTCFullYear() - 2000, d.getUTCMonth() + 1, d.getUTCDate(), d.getUTCHours(), d.getUTCMinutes()]; };

// ---------- 글자 조각 표 (1비트 타일, 같은 모양은 한 번만) ----------
class Strings {
  constructor() { this.pool = [Buffer.alloc(8)]; this.dict = new Map([['0000000000000000', 0]]); this.list = []; }
  add(T) {   // T: renderer ticker 결과 {w, L}
    const { w, L } = T; let x0 = w, x1 = -1;
    for (let y = 0; y < 16; y++) for (let x = 0; x < w; x++) if (L[y * w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
    if (x1 < 0) { this.list.push({ cols: 0, idx: [] }); return this.list.length - 1; }
    x0 &= ~7; const cols = Math.min(64, ((x1 - x0) >> 3) + 1), idx = [];
    for (let r = 0; r < 2; r++) for (let c = 0; c < cols; c++) {
      const t = Buffer.alloc(8);
      for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) if (L[(r * 8 + y) * w + x0 + c * 8 + x]) t[y] |= 0x80 >> x;
      const k = t.toString('hex'); let id = this.dict.get(k);
      if (id == null) { id = this.pool.length; this.dict.set(k, id); this.pool.push(t); }
      idx.push(id);
    }
    this.list.push({ cols, idx }); return this.list.length - 1;
  }
  // 여러 줄: 앞 줄들은 w열로 채워 이어 붙임(카트가 w열마다 다음 줄로)
  addLines(Ts, w) {
    const parts = Ts.map(T => { const i = this.add(T); return this.list.pop(); });
    const top = [], bot = [];
    parts.forEach((p, li) => {
      const n = li < parts.length - 1 ? w : p.cols;
      for (let c = 0; c < n; c++) { top.push(c < p.cols ? p.idx[c] : 0); bot.push(c < p.cols ? p.idx[p.cols + c] : 0); }
    });
    this.list.push({ cols: top.length, idx: [...top, ...bot] }); return this.list.length - 1;
  }
  // [nstr u16][ntiles u16] then per string [cols u8][idx u16 × cols×2] then tiles 8B each
  bytes() {
    const parts = [Buffer.alloc(4)]; parts[0].writeUInt16LE(this.list.length, 0); parts[0].writeUInt16LE(this.pool.length, 2);
    for (const s of this.list) { const b = Buffer.alloc(1 + s.idx.length * 2); b[0] = s.cols; s.idx.forEach((v, i) => b.writeUInt16LE(v, 1 + i * 2)); parts.push(b); }
    return Buffer.concat([...parts, ...this.pool]);
  }
}

// 공통 머리 16바이트: "FCRT", version, kind, id(u16), updated(u32 UNIX), body_crc(u32), 예약 2
function wrap(kind, id, updatedIso, body) {
  const h = Buffer.alloc(16);
  h.write('FCRT', 0, 'ascii'); h[4] = 1; h[5] = kind; h.writeUInt16LE(id, 6);
  h.writeUInt32LE(updatedIso ? Math.floor(new Date(updatedIso).getTime() / 1000) : 0, 8); h.writeUInt32LE(crc32(body), 12);
  return Buffer.concat([h, body]);
}

async function writeIfChanged(path, buf) {
  try { const old = await readFile(path); if (old.equals(buf)) return false; } catch {}
  await writeFile(path, buf); return true;
}

async function main() {
  const { browser, pg } = await openRenderer();
  let changed = 0;
  for (const LANG of ['ja', 'ko']) changed += await one(pg, LANG);
  await browser.close();
  if (koUnknown.size) console.log('한국어로 못 옮긴 진앙 이름(일본어 그대로):', [...koUnknown].join(', '));
  console.log(`바뀐 파일 ${changed}개`);
}

async function one(pg, LANG) {
  const OUT = `dist/rt/${LANG}`, KO = LANG === 'ko';
  await mkdir(OUT, { recursive: true });
  await pg.evaluate(l => FC_EXPORT.lang(l), LANG);
  const KP = KO ? await pg.evaluate(() => FC_EXPORT.koPlace()) : null;
  const strip = t => pg.evaluate(([s]) => FC_EXPORT.ticker(s, 7), [t]);
  let changed = 0;

  // ----- 지역 목록 (kind 2) -----
  const reg = JSON.parse(await readFile(`${SRC}/wx_regions.json`, 'utf8'));
  const RG = await pg.evaluate(() => FC_EXPORT.regions());   // 목업의 짧은 이름(週間予報　東京 의 「東京」)
  // 都道府県로 묶기 (北海道·鹿児島·沖縄은 여러 予報区를 하나로)
  const prefOf = g => g.office.startsWith('01') ? '北海道' : g.office.startsWith('46') ? '鹿児島県' : g.office.startsWith('47') ? '沖縄県' : g.name;
  const prefs = [];
  for (const g of [...reg.groups].sort((a, b) => a.office < b.office ? -1 : 1)) {
    const pn = prefOf(g); let p = prefs.find(x => x.name === pn);
    if (!p) prefs.push(p = { name: pn, areas: [] });
    for (const a of g.areas) p.areas.push({ code: +a.key, name: a.name === g.name && !pn.startsWith('北海道') && !pn.startsWith('沖縄') ? pn : a.name });
  }
  const S = new Strings(), body = [];
  const hdr = Buffer.alloc(2); hdr[0] = prefs.length; body.push(hdr);
  for (const p of prefs) {
    const b = Buffer.alloc(4); b.writeUInt16LE(S.add(await strip(KO ? KP.pref[p.name] || p.name : p.name)), 0); b[2] = p.areas.length; body.push(b);
    const pi = S.list.length - 1;   // 방금 넣은 都道府県 이름 조각
    for (const a of p.areas) {
      // [코드 u32][이름 조각 u16][짧은 이름 조각 u16] — 이름이 都道府県와 같으면 같은 조각 번호(카트가 900에서 겹쳐 쓰지 않게)
      const e = Buffer.alloc(8); e.writeUInt32LE(a.code, 0);
      const ck = String(a.code).padStart(6, '0'), ka = KO && KP.area[ck];
      const an = ka ? ka[0].replace(KP.pref[p.name] + ' ', '') : a.name;   // 한국어: 구역 이름(都道府県 뺀 것)
      e.writeUInt16LE(a.name === p.name ? pi : S.add(await strip(an)), 4);
      const sh = ka ? ka[1] : RG[ck]?.short || a.name;
      e.writeUInt16LE(S.add(await strip(sh)), 6); body.push(e);
    }
  }
  body.push(S.bytes());
  const regBuf = wrap(2, 0, null, Buffer.concat(body));
  if (await writeIfChanged(`${OUT}/wregions.rt`, regBuf)) changed++;
  console.log(`${LANG}/wregions.rt: 都道府県 ${prefs.length}, 구역 ${prefs.reduce((n, p) => n + p.areas.length, 0)}, 글자 타일 ${S.pool.length}, ${regBuf.length}B`);

  // ----- 구역별 날씨 (kind 3) — 숫자뿐이라 일본어판에만(한국어판 카트도 rt/ja/w*.rt 를 받음) -----
  const files = KO ? [] : (await readdir(SRC)).filter(f => /^wx_\d{6}\.json$/.test(f));
  let wsz = 0;
  for (const f of files) {
    const w = JSON.parse(await readFile(`${SRC}/${f}`, 'utf8'));
    const b = [];
    const now = Buffer.alloc(4); now[0] = s8(w.now?.temp); now[1] = w.now ? jstParts(w.now.time)[3] : 255; now[2] = w.days.length; now[3] = w.pops.length; b.push(now);
    for (const d of w.days) { const t = w.temps.find(x => x.date === d.date) || {}; const e = Buffer.alloc(6); e[0] = +d.date.slice(5, 7); e[1] = +d.date.slice(8, 10); e[2] = ICON[d.k] || 0; e[3] = s8(t.hi); e[4] = s8(t.lo); const ps = w.pops.filter(p => jstParts(p.time).slice(1, 3).join() === [e[0], e[1]].join() && p.pop != null).map(p => p.pop); e[5] = ps.length ? Math.max(...ps) : 255; b.push(e); }
    for (const p of w.pops) { const [, mo, da, h] = jstParts(p.time); const e = Buffer.from([mo, da, h, u8p(p.pop)]); b.push(e); }
    const wk = Buffer.alloc(1); wk[0] = w.week.length; b.push(wk);
    for (const d of w.week) { const e = Buffer.alloc(7); e[0] = +d.date.slice(5, 7); e[1] = d.day; e[2] = '日月火水木金土'.indexOf(d.wd); e[3] = ICON[d.k] || 0; e[4] = s8(d.hi); e[5] = s8(d.lo); e[6] = u8p(d.pop); b.push(e); }
    const buf = wrap(3, 0, w.report, Buffer.concat(b));
    wsz += buf.length;
    if (await writeIfChanged(`${OUT}/w${w.key}.rt`, buf)) changed++;
  }
  if (files.length) console.log(`w*.rt: ${files.length}개, 평균 ${Math.round(wsz / files.length)}B`);

  // ----- 지진 (kind 1) + 전광판 조각 -----
  const q = JSON.parse(await readFile(`${SRC}/quake.json`, 'utf8'));
  const QS = new Strings(), qb = [];
  const list = (q.list || []).slice(0, 7);
  const qh = Buffer.alloc(2); qh[0] = list.length; qb.push(qh);
  for (const e of list) {
    const b = Buffer.alloc(16), t = jstParts(e.time);
    t.forEach((v, i) => { b[i] = v; });
    b[5] = INT[e.maxInt] || 0; b[6] = e.mag == null ? 255 : Math.round(e.mag * 10); b[7] = e.depth == null ? 255 : Math.min(254, e.depth);
    const xy = e.lat == null ? { x: 255, y: 255 } : await pg.evaluate(([a, o]) => FC_EXPORT.qproj(a, o), [e.lat, e.lon]);
    b[8] = xy.x; b[9] = xy.y;                       // 화면 좌표(px). 255 = 없음
    b[10] = e.tsunamiSafe ? 1 : 0;
    let an = KO ? quakeAreaKo(e.show.area) : e.show.area;
    if (KO) {   // 401 목록은 한 줄 20열: 넘치면 띄어쓰기를 빼고, 그래도 넘치면 끝의 「지방」을 뺌(12/27 Da.D)
      const cols = t => pg.evaluate(x => FC_EXPORT.strCols(x), t);
      if (await cols(an) > 20) an = an.replace(/ /g, '');
      if (await cols(an) > 20) an = an.replace(/지방$/, '');
    }
    const lines = (await pg.evaluate(([t, l]) => FC_EXPORT.wrap(t, 15, l), [an, LANG])).slice(0, 2);   // 400 화면과 같은 줄바꿈(15열)
    b.writeUInt16LE(QS.addLines(await Promise.all(lines.map(strip)), 15), 11);
    // 400 화면은 15열 한 줄: 기상청 문구를 짧게
    const ts = !e.show.tsunami ? null : e.tsunamiSafe ? (KO ? '쓰나미 안정적' : '津波の心配なし') : /海面変動/.test(e.show.tsunami) ? (KO ? '해면 변동 있음' : '海面変動あり') : (KO ? '쓰나미 정보 주의' : '津波情報に注意');
    b.writeUInt16LE(ts ? QS.add(await strip(ts)) : 0xFFFF, 13);
    qb.push(b);
  }
  qb.push(QS.bytes());
  const qBuf = wrap(1, 0, q.updated || null, Buffer.concat(qb));
  if (await writeIfChanged(`${OUT}/quake.rt`, qBuf)) changed++;
  console.log(`${LANG}/quake.rt: ${list.length}건, ${qBuf.length}B`);
  if (q.latest) {
    const L0 = q.latest, tm = jstParts(L0.time), two = n => String(n).padStart(2, '0'), MI = { '5-': '5약', '5+': '5강', '6-': '6약', '6+': '6강' };
    const tk = KO ? `◆[지진] ${two(tm[3])}시 ${two(tm[4])}분경  ${quakeAreaKo(L0.area) || '조사 중'}  최대 진도 ${MI[L0.maxInt] || L0.maxInt || '-'}` : '◆【地震】' + L0.show.ticker;
    const T = await pg.evaluate(([t]) => FC_EXPORT.ticker(t, 2), [tk]);
    const st = packStrip(T, 1, 0, 0);
    if (st && await writeIfChanged(`${OUT}/quake.st`, st)) changed++;
    console.log(`${LANG}/quake.st: 「${tk}」 ${st.length}B`);
  }
  return changed;
}
main().catch(e => { console.error(e); process.exit(1); });

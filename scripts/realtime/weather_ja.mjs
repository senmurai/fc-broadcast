// 200 天気: 기상청 예보 JSON + 아메다스로 전국 一次細分区域별 dist/realtime/ja/wx_<지역코드>.json 을 만든다.
// 출처: 気象庁ホームページ (forecast / amedas). 등록 불필요. 표시용 데이터라 형식이 바뀔 수 있음 → 실패해도 이전 파일 유지.
import { getJSON, get, writeIfChanged, jst } from './lib.mjs';

const BASE = process.env.JMA_BASE || 'https://www.jma.go.jp/bosai';
// 주간 예보는 一次細分区域보다 넓은 단위인 곳이 많아 대체가 흔하다 → 로그 생략
const QUIET = new Set(['주간 지역', '주간 기온 지점']);
const OUTDIR = 'dist/realtime/ja';

// 날씨 코드 → 목업 아이콘(sun / sunc / cloud / rain / snow)
function iconOf(code) {
  const c = Number(code);
  if (!c) return null;
  const h = Math.floor(c / 100);
  if (h === 1) return [100, 123, 124, 130, 131].includes(c) ? 'sun' : 'sunc';
  if (h === 2) return 'cloud';
  if (h === 3) return 'rain';
  if (h === 4) return 'snow';
  return 'cloud';
}
const num = v => (v === '' || v == null || isNaN(Number(v)) ? null : Math.round(Number(v)));
const dayKey = iso => { const t = jst(iso); return `${t.y}-${String(t.mo).padStart(2, "0")}-${String(t.d).padStart(2, "0")}`; };
const pick = (areas, code, what) => {
  const a = areas.find(x => x.area?.code === code);
  if (!a && code && !QUIET.has(what)) console.log(`  ${what}: ${code} 없음 → ${areas[0]?.area?.code}(${areas[0]?.area?.name}) 사용`);
  return a || areas[0];
};

async function amedasMap() {
  try {
    const t = (await get(`${BASE}/amedas/data/latest_time.txt`)).trim();
    const d = new Date(t), j = jst(t);
    const stamp = `${j.y}${String(j.mo).padStart(2, '0')}${String(j.d).padStart(2, '0')}${String(j.h).padStart(2, '0')}${String(j.mi).padStart(2, '0')}00`;
    if (isNaN(d)) throw new Error('시각 읽기 실패: ' + t);
    return { time: t, map: await getJSON(`${BASE}/amedas/data/map/${stamp}.json`) };
  } catch (e) { console.log('아메다스 실패: ' + e.message); return null; }
}

// 아메다스 지점의 오늘 최고·최저(지금까지). 지도 파일에는 없고 지점 파일(3시간 묶음)의 마지막 항목에 있음.
const amDay = new Map();
async function amedasDay(id, time) {
  if (!id || !time) return null;
  if (amDay.has(id)) return amDay.get(id);
  let v = null;
  try {
    const j = jst(time), hh = String(Math.floor(j.h / 3) * 3).padStart(2, '0');
    const d = await getJSON(`${BASE}/amedas/data/point/${id}/${j.y}${String(j.mo).padStart(2, '0')}${String(j.d).padStart(2, '0')}_${hh}.json`);
    const last = d[Object.keys(d).sort().pop()];
    const g = k => (last?.[k] && last[k][1] === 0 ? Math.round(Number(last[k][0])) : null);
    v = { hi: g('maxTemp'), lo: g('minTemp') };
  } catch (e) { v = null; }
  amDay.set(id, v);
  return v;
}

function build(r, fc, am, ad) {
  const [short, week] = fc;
  const ts = short.timeSeries;
  // 1) 오늘·내일·모레 날씨
  const wA = pick(ts[0].areas, r.area, '날씨 지역');
  const days = ts[0].timeDefines.map((t, i) => ({ date: dayKey(t), code: wA.weatherCodes?.[i] || null, k: iconOf(wA.weatherCodes?.[i]), text: (wA.weathers?.[i] || '').replace(/\u3000/g, ' ') }));
  // 2) 6시간 강수확률
  const pA = pick(ts[1].areas, r.area, '강수 지역');
  const pops = ts[1].timeDefines.map((t, i) => ({ time: t, pop: num(pA.pops?.[i]) }));
  // 3) 기온 (00:00 = 그날 최저, 09:00 = 그날 최고)
  const tA = pick(ts[2].areas, r.city, '기온 지점');
  const temps = {};
  ts[2].timeDefines.forEach((t, i) => {
    const k = dayKey(t), h = jst(t).h, v = num(tA.temps?.[i]);
    temps[k] ??= {};
    if (h === 0) temps[k].lo ??= v; else temps[k].hi ??= v;
  });
  // 4) 주간 (7일)
  const wk = week?.timeSeries || [];
  const wwA = wk[0] ? pick(wk[0].areas, r.week, '주간 지역') : null;
  const wtA = wk[1] ? pick(wk[1].areas, r.weekCity, '주간 기온 지점') : null;
  const weekDays = (wk[0]?.timeDefines || []).map((t, i) => {
    const k = dayKey(t), j = jst(t);
    let hi = num(wtA?.tempsMax?.[i]), lo = num(wtA?.tempsMin?.[i]);
    if (hi == null) hi = temps[k]?.hi ?? null;
    if (lo == null) lo = temps[k]?.lo ?? null;
    let pop = num(wwA?.pops?.[i]);
    if (pop == null) { const ps = pops.filter(p => dayKey(p.time) === k && p.pop != null).map(p => p.pop); pop = ps.length ? Math.max(...ps) : null; }
    return { date: k, day: j.d, wd: '日月火水木金土'[j.wd], code: wwA?.weatherCodes?.[i] || null, k: iconOf(wwA?.weatherCodes?.[i]), hi, lo, pop };
  });
  // 5) 지금 기온 (아메다스)
  let now = null;
  const s = am?.map?.[r.amedas];
  if (s?.temp && s.temp[1] === 0) now = { temp: num(s.temp[0]), time: am.time };
  // 6) 오늘 최저: 기상청은 오늘 아침 최저를 이미 지난 뒤(5시 이후 발표)에는 내지 않고, 그 자리에 최고와 같은 값을 넣음
  //    (그래서 「17℃/17℃」). 발표일 = 오늘이고 최저 = 최고이면 버리고, 아메다스의 오늘 관측 최저로 채움(없으면 「-」)
  const today = dayKey(short.reportDatetime);
  if (temps[today] && temps[today].lo != null && temps[today].lo === temps[today].hi) temps[today].lo = null;
  if (temps[today] && temps[today].lo == null && ad?.lo != null) temps[today].lo = ad.lo;
  // 7) 오늘 최고·최저가 예보에서 빠졌으면(17시 발표부터는 오늘 최고도 빠짐) 아메다스의 오늘 관측값으로 채움 (12/26 Da.D)
  const day0 = jst(new Date().toISOString());
  const todayNow = `${day0.y}-${String(day0.mo).padStart(2, '0')}-${String(day0.d).padStart(2, '0')}`;
  if (am && ad && dayKey(am.time) === todayNow && (ad.hi != null || ad.lo != null)) {
    temps[todayNow] ??= {};
    const T = temps[todayNow];
    if (T.hi == null && ad.hi != null) T.hi = ad.hi;
    if (T.lo == null && ad.lo != null) T.lo = ad.lo;
  }
  for (const d of weekDays) if (d.date === today && temps[today]) d.lo = temps[today].lo;
  return {
    format: 1,
    source: '気象庁ホームページより加工',
    key: r.key, name: r.name, short: r.short,
    office: short.publishingOffice, report: short.reportDatetime, weekReport: week?.reportDatetime || null,
    now, days, pops, temps: Object.entries(temps).map(([date, v]) => ({ date, ...v })), week: weekDays
  };
}

// 전국 지역 목록을 기상청 상수 파일에서 만든다.
// area.json: offices(府県予報区) / class10s(一次細分区域) 이름
// forecast_area.json: 府県予報区 → [{class10, amedas[]}] (기온 지점 = 아메다스 지점)
// 자기 예보 파일이 없는 府県予報区 → 예보가 실려 있는 파일 (十勝は釧路, 奄美は鹿児島)
const FILE_OF = { '014030': '014100', '460040': '460100' };

async function regionList() {
  const area = await getJSON(`${BASE}/common/const/area.json`);
  let fa = {};
  try { fa = await getJSON(`${BASE}/forecast/const/forecast_area.json`); } catch (e) { console.log('forecast_area.json 실패: ' + e.message); }
  const list = [];
  for (const [office, o] of Object.entries(area.offices || {})) {
    for (const c10 of o.children || []) {
      const c = area.class10s?.[c10];
      if (!c) continue;
      const m = (fa[office] || []).find(x => x.class10 === c10);
      const am = m?.amedas?.[0] || null;
      list.push({ key: c10, office, file: FILE_OF[office] || office, officeName: o.name, area: c10, name: o.name === c.name ? o.name : `${o.name}　${c.name}`, short: c.name, city: am, amedas: am, week: c10, weekCity: am });
    }
  }
  return list;
}

async function main() {
  let regions = [];
  try { regions = await regionList(); } catch (e) { console.log('지역 목록 실패: ' + e.message); }
  if (!regions.length) { console.log('지역 목록 없음 → 중단(이전 파일 유지)'); process.exitCode = 1; return; }
  console.log(`지역 ${regions.length}곳, 府県予報区 ${new Set(regions.map(r => r.office)).size}곳`);
  const am = await amedasMap();
  const cache = new Map();
  let ok = 0, fail = 0;
  const done = [];
  for (const r of regions) {
    try {
      if (!cache.has(r.file)) cache.set(r.file, await getJSON(`${BASE}/forecast/data/forecast/${r.file}.json`));
      const ad = await amedasDay(r.amedas, am?.time);   // 오늘 관측 최고·최저(예보에서 빠진 것 채우기)
      await writeIfChanged(`${OUTDIR}/wx_${r.key}.json`, build(r, cache.get(r.file), am, ad));
      done.push(r); ok++;
    } catch (e) { console.log(`[${r.key}] ${r.name} 실패(이전 파일 유지): ${e.message}`); fail++; }
  }
  // 지역 고르기 화면용: 都道府県(府県予報区) → 地域
  const groups = [];
  for (const r of regions) {
    let g = groups.find(x => x.office === r.office);
    if (!g) groups.push(g = { office: r.office, name: r.officeName, areas: [] });
    g.areas.push({ key: r.key, name: r.short, file: `wx_${r.key}.json` });
  }
  await writeIfChanged(`${OUTDIR}/wx_regions.json`, { format: 2, source: '気象庁ホームページより加工', groups });
  console.log(`성공 ${ok}, 실패 ${fail}`);
  if (!ok && fail) process.exitCode = 1;
}
main().catch(e => { console.error(e); process.exit(1); });

// 200 天気: 기상청 예보 JSON + 아메다스로 지역별 dist/realtime/ja/wx_<key>.json 을 만든다.
// 출처: 気象庁ホームページ (forecast / amedas). 등록 불필요. 표시용 데이터라 형식이 바뀔 수 있음 → 실패해도 이전 파일 유지.
import { getJSON, get, readJSON, writeIfChanged, jst } from './lib.mjs';

const BASE = process.env.JMA_BASE || 'https://www.jma.go.jp/bosai';
const CFG = process.env.WX_CONFIG || 'config/weather_ja.json';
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
  if (!a) console.log(`  ${what}: ${code} 없음 → ${areas[0]?.area?.code}(${areas[0]?.area?.name}) 사용. 있는 코드: ${areas.map(x => x.area.code + x.area.name).join(' ')}`);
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

function build(r, fc, am) {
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
  return {
    format: 1,
    source: '気象庁ホームページより加工',
    key: r.key, name: r.name, short: r.short,
    office: short.publishingOffice, report: short.reportDatetime, weekReport: week?.reportDatetime || null,
    now, days, pops, temps: Object.entries(temps).map(([date, v]) => ({ date, ...v })), week: weekDays
  };
}

async function main() {
  const { regions } = await readJSON(CFG, { regions: [] });
  const am = await amedasMap();
  const cache = new Map();
  let ok = 0, fail = 0;
  for (const r of regions) {
    console.log(`[${r.key}] ${r.name}`);
    try {
      if (!cache.has(r.office)) cache.set(r.office, await getJSON(`${BASE}/forecast/data/forecast/${r.office}.json`));
      await writeIfChanged(`${OUTDIR}/wx_${r.key}.json`, build(r, cache.get(r.office), am));
      ok++;
    } catch (e) { console.log(`  실패(이전 파일 유지): ${e.message}`); fail++; }
  }
  // 지역 목록 (카트의 지역 고르기 화면용)
  await writeIfChanged(`${OUTDIR}/wx_regions.json`, { format: 1, regions: regions.map(({ key, name, short }) => ({ key, name, short, file: `wx_${key}.json` })) });
  console.log(`성공 ${ok}, 실패 ${fail}`);
  if (!ok && fail) process.exitCode = 1;
}
main().catch(e => { console.error(e); process.exit(1); });

// 400 災害情報: 기상청 방재정보 XML(지진)에서 최근 지진을 모아 dist/realtime/ja/quake.json 을 만든다.
// 출처: 気象庁防災情報XML (政府標準利用規約). 등록 불필요.
// 환경변수 FEED_URLS 로 피드 주소를 바꿀 수 있다(시험용 file: 주소 등).
import { XMLParser } from 'fast-xml-parser';
import { get, readJSON, writeIfChanged, half, jst, two } from './lib.mjs';

const OUT = 'dist/realtime/ja/quake.json';
const SEEN = 'state/quake_seen.json';   // 이미 읽은 전문 주소 (같은 전문을 10분마다 다시 받지 않도록)
const FEEDS = (process.env.FEED_URLS ||
  'https://www.data.jma.go.jp/developer/xml/feed/eqvol.xml https://www.data.jma.go.jp/developer/xml/feed/eqvol_l.xml').split(/\s+/).filter(Boolean);
const KEEP = 10;          // 기억해 둘 지진 수
const WANT = ['震源・震度に関する情報', '震度速報', '震源に関する情報'];
const RANK = { '震度速報': 1, '震源に関する情報': 2, '震源・震度に関する情報': 3 };
const INT_ORDER = ['1', '2', '3', '4', '5-', '5+', '6-', '6+', '7'];
const INT_TEXT = { '5-': '5弱', '5+': '5強', '6-': '6弱', '6+': '6強' };

const xp = new XMLParser({ ignoreAttributes: false, attributeNamePrefix: '@', removeNSPrefix: true, textNodeName: '#t', parseTagValue: false });
const arr = x => (x == null ? [] : Array.isArray(x) ? x : [x]);
const txt = x => (x == null ? '' : typeof x === 'object' ? String(x['#t'] ?? '') : String(x)).trim();

function maxIntOf(intensity) {
  // Body/Intensity/Observation/MaxInt, 없으면 Pref/Area 중 최대
  const obs = intensity?.Observation;
  let m = txt(obs?.MaxInt);
  if (!m) for (const p of arr(obs?.Pref)) for (const a of arr(p.Area)) {
    const v = txt(a.MaxInt);
    if (INT_ORDER.indexOf(v) > INT_ORDER.indexOf(m)) m = v;
  }
  return m || null;
}
function maxAreaOf(intensity, mi) {
  // 震度速報에는 진원이 없으므로 최대 진도 지역 이름을 대신 쓴다
  for (const p of arr(intensity?.Observation?.Pref)) for (const a of arr(p.Area)) if (txt(a.MaxInt) === mi) return txt(a.Name);
  return null;
}

function parseReport(xml, url) {
  const R = xp.parse(xml).Report;
  if (!R) return null;
  const ctl = R.Control, head = R.Head, body = R.Body || {};
  const status = txt(ctl?.Status);
  if (status !== '通常') return { skip: `상태 ${status}` };
  const title = txt(ctl?.Title);
  const id = txt(head?.EventID);
  const infoType = txt(head?.InfoType);
  if (infoType === '取消') return { id, cancel: true, title };
  const eq = body.Earthquake;
  const time = txt(eq?.OriginTime) || txt(eq?.ArrivalTime) || txt(head?.TargetDateTime);
  const mi = maxIntOf(body.Intensity);
  let area = txt(eq?.Hypocenter?.Area?.Name) || null;
  let mag = null, magText = null;
  if (eq?.Magnitude != null) {
    const m = eq.Magnitude, v = txt(m), desc = half(typeof m === 'object' ? m['@description'] : '');
    mag = v && v !== 'NaN' ? Number(v) : null;
    magText = mag != null ? 'M' + mag.toFixed(1) : (desc ? desc.replace(/^Ｍ|^M/, 'M') : null);
  }
  if (!area && mi) area = maxAreaOf(body.Intensity, mi);
  // 진앙 좌표 "+35.7+140.1-70000/" → 위도·경도·깊이(km). 지도 표시용
  let lat = null, lon = null, depth = null;
  const co = eq?.Hypocenter?.Area?.Coordinate;
  const cm = txt(co).match(/^([+-][\d.]+)([+-][\d.]+)(?:([+-]\d+))?/);
  if (cm) { lat = Number(cm[1]); lon = Number(cm[2]); depth = cm[3] != null ? Math.round(-Number(cm[3]) / 1000) : null; }
  // 쓰나미 문구: 고정부가문 0215 = 津波の心配なし
  const fc = body.Comments?.ForecastComment;
  const fcText = txt(fc?.Text).split(/\n/)[0] || null;
  const fcCode = txt(fc?.Code);
  const tsunami = fcText ? fcText.replace(/^この地震による/, '').replace(/。$/, '') : null;
  return {
    id, title, rank: RANK[title] || 0, report: txt(head?.ReportDateTime), time, area, maxInt: mi, mag, magText, lat, lon, depth,
    tsunami, tsunamiSafe: /(^|\s)0215(\s|$)/.test(fcCode), url
  };
}

function display(q) {
  const t = jst(q.time);
  const mi = q.maxInt ? (INT_TEXT[q.maxInt] || q.maxInt) : null;
  return {
    id: q.id, time: q.time, area: q.area, maxInt: q.maxInt, mag: q.mag, lat: q.lat ?? null, lon: q.lon ?? null, depth: q.depth ?? null, tsunamiSafe: q.tsunamiSafe, kind: q.title,
    // 화면용 글자 (목업 400 그대로)
    show: {
      when: `${t.mo}月${t.d}日　${two(t.h)}時${two(t.mi)}分ごろ`,
      date: `${t.mo}/${t.d}`,
      area: q.area || '調査中',
      maxInt: mi || '-',
      mag: q.magText || '',
      tsunami: q.tsunami || '',
      ticker: `${two(t.h)}時${two(t.mi)}分ごろ　${q.area || '調査中'}　最大震度${mi || '-'}`
    }
  };
}

async function main() {
  const old = await readJSON(OUT, { list: [] });
  const byId = new Map((old.list || []).map(q => [q.id, { ...q, rank: RANK[q.kind] || 0, report: q.report || '' }]));
  const done = new Set(await readJSON(SEEN, []));
  const seen = new Set();
  let entries = 0, fetched = 0, errors = 0, feedFail = 0;
  for (const f of FEEDS) {
    let feed;
    try { feed = xp.parse(await get(f)).feed; } catch (e) { console.log(`피드 실패 ${f}: ${e.message}`); errors++; feedFail++; continue; }
    for (const e of arr(feed?.entry)) {
      const title = txt(e.title);
      if (!WANT.includes(title)) continue;
      const href = arr(e.link).map(l => l['@href']).find(Boolean) || txt(e.id);
      if (!href || seen.has(href)) continue;
      seen.add(href); entries++;
      if (done.has(href)) continue;
      let q;
      try { q = parseReport(await get(href), href); fetched++; done.add(href); } catch (err) { console.log(`전문 실패 ${href}: ${err.message}`); errors++; continue; }
      if (!q || q.skip) { if (q?.skip) console.log(`건너뜀 ${href}: ${q.skip}`); continue; }
      if (q.cancel) { byId.delete(q.id); console.log(`취소 ${q.id}`); continue; }
      if (!q.id || !q.time) continue;
      const prev = byId.get(q.id);
      // 같은 지진이면 더 자세한 정보(진원·진도 > 진원 > 진도속보), 같으면 더 늦은 발표를 쓴다
      const better = !prev || q.rank > prev.rank || (q.rank === prev.rank && (q.report > prev.report || (prev.lat == null && q.lat != null)));
      if (!better) continue;
      // 진원 정보에는 진도가 없으므로 앞서 받은 진도를 이어받는다
      if (prev && !q.maxInt) q.maxInt = prev.maxInt;
      if (prev && q.title === '震度速報' && prev.area) q.area = prev.area;
      if (prev && q.lat == null) { q.lat = prev.lat; q.lon = prev.lon; q.depth = prev.depth; }
      byId.set(q.id, { ...display(q), rank: q.rank, report: q.report });
    }
  }
  console.log(`피드 항목 ${entries}, 새로 읽은 전문 ${fetched}, 오류 ${errors}`);
  // 피드를 하나도 못 받았으면 실패(이전 파일은 그대로 둠) → 681 「地震」 램프 판정에 쓰임
  if (feedFail === FEEDS.length) process.exitCode = 1;

  const list = [...byId.values()]
    .filter(q => q.maxInt)                     // 진도가 없는(진원만 있는) 먼 바다 지진은 뺀다
    .sort((a, b) => (a.time < b.time ? 1 : -1))
    .slice(0, KEEP)
    .map(({ rank, ...q }) => q);
  const out = {
    format: 1,
    source: '気象庁防災情報XML（気象庁ホームページより加工）',
    updated: list.reduce((m, q) => (q.report > m ? q.report : m), old.updated || ''),
    latest: list[0] || null,
    list
  };
  await writeIfChanged(OUT, out);
  await writeIfChanged(SEEN, [...done].slice(-400));
}
main().catch(e => { console.error(e); process.exit(1); });

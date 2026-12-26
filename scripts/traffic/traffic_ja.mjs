// 300 交通情報: ODPT(公共交通オープンデータセンター) 운행정보 → 카트용 파일 (10분마다, realtime-ja)
//   dist/realtime/ja/traffic.json   사람이 읽는 결과(노선별 상태·원문)
//   dist/rt/ja/traffic.rt           카트용(kind 4): 노선 수, 시각, 노선마다 상태 번호 1바이트
//   dist/rt/ja/tNN.st               전광판 조각(kind 3, key = 노선 번호). 평상시가 아닌 노선만, 평상시면 지움
// 노선 목록·순서·이름·상태 글은 목업(renderer)의 LINES·TSTAT 이 기준(FC_EXPORT.lines()).
// 키: 환경 변수 ODPT_KEY (GitHub Secrets). 결과·로그에 키를 쓰지 않는다.
// 이 기능은 따로 떼어낼 수 있게 scripts/traffic/ 에만 둔다(제거 방법: docs/traffic.md).
import { readFile, writeFile, mkdir, unlink, readdir } from 'node:fs/promises';
import { crc32, packStrip, openRenderer } from '../build/broadcast.mjs';

const KEY = process.env.ODPT_KEY || '';
const OUT = 'dist/rt/ja', JSON_OUT = 'dist/realtime/ja/traffic.json';

// ODPT trainInformationStatus(일본어) → 상태 번호 (목업 TSTAT 과 같은 순서)
//   0 平常運転 · 1 遅延 · 2 ダイヤ乱れ · 3 一部見合せ · 4 見合わせ · 5 運休 · 6 情報あり
export function statusCode(st) {
  const s = (st && (st.ja || '')) || '';
  if (!s) return 0;
  if (/見合わせ|見合せ/.test(s)) return /一部/.test(s) ? 3 : 4;
  if (/運休|運転中止/.test(s)) return 5;
  if (/ダイヤ/.test(s)) return 2;
  if (/遅延|遅れ/.test(s)) return 1;
  if (/平常/.test(s)) return 0;
  return 6;
}

function wrap(kind, id, unix, body) {
  const h = Buffer.alloc(16);
  h.write('FCRT', 0, 'ascii'); h[4] = 1; h[5] = kind; h.writeUInt16LE(id, 6);
  h.writeUInt32LE(unix, 8); h.writeUInt32LE(crc32(body), 12);
  return Buffer.concat([h, body]);
}
async function putIfChanged(path, buf) {
  try { if ((await readFile(path)).equals(buf)) return false; } catch {}
  await writeFile(path, buf); console.log('저장:', path); return true;
}

async function main() {
  let data;
  if (process.env.ODPT_FILE) data = JSON.parse(await readFile(process.env.ODPT_FILE, 'utf8'));   // 시험용(받은 JSON 배열)
  else {
    if (!KEY) { console.log('ODPT_KEY 없음 → 건너뜀'); return; }
    const r = await fetch(`https://api.odpt.org/api/v4/odpt:TrainInformation?acl:consumerKey=${encodeURIComponent(KEY)}`);
    if (!r.ok) throw new Error(`ODPT HTTP ${r.status}`);
    data = await r.json();
  }
  const byRail = new Map(data.map(x => [String(x['odpt:railway'] || '').replace('odpt.Railway:', ''), x]));

  const { browser, pg } = await openRenderer();
  try {
    const { lines, tstat } = await pg.evaluate(() => FC_EXPORT.lines());
    let latest = 0;
    const res = lines.map((ln, i) => {
      const x = byRail.get(ln.odpt);
      if (!x) return { i, key: ln.key, name: ln.name, s: 255 };
      const t = Date.parse(x['dc:date'] || '') || 0; if (t > latest) latest = t;
      return { i, key: ln.key, name: ln.name, s: statusCode(x['odpt:trainInformationStatus']), status: x['odpt:trainInformationStatus']?.ja || null, text: x['odpt:trainInformationText']?.ja || null, date: x['dc:date'] || null };
    });
    // 사람이 읽는 JSON (바뀔 때만)
    const js = JSON.stringify({ format: 1, source: '公共交通オープンデータセンター', updated: latest ? new Date(latest).toISOString() : null, lines: res }, null, 1) + '\n';
    await mkdir('dist/realtime/ja', { recursive: true }); await mkdir(OUT, { recursive: true });
    let old = ''; try { old = await readFile(JSON_OUT, 'utf8'); } catch {}
    if (old !== js) { await writeFile(JSON_OUT, js); console.log('저장:', JSON_OUT); }

    // traffic.rt (kind 4): [N][hh][mm][예약] + 상태 N바이트 (255 = 정보 없음)
    const d = new Date(latest + 9 * 3600e3);
    const body = Buffer.from([res.length, latest ? d.getUTCHours() : 255, latest ? d.getUTCMinutes() : 255, 0, ...res.map(x => x.s)]);
    await putIfChanged(`${OUT}/traffic.rt`, wrap(4, 0, Math.floor(latest / 1000), body));

    // 전광판 조각: 평상시가 아닌 노선만 tNN.st
    const keep = new Set();
    for (const x of res) {
      if (!(x.s >= 1 && x.s <= 6)) continue;
      const [, col, say] = tstat[x.s];
      const name = `t${String(x.i).padStart(2, '0')}.st`; keep.add(name);
      const color = col === 'R' ? 0 : 1;   // 0 赤 · 1 黄
      const T = await pg.evaluate(([t, c]) => FC_EXPORT.ticker(t, c), [`◆【交通】${x.name}　${say}`, [2, 6][color]]);
      await putIfChanged(`${OUT}/${name}`, packStrip(T, 3, x.i, color));
    }
    for (const f of await readdir(OUT)) if (/^t\d\d\.st$/.test(f) && !keep.has(f)) { await unlink(`${OUT}/${f}`); console.log('지움:', f); }
    // 한국어판 전광판 조각(12/27): 노선 이름·상태 글만 한국어. traffic.rt 는 숫자뿐이라 ja 하나를 같이 씀
    const OK = 'dist/rt/ko'; await mkdir(OK, { recursive: true });
    const K = await pg.evaluate(() => { FC_EXPORT.lang('ko'); const r = FC_EXPORT.lines(); return { lines: r.lines.map(l => l.name), tstat: r.tstat.map(t => [t[0], t[1], t[2]]) }; });
    for (const x of res) {
      if (!(x.s >= 1 && x.s <= 6)) continue;
      const [, col, say] = K.tstat[x.s], color = col === 'R' ? 0 : 1;
      const T = await pg.evaluate(([t, c]) => FC_EXPORT.ticker(t, c), [`◆[교통] ${K.lines[x.i]}  ${say}`, [2, 6][color]]);
      await putIfChanged(`${OK}/t${String(x.i).padStart(2, '0')}.st`, packStrip(T, 3, x.i, color));
    }
    for (const f of await readdir(OK)) if (/^t\d\d\.st$/.test(f) && !keep.has(f)) { await unlink(`${OK}/${f}`); console.log('지움: ko/', f); }
    console.log('교통:', res.map(x => `${x.key}=${x.s}`).join(' '));
  } finally { await browser.close(); }
}
main().catch(e => { console.error(String(e.message || e).replace(KEY, '***')); process.exit(1); });

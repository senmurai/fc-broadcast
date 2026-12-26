// 681 「運行状況」 자동 판정 + 전광판 조각(정지 공지·기념일)
// 각 수집 단계의 결과(OUTCOME_QUAKE / OUTCOME_WEATHER: success|failure|skipped)를 받아
// 연속 실패 횟수(state/health_ja.json, 바뀔 때만 씀)로 램프 색을 정하고 dist/rt/ja/status.json 에 쓴다.
//   지진(10분마다): 실패 1~5회 = 遅れ(노랑), 6회 이상(약 1시간) = 停止(빨강)
//   날씨(매시): 실패 1~2회 = 遅れ, 3회 이상 = 停止. 예보 발표가 13시간 넘게 그대로여도 遅れ
//   時計 = 정상(카트가 NTP로 직접), 交通 = traffic.rt 가 있으면 정상(실패 1~2회 遅れ, 3회 이상 停止), 없으면 準備中, 放送 = 정상, 音楽 = 곡이 없으면 準備中
import { readJSON, writeIfChanged } from './lib.mjs';
import { unlink, writeFile, readFile, mkdir } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { openRenderer, packStrip } from '../build/broadcast.mjs';

const H = 'state/health_ja.json', OUT = 'dist/rt/ja';
const NAME = { clock: '時計', cloud: '天気', train: '交通', quake: '地震', tower: '放送', note: '音楽' };

async function main() {
  const h = await readJSON(H, { quake: 0, weather: 0 });
  const upd = (k, o) => { if (o === 'success') h[k] = 0; else if (o === 'failure') h[k] = (h[k] || 0) + 1; };
  upd('quake', process.env.OUTCOME_QUAKE); upd('weather', process.env.OUTCOME_WEATHER); upd('traffic', process.env.OUTCOME_TRAFFIC);
  await writeIfChanged(H, h);

  const wx = await readJSON('dist/realtime/ja/wx_130010.json', null);
  const wxOld = wx ? (Date.now() - new Date(wx.report).getTime()) / 3600e3 > 13 : true;
  const songs = (await readJSON('content/music/songs.json', { songs: [] })).songs.length;
  const st = {
    clock: 'ok',
    cloud: h.weather >= 3 ? 'stop' : (h.weather >= 1 || wxOld) ? 'late' : 'ok',
    train: h.traffic >= 3 ? 'stop' : h.traffic >= 1 ? 'late' : existsSync('dist/rt/ja/traffic.rt') ? 'ok' : 'prep',   // 交通: 실패 1~2회 遅れ, 3회(30분) 이상 停止
    quake: h.quake >= 6 ? 'stop' : h.quake >= 1 ? 'late' : 'ok',
    tower: 'ok',
    note: songs ? 'ok' : 'prep'
  };
  const bad = Object.entries(st).filter(([, v]) => v === 'stop' || v === 'late');
  const stop = bad.filter(([, v]) => v === 'stop').map(([k]) => NAME[k]), late = bad.filter(([, v]) => v === 'late').map(([k]) => NAME[k]);
  const reason = stop.length ? `${stop.join('・')}の受信が止まっています` : late.length ? `${late.join('・')}の情報が一部遅れています` : '';
  await writeIfChanged(`${OUT}/status.json`, { format: 1, note: '681 運行状況의 「自動」 값. 작성 도구에서 自動으로 둔 계통만 이 값을 씀', status: st, reason });
  console.log('상태:', JSON.stringify(st), reason);

  // 전광판 조각: 기념일(오늘) — 있으면 special.st, 없으면 지움
  const up = await readJSON('dist/special/upcoming.json', { days: [] });
  const today = new Date(Date.now() + 9 * 3600e3).toISOString().slice(0, 10);
  const dd = up.days.find(d => d.date === today) || {}, sp = dd.ja, spk = dd.ko;
  const { browser, pg } = await openRenderer();
  const put = async (name, text, kind, color, dir = OUT) => {
    const path = `${dir}/${name}`;
    await mkdir(dir, { recursive: true });
    if (!text) { try { await unlink(path); console.log(`${name}: 지움`); } catch {} return; }
    const T = await pg.evaluate(([t, c]) => FC_EXPORT.ticker(t, c), [text, [2, 6, 5][color]]);
    const b = packStrip(T, kind, 0, color);
    let old = null; try { old = await readFile(path); } catch {}
    if (!old || !old.equals(b)) { await writeFile(path, b); console.log(`${name}: 「${text}」`); }
  };
  await put('special.st', sp ? `◆【今日の絵】${sp.name}　${sp.say}　P683` : '', 6, 2);
  // 정지 공지(빨강) — 자동 판정에서 停止인 계통
  await put('stop.st', stop.length ? `◆【お知らせ】${stop.join('・')} 受信停止中` : '', 2, 0);
  // 한국어판(12/27): 같은 내용을 한국어로 dist/rt/ko 에
  const NK = { clock: '시계', cloud: '날씨', train: '교통', quake: '지진', tower: '방송', note: '음악' };
  const stopK = bad.filter(([, v]) => v === 'stop').map(([k]) => NK[k]);
  await put('special.st', spk ? `◆[오늘의 그림] ${spk.name}  ${spk.say}  P683` : '', 6, 2, 'dist/rt/ko');
  await put('stop.st', stopK.length ? `◆[공지] ${stopK.join('・')} 수신 정지 중` : '', 2, 0, 'dist/rt/ko');
  await browser.close();
}
main().catch(e => { console.error(e); process.exit(1); });

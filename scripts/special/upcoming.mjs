// 앞으로 7일 동안의 기념일 그림을 정해 dist/special/upcoming.json 에 쓴다. 카트는 미리 받아 두었다가 그날 683에 크게 보여 준다.
import { readJSON, writeIfChanged, jst } from '../realtime/lib.mjs';
import { occurrences, KO_EVENT } from './events.mjs';

const CFG = 'content/special/specials.json';
const OUT = 'dist/special/upcoming.json';
const DAYS = 7;

export function pickDay(cfg, lang, date) {
  const y = +date.slice(0, 4);
  const extra = (cfg.custom?.[lang] || []).map(c => ({ ...c, pri: c.pri ?? 6 }));
  const list = occurrences(lang, y, extra).filter(o => o.date === date);
  const picOf = id => (cfg.pics || []).find(x => x.id === id);
  const out = (o, p) => ({ event: o.ev.id, name: o.ev.name, pic: p.id, file: `content/special/pics/${p.id}.png`, title: p.title?.[lang] || p.title?.ja || p.id, say: cfg.say?.[lang]?.[date] || o.ev.say || o.ev.name });
  const a = cfg.assign?.[lang]?.[date];
  if (a === 'none' || !list.length) return null;               // 그날은 쓰지 않음
  if (a && picOf(a)) return out(list[0], picOf(a));             // 그날만 지정한 그림 → 가장 높은 행사 이름으로
  for (const o of list) { const p = picOf(cfg.defaults?.[lang]?.[o.ev.id]); if (p) return out(o, p); }  // 기본 그림이 있는 첫 행사
  return null;
}

async function main() {
  const cfg = await readJSON(CFG, {});
  const now = jst(new Date().toISOString());
  const days = [];
  for (let i = 0; i < DAYS; i++) {
    const d = new Date(Date.UTC(now.y, now.mo - 1, now.d + i)).toISOString().slice(0, 10);
    const ja = pickDay(cfg, 'ja', d);
    // 한국어판 = 일본 기념일을 한국어로(12/27). 작성 도구의 한국어 한 줄(say.ko)이 있으면 그것
    const ko = ja && { ...ja, name: (KO_EVENT[ja.event] || [])[0] || cfg.custom?.ja?.find(c => c.id === ja.event)?.ko || ja.name,
      title: (cfg.pics || []).find(x => x.id === ja.pic)?.title?.ko || ja.title,
      say: cfg.say?.ko?.[d] || (KO_EVENT[ja.event] || [])[1] || ja.say };
    days.push({ date: d, ja, ko });
  }
  await writeIfChanged(OUT, { format: 1, days });
  console.log(days.filter(x => x.ja || x.ko).map(x => `${x.date} ${x.ja?.name || ''} ${x.ko?.name || ''}`).join('\n') || '앞으로 7일 그림 없음');
}
if (import.meta.url === `file://${process.argv[1]}`) main().catch(e => { console.error(e); process.exit(1); });

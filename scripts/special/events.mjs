// 기념일 목록 (일본어판 ja / 한국어판 ko 따로). 작성 도구에도 같은 내용을 넣는다.
// rule: fixed [월,일] | term 태양황경(도) | beforeTerm 황경(그 전날, 節分) | lunar [음력월,일] | fullmoon
// pri: 같은 날 겹치면 큰 쪽 / say: 전광판·683에 쓰는 기본 한 줄
import { solarTerm, lunarToSolar, phasesInYear, ymd, jdeToJst, solarTermJDE } from './astro.mjs';

export const EVENTS = {
  ja: [
    { id: 'ganjitsu',   name: '元日',           rule: { fixed: [1, 1] },   pri: 9, say: 'あけましておめでとうございます' },
    { id: 'setsubun',   name: '節分',           rule: { beforeTerm: 315 }, pri: 7, say: '鬼は外、福は内' },
    { id: 'valentine',  name: 'バレンタイン',   rule: { fixed: [2, 14] },  pri: 4, say: '今日はバレンタインデー' },
    { id: 'hina',       name: 'ひな祭り',       rule: { fixed: [3, 3] },   pri: 6, say: '今日はひな祭り' },
    { id: 'shunbun',    name: '春分の日',       rule: { term: 0 },         pri: 5, say: '昼と夜がほぼ同じ長さ' },
    { id: 'kodomo',     name: 'こどもの日',     rule: { fixed: [5, 5] },   pri: 6, say: '今日はこどもの日' },
    { id: 'tanabata',   name: '七夕',           rule: { fixed: [7, 7] },   pri: 7, say: '願いごとは決まりましたか' },
    { id: 'jugoya',     name: '十五夜',         rule: { lunar: [8, 15] },  pri: 8, say: '今夜は中秋の名月' },
    { id: 'shubun',     name: '秋分の日',       rule: { term: 180 },       pri: 5, say: '昼と夜がほぼ同じ長さ' },
    { id: 'halloween',  name: 'ハロウィン',     rule: { fixed: [10, 31] }, pri: 5, say: 'ハッピーハロウィン' },
    { id: 'shichigosan',name: '七五三',         rule: { fixed: [11, 15] }, pri: 4, say: '今日は七五三' },
    { id: 'toji',       name: '冬至',           rule: { term: 270 },       pri: 7, say: '今日は冬至、柚子湯の日' },
    { id: 'xmaseve',    name: 'クリスマスイブ', rule: { fixed: [12, 24] }, pri: 6, say: '今夜はクリスマスイブ' },
    { id: 'xmas',       name: 'クリスマス',     rule: { fixed: [12, 25] }, pri: 8, say: 'メリークリスマス' },
    { id: 'omisoka',    name: '大晦日',         rule: { fixed: [12, 31] }, pri: 8, say: '今年もありがとうございました' },
    { id: 'fullmoon',   name: '満月',           rule: { fullmoon: true },  pri: 2, say: '今夜は満月です' }
  ]
};

// 한국어판(12/27 Da.D): 지역은 일본 → 일본 기념일을 한국어로. 목록·날짜·그림은 ja 를 그대로 쓰고 이름·한 줄만 바꿈
export const KO_EVENT = {
  ganjitsu: ['새해 첫날', '새해 복 많이 받으세요'], setsubun: ['세쓰분', '귀신은 밖으로, 복은 안으로'], valentine: ['밸런타인데이', '오늘은 밸런타인데이'],
  hina: ['히나마쓰리', '오늘은 히나마쓰리'], shunbun: ['춘분의 날', '낮과 밤의 길이가 거의 같아요'], kodomo: ['어린이날', '오늘은 어린이날'],
  tanabata: ['칠석', '소원은 정했나요?'], jugoya: ['십오야', '오늘 밤은 한가위 보름달'], shubun: ['추분의 날', '낮과 밤의 길이가 거의 같아요'],
  halloween: ['핼러윈', '해피 핼러윈'], shichigosan: ['시치고산', '오늘은 시치고산'], toji: ['동지', '오늘은 동지, 유자탕의 날'],
  xmaseve: ['크리스마스이브', '오늘 밤은 크리스마스이브'], xmas: ['크리스마스', '메리 크리스마스'], omisoka: ['한 해 마지막 날', '올해도 고마웠어요'],
  fullmoon: ['보름달', '오늘 밤은 보름달이에요']
};

// 자정 앞뒤 20분 안이면 날짜가 갈릴 수 있으므로 표시해 둔다(공식 역서와 대조)
const near = t => (t.h === 23 && t.mi >= 40) || (t.h === 0 && t.mi < 20);
const pad = n => String(n).padStart(2, '0');

// 한 해의 [{date, ev, edge}] (날짜순)
export function occurrences(lang, y, extra = []) {
  const out = [];
  for (const ev of [...EVENTS[lang], ...extra]) {
    const r = ev.rule;
    if (r.fixed) out.push({ date: `${y}-${pad(r.fixed[0])}-${pad(r.fixed[1])}`, ev });
    else if (r.term != null) { const t = solarTerm(y, r.term); out.push({ date: ymd(t), ev, edge: near(t), at: `${pad(t.h)}:${pad(t.mi)}` }); }
    else if (r.beforeTerm != null) { const t = solarTerm(y, r.beforeTerm), d = new Date(Date.UTC(t.y, t.m - 1, t.d - 1)); out.push({ date: d.toISOString().slice(0, 10), ev, edge: near(t) }); }
    else if (r.lunar) { for (const ly of [y - 1, y]) { const s = lunarToSolar(ly, r.lunar[0], r.lunar[1]); if (s && s.y === y) out.push({ date: ymd(s), ev }); } }
    else if (r.fullmoon) for (const t of phasesInYear(y, true)) out.push({ date: ymd(t), ev, edge: near(t), at: `${pad(t.h)}:${pad(t.mi)}` });
  }
  return out.sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : b.ev.pri - a.ev.pri);
}

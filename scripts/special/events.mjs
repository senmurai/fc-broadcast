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
  ],
  ko: [
    { id: 'sinjeong',   name: '새해 첫날',      rule: { fixed: [1, 1] },   pri: 9, say: '새해 복 많이 받으세요' },
    { id: 'seollal',    name: '설날',           rule: { lunar: [1, 1] },   pri: 9, say: '설날, 새해 복 많이 받으세요' },
    { id: 'daeboreum',  name: '정월대보름',     rule: { lunar: [1, 15] },  pri: 7, say: '오늘은 정월대보름' },
    { id: 'valentine',  name: '밸런타인데이',   rule: { fixed: [2, 14] },  pri: 4, say: '오늘은 밸런타인데이' },
    { id: 'children',   name: '어린이날',       rule: { fixed: [5, 5] },   pri: 6, say: '오늘은 어린이날' },
    { id: 'parents',    name: '어버이날',       rule: { fixed: [5, 8] },   pri: 6, say: '오늘은 어버이날' },
    { id: 'dano',       name: '단오',           rule: { lunar: [5, 5] },   pri: 5, say: '오늘은 단오' },
    { id: 'chilseok',   name: '칠석',           rule: { lunar: [7, 7] },   pri: 6, say: '견우와 직녀가 만나는 날' },
    { id: 'chuseok',    name: '추석',           rule: { lunar: [8, 15] },  pri: 9, say: '풍성한 한가위 보내세요' },
    { id: 'hangeul',    name: '한글날',         rule: { fixed: [10, 9] },  pri: 5, say: '오늘은 한글날' },
    { id: 'halloween',  name: '핼러윈',         rule: { fixed: [10, 31] }, pri: 5, say: '해피 핼러윈' },
    { id: 'dongji',     name: '동지',           rule: { term: 270 },       pri: 7, say: '오늘은 동지, 팥죽 먹는 날' },
    { id: 'xmaseve',    name: '크리스마스이브', rule: { fixed: [12, 24] }, pri: 6, say: '오늘 밤은 크리스마스이브' },
    { id: 'xmas',       name: '크리스마스',     rule: { fixed: [12, 25] }, pri: 8, say: '메리 크리스마스' },
    { id: 'yearend',    name: '한 해 마지막 날',rule: { fixed: [12, 31] }, pri: 8, say: '올해도 고마웠어요' },
    { id: 'fullmoon',   name: '보름달',         rule: { fullmoon: true },  pri: 2, say: '오늘 밤은 보름달' }
  ]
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

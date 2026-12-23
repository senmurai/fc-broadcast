// 천문 계산 (Meeus, Astronomical Algorithms 2판). 외부 데이터 없음. 시각은 모두 JST(UTC+9) 기준 날짜로 돌려준다.
// - 朔·望(신월·만월): 49장 (오차 수십 초~수 분)
// - 태양 황경: 25장 저정밀식 + 장동·광행차 보정 (오차 약 0.01° ≈ 십여 분) → 절기 시각
// - 음력(태음태양력, JST 기준 = 일본 旧暦 / 한국 음력): 동지가 든 달 = 11월, 중기 없는 달 = 윤달
// 같은 코드를 작성 도구(브라우저)에도 그대로 넣어 쓴다. 이 파일에는 import/export 외의 의존성이 없다.
const D2R = Math.PI / 180;
const sin = d => Math.sin(d * D2R), cos = d => Math.cos(d * D2R);
const norm = d => ((d % 360) + 360) % 360;

export function deltaT(y) { // 초. Espenak & Meeus 다항식
  const t = y - 2000;
  if (y < 2050) return 62.92 + 0.32217 * t + 0.005589 * t * t;
  if (y < 2150) return -20 + 32 * ((y - 1820) / 100) ** 2 - 0.5628 * (2150 - y);
  return -20 + 32 * ((y - 1820) / 100) ** 2;
}
// JDE(역학시) → JST의 Date 부품
export function jdeToJst(jde) {
  const y0 = 2000 + (jde - 2451545) / 365.25;
  const ms = (jde - 2440587.5) * 864e5 - deltaT(y0) * 1000 + 9 * 3600e3;
  const d = new Date(ms);
  return { y: d.getUTCFullYear(), m: d.getUTCMonth() + 1, d: d.getUTCDate(), h: d.getUTCHours(), mi: d.getUTCMinutes(), ms };
}
export const ymd = o => `${o.y}-${String(o.m).padStart(2, '0')}-${String(o.d).padStart(2, '0')}`;

// 49장: k 정수 = 朔, k+0.5 = 望
export function moonPhaseJDE(k) {
  const T = k / 1236.85, T2 = T * T, T3 = T2 * T, T4 = T3 * T;
  let jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * T2 - 0.000000150 * T3 + 0.00000000073 * T4;
  const E = 1 - 0.002516 * T - 0.0000074 * T2;
  const M = norm(2.5534 + 29.10535670 * k - 0.0000014 * T2 - 0.00000011 * T3);
  const Mp = norm(201.5643 + 385.81693528 * k + 0.0107582 * T2 + 0.00001238 * T3 - 0.000000058 * T4);
  const F = norm(160.7108 + 390.67050284 * k - 0.0016118 * T2 - 0.00000227 * T3 + 0.000000011 * T4);
  const Om = norm(124.7746 - 1.56375588 * k + 0.0020672 * T2 + 0.00000215 * T3);
  const full = Math.abs(k % 1) > 0.25;
  const c = full ? [-0.40614, 0.17302, 0.01614, 0.01043, 0.00734, -0.00515, 0.00209, -0.00111, -0.00057, 0.00056, -0.00042, 0.00042, 0.00038, -0.00024, -0.00017, -0.00007, 0.00004, 0.00004, 0.00003, 0.00003, -0.00003, 0.00003, -0.00002, -0.00002, 0.00002]
                 : [-0.40720, 0.17241, 0.01608, 0.01039, 0.00739, -0.00514, 0.00208, -0.00111, -0.00057, 0.00056, -0.00042, 0.00042, 0.00038, -0.00024, -0.00017, -0.00007, 0.00004, 0.00004, 0.00003, 0.00003, -0.00003, 0.00003, -0.00002, -0.00002, 0.00002];
  const a = [Mp, M, 2 * Mp, 2 * F, Mp - M, Mp + M, 2 * M, Mp - 2 * F, Mp + 2 * F, 2 * Mp + M, 3 * Mp, M + 2 * F, M - 2 * F, 2 * Mp - M, Om, Mp + 2 * M, 2 * Mp - 2 * F, 3 * M, Mp + M - 2 * F, 2 * Mp + 2 * F, Mp + M + 2 * F, Mp - M + 2 * F, Mp - M - 2 * F, 3 * Mp + M, 4 * Mp];
  const ef = [0, 1, 0, 0, 1, 1, 2, 0, 0, 1, 0, 1, 1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  for (let i = 0; i < 25; i++) jde += c[i] * E ** ef[i] * sin(a[i]);
  const A = [299.77 + 0.107408 * k - 0.009173 * T2, 251.88 + 0.016321 * k, 251.83 + 26.651886 * k, 349.42 + 36.412478 * k, 84.66 + 18.206239 * k, 141.74 + 53.303771 * k, 207.14 + 2.453732 * k, 154.84 + 7.306860 * k, 34.52 + 27.261239 * k, 207.19 + 0.121824 * k, 291.34 + 1.844379 * k, 161.72 + 24.198154 * k, 239.56 + 25.513099 * k, 331.55 + 3.592518 * k];
  const Ac = [0.000325, 0.000165, 0.000164, 0.000126, 0.000110, 0.000062, 0.000060, 0.000056, 0.000047, 0.000042, 0.000040, 0.000037, 0.000035, 0.000023];
  for (let i = 0; i < 14; i++) jde += Ac[i] * sin(A[i]);
  return jde;
}
// 그해(JST)의 만월·신월 날짜 목록
export function phasesInYear(y, full) {
  const out = [];
  const k0 = Math.floor((y - 2000) * 12.3685) - 2;
  for (let k = k0; k < k0 + 16; k++) {
    const t = jdeToJst(moonPhaseJDE(k + (full ? 0.5 : 0)));
    if (t.y === y) out.push(t);
  }
  return out;
}

// 태양 겉보기 황경 (도)
export function sunLongitude(jde) {
  const T = (jde - 2451545) / 36525;
  const L0 = 280.46646 + 36000.76983 * T + 0.0003032 * T * T;
  const M = 357.52911 + 35999.05029 * T - 0.0001537 * T * T;
  const C = (1.914602 - 0.004817 * T - 0.000014 * T * T) * sin(M) + (0.019993 - 0.000101 * T) * sin(2 * M) + 0.000289 * sin(3 * M);
  const Om = 125.04 - 1934.136 * T;
  return norm(L0 + C - 0.00569 - 0.00478 * sin(Om));
}
// 황경 lon(도)이 되는 시각(JDE), 근처 jde0에서 시작
export function sunTermJDE(lon, jde0) {
  let j = jde0;
  for (let i = 0; i < 50; i++) {
    let d = lon - sunLongitude(j);
    d = ((d + 540) % 360) - 180;
    j += d * 365.2422 / 360;
    if (Math.abs(d) < 1e-7) break;
  }
  return j;
}
// 27장: 춘분·하지·추분·동지 (오차 1분 이내)
const EQ = [[485,324.96,1934.136],[203,337.23,32964.467],[199,342.08,20.186],[182,27.85,445267.112],[156,73.14,45036.886],[136,171.52,22518.443],[77,222.54,65928.934],[74,296.72,3034.906],[70,243.58,9037.513],[58,119.81,33718.147],[52,297.17,150.678],[50,21.02,2281.226],[45,247.54,29929.562],[44,325.15,31555.956],[29,60.93,4443.417],[18,155.12,67555.328],[17,288.79,4562.452],[16,198.04,62894.029],[14,199.76,31436.921],[12,95.39,14577.848],[12,287.11,31931.756],[12,320.81,34777.259],[9,227.73,1222.114],[8,15.45,16859.074]];
export function cardinalJDE(y, q) { // q: 0 춘분, 1 하지, 2 추분, 3 동지
  const Y = (y - 2000) / 1000;
  const c = [[2451623.80984, 365242.37404, 0.05169, -0.00411, -0.00057], [2451716.56767, 365241.62603, 0.00325, 0.00888, -0.00030],
             [2451810.21715, 365242.01767, -0.11575, 0.00337, 0.00078], [2451900.05952, 365242.74049, -0.06223, -0.00823, 0.00032]][q];
  const J0 = c[0] + c[1] * Y + c[2] * Y * Y + c[3] * Y ** 3 + c[4] * Y ** 4;
  const T = (J0 - 2451545) / 36525, W = 35999.373 * T - 2.47, dl = 1 + 0.0334 * cos(W) + 0.0007 * cos(2 * W);
  let S = 0; for (const [A, B, C] of EQ) S += A * cos(B + C * T);
  return J0 + 0.00001 * S / dl;
}
// 그해의 절기(황경 lon) 시각. 25장 식에 27장 기준점(그해 춘하추동)과의 차이를 직선으로 보간해 보정한다
export function solarTermJDE(y, lon) {
  const base = q => cardinalJDE(y, q);
  const raw = l => sunTermJDE(l, base(0) + l * 365.2422 / 360);
  // 기준점의 보정량(일)
  const corr = [0, 1, 2, 3].map(q => base(q) - raw(q * 90));
  let j = raw(lon);
  if (lon % 90 === 0) return base(lon / 90);
  // 1·2월(285~345°)은 그해 춘분 앞이므로 앞 동지와 춘분 사이로 본다
  let q = Math.floor(lon / 90);
  if (lon >= 270) { const c0 = cardinalJDE(y - 1, 3) - sunTermJDE(270, cardinalJDE(y - 1, 3)); const w = (lon - 270) / 90; return sunTermJDE(lon, j - 365.2422) + c0 * (1 - w) + corr[0] * w; }
  const w = (lon - q * 90) / 90;
  return j + corr[q] * (1 - w) + corr[(q + 1) % 4] * w;
}
export const solarTerm = (y, lon) => jdeToJst(solarTermJDE(y, lon));

// JST 날짜 → 일련번호(일)
const dayNo = o => Math.floor(Date.UTC(o.y, o.m - 1, o.d) / 864e5);
const fromDayNo = n => { const d = new Date(n * 864e5); return { y: d.getUTCFullYear(), m: d.getUTCMonth() + 1, d: d.getUTCDate() }; };

// 음력: lunar year Y 의 각 달 [{month, leap, start(dayNo), len}]
const lunarCache = new Map();
export function lunarYear(Y) {
  if (lunarCache.has(Y)) return lunarCache.get(Y);
  // Y-1년 동지 ~ Y년 동지 사이
  const ws = yy => dayNo(solarTerm(yy, 270));
  const newMoons = [];
  const k0 = Math.floor((Y - 1 - 2000) * 12.3685) + 8;
  for (let k = k0; k < k0 + 20; k++) newMoons.push(dayNo(jdeToJst(moonPhaseJDE(k))));
  const monthStartOn = d => { let s = null; for (const n of newMoons) if (n <= d) s = n; return s; };
  const m11a = monthStartOn(ws(Y - 1)), m11b = monthStartOn(ws(Y));
  const starts = newMoons.filter(n => n >= m11a && n <= m11b);
  // 중기(30°의 배수) 날짜 목록
  const zq = [];
  for (const yy of [Y - 1, Y]) for (let lon = 0; lon < 360; lon += 30) zq.push(dayNo(solarTerm(yy, lon)));
  const hasZq = (s, e) => zq.some(z => z >= s && z < e);
  const months = [];
  const leapYear = starts.length - 1 === 13;
  let leapUsed = !leapYear, num = 11;
  for (let i = 0; i < starts.length - 1; i++) {
    const s = starts[i], e = starts[i + 1];
    let leap = false;
    if (i > 0) {
      if (!leapUsed && !hasZq(s, e)) { leap = true; leapUsed = true; }
      else num = num % 12 + 1;
    }
    months.push({ month: num, leap, start: s, len: e - s });
  }
  // months: 11월(Y-1) ~ 10월(Y)까지. 다음 해 11·12월은 Y+1 계산에 들어감
  const res = { months };
  lunarCache.set(Y, res);
  return res;
}
// 음력 Y년 M월 D일(평달) → 양력
export function lunarToSolar(Y, M, D) {
  // 음력 Y년 1~10월은 lunarYear(Y), 11·12월은 lunarYear(Y+1)의 앞부분
  const table = M >= 11 ? lunarYear(Y + 1).months : lunarYear(Y).months;
  const mo = M >= 11 ? table.find(x => x.month === M && !x.leap) : table.find(x => x.month === M && !x.leap && x.start > table[0].start + 40);
  if (!mo) return null;
  return fromDayNo(mo.start + D - 1);
}

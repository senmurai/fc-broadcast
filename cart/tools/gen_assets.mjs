// 카트 자원 만들기 → cart/build/
//  ROM에 넣는 페이지(시험용. 실기에서 680~683·실시간 페이지는 받아 온 파일로 바뀜):
//   100 메뉴, 주제 페이지(200~800), 681~683(680~683 은 「받기 전」 안내 판)
//  페이지마다: 본문 .pg(4~25행) + 머리줄·바닥줄 타일(커서 위치마다 바닥줄 A:번호가 다름)
//  UI: 날짜·시각 숫자, 전파 아이콘, 머리줄 알림 글
//  16KB 데이터 뱅크에 페이지를 차례로 채운다(뱅크 1은 코드 고정)
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { openRenderer, packPage } from '../../scripts/build/broadcast.mjs';
import { renderPieces, eraseTemplate, packPieces, maskOf, KINDS, TEMP_MIN, TEMP_N } from './dyn_weather.mjs';

const OUT = process.env.OUT || 'cart/build';
const LANG = process.env.FC_LANG || 'ja';          // 화면 언어(12/27): ja = 앞 판, ko = 뒤 판(BANK_BASE 16)
const BASE = +(process.env.BANK_BASE || 0);         // 이 판의 16K 뱅크 시작(롬 안 위치)
const PACK = +(process.env.PACK_LIMIT || 16300);   // 뱅크 채우기 어림 한도(크기 어림이 넉넉해서 실제보다 큼)
const TOTAL16 = +(process.env.TOTAL_16K || 0);      // 머리(iNES)에 적을 전체 PRG 16K 수(0 = 이 판 크기)
/* 변환기가 직접 쓰는 글(카트가 덧쓰는 조각). 목업 J() 와 같은 한국어 */
const KO = {'曲':'곡','曲をえらんでね':'곡을 골라 줘','曲がありません':'곡이 없어요','新しい曲がとどきました':'새 곡이 도착했어요','いっぱいです。1曲以上けしてね':'가득 찼어요. 1곡 이상 지워 줘',
  '路線をえらんでね':'노선을 골라 줘','けす？':'지울까?','Aでセット　←→でけす':'A로 장착  ←→로 지우기','Aでけす　Bでやめる':'A로 지우기  B로 취소','保存':'저장',
  'Aボタンで設定してね':'A 버튼으로 설정해 줘','アラームはお休み中だよ':'알람은 쉬는 중이야','時に起こすね！':'시에 깨워 줄게!','分に起こすね！':'분에 깨워 줄게!','チャイム':'차임',
  '時に声をかけるね':'시에 말 걸게','時半に声をかけるね':'시 반에 말 걸게','おやすみ通知はオフだよ':'잘 자 알림은 꺼져 있어','※オフ中はアラームも鳴りません':'※꺼져 있으면 알람도 안 울려요',
  '時をお知らせします':'시를 알려 드립니다','※オフ中はアラームも':'※꺼져 있으면 알람도','　鳴らないよ':'　안 울려','Aで閉じる　Bで30分後':'A로 닫기  B로 30분 뒤','ボタンで閉じる':'버튼을 누르면 닫힘',
  '分です！':'분이에요!','Aで止める　Bで5分後':'A로 끄기  B로 5분 뒤','ボタンで止める':'버튼을 누르면 끄기','きょうは':'오늘은 ','の日':'의 날','傘を忘れずにね':'우산 챙기세요',
  '1回':'1회','毎週くり返す':'매주 반복','この日だけ':'이 날만','再検索':'다시 검색','＋ 新しく書く':'＋ 새로 쓰기',
  '受信中…':'수신 중…','受信完了':'수신 완료','新しい号あり':'새 호 있음','通信エラー':'통신 오류','最新です':'최신이에요','更新あり':'갱신 있음','東京都　東京地方':'도쿄 지방'};
const t = x => LANG === 'ko' && KO[x] != null ? KO[x] : x;
let hgFont = null;   // 한국어판 伝言板 한글 조각 글꼴(뱅크 FB+1·FB+2)
const NES = [0x0F, 0x12, 0x16, 0x24, 0x2A, 0x2C, 0x28, 0x30];
const PAL0 = [1, 6, 7];
const TRAFFIC = process.env.TRAFFIC !== '0';   // 300 交通(ODPT). 떼어낼 때 TRAFFIC=0 (docs/traffic.md)
const EXTRA = [...(TRAFFIC ? [310, 311] : []), 661, 401, 510, 651, 701, 702, 703, 704, 810, 811, 681, 682, 683, 821, 823, 830, 840, 850, 759, 751, 758, 757];   // 751 おやすみ通知 설정, 758 おやすみ 알림 화면(목업 rasterOya)   // 759 = 알람이 울릴 때 화면(목업 alarmPage)               // 주제 페이지 외에 넣을 하위 페이지
const MAXFOOT = 14;

class Pool { constructor() { this.t = [Buffer.alloc(16)]; this.d = new Map([['0'.repeat(32), 0]]); } add(t) { const k = t.toString('hex'); let i = this.d.get(k); if (i == null) { i = this.t.length; this.d.set(k, i); this.t.push(t); } return i; } }
function palettesOf(pg) { const p = [PAL0]; for (let i = 0; i < 3; i++) p.push([...pg.subarray(16 + i * 4 + 1, 16 + i * 4 + 4)].map(n => NES.indexOf(n)).filter(c => c > 0)); return p; }
function packBand(L, y0, pals, bg, pool) {
  const map = [], pal = [];
  for (let r = 0; r < 2; r++) for (let c = 0; c < 32; c++) {
    const m = new Set();
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const v = L[(y0 + r * 8 + y) * 256 + c * 8 + x]; if (v !== bg) m.add(v); }
    const pi = pals.findIndex(p => [...m].every(v => p.includes(v)));
    if (pi < 0) throw new Error(`띠 칸 (${c},${y0 / 8 + r}) 색 ${[...m]}에 맞는 팔레트 없음`);
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const v = L[(y0 + r * 8 + y) * 256 + c * 8 + x], k = v === bg ? 0 : pals[pi].indexOf(v) + 1; if (k & 1) t[y] |= 0x80 >> x; if (k & 2) t[y + 8] |= 0x80 >> x; }
    map.push(pool.add(t)); pal.push(pi);
  }
  return { map, pal };
}
const hex = a => a.map(v => `$${v.toString(16).padStart(2, '0')}`).join(',');
/* 롬 판 .pg(판 2): 네임테이블 704B·확장 속성 704B 를 따로 RLE(12/27). 카트 src/rle.s 가 풂. 받는 판(broadcast.mjs)은 판 1 그대로 */
function rle(buf) { const o = []; let i = 0, lit = [];
  const flush = () => { while (lit.length) { const n = Math.min(128, lit.length); o.push(n - 1, ...lit.splice(0, n)); } };
  while (i < buf.length) { let j = i; while (j < buf.length && buf[j] === buf[i] && j - i < 128) j++;
    if (j - i >= 3) { flush(); o.push(0x80 | (j - i - 1), buf[i]); i = j; } else lit.push(buf[i++]); }
  flush(); return Buffer.from(o); }
function packRom(pg) { const h = Buffer.from(pg.subarray(0, 28)); h[4] = 2;
  return Buffer.concat([h, rle(pg.subarray(28, 28 + 704)), rle(pg.subarray(28 + 704, 28 + 1408)), pg.subarray(28 + 1408)]); }
function unrle(b, at, n) { const o = []; while (o.length < n) { const c = b[at++]; if (c & 0x80) { const v = b[at++]; for (let k = 0; k <= (c & 0x7F); k++) o.push(v); } else for (let k = 0; k <= c; k++) o.push(b[at++]); } if (o.length !== n) throw new Error('rle 길이'); return [Buffer.from(o), at]; }

// 한국어판 빌드 때: 먼저 만든 일본어판(cart/build)의 본문·머리 타일 묶음과 뱅크 번호
async function jaShared() {
  const bt = new Map(), fc = new Map(); let pb = 0, fcb = null;
  if (LANG === 'ja') return { bt, fc, pb, fcb };
  const A = await readFile('cart/build/assets.s', 'utf8');
  const pk = (A.match(/pt_bk: \.byte ([\d,]+)/) || [])[1]; if (!pk) throw new Error('일본어판을 먼저 빌드해야 함');
  pb = +pk.split(',')[0]; fcb = +A.match(/^FC_BANK = (\d+)/m)[1];
  for (let k = 0; ; k++) { let b; try { b = await readFile(`cart/build/bpool${k}.chr`); } catch { break; }
    for (let i = 0; i < b.length; i += 16) { const h = b.subarray(i, i + 16).toString('hex'); if (!bt.has(h)) bt.set(h, k * 1024 + i / 16); } }
  const f = await readFile('cart/build/fcpool.chr'); for (let i = 0; i < f.length; i += 16) { const h = f.subarray(i, i + 16).toString('hex'); if (!fc.has(h)) fc.set(h, i / 16); }
  return { bt, fc, pb, fcb };
}

async function main() {
  await mkdir(OUT, { recursive: true });
  const { browser, pg } = await openRenderer();
  const ij = JSON.parse(await readFile('content/broadcast/issue.json', 'utf8'));
  await pg.evaluate(([a]) => FC_EXPORT.apply(a, null, null), [ij]);
  const { sorted } = await pg.evaluate(() => FC_EXPORT.pages());
  const list = [100, ...sorted, ...EXTRA];
  const pages = [];
  let qkBase = 0, extraAsm = null, trAsm = null; const sgAsm = [];
  // 1비트 문구 조각 [열 수][열마다 위 8 + 아래 8]
  const phraseBytes = async t => {
    const G = await pg.evaluate(([x]) => FC_EXPORT.ticker(x, 7), [t]);
    let x0 = G.w, x1 = -1;
    for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
    if (x1 < 0) return [0];
    x0 &= ~7; const cols = (x1 - x0 >> 3) + 1, b = [cols];
    for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let v = 0; for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + c * 8 + x]) v |= 0x80 >> x; b.push(v); }
    return b;
  };
  const GB = await pg.evaluate(l => FC_EXPORT.gb(l), LANG);
  // ASCII 글꼴(반각 1열) — 이름 앞에 페이지 번호를 붙여 페이지 뱅크마다 따로
  const asciiFont = async tag => {
    const lines = [], lo = [], hi = [];
    for (let c = 32; c < 127; c++) {
      const G = await pg.evaluate(([x]) => FC_EXPORT.ticker(x, 7), [c === 32 ? '!' : String.fromCharCode(c)]);
      let x0 = G.w; for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x] && x < x0) x0 = x;
      x0 &= ~7; const b = [];
      for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let v = 0; if (c !== 32) for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + x]) v |= 0x80 >> x; b.push(v); }
      lines.push(`a${tag}_${c}: .byte ${hex(b)}`); lo.push(`<a${tag}_${c}`); hi.push(`>a${tag}_${c}`);
    }
    lines.push(`asc${tag}: .byte ${lo.join(',')}`, `  .byte ${hi.join(',')}`);   // 아래 95 + 위 95
    return lines;
  };
  if (TRAFFIC) await pg.evaluate(() => FC_EXPORT.setLines(FC_EXPORT.lines().def, null, 'metro'));
  await pg.evaluate(l => FC_EXPORT.lang(l), LANG);
  // 660 은 저장 곡 1개(오늘 곡) 상태, 661 은 9개(목록 8줄 자리가 생기게)
  const LIBN = n => pg.evaluate(k => FC_EXPORT.setLib(k, true), n);   // 311 템플릿에 목록 줄(커서 자리)이 생기게
  for (const no of list) {
    await LIBN(no === 661 ? 9 : 1);
    await pg.evaluate(v => FC_EXPORT.bcNone(v), no >= 680 && no <= 683);   // 680~683 은 「받기 전」 판만 롬에(12/26 Da.D, 받으면 받은 판이 보임)
    const R0 = no === 759 ? await pg.evaluate(l => FC_EXPORT.rasterAlarm(l), LANG) : no === 758 ? await pg.evaluate(l => FC_EXPORT.rasterOya(l), LANG) : no === 757 ? await pg.evaluate(l => FC_EXPORT.rasterJiho(l), LANG) : await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l, 0), [no, LANG]);
    let body, dyn = null;
    if (no === 200) {
      // 天気予報: 값 자리를 비운 템플릿 + 카트가 얹을 조각
      const pieces = await renderPieces(pg, R0.bg, LANG);
      const extra = new Set();
      for (const k of KINDS) for (const cells of pieces[k[0]]) if (cells) for (const px of cells) extra.add(maskOf(px, R0.bg));
      const T = { ...R0, L: R0.L.slice() };
      eraseTemplate(T.L, R0.bg);
      body = packPage(T, no, 0, [...extra]);
      if (!body.errs.length) {
        dyn = packPieces(pieces, body.slots, R0.bg, 1024 + body.tiles, 'wx');
        if (dyn.errs.length) body.errs.push('조각: ' + dyn.errs[0]);
        else if (body.tiles + dyn.ntiles > 1024) body.errs.push(`타일 ${body.tiles}+${dyn.ntiles} > 1024`);
        else console.log(`p200: 날씨 조각 타일 ${dyn.ntiles} (템플릿 ${body.tiles})`);
      }
    } else if (no === 400) {
      // 災害情報: 최신 지진 값 자리를 비운 템플릿(카트가 글꼴·받은 글자 조각으로 씀)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      fill(17, 8, 15, 8); fill(LANG === 'ko' ? 27 : 25, 16, LANG === 'ko' ? 5 : 7, 2); fill(17, 18, 15, 4);   // 한국어 「최대 진도」 가 길어 값 칸을 좁힘
      body = packPage(T, no, 0, [1 << 7, 1 << 6, 1 << 4, 1 << 5]);   // W·Y·G·C 를 팔레트에
      if (!body.errs.length) qkBase = body.tiles;
    } else if (no === 800 || no === 821 || no === 823 || no === 840) {
      // 設定·地域: 지역 이름·목록 자리를 비운 템플릿(카트가 받은 지역 목록으로 씀)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      if (no === 800) { fill(16, 8, 14, 2); fill(14, 10, 16, 2); fill(LANG === 'ko' ? 23 : 18, 16, LANG === 'ko' ? 7 : 12, 2); }   // 한국어 「대기화면까지 시간」
      else if (no === 840) fill(18, 6, 13, 8);   // 북마크 값(카트 bm_overlay 가 씀)
      else { fill(4, 6, 28, 18); fill(30, 4, 2, 2); if (no === 823) fill(7, 4, 23, 2); }
      body = packPage(T, no, 0, [1 << 7, 1 << 6, 1 << 5]);
      if (no === 800 && !body.errs.length) extraAsm = await asciiFont(800);
    } else if (no === 651) {
      // 今日の運勢: 별자리·순위·별·행운 자리를 비운 템플릿 + 문구 조각(이 페이지 뱅크에)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      fill(13, 4, 19, 2); fill(2, 7, 7, 2); fill(10, 10, 12, 8); fill(20, 19, 12, 4); fill(2, 23, 30, 2);
      body = packPage(T, no, 0, [1 << 2, 1 << 1, 1 << 4, 1 << 6, 1 << 7, 1 << 5, 1 << 3]);   // R B G Y W C M
      if (!body.errs.length) {
        const LK = await pg.evaluate(() => FC_EXPORT.luck());
        const phrase = async t => {
          const G = await pg.evaluate(([x]) => FC_EXPORT.ticker(x, 7), [t]);
          let x0 = G.w, x1 = -1;
          for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
          x0 &= ~7; const cols = (x1 - x0 >> 3) + 1, b = [cols];
          for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let v = 0; for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + c * 8 + x]) v |= 0x80 >> x; b.push(v); }
          return b;
        };
        const lines = [];
        for (const [name, list] of [['sign', LK.signs], ['col', LK.colors.map(c => c[1])], ['item', LK.items], ['msg', LK.msgs]]) {
          const lo = [], hi = [];
          for (let i = 0; i < list.length; i++) { lines.push(`ph_${name}_${i}: .byte ${hex(await phrase(list[i]))}`); lo.push(`<ph_${name}_${i}`); hi.push(`>ph_${name}_${i}`); }
          lines.push(`ph_${name}_lo: .byte ${lo.join(',')}`, `ph_${name}_hi: .byte ${hi.join(',')}`, `PH_${name.toUpperCase()}_N = ${list.length}`);
        }
        lines.push(`ph_col_c: .byte ${LK.colors.map(c => 'KBRMGCYW'.indexOf(c[0])).join(',')}`);
        extraAsm = lines;
      }
    } else if (no === 850) {
      // 受信状況: 값 자리를 비운 템플릿 + ASCII 글꼴(SSID·숫자, 이 페이지 뱅크에)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      fill(8, 6, 24, 2); fill(12, 8, 20, 2); fill(14, 13, 18, 8); fill(11, 24, 21, 2);
      body = packPage(T, no, 0, [1 << 7, 1 << 5, 1 << 4, 1 << 2]);   // W C G R
      if (!body.errs.length) extraAsm = await asciiFont(850);
    } else if (no === 660) {
      // 音楽室: 상태 줄·목록 ♪ 자리를 비운 템플릿 + 문구 조각(이 페이지 뱅크에). 미터는 카트가 스프라이트로
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      fill(2, 18, 30, 2); fill(4, 20, 2, 2); fill(20, 20, 12, 2); fill(1, 22, 31, 2);   // (12/26 뮤직박스) 장착한 곡 줄·new·곡 수·알림 줄은 카트가 그림(song.s)
      body = packPage(T, no, 0, [1 << 7, 1 << 6, 1 << 1, 1 << 5]);   // W Y B C
      if (!body.errs.length) {
        const songs = await pg.evaluate(l => { const r = []; for (let i = 0; ; i++) { const s = FC_EXPORT.song(i); if (!s) break; r.push(s.title[l] || s.title.ja); } return r; }, LANG);
        const lines = [];
        for (let i = 0; i < songs.length; i++) lines.push(`ph660_s${i}: .byte ${hex(await phraseBytes(songs[i]))}`);   // 내장곡 이름
        lines.push(`ph660_s_lo: .byte ${songs.map((_, i) => `<ph660_s${i}`).join(',')}`, `ph660_s_hi: .byte ${songs.map((_, i) => `>ph660_s${i}`).join(',')}`);
        lines.push(`MUS_NSONG = ${songs.length}`);
        const SC = t => pg.evaluate(x => FC_EXPORT.strCols(x), t);
        const T660 = ['▶', '■', t('曲'), t('曲をえらんでね'), ...'0123456789', '\uE001', t('曲がありません'), t('新しい曲がとどきました'), t('いっぱいです。1曲以上けしてね')];   // 14 = 작은 new(목업 글리프)
        for (let i = 0; i < T660.length; i++) lines.push(`ph660_x${i}: .byte ${hex(await phraseBytes(T660[i]))}`);
        lines.push(`ph660_x_lo: .byte ${T660.map((_, i) => `<ph660_x${i}`).join(',')}`, `ph660_x_hi: .byte ${T660.map((_, i) => `>ph660_x${i}`).join(',')}`);
        sgAsm.push(`SG_TC = ${4 + await SC('▶ ')}`, `SG_TC2 = ${4 + await SC('　 ')}`, `SG_W_KYOKU = ${await SC(t('曲'))}`);
        extraAsm = lines;
      }
    } else if (TRAFFIC && (no === 300 || no === 310 || no === 311)) {
      // 300 交通: 노선 줄·상태 / 310 회사별 고른 수 / 311 노선 목록을 비운 템플릿 + 이름·상태 글 조각(이 페이지 뱅크에)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      const TL = await pg.evaluate(l => { FC_EXPORT.lang(l); return FC_EXPORT.lines(); }, LANG);
      const CI = c => 'KBRMGCYW'.indexOf(c);
      let texts = [];
      if (no === 300) { fill(1, 7, 31, 12); texts = [...TL.lines.map(l => l.name), ...TL.tstat.map(q => q[0]), t('路線をえらんでね'), '－']; }
      else if (no === 310) { fill(26, 6, 6, 8); texts = ['0', '1', '2', '3', '4', '5', '6']; }
      else { fill(1, 4, 31, 2); fill(2, 6, 30, 16); fill(30, 22, 2, 2); texts = [...TL.lines.map(l => l.name), ...TL.ops.map(o => o[1]), '●', '○']; }
      body = packPage(T, no, 0, no === 300 ? [(1 << 2) | (1 << 4) | (1 << 5), 1 << 3] : [1 << 5]);   // 300: 노선 색(B·Y·W 는 팔레트 0) R·G·C·M
      if (!body.errs.length) {
        const lines = [];
        for (let i = 0; i < texts.length; i++) lines.push(`ph${no}_${i}: .byte ${hex(await phraseBytes(texts[i]))}`);
        lines.push(`ph${no}_lo: .byte ${texts.map((_, i) => `<ph${no}_${i}`).join(',')}`, `ph${no}_hi: .byte ${texts.map((_, i) => `>ph${no}_${i}`).join(',')}`);
        if (no === 300) lines.push(`ph300_bar: .byte 1,${Array(16).fill('$FF').join(',')}`);   // 노선 색 막대(한 칸 꽉 참)
        extraAsm = lines;
        if (no === 300) trAsm = [`TR_N = ${TL.lines.length}`, `TR_NST = ${TL.tstat.length}`,
          `tr_colr: .byte ${TL.lines.map(l => CI(l.col)).join(',')}`,
          `tr_scol: .byte ${TL.tstat.map(t => 31 - [...t[0]].length * 2).join(',')}`,   // 상태 글 시작 열(30열에서 끝나게)
          `tr_stc: .byte ${TL.tstat.map(t => CI(t[1])).join(',')}`,
          `tr_opst: .byte ${[...TL.ops.map(o => TL.lines.findIndex(l => l.op === o[0])), TL.lines.length].join(',')}`,
          `TR_NOP = ${TL.ops.length}`,
          '.segment "MODN"', `tr_def: .byte ${[...TL.def.map(k => TL.lines.findIndex(l => l.key === k) + 1), 0, 0, 0, 0, 0, 0].slice(0, 6).join(',')}`];
      }
    } else if (no === 661) {
      // 保存した曲: 목록·수·안내 줄을 비운 템플릿 + 글 조각 (제목은 카트가 ESP 파일에서 읽어 그림, song.s)
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      fill(20, 4, 12, 2); fill(2, 6, 30, 16); fill(1, 22, 31, 2); fill(1, 24, 31, 2);
      body = packPage(T, no, 0, [1 << 7, 1 << 5, 1 << 2, 1 << 4, 1 << 6]);   // W C R G Y
      if (!body.errs.length) {
        const SC = t => pg.evaluate(x => FC_EXPORT.strCols(x), t);
        const songs = await pg.evaluate(l => { const r = []; for (let i = 0; ; i++) { const s = FC_EXPORT.song(i); if (!s) break; r.push(s.title[l] || s.title.ja); } return r; }, LANG);
        const TX = [...'0123456789', '/', t('けす？'), t('Aでセット　←→でけす'), t('Aでけす　Bでやめる'), t('いっぱいです。1曲以上けしてね'), t('曲がありません'), '♪', t('保存'), '\uE001', ...songs];   // 19~ = 내장곡 이름
        const lines = [];
        for (let i = 0; i < TX.length; i++) lines.push(`ph661_${i}: .byte ${hex(await phraseBytes(TX[i]))}`);
        lines.push(`ph661_lo: .byte ${TX.map((_, i) => `<ph661_${i}`).join(',')}`, `ph661_hi: .byte ${TX.map((_, i) => `>ph661_${i}`).join(',')}`);
        extraAsm = lines;
        sgAsm.push(`SL_RC_DEL = ${30 - await SC(t('けす？'))}`, `SL_W_HOZON = ${await SC(t('保存'))}`, `SL_TC = ${4 + await SC('　')}`);
      }
    } else if (no === 750 || no === 759 || no === 751 || no === 758 || no === 757) {
      // 750 アラーム설정 / 759 알람 화면: 시각·문구 자리를 비운 템플릿 + 문구 조각
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      let texts;
      if (no === 750) { fill(11, 5, 18, 5); fill(9, 11, 22, 2); fill(22, 14, 8, 2); fill(22, 16, 8, 2); fill(22, 18, 8, 2); fill(12, 20, 18, 2); fill(22, 24, 8, 2); texts = [t('Aボタンで設定してね'), t('アラームはお休み中だよ'), t('時に起こすね！'), t('分に起こすね！'), t('チャイム'), ...(await pg.evaluate(() => { const r = []; for (let i = 0; ; i++) { const s = FC_EXPORT.song(i); if (!s) break; r.push(s.title.ja); } return r; }))]; }
      else if (no === 751) { fill(9, 13, 22, 2); fill(22, 16, 8, 2); fill(22, 18, 8, 2); fill(0, 24, 32, 2); texts = [t('時に声をかけるね'), t('時半に声をかけるね'), t('おやすみ通知はオフだよ'), t('※オフ中はアラームも鳴りません')]; }
      else if (no === 757) { fill(9, 6, 22, 2); fill(9, 9, 22, 2); fill(17, 16, 5, 2); texts = [t('時をお知らせします'), ':00']; }   // 時報: 시각·날씨·화면 조정 그림 속 시각은 카트가
      else if (no === 758) { fill(9, 18, 22, 4); fill(0, 24, 32, 2); texts = [t('※オフ中はアラームも'), t('　鳴らないよ'), t('Aで閉じる　Bで30分後'), t('ボタンで閉じる')]; }   // 알람이 켜졌을 때만 주의 2줄, 24행 안내는 카트가
      else { fill(9, 6, 22, 2); fill(9, 10, 22, 11); fill(0, 24, 32, 2); texts = [t('分です！'), t('Aで止める　Bで5分後'), t('ボタンで止める'), t('きょうは'), t('の日'), '・', t('傘を忘れずにね')]; }   // 3~6: 쓰레기·우산 줄   // 24행 안내는 카트가(テスト 때는 5分後 없음)
      body = packPage(T, no, 0, no === 751 || no === 758 ? [1 << 7, 1 << 6, 1 << 5, 1 << 2, 1 << 4] : no === 757 || no === 759 ? [(1 << 2) | (1 << 6) | (1 << 7), 1 << 5, 1 << 4] : [1 << 7, 1 << 6, 1 << 5, 1 << 1, 1 << 4]);   // 757: 머리줄 시각 칸이 빨강이 되게(빨강·노랑·흰 한 팔레트)   // 751·758 은 빨간 주의 글
      if (!body.errs.length) {
        const lines = [];
        for (let i = 0; i < texts.length; i++) {
          const G = await pg.evaluate(([x]) => FC_EXPORT.ticker(x, 7), [texts[i]]);
          let x0 = G.w, x1 = -1;
          for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
          if (texts[i] === '・') { x0 = Math.max(0, (x0 + x1 >> 1) - 3); x1 = x0 + 7; } else x0 &= ~7;   // 「・」는 한 칸 가운데에(이름 사이가 벌어지지 않게)
          const cols = (x1 - x0 >> 3) + 1, b = [cols];
          for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let v = 0; for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + c * 8 + x]) v |= 0x80 >> x; b.push(v); }
          lines.push(`ph${no}_${i}: .byte ${hex(b)}`);
        }
        extraAsm = lines;
      }
    } else if (no === 500 || no === 510) {
      // ごみ収集: 칸 안 종류·오늘 테두리 / 510 목록을 비운 템플릿
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      if (no === 500) {
        for (const [ri, row] of [[1, 2, 3], [4, 5, 6, 0]].entries()) row.forEach((i, ci) => {
          const x = 2 + ci * 7, y = 7 + ri * 7; fill(x, y + 2, 7, 4);
          const X0 = x * 8 + 1, X1 = (x + 7) * 8 - 2, Y0 = y * 8 - 3, Y1 = (y + 6) * 8 + 2;   // 오늘 테두리(목업)는 카트가 화살표로
          for (let xx = X0; xx <= X1; xx++) { T.L[Y0 * 256 + xx] = R0.bg; T.L[Y1 * 256 + xx] = R0.bg; }
          for (let yy = Y0; yy <= Y1; yy++) { T.L[yy * 256 + X0] = R0.bg; T.L[yy * 256 + X1] = R0.bg; }
        });
        body = packPage(T, no, 0, [...new Set(GB.col)].map(c => 1 << 'KBRMGCYW'.indexOf(c)));
      } else {
        fill(2, 6, 30, 16); fill(30, 4, 2, 2); fill(30, 22, 2, 2);
        body = packPage(T, no, 0, [1 << 7, 1 << 5, 1 << 6]);
        if (!body.errs.length) {
          const lines = [], lo = [], hi = [];
          for (let i = 0; i < GB.long.length; i++) { lines.push(`gbl_${i}: .byte ${hex(await phraseBytes(GB.long[i]))}`); lo.push(`<gbl_${i}`); hi.push(`>gbl_${i}`); }
          lines.push(`gbl_lo: .byte ${lo.join(',')}`, `gbl_hi: .byte ${hi.join(',')}`);
          lines.push(`gbo_once: .byte ${hex(await phraseBytes(t('1回')))}`, `gbo_w: .byte ${hex(await phraseBytes(t('毎週くり返す')))}`, `gbo_d: .byte ${hex(await phraseBytes(t('この日だけ')))}`);   // この日だけ 표시·묻기 창
          extraAsm = lines;
        }
      }
    } else if (no === 700 || no === 701 || no === 703 || no === 704) {
      // 伝言板: 700 은 글 자리(노란 테두리 안), 701 은 문구 줄(카트가 かな 글꼴로), 703·704 는 입력·키 자리
      const T = { ...R0, L: R0.L.slice() };
      const px = (x0, y0, x1, y1) => { for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) T.L[y * 256 + x] = R0.bg; };
      const fill = (x0, y0, w, h) => px(x0 * 8, y0 * 8, (x0 + w) * 8 - 1, (y0 + h) * 8 - 1);
      if (no === 700) { px(16, 32, 247, 45); px(16, 48, 247, 185); }
      else if (no === 701) fill(4, 8, 28, 12);
      else { fill(0, 6, 32, 2); fill(24, 4, 8, 2); fill(0, 9, 32, 14); fill(0, 24, 32, 2); }
      body = packPage(T, no, 0, no >= 703 ? [1 << 7, 1 << 6, 1 << 5, 1 << 4, 1 << 1] : [1 << 7, 1 << 6, 1 << 5]);
    } else if (no === 810 || no === 811) {
      // Wi-Fi: 810 목록·811 키보드 값 자리를 비운 템플릿 + ASCII 글꼴
      const T = { ...R0, L: R0.L.slice() };
      const fill = (x0, y0, w, h) => { for (let y = y0 * 8; y < (y0 + h) * 8; y++) for (let x = x0 * 8; x < (x0 + w) * 8; x++) T.L[y * 256 + x] = R0.bg; };
      if (no === 810) fill(4, 6, 28, 16);
      else { fill(7, 6, 25, 2); fill(12, 8, 20, 2); fill(1, 11, 30, 11); }
      body = packPage(T, no, 0, [1 << 7, 1 << 5, 1 << 6]);
      if (!body.errs.length) {
        extraAsm = await asciiFont(no);
        if (no === 810) extraAsm.push(`wn_rescan: .byte ${hex(await phraseBytes(t('再検索')))}`);
      }
    } else if (no === 401) {
      // これまでの地震: 목록 자리를 비운 템플릿
      const T = { ...R0, L: R0.L.slice() };
      for (let y = 8 * 8; y < 22 * 8; y++) for (let x = 16; x < 256; x++) T.L[y * 256 + x] = R0.bg;
      body = packPage(T, no, 0, [1 << 7, 1 << 6]);
    } else body = packPage(R0, no, 0);
    if (body.errs.length) { console.log(`p${no}: 건너뜀 (${body.errs[0]})`); continue; }
    const pals = palettesOf(body.buf);
    const pool = new Pool();
    const nfoot = Math.max(1, Math.min(MAXFOOT, R0.links.length));
    let head = null; const foots = []; let alt = null;
    try {
      for (let s = 0; s < nfoot; s++) {
        const R = s === 0 ? R0 : await pg.evaluate(([n, k, l]) => FC_EXPORT.raster(n, l, k), [no, s, LANG]);
        const L = R.L.slice();
        for (let y = 16; y < 32; y++) for (let x = 144; x < 256; x++) L[y * 256 + x] = no === 759 || no === 757 ? 2 : 1;   // 날짜·시각·아이콘 자리(알람 화면은 빨간 띠)
        if (!head) head = packBand(L, 16, pals, R.bg, pool);
        foots.push(packBand(L, 208, pals, R.bg, pool));
      }
      if (R0.gated) {                         // 고르기 전(커서 없음) 바닥줄 = 마지막
        const R = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l, 0, false), [no, LANG]);
        const L = R.L.slice();
        // 본문에서 고르기 전·뒤가 다른 줄(안내 글 등) → 두 가지를 띠로 들고 있다가 바꿔 씀
        const rows = new Set();
        // 같은 상태로 여러 번 더 그려 시계처럼 저절로 바뀌는 줄은 빼기
        const R1 = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l, 0), [no, LANG]);
        const R2 = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l, 0, false), [no, LANG]);
        const vol = new Set();
        for (let i = 32 * 256; i < 208 * 256; i++) if (R1.L[i] !== R0.L[i] || R2.L[i] !== R.L[i]) vol.add((i >> 8) >> 3);
        // 초가 바뀌는 순간을 피하려고 한 번 더 비교
        await new Promise(r => setTimeout(r, 1100));
        const R3 = await pg.evaluate(([n, l]) => FC_EXPORT.raster(n, l, 0), [no, LANG]);
        for (let i = 32 * 256; i < 208 * 256; i++) if (R3.L[i] !== R1.L[i]) vol.add((i >> 8) >> 3);
        const ign = no === 750 ? r => r >= 5 && r <= 12 : () => false;   // 750: 큰 시각·말풍선 줄은 카트가 씀
        for (let i = 32 * 256; i < 208 * 256; i++) if (R.L[i] !== R0.L[i] && !vol.has((i >> 8) >> 3) && !ign((i >> 8) >> 3)) rows.add((i >> 8) >> 3);
        if (rows.size) {
          const y0 = Math.min(...rows);
          if (Math.max(...rows) - y0 > 1) throw new Error(`고르기 전·뒤 다른 줄이 3줄 이상 (${[...rows]})`);
          alt = { y: y0, on: packBand(R0.L, y0 * 8, pals, R0.bg, pool), off: packBand(R.L, y0 * 8, pals, R.bg, pool) };
        }
        foots.push(packBand(L, 208, pals, R.bg, pool));
      }
    } catch (e) { console.log(`p${no}: 건너뜀 (${e.message})`); continue; }
    if (pool.t.length > 255) { console.log(`p${no}: 건너뜀 (머리·바닥 타일 ${pool.t.length})`); continue; }
    const chr = Buffer.concat(pool.t);
    const rom = packRom(body.buf);
    { const [nt, a1] = unrle(rom, 28, 704), [ex, a2] = unrle(rom, a1, 704);   // 되풀어 확인
      if (!nt.equals(body.buf.subarray(28, 732)) || !ex.equals(body.buf.subarray(732, 1436)) || !rom.subarray(a2).equals(body.buf.subarray(1436))) throw new Error(`p${no} rle 확인 실패`); }
    // 본문 타일(12/27): 롬 판은 타일 대신 공용 묶음 번호(2바이트) — 묶음·번호는 뱅크를 정한 뒤 씀
    const nT = body.buf.readUInt16LE(8), tOff = rom.length - nT * 16, btiles = [];
    for (let i = 0; i < nT; i++) btiles.push(rom.subarray(tOff + i * 16, tOff + i * 16 + 16).toString('hex'));
    const romHead = rom.subarray(0, tOff);
    await writeFile(`${OUT}/f${no}.chr`, chr);
    let size = romHead.length + nT * 2 + pool.t.length * 2 + 128 + foots.length * 128;   // 머리·바닥 타일은 공용 묶음(FC_BANK)에, 페이지는 번호 목록만
    const extra = extraAsm; extraAsm = null;
    if (extra) size += extra.join('').length / 3;
    if (dyn) { await writeFile(`${OUT}/d${no}.chr`, dyn.chr); size += dyn.chr.length + dyn.asm.join('').length / 3; }
    pages.push({ no, head, foots, ntiles: pool.t.length, ftiles: pool.t, size, romHead, btiles, pgKey: (k => { k[5] = k[6] = k[14] = 0; return k.toString("base64"); })(Buffer.from(body.buf)) /* 페이지 번호·OVERLAY 칸은 카트가 롬 판에서 안 읽음 */, fcKey: chr.toString('base64'), links: R0.links.length, topic: R0.topic, parent: R0.parent, flags: (R0.grid ? 1 : 0) | (R0.gated ? 2 : 0), alt, dyn, base: body.tiles, extra });
    console.log(`p${no}: 본문 ${body.buf.length}B, 머리·바닥 타일 ${pool.t.length}, 바닥줄 ${foots.length}, 링크 ${R0.links.length}`);
  }
  // 뱅크 채우기(뱅크 1 = 코드)
  const banks = [0, ...Array.from({ length: 30 }, (_, i) => i + 2)];   // 뱅크 1 = 코드
  let bi = 0, used = 0;
  // 반각 영문 글꼴을 가진 페이지(800·810·811·850)는 한 뱅크에 모아 글꼴을 한 벌만(12/27)
  const ASCG = new Set([800, 810, 811, 850]);
  { // 큰 것부터 빈자리가 있는 첫 뱅크에(12/27, 판 하나를 16뱅크 안에 넣으려고). 영문 글꼴 묶음은 한 덩어리
    const items = [{ ps: pages.filter(p => ASCG.has(p.no)) }, ...pages.filter(p => !ASCG.has(p.no)).map(p => ({ ps: [p] }))];
    for (const it of items) it.size = it.ps.reduce((a, p) => a + p.size, 0) - (it.ps.length > 1 ? 1600 * (it.ps.length - 1) : 0);
    items.sort((x, y) => y.size - x.size);
    const fill = [];
    for (const it of items) { let k = fill.findIndex(u => u + it.size <= PACK); if (k < 0) { k = fill.length; fill.push(0); } fill[k] += it.size; for (const p of it.ps) p.bank = banks[k]; }
    bi = fill.length - 1; used = fill[bi]; }
  const AB = banks[bi + 1];                         // 자원 뱅크: $6000 창(4K)에 글꼴 등, $9000~ 에 UI 타일
  const NB = banks[bi + 2];                         // 모듈 뱅크: 앞 8K = 통신 모듈(MODN), 뒤 8K = 예비(MODX)
  const SB = banks[bi + 3];                         // 소리 뱅크: 앞 8K = FamiStudio 엔진 + 내장 곡(MODS, $C000), 뒤 8K = 예비
  const YB = banks[bi + 4];                         // 모듈 뱅크 2: MODY·MODZ (12/25, 코드가 늘어 추가)
  const FB = banks[bi + 5];                         // 머리줄·바닥줄 타일 공용 묶음(12/27): 타일 한 벌 + 페이지마다 주소 목록
  // 본문 타일 공용 묶음(12/27): FB 다음 뱅크부터 1024개씩. 페이지 파일 = 롬 판 머리 + 번호 목록
  //  12/27: 한국어판은 일본어판 묶음에 이미 있는 타일을 일본어판 뱅크에서 읽음(번호 0~ = 일본어판 묶음, JN~ = 한국어판에만 있는 것)
  const JA = await jaShared();
  const bp = new Map(); for (const p of pages) for (const t of p.btiles) if (!JA.bt.has(t) && !bp.has(t)) bp.set(t, bp.size);
  const JN = JA.bt.size ? Math.ceil(JA.bt.size / 1024) * 1024 : 0;
  const PB = FB + 1, npb = Math.ceil(bp.size / 1024), HB = PB + npb;
  const ptbk = [...Array.from({ length: JN / 1024 }, (_, k) => JA.pb + k), ...Array.from({ length: npb }, (_, k) => PB + k + BASE)];
  const bnum = t => JA.bt.has(t) ? JA.bt.get(t) : JN + bp.get(t);
  if (JN) console.log(`본문 타일: 일본어판 묶음에서 ${new Set(pages.flatMap(p => p.btiles).filter(t => JA.bt.has(t))).size}개 빌려 씀`);
  for (const p of pages) { const l = Buffer.alloc(p.btiles.length * 2); p.btiles.forEach((t, i) => l.writeUInt16LE(bnum(t), i * 2));
    await writeFile(`${OUT}/p${p.no}.pg`, Buffer.concat([p.romHead, l])); }
  console.log(`본문 타일 공용 ${bp.size}개(${pages.reduce((a, p) => a + p.btiles.length, 0)}개 중), ${bp.size * 16}B, 뱅크 ${PB}~${HB - 1}`);
  const nbank = 16;                                  // 판 하나 = 256KB(12/27: 앞 판 일본어, 뒤 판 한국어)
  if (HB > nbank) throw new Error(`뱅크 ${HB}개 > ${nbank}`);
  const asm = ['; gen_assets.mjs 가 만든 파일. 고치지 말 것'];
  { const all = [...bp.keys()].map(k => Buffer.from(k, 'hex'));
    for (let k = 0; k < npb; k++) { await writeFile(`${OUT}/bpool${k}.chr`, Buffer.concat(all.slice(k * 1024, k * 1024 + 1024))); asm.push(`.segment "BANK${PB + k}"`, `.incbin "bpool${k}.chr"`); }
    asm.push('.segment "MODY"', `pt_bk: .byte ${ptbk.join(',')}`); }
  const segs = {};
  // 머리줄·바닥줄·바꿈 줄 자료: 같은 뱅크 안에서 내용이 같으면 한 벌만 두고 이름만 더함(12/26, 약 14KB 절약)
  const shared = {};
  const blob = (b, name, body) => { const m = (shared[b] ||= new Map()); const k = body;
    if (m.has(k)) return `${name} = ${m.get(k)}`; m.set(k, name); return `${name}: .byte ${body}`; };
  for (const p of pages) {
    const s = (segs[p.bank] ||= []);
    const B = (name, body) => s.push(blob(p.bank, name, body));
    const F = (name, file, key) => { const m = (shared[p.bank] ||= new Map()), k = 'F' + key;
      if (m.has(k)) s.push(`${name} = ${m.get(k)}`); else { m.set(k, name); s.push(`${name}: .incbin "${file}"`); } };
    F(`pg${p.no}`, `p${p.no}.pg`, p.pgKey);   // 본문이 같은 페이지(681~683 받기 전 판 등)도 한 벌
    B(`fh${p.no}`, hex(p.head.map)); B(`fhp${p.no}`, p.head.pal.join(','));
    if (p.alt) for (const k of ['on', 'off']) { B(`fa${k}${p.no}`, hex(p.alt[k].map)); B(`fap${k}${p.no}`, p.alt[k].pal.join(',')); }
    if (p.dyn) s.push(`dyn${p.no}: .incbin "d${p.no}.chr"`, ...p.dyn.asm);
    if (p.extra) p.extra.forEach((l, i) => {   // 같은 뱅크 안에서 내용이 같은 자료 줄(영문 글꼴 등)은 한 벌만. 뒤에 이어지는 줄이 있는 표는 그대로
      const m = /^(\w+): \.byte (.*)$/.exec(l), nx = p.extra[i + 1];
      if (m && !(nx && /^\s/.test(nx)) && !/[<>]/.test(m[2])) B(m[1], m[2]); else s.push(l); });
    p.foots.forEach((f, i) => { B(`ff${p.no}_${i}`, hex(f.map)); B(`ffp${p.no}_${i}`, f.pal.join(',')); });
  }
  for (const [b, lines] of Object.entries(segs)) asm.push(`.segment "BANK${b}"`, ...lines);
  const idx = n => pages.findIndex(p => p.no === n);
  const topics = pages.filter(p => p.topic && p.no !== 100);
  const prevOf = p => p.topic && p.no !== 100 ? idx(topics[(topics.indexOf(p) - 1 + topics.length) % topics.length].no) : 255;
  const nextOf = p => p.topic && p.no !== 100 ? idx(topics[(topics.indexOf(p) + 1) % topics.length].no) : 255;
  const T = (name, f) => asm.push(`${name}: .byte ${pages.map(f).join(',')}`);
  asm.push('.segment "RODATA"', `NPAGES = ${pages.length}`);
  T('t_no_lo', p => `<${p.no}`); T('t_no_hi', p => `>${p.no}`); T('t_bank', p => p.bank + BASE);
  T('t_pg_lo', p => `<pg${p.no}`); T('t_pg_hi', p => `>pg${p.no}`);
  T('t_fcl_lo', p => `<fcl${p.no}`); T('t_fcl_hi', p => `>fcl${p.no}`); T('t_fn', p => p.ntiles);
  { const fp = new Map(), lists = [];
    // 12/27: 한국어판은 일본어판 묶음에 있는 타일을 그 뱅크에서(주소 위 바이트 $40 = 일본어판 FC 뱅크 JA_FC_BANK)
    for (const p of pages) lists.push(`fcl${p.no}: .word ${p.ftiles.map(t => { const k = t.toString('hex'); if (JA.fc.has(k)) return `$${(0xC000 + JA.fc.get(k) * 16).toString(16)}`;
      if (!fp.has(k)) fp.set(k, fp.size); return `fc_pool+${fp.get(k) * 16}`; }).join(',')}`);
    lists.push(`JA_FC_BANK = ${JA.fcb ?? 0}`);
    await writeFile(`${OUT}/fcpool.chr`, Buffer.concat([...fp.keys()].map(k => Buffer.from(k, 'hex'))));
    const sz = fp.size * 16 + pages.reduce((a, p) => a + p.ntiles * 2, 0);
    if (sz > 16384) throw new Error(`머리·바닥 타일 묶음 ${sz}B > 16K`);
    console.log(`머리·바닥 타일 공용 ${fp.size}개(${pages.reduce((a, p) => a + p.ntiles, 0)}개 중), ${sz}B`);
    asm.push(`.segment "BANK${FB}"`, `fc_pool: .incbin "fcpool.chr"`, ...lists, '.segment "RODATA"', `FC_BANK = ${FB + BASE}`); }
  T('t_fh_lo', p => `<fh${p.no}`); T('t_fh_hi', p => `>fh${p.no}`); T('t_fhp_lo', p => `<fhp${p.no}`); T('t_fhp_hi', p => `>fhp${p.no}`);
  T('t_nfoot', p => p.foots.length); T('t_parent', p => { const i = idx(p.parent); return i < 0 ? 255 : i; });
  T('t_flags', p => p.flags);
  T('t_alt_y', p => p.alt ? p.alt.y : 0);
  for (const k of ['on', 'off']) {
    T(`t_a${k}_lo`, p => p.alt ? `<fa${k}${p.no}` : 0); T(`t_a${k}_hi`, p => p.alt ? `>fa${k}${p.no}` : 0);
    T(`t_ap${k}_lo`, p => p.alt ? `<fap${k}${p.no}` : 0); T(`t_ap${k}_hi`, p => p.alt ? `>fap${k}${p.no}` : 0);
  }
  let k = 0; const first = [], fl = [], fh = [], fpl = [], fph = [];
  for (const p of pages) { first.push(k); p.foots.forEach((_, i) => { fl.push(`<ff${p.no}_${i}`); fh.push(`>ff${p.no}_${i}`); fpl.push(`<ffp${p.no}_${i}`); fph.push(`>ffp${p.no}_${i}`); k++; }); }
  asm.push(`t_foot_first: .byte ${first.join(',')}`, `t_ff_lo: .byte ${fl.join(',')}`, `t_ff_hi: .byte ${fh.join(',')}`, `t_ffp_lo: .byte ${fpl.join(',')}`, `t_ffp_hi: .byte ${fph.join(',')}`);
  asm.push(`IDX_MENU = ${idx(100)}`);
  // ごみ 짧은 이름(500 칸·900 날짜 줄) → 페이지 모듈(MODP)에
  asm.push('.segment "MODP"');
  { const lo = [], hi = [];
    for (let i = 0; i < GB.short.length; i++) { asm.push(`gbs_${i}: .byte ${hex(await phraseBytes(GB.short[i] || ' '))}`); lo.push(`<gbs_${i}`); hi.push(`>gbs_${i}`); }
    asm.push(`gbs_lo: .byte ${lo.join(',')}`, `gbs_hi: .byte ${hi.join(',')}`, `gbs_col: .byte ${GB.col.map(c => 'KBRMGCYW'.indexOf(c)).join(',')}`, `gb_dash: .byte ${hex(await phraseBytes('―'))}`);
  }
  // 伝言板 문구(정해진 글 + 기본 글, 보낸 사람) → 예비 모듈(MODX)
  { const B = await pg.evaluate(l => FC_EXPORT.board(l), LANG);
    const texts = [...B.presets]; for (const m of B.def) if (!texts.includes(m.text)) texts.push(m.text);
    asm.push('.segment "MODX"');
    asm.push('.segment "MODY"');   // 伝言板 화면(board.s)이 MODY 에
    asm.push(`bd_new: .byte ${hex(await phraseBytes(t('＋ 新しく書く')))}`, `bd_env: .byte ${hex([..."WWWWWWWW|WW....WW|W.W..W.W|W..WW..W|W......W|WWWWWWWW|........|........".split('|').map(r => [...r].reduce((v, c, i) => v | (c === 'W' ? 0x80 >> i : 0), 0)), 0, 0, 0, 0, 0, 0, 0, 0])}`);
    asm.push('.segment "MODX"');
    // 테레코(스프라이트): 전신(750·알람) + 얼굴 3가지(680 이스터에그, 위 40줄). 같은 타일은 한 번만
    { const tiles = [], dict = new Map();
      const variants = [];
      let CP = null;
      for (const m of [null, 'happy', 'normal', 'sad']) {
        const C = await pg.evaluate(([x]) => FC_EXPORT.chara(x), [m]); CP = C;
        const ent = [];
        for (let ty = 0; ty < C.rows.length / 8; ty++) for (let tx = 0; tx < C.rows[0].length / 8; tx++) {
          const cs = new Set();
          for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const c = C.rows[ty * 8 + y][tx * 8 + x]; if (c !== '.') cs.add(c); }
          if (!cs.size) continue;
          const pi = C.pal.findIndex(pl => [...cs].every(c => pl.includes(c)));
          const t = Buffer.alloc(16);
          for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const c = C.rows[ty * 8 + y][tx * 8 + x]; const v = c === '.' ? 0 : C.pal[pi].indexOf(c) + 1; if (v & 1) t[y] |= 0x80 >> x; if (v & 2) t[y + 8] |= 0x80 >> x; }
          const k = t.toString('hex'); let id = dict.get(k); if (id == null) { id = tiles.length; dict.set(k, id); tiles.push(t); }
          ent.push(tx * 8, ty * 8, id, pi);
        }
        variants.push(ent);
      }
      asm.push(`ch_tiles: .byte ${hex([...Buffer.concat(tiles)])}`, `CH_NT = ${tiles.length}`);
      // 전신은 그대로, 얼굴 3가지는 자리·팔레트가 같으므로 한 벌 + 표정마다 타일 번호만 (12/26 절약)
      asm.push(`ch_v0: .byte ${variants[0].length / 4},${hex(variants[0])}`);
      const F = variants.slice(1), pos = e => e.filter((_, k) => k % 4 < 2).join(',');
      if (!F.every(e => pos(e) === pos(F[0])) || tiles.length > 64) throw new Error('테레코 얼굴 3가지의 스프라이트 자리가 다름(또는 타일 64개 넘음)');
      asm.push(`ch_fpos: .byte ${F[0].length / 4},${hex(F[0].filter((_, k) => k % 4 < 2))}`);   // [dx,dy]
      F.forEach((e, i) => asm.push(`ch_ft${i + 1}: .byte ${hex(e.flatMap((v, k) => k % 4 === 2 ? [v | (e[k + 1] << 6)] : []))}`));   // 타일 | 팔레트<<6
      asm.push(`ch_ft_lo: .byte ${F.map((_, i) => `<ch_ft${i + 1}`).join(',')}`, `ch_ft_hi: .byte ${F.map((_, i) => `>ch_ft${i + 1}`).join(',')}`);
      asm.push(`ch_pal: .byte ${CP.pal.map(pl => ['$0F', ...pl.map(c => '$' + CP.nes[c].toString(16).padStart(2, '0'))].join(',')).join(',')}`);
      console.log(`테레코 타일 ${tiles.length}, 스프라이트 ${variants.map(v => v.length / 4).join('/')}`);
    }
  }
  // 伝言板 かな 글꼴·키보드 표(MODS2, $C000). 글자 번호 1~26 = A~Z(이름에 쓸 수 있는 글자), 0 = 끝
  { const K = await pg.evaluate(l => FC_EXPORT.kana(l), LANG);
    const isSyl = c => c >= '\uAC00' && c <= '\uD7A3';   // 한국어판: 한글 음절은 2바이트(위 $80|상위, 아래), 글꼴은 조각(hangul.mjs)
    const CH = ['', ...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'];
    const add = c => { if (!CH.includes(c)) CH.push(c); };
    for (const t of K.tab) for (const row of t) for (const c of row) add(c);
    for (const k of Object.keys(K.marks)) for (const str of K.marks[k]) for (const c of str) add(c);
    for (const t of K.presets) for (const c of t) if (!isSyl(c)) add(c);
    add('_');
    if (CH.length > (LANG === 'ko' ? 128 : 250)) throw new Error('かな 글자 수가 너무 많음');
    const code = c => { const i = CH.indexOf(c); if (i < 0) throw new Error('글자 없음 ' + c); return i; };
    const codes = c => isSyl(c) ? [0x80 | ((c.charCodeAt(0) - 0xAC00) >> 8), (c.charCodeAt(0) - 0xAC00) & 255] : [code(c)];
    const half = await pg.evaluate(cs => cs.map(c => FONT_HALF_R.some(([a, b]) => c.codePointAt(0) >= a && c.codePointAt(0) <= b)), CH.slice(1));
    // 글자 원점: 「あ」 뒤에 붙여 그려서 17번째 px 부터(왼쪽 여백이 있는 글자도 칸에 맞게)
    const B0 = await pg.evaluate(() => FC_EXPORT.ticker('あ', 7));
    let xb = B0.w; for (let y = 0; y < 16; y++) for (let x = 0; x < B0.w; x++) if (B0.L[y * B0.w + x] && x < xb) xb = x;
    xb &= ~7;
    const cellBytes = async (t, cols, off = 0) => {
      const G = await pg.evaluate(([x]) => FC_EXPORT.ticker(x, 7), ['あ' + t]);
      const xo = xb + 16 - off, b = [];
      for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let v = 0; for (let x = 0; x < 8; x++) { const sx = xo + c * 8 + x; if (sx >= xb + 16 && sx < G.w && G.L[(r * 8 + y) * G.w + sx]) v |= 0x80 >> x; } b.push(v); }
      return b;
    };
    asm.push('.segment "MODS2"');
    const lo = [], hi = [], data = [];
    for (let i = 1; i < CH.length; i++) { const cols = half[i - 1] ? 1 : 2; data.push(`kf_${i}: .byte ${cols},${hex(await cellBytes(CH[i], cols))}`); lo.push(`<kf_${i}`); hi.push(`>kf_${i}`); }
    asm.push(`kf_lo: .byte 0,${lo.join(',')}`, `kf_hi: .byte 0,${hi.join(',')}`, ...data);
    asm.push(`kn_tab: .byte ${K.tab.flatMap(t => t.flatMap(row => [...row].map(code))).join(',')}`);
    if (LANG !== 'ko') for (const [k, nm] of [['゛', 'd'], ['゜', 'h'], ['小', 's']]) { const [f, t] = K.marks[k]; asm.push(`km_${nm}f: .byte ${[...f].map(code).join(',')}`, `km_${nm}t: .byte ${[...t].map(code).join(',')}`, `KM_${nm.toUpperCase()}N = ${[...f].length}`); }
    const PL = LANG === 'ko' ? 20 : 10;   // 문구 바이트(한국어판은 음절 2바이트라 20)
    asm.push(`kn_pre: .byte ${K.presets.flatMap(t => { const a = [...t].flatMap(codes); if (a.length > PL) throw new Error('문구가 김 ' + t); while (a.length < PL) a.push(0); return a; }).join(',')}`, `KN_NPRE = ${K.presets.length}`);
    if (LANG === 'ko') {   // 자모 키 → 종류·번호, 조각 글꼴
      const H = await import('./hangul.mjs');
      const { readFile: rf } = await import('node:fs/promises');
      const F = H.build('renderer/font.js', [...await rf('cart/tools/ks2350.txt', 'utf8')]);
      const kty = [], kix = [];
      for (let i = 0; i < CH.length; i++) { const c = CH[i], ci = H.CHO.indexOf(c), vi = H.JUNG.indexOf(c); kty.push(c && ci >= 0 ? 1 : c && vi >= 0 ? 2 : 0); kix.push(c && ci >= 0 ? ci : c && vi >= 0 ? vi : 0); }
      const cho2jong = [...H.CHO].map(c => { const j = H.JONG.indexOf(c); return j > 0 ? j : 255; });
      const jong2cho = H.JONG.map(c => { const i = c ? H.CHO.indexOf(c) : -1; return i >= 0 ? i : 255; });
      const DBL = { 'ㄱㅅ': 'ㄳ', 'ㄴㅈ': 'ㄵ', 'ㄴㅎ': 'ㄶ', 'ㄹㄱ': 'ㄺ', 'ㄹㅁ': 'ㄻ', 'ㄹㅂ': 'ㄼ', 'ㄹㅅ': 'ㄽ', 'ㄹㅌ': 'ㄾ', 'ㄹㅍ': 'ㄿ', 'ㄹㅎ': 'ㅀ', 'ㅂㅅ': 'ㅄ' };
      const D = Object.entries(DBL);
      asm.push(`hg_kty: .byte ${kty.join(',')}`, `hg_kix: .byte ${kix.join(',')}`, `hg_c2j: .byte ${cho2jong.join(',')}`, `hg_j2c: .byte ${jong2cho.join(',')}`,
        `hg_dba: .byte ${D.map(([k]) => H.JONG.indexOf(k[0])).join(',')}`, `hg_dbb: .byte ${D.map(([k]) => H.CHO.indexOf(k[1])).join(',')}`, `hg_dbr: .byte ${D.map(([, v]) => H.JONG.indexOf(v)).join(',')}`, `HG_NDB = ${D.length}`,
        `hg_cc: .byte ${[...H.CHO].map(code).join(',')}`, `hg_vc: .byte ${[...H.JUNG].map(code).join(',')}`,
        `hg_kvc: .byte ${H.KVC.join(',')}`,
        `hg_c42l: .byte ${Array.from({ length: 19 }, (_, c) => (c * 42) & 255).join(',')}`, `hg_c42h: .byte ${Array.from({ length: 19 }, (_, c) => (c * 42) >> 8).join(',')}`,
        `hg_t21l: .byte ${Array.from({ length: 28 }, (_, t) => (t * 21) & 255).join(',')}`, `hg_t21h: .byte ${Array.from({ length: 28 }, (_, t) => (t * 21) >> 8).join(',')}`,
        `hg_exl: .byte ${F.ex.map(x => x & 255).join(',')}`, ...(() => { if (F.ex.some((x, i) => i && F.ex[i - 1] >= x)) throw new Error('예외 차례'); const st = []; for (let h = 0; h <= 44; h++) st.push(F.ex.findIndex(x => (x >> 8) >= h) < 0 ? F.ex.length : F.ex.findIndex(x => (x >> 8) >= h)); return [`hg_exbl: .byte ${st.map(x => x & 255).join(',')}`, `hg_exbh: .byte ${st.map(x => x >> 8).join(',')}`]; })(), `HG_NEX = ${F.ex.length}`);
      hgFont = F;
      // 글꼴 뱅크 FB+1~: 맨 앞에 조각 번호 표(2바이트씩, 이미 HG_OFS 를 더한 칸 번호), 그 뒤 칸(32바이트)
      const tb = F.cp.length * 2 + F.vp.length * 2 + F.tp.length * 2, OFS = Math.ceil(tb / 32), nsl = OFS + F.glyphs.length, nbk = Math.ceil(nsl / 512);
      if (HB + nbk > 16) throw new Error('한글 글꼴 뱅크 자리 없음');
      const w = a => a.flatMap(x => [(x + OFS) & 255, (x + OFS) >> 8]);
      const all = [...Array.from({ length: OFS }, () => null), ...F.glyphs];
      for (let k = 0; k < nbk; k++) { asm.push(`.segment "BANK${HB + k}"`);
        if (k === 0) { for (const [nm, t] of [['hgt_cp', F.cp], ['hgt_vp', F.vp], ['hgt_tp', F.tp]]) { const b = w(t); asm.push(`${nm}:`); for (let i = 0; i < b.length; i += 32) asm.push(`.byte ${b.slice(i, i + 32).join(',')}`); }
          asm.push(`.res ${OFS * 32 - tb}`); }
        const part = all.slice(Math.max(k * 512, k ? 0 : OFS) || k * 512, k * 512 + 512).filter(Boolean);
        for (let i = 0; i < part.length; i += 16) asm.push(`.byte ${part.slice(i, i + 16).flat().join(',')}`); }
      asm.push('.segment "MODS2"', `HG_BANK = ${HB + BASE}`, `HG_EX0 = ${OFS + F.np}`);
      console.log(`한글 조각 ${F.np}개 + 예외 ${F.ex.length}자 = ${F.glyphs.length * 32}B (+표 ${tb}B)`);
    }
    asm.push('.segment "MODY"');   // 기능 키 이름은 board.s(MODY)가 그림
    const fkdc = [];   // 키 폭 5열 안 가운데(목업 kanaKey dx). 넘치면 한 열 왼쪽에서 6열
    for (let i = 0; i < K.fkeys.length; i++) { const t = K.fkeys[i], w = [...t].reduce((n, ch) => n + (ch.charCodeAt(0) < 128 ? 1 : 2), 0) * 8, dx = (40 - w) / 2 | 0;
      const dc = dx < 0 ? -1 : 0, cols = Math.max(5, Math.ceil((dx - dc * 8 + w) / 8)); fkdc.push(dc & 255); asm.push(`kn_fk${i}: .byte ${cols},${hex(await cellBytes(t, cols, dx - dc * 8))}`); }
    asm.push(`kn_fk_dc: .byte ${fkdc.join(',')}`);
    asm.push(`kn_fk_lo: .byte ${K.fkeys.map((_, i) => `<kn_fk${i}`).join(',')}`, `kn_fk_hi: .byte ${K.fkeys.map((_, i) => `>kn_fk${i}`).join(',')}`);
    asm.push(LANG === 'ko' ? 'K_DAK = 255\nK_HAN = 255\nK_SMALL = 255' : `K_DAK = ${code('゛')}\nK_HAN = ${code('゜')}\nK_SMALL = ${code('小')}`, `K_US = ${code('_')}`, `K_SP = ${LANG === 'ko' ? code(' ') : 0}`, `KN_MAXCOL = ${K.max}`, `KN_NCH = ${CH.length}`, `BD_PL = ${PL}`, `KN_NMODE = ${K.tab.length}`);
    console.log(`かな 글꼴 ${CH.length - 1}자`);
  }
  asm.push('.segment "MODX"'); T('t_prev', prevOf); T('t_next', nextOf);   // ←→ 주제 이동은 MODX 에서만(12/26 코어 정리)
  asm.push('.segment "MODN"', `gb_def: .byte ${GB.def.flat().join(',')}`, `GB_NT = ${GB.long.length}`);
  asm.push(`MUS_IDX = ${idx(660)}`, `BC_IDX = ${idx(680)}`, `WN_IDX = ${idx(810)}`, `KB_IDX = ${idx(811)}`, `BD_IDX = ${idx(700)}`, `BW_IDX = ${idx(701)}`, `BA_IDX = ${idx(702)}`, `KN_IDX = ${idx(703)}`, `KN2_IDX = ${idx(704)}`, `GB_IDX = ${idx(500)}`, `GE_IDX = ${idx(510)}`, `ALM_IDX = ${idx(750)}`, `RING_IDX = ${idx(759)}`, `OYE_IDX = ${idx(751)}`, `OYA_IDX = ${idx(758)}`, `JH_IDX = ${idx(757)}`, `ST_IDX = ${idx(850)}`, `FM_IDX = ${idx(650)}`, `FT_IDX = ${idx(651)}`, `SET_IDX = ${idx(800)}`, `BM_IDX = ${idx(840)}`, `RL_IDX = ${idx(821)}`, `AL_IDX = ${idx(823)}`, `QL_IDX = ${idx(401)}`, `QK_IDX = ${idx(400)}`, `QK_BASE = ${qkBase}`, `SL_IDX = ${idx(661)}`, ...sgAsm, `TRAFFIC = ${TRAFFIC ? 1 : 0}`, ...(TRAFFIC ? [`TR_IDX = ${idx(300)}`, `TO_IDX = ${idx(310)}`, `TL_IDX = ${idx(311)}`, '.segment "MODZ"', ...trAsm] : []), '.segment "ASSETS"');   // 300 交通(TRAFFIC=0 이면 빠짐)
  // 카트 글꼴(지진 화면 등): 목업 글꼴에서 한 글자씩. 글자마다 [열 수] + 열마다 16바이트(위 8 + 아래 8, 1비트)
  // 글자 칸(slot): 카트 코드는 번호로 씀. 한국어판은 같은 칸에 같은 뜻의 글자(12/27). '' = 아무것도 안 씀(0열), 여러 글자도 됨
  const FONT = [...'0123456789月日時分ごろM.深さkm弱強-（）火水木金土℃%/降晴れ曇り雨雪いまきょうあす▲▼●第位★☆OFN:中P'];
  const FKO = { '月': '월', '日': '일', '時': '시', '分': '분', 'ご': '경', 'ろ': '', '深': '깊', 'さ': '이 ', '弱': '약', '強': '강', '（': ' (', '）': ')', '火': '화', '水': '수', '木': '목', '金': '금', '土': '토',
    '降': '강', '晴': '맑', 'れ': '음', '曇': '흐', 'り': '림', '雨': '비', '雪': '눈', 'い': '지', 'ま': '금', 'き': '오', 'ょ': '늘', 'う': '', 'あ': '내', 'す': '일', '第': '', '位': '위', '中': '중' };
  const FG = FONT.map(c => LANG === 'ko' && FKO[c] != null ? FKO[c] : c);
  const fslot = c => FONT.indexOf(c);
  // 뜻이 다른 자리(날짜의 「月」 뒤 띄어쓰기 등)는 덧붙인 칸으로
  const XT = LANG === 'ko' ? { TSUKI: '월 ', JI: '시 ', JO: '조' } : {};   // 晴曇 = 구름 그림 옆 「조금」(12/27 Da.D)
  const xi = {}; for (const [k, v] of Object.entries(XT)) { xi[k] = FG.length; FG.push(v); }
  const G = (k, c) => xi[k] ?? fslot(c);
  asm.push(`G_P = ${fslot('P')}`, `G_TSUKI = ${G('TSUKI', '月')}`, `G_HI = ${fslot('日')}`, `G_JI = ${G('JI', '時')}`, `G_FUN = ${fslot('分')}`, `G_GO = ${fslot('ご')}`, `G_RO = ${fslot('ろ')}`,
    `G_M = ${fslot('M')}`, `G_DOT = ${fslot('.')}`, `G_FUKA = ${fslot('深')}`, `G_SA = ${fslot('さ')}`, `G_K = ${fslot('k')}`, `G_SMALLM = ${fslot('m')}`, `G_JAKU = ${fslot('弱')}`, `G_KYOU = ${fslot('強')}`,
    `G_DASH = ${fslot('-')}`, `G_UP = ${fslot('▲')}`, `G_DOWN = ${fslot('▼')}`, `G_DOT_MARK = ${fslot('●')}`, `G_DAI = ${fslot('第')}`, `G_I = ${fslot('位')}`, `G_STAR = ${fslot('★')}`, `G_N = ${fslot('N')}`, `G_COLON = ${fslot(':')}`,
    `G_WD_SUN = ${fslot('日')}`, `G_WD_MON = ${fslot('月')}`);
  // 900 날씨 글자(아이콘마다 2칸까지, $FF = 없음): 晴れ / 晴曇 / 曇り / 雨 / 雪
  const cond = LANG === 'ko' ? [[fslot('晴'), fslot('れ')], [xi.JO, fslot('金')], [fslot('曇'), fslot('り')], [fslot('雨'), 255], [fslot('雪'), 255]]
    : [[fslot('晴'), fslot('れ')], [fslot('晴'), fslot('曇')], [fslot('曇'), fslot('り')], [fslot('雨'), 255], [fslot('雪'), 255]];
  asm.push(`cond_tab: .byte $FF,$FF, ${cond.flat().join(',')}`);
  const fnl = [], fnh = [];
  for (let i = 0; i < FG.length; i++) {
    const ch = FG[i];
    const bytes = [0];
    if (ch.length) {
      const G = await pg.evaluate(([t]) => FC_EXPORT.ticker(t, 7), [ch]);
      let x0 = G.w; for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x] && x < x0) x0 = x;
      const cols = [...ch].reduce((a, c) => a + (c.charCodeAt(0) < 128 ? 1 : 2), 0);
      if (ch[0] === ' ') x0 = Math.max(0, x0 - 8);   // 앞 띄어쓰기
      x0 &= ~7; bytes[0] = cols;
      for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let b = 0; for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + c * 8 + x]) b |= 0x80 >> x; bytes.push(b); }
    }
    asm.push(`font_${i}: .byte ${hex(bytes)}`); fnl.push(`<font_${i}`); fnh.push(`>font_${i}`);
  }
  asm.push(`font_lo: .byte ${fnl.join(',')}`, `font_hi: .byte ${fnh.join(',')}`);
  // --- 900 待受画面 자원
  // 큰 시계: 칸마다 8방향 이웃(N S W E NW NE SW SE 비트)에 따른 테두리 타일(목업 bigO 와 같은 규칙). 1비트
  {
    const tiles = [Buffer.alloc(8)], dict = new Map([['0'.repeat(16), 0]]), map = [];
    for (let m = 0; m < 256; m++) {
      const h = (dx, dy) => { const b = { '0,-1': 0, '0,1': 1, '-1,0': 2, '1,0': 3, '-1,-1': 4, '1,-1': 5, '-1,1': 6, '1,1': 7 }[dx + ',' + dy]; return !!(m >> b & 1); };
      const px = new Uint8Array(64), put = (x, y) => { px[y * 8 + x] = 1; };
      for (let i = 0; i < 8; i++) for (let j = 0; j < 2; j++) { if (!h(0, -1)) put(i, j); if (!h(0, 1)) put(i, 7 - j); if (!h(-1, 0)) put(j, i); if (!h(1, 0)) put(7 - j, i); }
      for (const [dx, dy] of [[-1, -1], [1, -1], [-1, 1], [1, 1]]) if (h(dx, 0) && h(0, dy) && !h(dx, dy)) for (let i = 0; i < 2; i++) for (let j = 0; j < 2; j++) put(dx < 0 ? i : 7 - i, dy < 0 ? j : 7 - j);
      const t = Buffer.alloc(8); for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) if (px[y * 8 + x]) t[y] |= 0x80 >> x;
      const k = t.toString('hex'); let id = dict.get(k); if (id == null) { id = tiles.length; dict.set(k, id); tiles.push(t); } map.push(id);
    }
    asm.push(`big_map: .byte ${hex(map)}`, `big_tiles: .byte ${hex([...Buffer.concat(tiles)])}`, `BIG_N = ${tiles.length}`);
    console.log(`큰 시계 타일 ${tiles.length}`);
  }
  // 날씨 아이콘 16×16 → 2×2 타일(2비트, 900 팔레트 3 = {C, Y, W} 로 1·2·3)
  {
    const I = await pg.evaluate(() => FC_EXPORT.icons());
    const V = { C: 1, Y: 2, W: 3 };
    const out = [];
    for (const k of ['sun', 'sunc', 'cloud', 'rain', 'snow']) for (const [cx, cy] of [[0, 0], [1, 0], [0, 1], [1, 1]]) {
      const lo = [], hi = [];
      for (let y = 0; y < 8; y++) { let a = 0, b = 0; for (let x = 0; x < 8; x++) { const v = V[I[k][cy * 8 + y][cx * 8 + x]] || 0; if (v & 1) a |= 0x80 >> x; if (v & 2) b |= 0x80 >> x; } lo.push(a); hi.push(b); }
      out.push(...lo, ...hi);
    }
    asm.push(`wicon_tiles: .byte ${hex(out)}`);   // 아이콘 1~5 × 4타일(왼위, 오른위, 왼아래, 오른아래)
  }
  // 지역 이름(지금은 東京 고정): 1비트 글자 조각 [열 수][열마다 위 8 + 아래 8]
  {
    const name = t('東京都　東京地方');
    const G = await pg.evaluate(([t]) => FC_EXPORT.ticker(t, 7), [name]);
    let x0 = G.w, x1 = -1;
    for (let y = 0; y < 16; y++) for (let x = 0; x < G.w; x++) if (G.L[y * G.w + x]) { if (x < x0) x0 = x; if (x > x1) x1 = x; }
    x0 &= ~7; const cols = (x1 - x0 >> 3) + 1;
    const bytes = [cols];
    for (let c = 0; c < cols; c++) for (let r = 0; r < 2; r++) for (let y = 0; y < 8; y++) { let b = 0; for (let x = 0; x < 8; x++) if (G.L[(r * 8 + y) * G.w + x0 + c * 8 + x]) b |= 0x80 >> x; bytes.push(b); }
    asm.push(`loc_name: .byte ${hex(bytes)}`);
  }
  asm.push('.segment "RODATA"');
  const pw = pages.find(p => p.no === 200 && p.dyn);
  if (pw) asm.push(`WX_IDX = ${idx(200)}`, `WX_BASE = ${pw.base}`, `WX_N = ${pw.dyn.ntiles}`, `WX_TMIN = ${TEMP_MIN}`, `WX_TN = ${TEMP_N}`);
  else asm.push('WX_IDX = 255', 'WX_BASE = 0', 'WX_N = 0', `WX_TMIN = ${TEMP_MIN}`, `WX_TN = ${TEMP_N}`, ...KINDS.flatMap(k => [`wx_${k[0]}_lo = 0`, `wx_${k[0]}_hi = 0`]), 'dyn200 = 0');
  asm.push('.segment "ASSETS"');
  // CRC-32 표(바이트별 4개)
  const ct = [[], [], [], []];
  for (let n = 0; n < 256; n++) { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; for (let b = 0; b < 4; b++) ct[b].push((c >>> (8 * b)) & 255); }
  ct.forEach((t, b) => asm.push(`crc_t${b}: .byte ${hex(t)}`));

  // UI 타일 (숫자·아이콘·알림)
  const T0 = await pg.evaluate(() => FC_EXPORT.ticker('0123456789/: ', 7));
  let x0 = T0.w; for (let y = 0; y < 16; y++) for (let x = 0; x < T0.w; x++) if (T0.L[y * T0.w + x] && x < x0) x0 = x;
  x0 &= ~7;
  const glyph = [];
  for (const val of [2, 3]) for (let ch = 0; ch < 13; ch++) for (let r = 0; r < 2; r++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const on = T0.L[(r * 8 + y) * T0.w + x0 + ch * 8 + x]; const kk = on ? val : 1; if (kk & 1) t[y] |= 0x80 >> x; if (kk & 2) t[y + 8] |= 0x80 >> x; }
    glyph.push(t);
  }
  const ICONS = [["......W.", "......W.", "....W.W.", "....W.W.", "..W.W.W.", "..W.W.W.", "W.W.W.W.", "W.W.W.W."],
    ["W.....W.", ".W...W..", "..W.W...", "...W....", "..W.W...", ".W...W..", "W.....W.", "........"],
    null];
  // 받는 중: 노랑 막대가 하나씩 차오르는 4프레임(첫 프레임이 기본 「받는 중」 아이콘)
  const RXF = [1, 2, 3, 4].map(k => ["......W.", "......W.", "....W.W.", "....W.W.", "..W.W.W.", "..W.W.W.", "W.W.W.W.", "W.W.W.W."].map(row => [...row].map((c, x) => c === 'W' && x <= (k - 1) * 2 ? 'Y' : '.').join('')));
  ICONS[2] = RXF[0];
  for (const ic of ICONS) for (let r = 0; r < 2; r++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const py = r * 8 + y - 4, px = x - 1, c = py >= 0 && py < 8 && px >= 0 ? ic[py][px] : '.'; const kk = c === 'W' ? 3 : c === 'Y' ? 2 : 1; if (kk & 1) t[y] |= 0x80 >> x; if (kk & 2) t[y + 8] |= 0x80 >> x; }
    glyph.push(t);
  }
  const NOTES = ['受信中…', '受信完了', '新しい号あり', '通信エラー', '最新です', '更新あり'].map(t);
  const iconTile = (ic) => { for (let r = 0; r < 2; r++) {
    const t = Buffer.alloc(16);
    for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const py = r * 8 + y - 4, px = x - 1, c = py >= 0 && py < 8 && px >= 0 ? ic[py][px] : '.'; const kk = c === 'W' ? 3 : c === 'Y' ? 2 : 1; if (kk & 1) t[y] |= 0x80 >> x; if (kk & 2) t[y + 8] |= 0x80 >> x; }
    rxTiles.push(t); } };
  const rxTiles = []; RXF.forEach(iconTile);
  for (const n of NOTES) {
    const N = await pg.evaluate(([t]) => FC_EXPORT.ticker(t, 7), [n]);
    let a = N.w; for (let y = 0; y < 16; y++) for (let x = 0; x < N.w; x++) if (N.L[y * N.w + x] && x < a) a = x;
    a &= ~7;
    for (let r = 0; r < 2; r++) for (let c = 0; c < 13; c++) {
      const t = Buffer.alloc(16);
      for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const sx = a + c * 8 + x, on = sx < N.w && N.L[(r * 8 + y) * N.w + sx]; const kk = on ? 2 : 1; if (kk & 1) t[y] |= 0x80 >> x; if (kk & 2) t[y + 8] |= 0x80 >> x; }
      glyph.push(t);
    }
  }
  const UI_RX = glyph.length; glyph.push(...rxTiles);
  // 페이지 번호 입력의 「-」「P」(노랑, 위·아래 2타일씩)
  const UI_DASH = glyph.length;
  for (const ch of ['-', 'P']) { const D = await pg.evaluate(([c]) => FC_EXPORT.ticker(c, 7), [ch]); let a = D.w, b = -1; for (let y = 0; y < 16; y++) for (let x = 0; x < D.w; x++) if (D.L[y * D.w + x]) { a = Math.min(a, x); b = Math.max(b, x); }
    const off = ch === 'P' ? a - 1 : Math.round((a + b) / 2) - 3;
    for (let r = 0; r < 2; r++) { const t = Buffer.alloc(16); for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const sx = off + x, on = sx >= 0 && sx < D.w && D.L[(r * 8 + y) * D.w + sx]; const kk = on ? 2 : 1; if (kk & 1) t[y] |= 0x80 >> x; if (kk & 2) t[y + 8] |= 0x80 >> x; } glyph.push(t); } }
  await writeFile(`${OUT}/ui.chr`, Buffer.concat(glyph));
  // 音楽室 미터: 막대 1개 = 스프라이트 8개(8×64). 목업과 같은 4px 눈금(3px 켜짐, 16칸 = 63px), 음량 0~15 → 타일 표.
  //   꺼진 막대는 맨 아래 칸만 색 2(파랑, 660 에서 스프라이트 팔레트 2·3 의 2번 색을 파랑으로)
  { const tiles = [], dict = new Map(), map = [];
    for (let v = 0; v < 16; v++) for (let t = 0; t < 8; t++) {
      const b = Buffer.alloc(16);
      for (let r = 0; r < 8; r++) { const y = t * 8 + r; if (y > 62) continue; const k = Math.floor((62 - y) / 4), seg = (62 - y) % 4 < 3; if (seg && k < v) b[r] = 0xFF; else if (seg && k === 0 && v === 0) b[r + 8] = 0xFF; }
      const key = b.toString('hex'); let id = dict.get(key); if (id == null) { id = tiles.length; dict.set(key, id); tiles.push(b); }
      map.push(id);
    }
    asm.push('.segment "MODS"', `met_tiles: .byte ${hex([...Buffer.concat(tiles)])}`, `MET_NT = ${tiles.length}`, `met_map: .byte ${map.join(',')}`);
    console.log(`음악실 미터 타일 ${tiles.length}`);
  }
  asm.push('.segment "UIDATA"', `ui_chr: .incbin "ui.chr"`, `ui_ntiles = ${glyph.length}`, `UI_ICON = 52`, `UI_NOTE = 58`, `UI_RX = ${UI_RX}`, `UI_DASH = ${UI_DASH}`, `ASSET_BANK = ${AB + BASE}`);
  await writeFile(`${OUT}/assets.s`, asm.join('\n') + '\n');
  const mem = [], seg = [];
  for (let b = 0; b < nbank; b++) {
    if (b === 1) {                                  // 16K 뱅크 1 = 8K 뱅크 2(페이지 모듈, $C000) + 3(코어, $E000)
      mem.push(`  MODP: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${2 + BASE * 2};`, `  CORE: start = $E000, size = $2000, type = ro, file = %O, fill = yes, bank = ${3 + BASE * 2};`);
      seg.push(`  MODP: load = MODP, type = ro;`);
      continue;
    }
    if (b === NB) {
      mem.push(`  MODN: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(NB + BASE) * 2};`, `  MODX: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(NB + BASE) * 2 + 1};`);
      seg.push(`  MODN: load = MODN, type = ro;`, `  MODX: load = MODX, type = ro, optional = yes;`);
      continue;
    }
    if (b === SB) {
      mem.push(`  MODS: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(SB + BASE) * 2};`, `  MODS2: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(SB + BASE) * 2 + 1};`);
      seg.push(`  MODS: load = MODS, type = ro;`, `  MODS2: load = MODS2, type = ro, optional = yes;`);
      continue;
    }
    if (b === YB) {
      mem.push(`  MODY: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(YB + BASE) * 2};`, `  MODZ: start = $C000, size = $2000, type = ro, file = %O, fill = yes, bank = ${(YB + BASE) * 2 + 1};`);
      seg.push(`  MODY: load = MODY, type = ro, optional = yes;`, `  MODZ: load = MODZ, type = ro, optional = yes;`);
      continue;
    }
    if (b === AB) {
      mem.push(`  ASSET: start = $6000, size = $1000, type = ro, file = %O, fill = yes;`, `  UIDATA: start = $9000, size = $3000, type = ro, file = %O, fill = yes;`);
      seg.push(`  ASSETS: load = ASSET, type = ro;`, `  UIDATA: load = UIDATA, type = ro;`);
      continue;
    }
    mem.push(`  BANK${b}: start = $${b === 1 ? 'C000' : '8000'}, size = $4000, type = ro, file = %O, fill = yes;`);
    if (b !== 1) seg.push(`  BANK${b}: load = BANK${b}, type = ro, optional = yes;`);
  }
  await writeFile(`${OUT}/rainbow.cfg`, `MEMORY {\n  ZP: start = $0000, size = $0100, type = rw;\n  RAM: start = $0300, size = $0500, type = rw;\n  WRAM: start = $7000, size = $1000, type = rw;\n  HDR: start = $0000, size = $0010, type = ro, file = %O, fill = yes;\n${mem.join('\n')}\n}\nSEGMENTS {\n  ZEROPAGE: load = ZP, type = zp;\n  BSS: load = RAM, type = bss;\n  WRAM: load = WRAM, type = bss, define = yes;\n  HEADER: load = HDR, type = ro;\n  CODE: load = CORE, type = ro;\n  RODATA: load = CORE, type = ro;\n  VECTORS: load = CORE, type = ro, start = $FFFA;\n${seg.join('\n')}\n}\n`);
  await writeFile(`${OUT}/prg.inc`, `PRG_16K = ${TOTAL16 || nbank}\n`);
  await writeFile(`${OUT}/lang.inc`, `.define LANGS "${LANG}"\nBASE16 = ${BASE}\nLANG_KO = ${LANG === 'ko' ? 1 : 0}\nLANG_ID = ${LANG === 'ko' ? 1 : 0}\n`);
  console.log(`페이지 ${pages.length}개, PRG ${nbank * 16}KB, UI 타일 ${glyph.length}`);
  await browser.close();
}
main().catch(e => { console.error(e); process.exit(1); });

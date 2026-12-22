// 실시간 데이터 공용 함수 (GitHub Actions에서 Node 22로 실행)
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname } from 'node:path';

const UA = 'fc-broadcast/0.1 (+https://github.com/senmurai/fc-broadcast)';

// 파일 이름이 file:로 시작하면 로컬 파일을 읽는다(시험용)
export async function get(url, { text = true, tries = 3 } = {}) {
  if (url.startsWith('file:')) return readFile(new URL(url), 'utf8');
  let last;
  for (let i = 0; i < tries; i++) {
    try {
      const r = await fetch(url, { headers: { 'User-Agent': UA } });
      if (!r.ok) throw new Error(`HTTP ${r.status} ${url}`);
      return text ? await r.text() : await r.json();
    } catch (e) {
      last = e;
      await new Promise(s => setTimeout(s, 2000 * (i + 1)));
    }
  }
  throw last;
}
export const getJSON = async url => JSON.parse(await get(url));

export async function readJSON(path, fallback) {
  try { return JSON.parse(await readFile(path, 'utf8')); } catch { return fallback; }
}

// 내용이 같으면 쓰지 않는다 → 커밋이 생기지 않음
export async function writeIfChanged(path, obj) {
  const s = JSON.stringify(obj, null, 1) + '\n';
  let old = null;
  try { old = await readFile(path, 'utf8'); } catch {}
  if (old === s) { console.log(`변경 없음: ${path}`); return false; }
  await mkdir(dirname(path), { recursive: true });
  await writeFile(path, s);
  console.log(`저장: ${path}`);
  return true;
}

// 전각 숫자·기호 → 반각
export const half = s => String(s ?? '').replace(/[０-９Ａ-Ｚａ-ｚ．－＋]/g, c => String.fromCharCode(c.charCodeAt(0) - 0xFEE0));

// "2026-12-19T22:41:00+09:00" → JST 기준 부품
export function jst(iso) {
  const d = new Date(new Date(iso).getTime() + 9 * 3600e3);
  return { y: d.getUTCFullYear(), mo: d.getUTCMonth() + 1, d: d.getUTCDate(), h: d.getUTCHours(), mi: d.getUTCMinutes(), wd: d.getUTCDay() };
}
export const two = n => String(n).padStart(2, '0');

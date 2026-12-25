// ODPT 키 확인용(한 번 실행): 운행정보를 주는 사업자 목록, 세이부 노선 유무를 state/odpt_probe.json 에 적는다.
// 키는 환경 변수 ODPT_KEY 로만 받고, 결과·로그에는 절대 넣지 않는다.
import { writeFileSync } from 'node:fs';
const KEY = process.env.ODPT_KEY || '';
const out = { checkedAt: new Date().toISOString(), hasKey: KEY.length > 0 };
const get = async (type, q = '') => {
  const url = `https://api.odpt.org/api/v4/${type}?${q}${q ? '&' : ''}acl:consumerKey=${encodeURIComponent(KEY)}`;
  try {
    const r = await fetch(url);
    const st = r.status;
    if (!r.ok) return { status: st };
    return { status: st, data: await r.json() };
  } catch (e) { return { status: 'error', error: String(e.name || 'fetch failed') }; }
};
if (KEY) {
  const ti = await get('odpt:TrainInformation');
  out.trainInformation = { status: ti.status };
  if (ti.data) {
    const ops = {};
    for (const x of ti.data) { const o = x['odpt:operator'] || '?'; ops[o] = (ops[o] || 0) + 1; }
    out.trainInformation.count = ti.data.length;
    out.trainInformation.operators = ops;
    out.trainInformation.items = ti.data.map(x => ({ railway: x['odpt:railway'] || null, operator: x['odpt:operator'], status: x['odpt:trainInformationStatus'] || null, text: x['odpt:trainInformationText'] || null, cause: x['odpt:trainInformationCause'] || null, date: x['dc:date'] || null, valid: x['dct:valid'] || null, keys: Object.keys(x) }));
    out.trainInformation.seibu = ti.data.filter(x => /Seibu/.test(x['odpt:operator'] || '')).map(x => ({ railway: x['odpt:railway'] || null, text: x['odpt:trainInformationText']?.ja || null }));
  }
  const rw = await get('odpt:Railway', 'odpt:operator=odpt.Operator:Seibu');
  out.seibuRailway = { status: rw.status };
  if (rw.data) out.seibuRailway.lines = rw.data.map(x => ({ id: x['owl:sameAs'], title: x['dc:title'] }));
  const rws = {};
  for (const o of ['TokyoMetro', 'Toei', 'YokohamaMunicipal', 'TamaMonorail', 'TWR', 'MIR']) {
    const r = await get('odpt:Railway', `odpt:operator=odpt.Operator:${o}`);
    rws[o] = r.data ? r.data.map(x => ({ id: x['owl:sameAs'], title: x['dc:title'], code: x['odpt:lineCode'] || null, color: x['odpt:color'] || null })) : r.status;
  }
  out.railways = rws;
  const op = await get('odpt:Operator');
  out.operator = { status: op.status };
  if (op.data) out.operator.list = op.data.map(x => ({ id: x['owl:sameAs'], title: x['dc:title'] }));
}
writeFileSync('state/odpt_probe.json', JSON.stringify(out, null, 1) + '\n');
console.log('hasKey', out.hasKey, 'TrainInformation', out.trainInformation?.status, out.trainInformation?.count, 'SeibuRailway', out.seibuRailway?.status, out.seibuRailway?.lines?.length);

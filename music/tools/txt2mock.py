# FamiStudio Text → 목업(WebAudio 흉내) 곡 데이터 JS
# 목업 음표 형식: [시작(프레임), 길이(프레임), 음(MIDI) 또는 노이즈 'k'/'s'/'h', 음량 0~15, 감쇠(1/초), 듀티]
# 사용: python3 txt2mock.py song.txt id 제목ja 제목ko > out.js
import sys, re, os, json, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fsfix
attr = lambda l: {k: v.replace('""', '"') for k, v in re.findall(r'(\w+)="((?:[^"]|"")*)"', l)}
FPS = 1789773 / 29780.5
src = open(sys.argv[1], encoding='utf-8').read().splitlines()
insts, chans, song = {}, [], None
for l in src:
    obj = l.strip().split(' ')[0]; a = attr(l)
    if obj == 'Instrument': ins = insts[a['Name']] = {'env': {}}
    elif obj == 'Envelope': ins['env'][a['Type']] = [int(x) for x in a['Values'].split(',')]
    elif obj == 'Song': song = a
    elif obj == 'Channel': ch = {'type': a['Type'], 'pats': {}, 'inst': {}}; chans.append(ch)
    elif obj == 'Pattern': pat = ch['pats'][a['Name']] = []
    elif obj == 'Note' and 'Value' in a: pat.append(a)
    elif obj == 'PatternInstance': ch['inst'][int(a['Time'])] = a['Pattern']
NL = int(song['NoteLength']); PL = int(song['PatternLength']) * NL
LEN, LP = int(song['Length']), int(song['LoopPoint'])
ORDER = ['Square1', 'Square2', 'Triangle', 'Noise', 'VRC6Square1', 'VRC6Square2', 'VRC6Saw']
def shape(name):            # 음량 엔벨로프 → (최대, 감쇠)
    v = insts[name]['env'].get('Volume', [15]); pk = max(v)
    if pk == 0: return 0, 0
    half = next((i for i, x in enumerate(v) if x <= pk / 2), None)
    dk = 0 if half is None else math.log(2) / max(1, half) * FPS
    return pk, round(dk, 2)
def duty(name, ct):
    d = insts[name]['env'].get('DutyCycle', [0])[0]
    if ct.startswith('VRC6Square'): return round((d + 1) / 16, 4)
    if ct in ('Square1', 'Square2'): return [0.125, 0.25, 0.5, 0.75][d & 3]
    return 0
ev = [[] for _ in ORDER]
for c in chans:
    if c['type'] not in ORDER: continue
    k = ORDER.index(c['type']); vol = 15
    for b in range(LEN):
        pn = c['inst'].get(b)
        if not pn: continue
        for a in c['pats'][pn]:
            if 'Volume' in a: vol = int(a['Volume'])
            if a['Value'] in ('Stop', 'Release'): continue
            ins = a['Instrument']; pk, dk = shape(ins)
            t = b * PL + int(a['Time']); d = int(a['Duration'])
            if c['type'] == 'Noise':
                p = (fsfix.real(a['Value'], 'Noise') + 1) & 15        # FamiStudio 값 & 15 (C0 = 1)
                m = 'h' if p >= 13 else 's'
            else:
                m = fsfix.real(a['Value'], c['type']) + 12           # 실제 음 → MIDI
            ev[k].append([t, d, m, round(pk * vol / 15), dk, duty(ins, c['type'])])
s = {'id': sys.argv[2], 'title': [sys.argv[3], sys.argv[4]], 'bpm': round(3600 / (NL * int(song['BeatLength'])), 1), 'loop': LP >= 0,
     'vrc6': True, 'rd': round(1 / FPS, 8), 'rows': LEN * PL, 'loopRow': LP * PL, 'ev': ev}
print(json.dumps(s, ensure_ascii=False, separators=(',', ':')))

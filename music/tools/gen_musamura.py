# 「ムサムラのスイング」(작업명 放送室ラウンジ) — 앱 첫 데뷔곡. 팝 재즈풍 오리지널 (스윙, F장조, 120 BPM)
# 스윙: 한 박 = 6칸(셋잇단 8분 = 2칸), 앞 8분 4칸 + 뒤 8분 2칸. 한 칸 5프레임, 한 마디 24칸
# 인트로 4 + A 8 + B(브리지) 8 + A' 8, A부터 반복. 2A03 + VRC6
# 편성: Square1 리드 / Square2 메아리 / Triangle 워킹 베이스 / Noise 라이드·하이햇·고스트 스네어
#       VRC6 펄스1·2 컴핑(3도·7도, 찰스턴 리듬) / VRC6 톱니파 혼(A: 앞당김 찌르기, B: 긴 배경음)
import sys

NL, ROWS, BEAT = 5, 24, 6
out = []
def q(s): return '"' + str(s).replace('"', '""') + '"'
def line(d, obj, **kw): out.append('\t' * d + obj + ''.join(f' {k}={q(v)}' for k, v in kw.items() if v is not None))
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
def nv(n): return int(n[-1]) * 12 + NAMES.index(n[:-1])
def nn(v): return NAMES[v % 12] + str(v // 12)

# ---------------------------------------------------------------- 코드 (마디마다 1개 또는 2개 = 반 마디씩)
Q = {'maj7': [0, 4, 7, 11], '6': [0, 4, 7, 9], '7': [0, 4, 7, 10], 'm7': [0, 3, 7, 10]}
def chord(s):
    for k in ('maj7', 'm7', '7', '6'):
        if s.endswith(k): return NAMES.index(s[:-len(k)]), k
    raise ValueError(s)
INTRO = [['A#maj7'], ['Am7'], ['Gm7'], ['C7']]
SEC_A = [['Fmaj7'], ['D7'], ['Gm7'], ['C7'], ['Am7'], ['D7'], ['Gm7', 'C7'], ['F6']]
SEC_B = [['A#maj7'], ['A#m7', 'D#7'], ['Am7'], ['D7'], ['Gm7'], ['C7'], ['Am7', 'D7'], ['Gm7', 'C7']]
SEC_A2 = SEC_A[:7] + [['Gm7', 'F#7']]          # 끝: 트라이톤 대리(F#7 → F)
BARS = INTRO + SEC_A + SEC_B + SEC_A2
NB, LOOP = len(BARS), len(INTRO)
iA, iB, iA2 = len(INTRO), len(INTRO) + 8, len(INTRO) + 16

# ---------------------------------------------------------------- 멜로디 (칸 0~23, 음, 길이)
MA = [
    [(0, 'A5', 4), (4, 'C6', 2), (6, 'E6', 6), (12, 'D6', 4), (16, 'C6', 2), (18, 'A5', 6)],
    [(0, 'F#5', 4), (4, 'A5', 2), (6, 'C6', 6), (12, 'B5', 4), (16, 'A5', 2), (18, 'F#5', 6)],
    [(0, 'G5', 4), (4, 'A#5', 2), (6, 'D6', 4), (10, 'F6', 8), (18, 'E6', 2), (20, 'D6', 4)],
    [(0, 'E6', 6), (6, 'C6', 4), (10, 'A#5', 2), (12, 'G5', 6), (18, 'E5', 4), (22, 'F5', 2)],
    [(0, 'E5', 4), (4, 'G5', 2), (6, 'C6', 6), (12, 'B5', 4), (16, 'C6', 2), (18, 'E6', 6)],
    [(0, 'D6', 4), (4, 'C6', 2), (6, 'A5', 4), (10, 'F#5', 2), (12, 'A5', 6), (18, 'C6', 4), (22, 'D6', 2)],
    [(0, 'F6', 4), (4, 'D6', 2), (6, 'A#5', 6), (12, 'A#5', 4), (16, 'G5', 2), (18, 'E5', 6)],
    [(0, 'F5', 12), (16, 'A5', 2), (18, 'C6', 4), (22, 'A5', 2)],
]
MB = [
    [(0, 'D6', 6), (6, 'C6', 4), (10, 'A5', 2), (12, 'F5', 6), (18, 'A5', 6)],
    [(0, 'C#6', 4), (4, 'A#5', 2), (6, 'F5', 6), (12, 'G5', 4), (16, 'A#5', 2), (18, 'C#6', 6)],
    [(0, 'C6', 12), (12, 'B5', 4), (16, 'A5', 2), (18, 'G5', 6)],
    [(0, 'F#5', 4), (4, 'A5', 2), (6, 'C6', 4), (10, 'E6', 8), (18, 'D6', 6)],
    [(0, 'D6', 4), (4, 'F6', 2), (6, 'A#5', 6), (12, 'A5', 4), (16, 'G5', 2), (18, 'F5', 6)],
    [(0, 'E5', 4), (4, 'G5', 2), (6, 'A#5', 4), (10, 'D6', 2), (12, 'E6', 12)],
    [(0, 'C6', 4), (4, 'A5', 2), (6, 'G5', 6), (12, 'F#5', 4), (16, 'A5', 2), (18, 'C6', 6)],
    [(0, 'A#5', 6), (6, 'A5', 4), (10, 'G5', 2), (12, 'E5', 6), (18, 'G5', 4), (22, 'G#5', 2)],
]
MA2 = MA[:7] + [[(0, 'A#5', 4), (4, 'A5', 2), (6, 'G5', 6), (12, 'A#5', 4), (16, 'F#5', 2), (18, 'E5', 4), (22, 'G#5', 2)]]
MEL = [[] for _ in INTRO] + MA + MB + MA2
ECHO = 4

# ---------------------------------------------------------------- 프로젝트·악기
line(0, 'Project', TempoMode='FamiStudio', Name='Musamura no Swing', Author='Da.D', Expansions='VRC6')
VIB = ','.join(['0'] * 16 + ['0', '1', '2', '2', '1', '0', '-1', '-2', '-2', '-1'])
def inst(name, envs, exp=None, **kw):
    line(1, 'Instrument', Name=name, Expansion=exp, **kw)
    for t, vals, *loop in envs:
        line(2, 'Envelope', Type=t, Length=len(vals.split(',')), Loop=(loop[0] if loop else None), Values=vals)
inst('Lead',  [('Volume', '11,12,11,10,10,9,9,9,8,8,8,7'), ('DutyCycle', '2'), ('Pitch', VIB, 16)])
inst('Echo',  [('Volume', '4,4,4,3,3,3,2'), ('DutyCycle', '2'), ('Pitch', VIB, 16)])
inst('Bass',  [('Volume', '15')])
inst('Ride',  [('Volume', '6,5,5,4,4,3,3,3,2,2,2,1,1,1,0')])
inst('Chick', [('Volume', '7,3,1,0')])
inst('Ghost', [('Volume', '4,3,2,1,0')])
inst('Snare', [('Volume', '11,9,7,5,4,3,2,1,0')])
inst('Comp',  [('Volume', '10,9,8,7,6,6,5,5,4,4,3,3,3,2'), ('DutyCycle', '3')], exp='VRC6')
inst('Horn',  [('Volume', '4,6,7,8,8,8,7,7,7,6'), ], exp='VRC6', Vrc6SawMasterVolume='Half')
inst('Stab',  [('Volume', '10,9,7,5,3,2,0')], exp='VRC6', Vrc6SawMasterVolume='Half')

line(1, 'Song', Name='Musamura no Swing', Length=NB, LoopPoint=LOOP, PatternLength=ROWS, BeatLength=BEAT,
     NoteLength=NL, Groove=NL, GroovePaddingMode='Middle')

def channel(ctype, pats, order):
    line(2, 'Channel', Type=ctype)
    for name, notes in pats.items():
        line(3, 'Pattern', Name=name)
        for r, v, d, ins, *ex in sorted(notes, key=lambda x: x[0]):
            d = min(d, ROWS - r)
            line(4, 'Note', Time=r * NL, Value=v, Duration=d * NL, Instrument=ins, **(ex[0] if ex else {}))
    for i, name in enumerate(order):
        if name: line(3, 'PatternInstance', Time=i, Pattern=name)

def spans(b):          # [(시작칸, 길이칸, 코드)]
    cs = BARS[b]
    return [(0, 24, cs[0])] if len(cs) == 1 else [(0, 12, cs[0]), (12, 12, cs[1])]

# Square1 리드 / Square2 메아리
channel('Square1', {f'L{b}': [(r, v, d, 'Lead') for r, v, d in ns] for b, ns in enumerate(MEL) if ns},
        [f'L{b}' if MEL[b] else None for b in range(NB)])
echo = {}
for b, ns in enumerate(MEL):
    for r, v, d in ns:
        t = b * ROWS + r + ECHO; bb = t // ROWS
        if bb >= NB: bb = LOOP + bb - NB
        echo.setdefault(f'E{bb}', []).append((t % ROWS, v, min(d, 4), 'Echo'))
channel('Square2', echo, [f'E{b}' if f'E{b}' in echo else None for b in range(NB)])

# Triangle 워킹 베이스: 4분음표, 코드 바뀌기 전 박은 반음 접근
LO, HI = nv('E2'), nv('D#3')
def place(pc, near, lo=None, hi=None):
    lo = LO if lo is None else lo; hi = HI if hi is None else hi
    c = [o * 12 + pc for o in range(0, 8) if lo <= o * 12 + pc <= hi]
    return min(c, key=lambda v: abs(v - near))
walk = {}
prev = nv('A#2')
flat = [(b, s, l, c) for b in range(NB) for s, l, c in spans(b)]
for k, (b, s, l, c) in enumerate(flat):
    root, qual = chord(c); tones = Q[qual]
    nroot = chord(flat[(k + 1) % len(flat)][3] if k + 1 < len(flat) else BARS[LOOP][0])[0]
    beats = l // BEAT
    r0 = place(root, prev)
    seq = [r0]
    if beats == 4:
        up = r0 < nv('G#2')
        t3 = place((root + tones[1]) % 12, r0 + (4 if up else -4))
        t5 = place((root + tones[2]) % 12, t3 + (3 if up else -3))
        seq += [t3, t5]
    target = place(nroot, seq[-1])
    a = target - 1 if seq[-1] < target else target + 1
    if a < LO: a = target + 1
    if a > HI: a = target - 1
    seq.append(a)
    for i, v in enumerate(seq):
        walk.setdefault(f'W{b}', []).append((s + i * BEAT, nn(v), 5, 'Bass'))
    prev = seq[-1]
channel('Triangle', walk, [f'W{b}' for b in range(NB)])

# Noise: 스윙 라이드(딩 딩-가 딩), 2·4박 하이햇, 가끔 고스트, 단락 끝 셋잇단 필
RIDE, CHK, SN = 'D1', 'F2', 'C2'
def drums(b):
    p = [(r, RIDE, 2 if r in (4, 10, 16, 22) else 4, 'Ride') for r in (0, 6, 10, 12, 18, 22)]
    p = [x for x in p if x[0] not in (6, 18)] + [(6, CHK, 2, 'Chick'), (18, CHK, 2, 'Chick')]
    if b % 2: p.append((16, SN, 2, 'Ghost'))
    if b in (iA - 1, iB - 1, iA2 - 1, NB - 1):
        p = [x for x in p if x[0] < 12] + [(r, SN, 2, 'Snare') for r in (12, 14, 16, 18, 20, 22)]
    return p
channel('Noise', {f'D{b}': drums(b) for b in range(NB)}, [f'D{b}' for b in range(NB)])
line(2, 'Channel', Type='DPCM')

# VRC6 펄스 1·2 컴핑: 3도·7도를 가까운 자리로 이어 감, 찰스턴(1박·2박 뒤)
CLO, CHI = nv('E4'), nv('F5')
def voicing(c, prev):
    root, qual = chord(c)
    g3, g7 = (root + Q[qual][1]) % 12, (root + Q[qual][3]) % 12
    best = None
    for o3 in range(3, 6):
        for o7 in range(3, 6):
            a, z = o3 * 12 + g3, o7 * 12 + g7
            lo, hi = min(a, z), max(a, z)
            if lo < CLO or hi > CHI or hi - lo > 9: continue
            cost = abs(lo - prev[0]) + abs(hi - prev[1])
            if best is None or cost < best[0]: best = (cost, lo, hi)
    return best[1], best[2]
v = (nv('A4'), nv('E5'))
cA, cB = {}, {}
for b in range(NB):
    for s, l, c in spans(b):
        v = voicing(c, v)
        hits = [(s, 3), (s + 10, 4)] if l == 24 else [(s if s == 0 else 10, 4 if s == 0 else 6)]
        for r, d in hits:
            cA.setdefault(f'C{b}', []).append((r, nn(v[0]), d, 'Comp'))
            cB.setdefault(f'C{b}', []).append((r, nn(v[1]), d, 'Comp'))
channel('VRC6Square1', cA, [f'C{b}' for b in range(NB)])
channel('VRC6Square2', cB, [f'C{b}' for b in range(NB)])

# VRC6 톱니파 혼: A·A'는 짝수 마디 끝에서 다음 코드 3도를 앞당겨 찌름, B는 7도 긴 음(배경)
horn = {}
for b in range(NB):
    if iB <= b < iA2:
        for s, l, c in spans(b):
            root, qual = chord(c)
            hv = place((root + Q[qual][3]) % 12, nv('C4'), nv('G3'), nv('F4'))
            horn.setdefault(f'H{b}', []).append((s, nn(hv), l - 2, 'Horn'))
    elif b >= iA and b % 2 == 1:
        nb = b + 1 if b + 1 < NB else LOOP
        root, qual = chord(BARS[nb][0])
        hv = place((root + Q[qual][1]) % 12, nv('D4'), nv('G3'), nv('F#4'))
        horn[f'H{b}'] = [(16, nn(hv), 2, 'Stab'), (22, nn(hv), 2, 'Stab')]
channel('VRC6Saw', horn, [f'H{b}' if f'H{b}' in horn else None for b in range(NB)])

import fsfix
out = fsfix.fix(out)    # 펄스·VRC6 는 FamiStudio 이름으로 한 옥타브 내려 적음
open(sys.argv[1], 'w', encoding='utf-8', newline='\r\n').write('\n'.join(out) + '\n')
print(len(out), 'lines,', NB, 'bars, loop', LOOP)

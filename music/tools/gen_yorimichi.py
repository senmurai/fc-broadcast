# 「よりみちグルーヴ」(작업명) — 배포 시험용 두 번째 곡. 오리지널 (Claude 작곡)
# 느긋한 재즈 펑크 그루브(Da.D 요청: JK 「Off the Hook」 같은 느낌 — 템포 90~100, 베이스 라인·드럼 그루브, 리드는 뮤트 기타 펄스)
# 참고곡의 선율·리프는 쓰지 않고 분위기(느긋한 16비트, 튀는 베이스, 뮤트 기타)만 따름.
# E 도리안, 90 BPM 16비트(한 칸 = 16분음표 10프레임, 한 마디 16칸). 2A03 + VRC6
# 인트로 4(드럼·베이스 → 컴핑) + A 8 + B 8, A부터 반복(첫 바퀴 약 53초, 반복 약 43초)
# 편성: Square1 뮤트 기타 리드 / Square2 메아리(3칸 뒤, 작게) / Triangle 펑크 베이스(옥타브 튀기·반음 접근)
#       Noise 킥·스네어·고스트·16분 하이햇(강약) / VRC6 펄스1·2 일렉 피아노풍 컴핑(가이드 톤) / VRC6 톱니파 B 배경음·A 찌르기
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fsfix

NL, ROWS, BEAT = 10, 16, 4
out = []
def q(s): return '"' + str(s).replace('"', '""') + '"'
def line(d, obj, **kw): out.append('\t' * d + obj + ''.join(f' {k}={q(v)}' for k, v in kw.items() if v is not None))
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
def nv(n): return int(n[-1]) * 12 + NAMES.index(n[:-1])
def nn(v): return NAMES[v % 12] + str(v // 12)

# ---------------------------------------------------------------- 코드
Q = {'m9': [0, 3, 7, 10, 14], '13': [0, 4, 7, 10, 21], 'maj7': [0, 4, 7, 11], '7#9': [0, 4, 7, 10, 15],
     'm7': [0, 3, 7, 10], '9': [0, 4, 7, 10, 14], 'm7b5': [0, 3, 6, 10], '7': [0, 4, 7, 10]}
GUIDE = {'m9': (10, 14), '13': (4, 9), 'maj7': (4, 11), '7#9': (10, 15), 'm7': (3, 10), '9': (4, 14), 'm7b5': (3, 6), '7': (4, 10)}
def chord(s):
    for k in sorted(Q, key=len, reverse=True):
        if s.endswith(k): return NAMES.index(s[:-len(k)]), k
    raise ValueError(s)
INTRO = ['Em9', 'Em9', 'Em9', 'Em9']
SEC_A = ['Em9', 'Em9', 'A13', 'A13', 'Em9', 'Em9', 'Cmaj7', 'B7#9']
SEC_B = ['Cmaj7', 'Bm7', 'Am7', 'D9', 'Gmaj7', 'F#m7b5', 'Cmaj7', 'B7']
BARS = INTRO + SEC_A + SEC_B
NB, LOOP = len(BARS), len(INTRO)
iA, iB = len(INTRO), len(INTRO) + 8

# ---------------------------------------------------------------- 리드 (칸, 음, 길이, 악기)  M = 뮤트, P = 뜯기, L = 긴 음
M, P, L = 'Mute', 'Pluck', 'Long'
MA = [
    [(0, 'E5', 1, M), (2, 'G5', 1, M), (3, 'A5', 2, P), (6, 'B5', 1, M), (7, 'A5', 1, M), (8, 'G5', 2, P), (11, 'E5', 1, M), (12, 'D5', 1, M), (14, 'E5', 2, P)],
    [(0, 'B4', 1, M), (2, 'D5', 1, M), (3, 'E5', 3, P), (8, 'F#5', 1, M), (9, 'G5', 1, M), (10, 'F#5', 1, M), (11, 'D5', 2, P), (14, 'B4', 1, M), (15, 'D5', 1, M)],
    [(0, 'C#5', 2, P), (3, 'E5', 1, M), (4, 'F#5', 1, M), (6, 'G5', 2, P), (9, 'F#5', 1, M), (10, 'E5', 1, M), (12, 'C#5', 3, P)],
    [(2, 'A4', 1, M), (3, 'C#5', 1, M), (4, 'E5', 1, M), (5, 'G5', 1, M), (6, 'F#5', 4, L), (12, 'E5', 1, M), (14, 'D5', 1, M), (15, 'C#5', 1, M)],
    [(0, 'E5', 1, M), (2, 'G5', 1, M), (3, 'A5', 2, P), (6, 'B5', 1, M), (7, 'A5', 1, M), (8, 'G5', 2, P), (11, 'E5', 1, M), (12, 'D5', 1, M), (14, 'G5', 2, P)],
    [(0, 'A5', 1, M), (1, 'B5', 1, M), (3, 'D6', 2, P), (6, 'B5', 1, M), (8, 'A5', 1, M), (9, 'G5', 1, M), (10, 'E5', 3, L), (14, 'D5', 1, M), (15, 'E5', 1, M)],
    [(0, 'G5', 3, L), (4, 'E5', 1, M), (6, 'B4', 1, M), (7, 'C5', 1, M), (8, 'E5', 2, P), (11, 'G5', 1, M), (12, 'B5', 4, L)],
    [(0, 'A5', 1, M), (2, 'D6', 1, M), (3, 'B5', 1, M), (4, 'A5', 1, M), (6, 'F#5', 2, P), (9, 'D#5', 1, M), (10, 'F#5', 1, M), (12, 'A5', 2, P), (14, 'D#5', 2, P)],
]
MB = [
    [(0, 'E5', 4, L), (6, 'G5', 1, M), (7, 'B5', 1, M), (8, 'C6', 2, P), (11, 'B5', 1, M), (12, 'G5', 2, P), (14, 'E5', 2, P)],
    [(0, 'D5', 2, P), (3, 'F#5', 1, M), (4, 'A5', 3, L), (8, 'B5', 1, M), (10, 'A5', 1, M), (11, 'F#5', 1, M), (12, 'D5', 4, L)],
    [(0, 'C5', 1, M), (2, 'E5', 1, M), (3, 'G5', 2, P), (6, 'A5', 1, M), (7, 'C6', 1, M), (8, 'B5', 2, P), (10, 'G5', 1, M), (11, 'E5', 3, L), (15, 'D5', 1, M)],
    [(0, 'E5', 2, P), (2, 'F#5', 1, M), (3, 'A5', 1, M), (4, 'C6', 4, L), (10, 'A5', 1, M), (12, 'F#5', 1, M), (13, 'E5', 1, M), (14, 'D5', 2, P)],
    [(0, 'B4', 2, P), (3, 'D5', 1, M), (4, 'F#5', 2, P), (7, 'G5', 1, M), (8, 'A5', 1, M), (9, 'B5', 1, M), (10, 'D6', 4, L), (14, 'B5', 1, M), (15, 'A5', 1, M)],
    [(0, 'A5', 2, P), (3, 'C6', 1, M), (4, 'A5', 1, M), (6, 'E5', 2, P), (9, 'C5', 1, M), (10, 'E5', 1, M), (12, 'A5', 3, L)],
    [(0, 'G5', 1, M), (1, 'E5', 1, M), (3, 'B4', 1, M), (4, 'C5', 2, P), (7, 'E5', 1, M), (8, 'G5', 4, L), (13, 'B5', 1, M), (14, 'C6', 1, M), (15, 'B5', 1, M)],
    [(0, 'A5', 2, P), (3, 'F#5', 1, M), (4, 'D#5', 1, M), (6, 'F#5', 1, M), (7, 'A5', 1, M), (8, 'B5', 4, L), (14, 'D#5', 1, M), (15, 'F#5', 1, M)],
]
MEL = [[] for _ in INTRO] + MA + MB
ECHO = 3

# ---------------------------------------------------------------- 프로젝트·악기
line(0, 'Project', TempoMode='FamiStudio', Name='Yorimichi Groove', Author='Da.D', Expansions='VRC6')
VIB = ','.join(['0'] * 18 + ['0', '1', '1', '0', '-1', '-1'])
def inst(name, envs, exp=None, **kw):
    line(1, 'Instrument', Name=name, Expansion=exp, **kw)
    for t, vals, *loop in envs:
        line(2, 'Envelope', Type=t, Length=len(vals.split(',')), Loop=(loop[0] if loop else None), Values=vals)
inst('Mute',  [('Volume', '10,7,4,2,1,0'), ('DutyCycle', '1')])
inst('Pluck', [('Volume', '11,10,8,7,6,5,4,4,3,3,2,2,1,1,0'), ('DutyCycle', '1')])
inst('Long',  [('Volume', '11,10,9,9,8,8,7,7,7,6,6,6,5,5,5,4'), ('DutyCycle', '1'), ('Pitch', VIB, 18)])
inst('Echo',  [('Volume', '4,3,3,2,2,1,1,0'), ('DutyCycle', '1')])
inst('Bass',  [('Volume', '15')])
inst('Kick',  [('Volume', '15,12,8,5,2,0')])
inst('Snare', [('Volume', '12,10,8,6,5,4,3,2,1,0')])
inst('Ghost', [('Volume', '5,3,2,1,0')])
inst('Hat',   [('Volume', '5,2,1,0')])
inst('HatAcc', [('Volume', '8,4,2,0')])
inst('OHat',  [('Volume', '6,6,5,4,4,3,2,2,1,0')])
inst('EP',    [('Volume', '9,8,7,7,6,6,5,5,5,4,4,4,3,3,3,2'), ('DutyCycle', '3')], exp='VRC6')
inst('Pad',   [('Volume', '2,3,4,5,6,6,6,6,6,5'), ], exp='VRC6', Vrc6SawMasterVolume='Half')
inst('Stab',  [('Volume', '9,8,6,4,2,1,0')], exp='VRC6', Vrc6SawMasterVolume='Half')

line(1, 'Song', Name='Yorimichi Groove', Length=NB, LoopPoint=LOOP, PatternLength=ROWS, BeatLength=BEAT,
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

def nxt(b): return BARS[b + 1] if b + 1 < NB else BARS[LOOP]

# Square1 리드 / Square2 메아리(뜯기·긴 음만)
channel('Square1', {f'L{b}': [(r, v, d, i) for r, v, d, i in ns] for b, ns in enumerate(MEL) if ns},
        [f'L{b}' if MEL[b] else None for b in range(NB)])
echo = {}
for b, ns in enumerate(MEL):
    for r, v, d, i in ns:
        if i == M: continue
        t = b * ROWS + r + ECHO; bb = t // ROWS
        if bb >= NB: bb = LOOP + bb - NB
        echo.setdefault(f'E{bb}', []).append((t % ROWS, v, min(d, 3), 'Echo'))
channel('Square2', echo, [f'E{b}' if f'E{b}' in echo else None for b in range(NB)])

# Triangle 펑크 베이스: 뿌리 → 옥타브 튀기 → 7도·5도, 마디 끝은 다음 뿌리로 반음 접근
LO, HI = nv('E2'), nv('D#3')
def place(pc, near, lo=LO, hi=HI):
    c = [o * 12 + pc for o in range(0, 8) if lo <= o * 12 + pc <= hi]
    return min(c, key=lambda v: abs(v - near))
R1 = [(0, 0, 3), (3, 12, 1), (5, 0, 1), (7, 'q5', 2), (10, 'q7', 1), (11, 12, 1), (13, 'q5', 1), (14, 'q3', 1), (15, 'ap', 1)]
R2 = [(0, 0, 2), (2, 0, 1), (4, 12, 1), (6, 'q7', 2), (8, 'q5', 1), (10, 0, 1), (11, 'q3', 1), (12, 5, 2), (15, 'ap', 1)]   # (5 = 11도, 도리안 느낌)
bass = {}
prev = nv('E2')
for b in range(NB):
    root, qual = chord(BARS[b]); r0 = place(root, prev)
    riff = R2 if (b % 2 == 1 and BARS[b] == BARS[b - 1]) else R1
    nroot = place(chord(nxt(b))[0], r0)
    for r, o, d in riff:
        if o == 'q3': v = r0 + Q[qual][1]
        elif o == 'q5': v = r0 + Q[qual][2]
        elif o == 'q7': v = r0 + Q[qual][3]
        elif o == 'ap':
            v = nroot - 1 if nroot > r0 + Q[qual][1] else nroot + 1
            if nroot == r0: v = r0 + Q[qual][3]  # 같은 코드가 이어지면 7도로 걸쳐 둠
        else: v = r0 + o
        bass.setdefault(f'B{b}', []).append((r, nn(v), d, 'Bass'))
    prev = r0
channel('Triangle', bass, [f'B{b}' for b in range(NB)])

# Noise: 킥 F1 · 스네어 C2 · 하이햇 F2(16분, 짝수 칸 강하게) · 오픈햇 D1. 한 칸에 하나(킥 > 스네어 > 고스트 > 햇)
KICK, SN, HAT, OH = 'F1', 'C2', 'F2', 'D1'
def drums(b):
    odd = b % 2 == 1
    kick = {0, 3, 10} if odd else {0, 7, 10}
    if b < 2: kick = {0, 10}
    snare = {4, 12}
    ghost = {7, 9, 15} if odd else {6, 14}
    fill = b in (iA - 1, iB - 1, NB - 1)
    p = []
    for r in range(ROWS):
        if fill and r >= 12: p.append((r, SN, 1, 'Snare' if r != 13 else 'Ghost')); continue
        if r in kick: p.append((r, KICK, 1, 'Kick'))
        elif r in snare: p.append((r, SN, 2, 'Snare'))
        elif r in ghost: p.append((r, SN, 1, 'Ghost'))
        elif r == 14 and b % 4 == 3: p.append((r, OH, 2, 'OHat'))
        elif r == 15 and b % 4 == 3: continue
        else: p.append((r, HAT, 1, 'HatAcc' if r % 4 == 2 else 'Hat'))
    return p
channel('Noise', {f'D{b}': drums(b) for b in range(NB)}, [f'D{b}' for b in range(NB)])
line(2, 'Channel', Type='DPCM')

# VRC6 펄스 1·2 일렉 피아노풍 컴핑: 가이드 톤 두 개를 가까운 자리로. 인트로 3마디째부터
CLO, CHI = nv('G4'), nv('A5')
def voicing(c, prev):
    root, qual = chord(c); a0, z0 = GUIDE[qual]
    best = None
    for oa in range(3, 7):
        for oz in range(3, 7):
            a, z = oa * 12 + (root + a0) % 12, oz * 12 + (root + z0) % 12
            lo, hi = min(a, z), max(a, z)
            if lo < CLO or hi > CHI or hi - lo > 10 or hi == lo: continue
            cost = abs(lo - prev[0]) + abs(hi - prev[1])
            if best is None or cost < best[0]: best = (cost, lo, hi)
    return best[1], best[2]
v = (nv('D5'), nv('F#5'))
cA, cB = {}, {}
for b in range(2, NB):
    v = voicing(BARS[b], v)
    hits = [(0, 5), (7, 3)] if b % 2 == 0 else [(2, 2), (6, 4), (14, 2)]
    for r, d in hits:
        cA.setdefault(f'C{b}', []).append((r, nn(v[0]), d, 'EP'))
        cB.setdefault(f'C{b}', []).append((r, nn(v[1]), d, 'EP'))
channel('VRC6Square1', cA, [f'C{b}' if f'C{b}' in cA else None for b in range(NB)])
channel('VRC6Square2', cB, [f'C{b}' if f'C{b}' in cB else None for b in range(NB)])

# VRC6 톱니파: B 는 7도(또는 9도) 긴 배경음, A 는 짝수 마디 끝에서 다음 코드 3도를 찌름
saw = {}
for b in range(iA, NB):
    root, qual = chord(BARS[b])
    if b >= iB:
        hv = place((root + Q[qual][3]) % 12, nv('D4'), nv('G3'), nv('F#4'))
        saw[f'S{b}'] = [(0, nn(hv), 14, 'Pad')]
    elif b % 2 == 1:
        nr, nq = chord(nxt(b))
        hv = place((nr + Q[nq][1]) % 12, nv('E4'), nv('A3'), nv('A4'))
        saw[f'S{b}'] = [(14, nn(hv), 2, 'Stab')]
channel('VRC6Saw', saw, [f'S{b}' if f'S{b}' in saw else None for b in range(NB)])

out = fsfix.fix(out)    # 펄스·VRC6 는 FamiStudio 이름으로 한 옥타브 내려 적음
open(sys.argv[1], 'w', encoding='utf-8', newline='\r\n').write('\n'.join(out) + '\n')
print(len(out), 'lines,', NB, 'bars, loop', LOOP)

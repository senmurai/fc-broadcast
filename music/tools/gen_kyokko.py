# 「極光の階段」 — 빠른 아르페지오·흐르는 리드의 프로그레시브풍(80~90년대 해외 패미컴 음악 느낌) 오리지널 곡
# D단조, 150 BPM(한 칸 6프레임), 인트로 4 + A 8 + B 8 + C(잔잔한 쉼) 8 + A'(클라이맥스) 8마디, A부터 반복. 2A03 + VRC6
# 앞 20마디(인트로·A·B)는 처음 판(12/24 13:20)과 같은 데이터. C·A' 도 같은 악기만 씀
# 출력: FamiStudio Text (.txt). 같은 데이터로 미리듣기는 render_preview.py
import sys

NL, ROWS = 6, 16
out = []
def q(s): return '"' + str(s).replace('"', '""') + '"'
def line(d, obj, **kw): out.append('\t' * d + obj + ''.join(f' {k}={q(v)}' for k, v in kw.items() if v is not None))

# ---------------------------------------------------------------- 코드 (근음 4옥타브 기준, 종류)
CH = {
    'Dm': ('D4', 'min'), 'Dm7': ('D4', 'min7'), 'Bbmaj7': ('A#3', 'maj7'), 'Gm7': ('G3', 'min7'),
    'A7': ('A3', 'dom7'), 'Asus4': ('A3', 'sus4'), 'F': ('F3', 'maj'), 'Fmaj7': ('F3', 'maj7'),
    'C': ('C4', 'maj'), 'C7': ('C4', 'dom7'), 'Am7': ('A3', 'min7'), 'Dadd9': ('D4', 'madd9'),
}
INTRO = ['Dadd9', 'Bbmaj7', 'C', 'Asus4']
SEC_A = ['Dm', 'Bbmaj7', 'Gm7', 'A7', 'Dm', 'F', 'C', 'Asus4']
SEC_B = ['Bbmaj7', 'C7', 'Am7', 'Dm7', 'Gm7', 'C7', 'Fmaj7', 'A7']
SEC_C = ['Bbmaj7', 'Am7', 'Gm7', 'Fmaj7', 'Bbmaj7', 'Am7', 'Gm7', 'Asus4']
SEC_X = SEC_A                       # 클라이맥스: A 진행 그대로
BARS = INTRO + SEC_A + SEC_B + SEC_C + SEC_X
nI, nA, nB, nC = len(INTRO), len(SEC_A), len(SEC_B), len(SEC_C)
iC = nI + nA + nB; iX = iC + nC
NB = len(BARS)
LOOP = len(INTRO)

ARP = {  # 2프레임마다 한 음
    'min': [0, 3, 7, 12], 'maj': [0, 4, 7, 12], 'min7': [0, 3, 7, 10], 'maj7': [0, 4, 7, 11],
    'dom7': [0, 4, 7, 10], 'sus4': [0, 5, 7, 12], 'madd9': [0, 3, 7, 14],
}
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
def nv(n): return (int(n[-1])) * 12 + NAMES.index(n[:-1])
def nn(v): return NAMES[v % 12] + str(v // 12)
def tr(n, k): return nn(nv(n) + k)

# ---------------------------------------------------------------- 멜로디 (칸, 음, 길이, [미끄럼 목표])
MA = [
    [(0, 'A5', 6), (6, 'F5', 2), (8, 'E5', 2), (10, 'F5', 2), (12, 'A5', 2), (14, 'D6', 2)],
    [(0, 'C6', 4), (4, 'A5', 4), (8, 'F5', 6), (14, 'G5', 2)],
    [(0, 'A#5', 3), (3, 'A5', 3), (6, 'G5', 2), (8, 'F5', 2), (10, 'G5', 2), (12, 'A#5', 2), (14, 'D6', 2)],
    [(0, 'C#6', 8), (8, 'E6', 4), (12, 'C#6', 2), (14, 'A5', 2)],
    [(0, 'D6', 6), (6, 'F6', 2), (8, 'E6', 2), (10, 'D6', 2), (12, 'C6', 2), (14, 'A5', 2)],
    [(0, 'C6', 6), (6, 'A5', 2), (8, 'C6', 2), (10, 'F6', 6)],
    [(0, 'E6', 4), (4, 'D6', 2), (6, 'C6', 2), (8, 'G5', 4), (12, 'E5', 2), (14, 'G5', 2)],
    [(0, 'G5', 12, 'A5')],
]
MB = [
    [(0, 'D5', 3), (3, 'F5', 3), (6, 'A5', 6), (12, 'G5', 2), (14, 'F5', 2)],
    [(0, 'E5', 3), (3, 'G5', 3), (6, 'C6', 6), (12, 'A#5', 2), (14, 'G5', 2)],
    [(0, 'A5', 4), (4, 'C6', 4), (8, 'E6', 6), (14, 'D6', 2)],
    [(0, 'C6', 2), (2, 'D6', 2), (4, 'F6', 4), (8, 'E6', 2), (10, 'D6', 2), (12, 'C6', 2), (14, 'A5', 2)],
    [(0, 'A#5', 3), (3, 'D6', 3), (6, 'F6', 6), (12, 'D6', 2), (14, 'A#5', 2)],
    [(0, 'C6', 3), (3, 'E6', 3), (6, 'G6', 4), (10, 'A#6', 4), (14, 'G6', 2)],
    [(0, 'A6', 8), (8, 'G6', 2), (10, 'F6', 2), (12, 'E6', 2), (14, 'C6', 2)],
    [(0, 'A6', 1), (1, 'G6', 1), (2, 'E6', 1), (3, 'C#6', 1), (4, 'A5', 1), (5, 'G5', 1), (6, 'E5', 1), (7, 'C#5', 1), (8, 'E5', 8, 'A5')],
]
MC = [   # 잔잔하게: 긴 음
    [(0, 'F5', 8), (8, 'A5', 8)],
    [(0, 'G5', 8), (8, 'E5', 8)],
    [(0, 'D5', 8), (8, 'F5', 4), (12, 'A#5', 4)],
    [(0, 'A5', 16)],
    [(0, 'D6', 8), (8, 'C6', 4), (12, 'A5', 4)],
    [(0, 'C6', 8), (8, 'G5', 8)],
    [(0, 'A#5', 6), (6, 'A5', 2), (8, 'G5', 4), (12, 'F5', 4)],
    [(0, 'E5', 8)],
]
MX = [b[:] for b in MA]             # 클라이맥스: A 멜로디 그대로 (편성만 두껍게)
MC = [[(r, tr(v, -12), d, *x) for r, v, d, *x in b] for b in MC]   # 낮게
MEL = [[] for _ in INTRO] + MA + MB + MC + MX
LEAD_INS = ['Lead'] * len(BARS)
ECHO = 3

# ---------------------------------------------------------------- 프로젝트·악기
line(0, 'Project', TempoMode='FamiStudio', Name='Kyokko no Kaidan', Author='Da.D', Expansions='VRC6')
for qn, steps in ARP.items():
    up = ','.join(str(s) for s in steps for _ in range(2))
    dn = ','.join(str(s) for s in [steps[0]] + steps[:0:-1] for _ in range(2))
    line(1, 'Arpeggio', Name=f'{qn}', Length=len(steps) * 2, Loop=0, Values=up)
    line(1, 'Arpeggio', Name=f'{qn}_dn', Length=len(steps) * 2, Loop=0, Values=dn)

VIB = ','.join(['0'] * 14 + ['0', '1', '2', '3', '2', '1', '0', '-1', '-2', '-3', '-2', '-1'])
def inst(name, envs, exp=None, **kw):
    line(1, 'Instrument', Name=name, Expansion=exp, **kw)
    for t, vals, *loop in envs:
        line(2, 'Envelope', Type=t, Length=len(vals.split(',')), Loop=(loop[0] if loop else None), Values=vals)
inst('Lead', [('Volume', '11,12,11,10,10,9,9,9,8'), ('DutyCycle', '2'), ('Pitch', VIB, 14)])
inst('Echo', [('Volume', '5,5,4,4,4,3'), ('DutyCycle', '1'), ('Pitch', VIB, 14)])
inst('Kick', [('Volume', '15'), ('Arpeggio', '0,-5,-10,-15,-20,-24')])
inst('Tom',  [('Volume', '15'), ('Arpeggio', '0,-1,-2,-3,-4,-5,-6')])
inst('Hat',  [('Volume', '6,3,1,0')])
inst('OHat', [('Volume', '7,6,5,4,3,2,2,1,1,0')])
inst('Snare', [('Volume', '13,11,9,7,6,5,4,3,2,1,0')])
inst('ArpA', [('Volume', '9,9,8,8,7,7,7,6,6,6,5,5,5,4'), ('DutyCycle', '3')], exp='VRC6')
inst('ArpB', [('Volume', '6,6,5,5,5,4,4,4,3'), ('DutyCycle', '1')], exp='VRC6')
inst('Bass', [('Volume', '15,14,12,11,10,10,9')], exp='VRC6', Vrc6SawMasterVolume='Full')

line(1, 'Song', Name='Kyokko', Length=NB, LoopPoint=LOOP, PatternLength=ROWS, BeatLength=4,
     NoteLength=NL, Groove=NL, GroovePaddingMode='Middle')

def channel(ctype, pats, order):
    line(2, 'Channel', Type=ctype)
    for name, notes in pats.items():
        line(3, 'Pattern', Name=name)
        for r, v, d, ins, *ex in sorted(notes, key=lambda x: x[0]):
            ex = ex[0] if ex else {}
            d = min(d, ROWS - r)
            line(4, 'Note', Time=r * NL, Value=v, Duration=d * NL, Instrument=ins, **ex)
    for i, name in enumerate(order):
        if name: line(3, 'PatternInstance', Time=i, Pattern=name)

# Square1 리드
lead = {}
for b, ns in enumerate(MEL):
    if ns:
        lead[f'L{b}'] = [(r, v, d, LEAD_INS[b], {'SlideTarget': s[0]} if s else {}) for r, v, d, *s in ns]
        if b == iC: lead[f'L{b}'][0][4]['Volume'] = 9        # C: 같은 음색, 작게 (음량 효과는 바뀔 때까지 유지)
        if b == iX: lead[f'L{b}'][0][4]['Volume'] = 15       # A': 원래 크기로
channel('Square1', lead, [f'L{b}' if MEL[b] else None for b in range(NB)])

# Square2 메아리 (3칸 늦게, 넘치면 다음 마디로. 마지막 마디는 반복 지점으로)
echo = {}
for b, ns in enumerate(MEL):
    for r, v, d, *s in ns:
        t = b * ROWS + r + ECHO
        bb = t // ROWS
        if bb >= NB: bb = LOOP + (bb - NB)
        ex = {}
        if (b, r) == (iC, 0): ex = {'Volume': 9}
        if (b, r) == (iX, 0): ex = {'Volume': 15}
        echo.setdefault(f'E{bb}', []).append((t % ROWS, v, min(d, 4), 'Echo', ex))
channel('Square2', echo, [f'E{b}' if f'E{b}' in echo else None for b in range(NB)])

# Triangle 킥 + 마디 끝 탐 필인
def kick_pat(fill):
    p = [(0, 'C4', 1, 'Kick'), (8, 'C4', 1, 'Kick'), (11, 'C4', 1, 'Kick')]
    if fill:
        p = [(0, 'C4', 1, 'Kick'), (8, 'A4', 1, 'Tom'), (10, 'F4', 1, 'Tom'), (12, 'D4', 1, 'Tom'), (14, 'A3', 1, 'Tom')]
    return p
tri = {'K': kick_pat(False), 'KF': kick_pat(True)}
tri_order = [None, None, 'K', 'KF'] + ['K'] * 7 + ['KF'] + ['K'] * 7 + ['KF'] + [None] * nC + ['K'] * 7 + ['KF']
channel('Triangle', tri, tri_order)

# Noise
HAT, SN, OH = 'F2', 'C2', 'G2'
def beat(fill=False, hats_only=False):
    p = []
    for r in range(0, 16, 2):
        if r in (4, 12) and not hats_only: continue
        p.append((r, OH if r == 14 else HAT, 2 if r == 14 else 1, 'OHat' if r == 14 else 'Hat'))
    if hats_only: return p
    p += [(4, SN, 2, 'Snare'), (12, SN, 2, 'Snare')]
    if fill:
        p = [n for n in p if n[0] < 8] + [(r, SN, 1, 'Snare') for r in (10, 12, 13, 14, 15)]
    return p
def beat16():                     # 클라이맥스: 16분 햇
    p = [(r, HAT, 1, 'Hat') for r in range(16) if r not in (4, 12, 14)]
    return p + [(14, OH, 2, 'OHat'), (4, SN, 2, 'Snare'), (12, SN, 2, 'Snare')]
# C 끝 마디: 뒷박 스네어 롤, 점점 크게
roll = [(r, SN, 1, 'Snare', {'Volume': min(15, 4 + (r - 8) * 2 + (r - 8) // 2)}) for r in range(8, 16)] + [(r, SN, 1, 'Snare', {'Volume': 3}) for r in (0, 4)]
cbreath = [(r, HAT, 1, 'Hat', {'Volume': 6}) for r in (0, 8)]     # C 부분: 숨소리 정도의 햇
noi = {'H': beat(hats_only=True), 'N': beat(), 'NF': beat(fill=True), 'CB': cbreath, 'ROLL': roll}
noi_order = [None, None, 'H', 'NF'] + ['N'] * 7 + ['NF'] + ['N'] * 7 + ['NF'] + [None, None] + ['CB'] * 5 + ['ROLL'] + ['N'] * 7 + ['NF']
channel('Noise', noi, noi_order)
line(2, 'Channel', Type='DPCM')

# VRC6 펄스1: 오르는 아르페지오 화음 (반 마디마다 다시 침)
arpA = {c: [(0, CH[c][0], 8, 'ArpA', {'Arpeggio': CH[c][1]}), (8, CH[c][0], 8, 'ArpA', {'Arpeggio': CH[c][1]})] for c in set(BARS)}
arpA.update({c + 's': [(0, CH[c][0], 16, 'ArpA', {'Arpeggio': CH[c][1]})] for c in set(SEC_C)})
channel('VRC6Square1', arpA, BARS[:iC] + [c + 's' for c in SEC_C] + BARS[iX:])
# VRC6 펄스2: B 부분에서만 한 옥타브 위 내리는 아르페지오 (엇박)
arpB = {c + 'h': [(4, tr(CH[c][0], 12), 4, 'ArpB', {'Arpeggio': CH[c][1] + '_dn'}), (12, tr(CH[c][0], 12), 4, 'ArpB', {'Arpeggio': CH[c][1] + '_dn'})] for c in set(SEC_B)}
arpB.update({c + 'h': [(4, tr(CH[c][0], 12), 4, 'ArpB', {'Arpeggio': CH[c][1] + '_dn'}), (12, tr(CH[c][0], 12), 4, 'ArpB', {'Arpeggio': CH[c][1] + '_dn'})] for c in set(SEC_X)})
channel('VRC6Square2', arpB, [None] * (nI + nA) + [c + 'h' for c in SEC_B] + [None] * nC + [c + 'h' for c in SEC_X])

# VRC6 톱니파 베이스: 16분 구동 (근음·옥타브·5도). 인트로 앞 2마디는 길게
def bass_pat(c, long=False):
    R = tr(CH[c][0], -24); O = tr(R, 12); Fv = tr(R, 7)
    if long: return [(0, R, 16, 'Bass')]
    return [(0, R, 2, 'Bass'), (2, R, 1, 'Bass'), (3, O, 1, 'Bass'), (4, R, 2, 'Bass'), (6, R, 1, 'Bass'), (7, O, 1, 'Bass'),
            (8, R, 2, 'Bass'), (10, R, 1, 'Bass'), (11, O, 1, 'Bass'), (12, Fv, 2, 'Bass'), (14, O, 2, 'Bass')]
bass = {}
order = []
for i, c in enumerate(BARS):
    if iC <= i < iX:              # C: 반 마디 긴 음, 작게. 마지막 마디는 8분 다시 시작(밀어 올림)
        k = c + 'S'
        R = tr(CH[c][0], -24)
        bass[k] = [(0, R, 8, 'Bass'), (8, tr(R, 7), 8, 'Bass')] if i < iX - 1 else \
                  [(0, R, 8, 'Bass')] + [(r, R, 1, 'Bass') for r in range(8, 16, 2)]
    else:
        k = c + ('L' if i < 2 else '')
        bass[k] = bass_pat(c, i < 2)
    order.append(k)
channel('VRC6Saw', bass, order)

import fsfix
out = fsfix.fix(out)    # 펄스·VRC6 는 FamiStudio 이름으로 한 옥타브 내려 적음
open(sys.argv[1], 'w', encoding='utf-8', newline='\r\n').write('\n'.join(out) + '\n')
print(len(out), 'lines,', NB, 'bars, loop', LOOP)

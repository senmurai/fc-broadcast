# 王道進行(Fmaj7 - G7 - Em7 - Am7) 곡 뼈대 → FamiStudio Text
# FamiStudio: 파일 → 가져오기 → 이 .txt. Version 을 비워 두면 어느 버전이든 "지금 버전"으로 읽힘.
# 시간 단위: Time·Duration 은 프레임. 한 칸(16분음표) = NL 프레임, 한 마디 = 16칸.
import sys

NL = 8            # 한 칸 8프레임 → 4분음표 32프레임 → 112.5 BPM (NTSC)
ROWS = 16         # 한 패턴 = 한 마디

def q(s):
    return '"' + str(s).replace('"', '""') + '"'

def attrs(**kw):
    return ''.join(f' {k}={q(v)}' for k, v in kw.items() if v is not None)

out = []
def line(depth, obj, **kw):
    out.append('\t' * depth + obj + attrs(**kw))

# ---------------------------------------------------------------- 코드
CHORDS = ['Fmaj7', 'G7', 'Em7', 'Am7']
ROOT = {'Fmaj7': 'F2', 'G7': 'G2', 'Em7': 'E2', 'Am7': 'A2'}
OCT  = {'Fmaj7': 'F3', 'G7': 'G3', 'Em7': 'E3', 'Am7': 'A3'}
FIFTH = {'Fmaj7': 'C3', 'G7': 'D3', 'Em7': 'B2', 'Am7': 'E3'}
# 패드: 3도·7도(가이드 톤). 윗소리 E4→F4→D4→C4 로 내려감
PAD_LO = {'Fmaj7': 'A3', 'G7': 'B3', 'Em7': 'G3', 'Am7': 'G3'}
PAD_HI = {'Fmaj7': 'E4', 'G7': 'F4', 'Em7': 'D4', 'Am7': 'C4'}

# ---------------------------------------------------------------- 멜로디 (칸, 음, 길이칸) × 8마디
MEL = [
    [(0, 'C6', 3), (3, 'A5', 3), (6, 'G5', 2), (8, 'A5', 6)],                                   # Fmaj7
    [(0, 'B5', 3), (3, 'G5', 3), (6, 'F5', 2), (8, 'G5', 4), (12, 'D5', 2), (14, 'F5', 2)],     # G7
    [(0, 'E5', 3), (3, 'G5', 3), (6, 'B5', 2), (8, 'D6', 6)],                                   # Em7
    [(0, 'C6', 4), (4, 'B5', 2), (6, 'A5', 2), (8, 'G5', 2), (10, 'E5', 6)],                    # Am7
    [(0, 'A5', 3), (3, 'C6', 3), (6, 'E6', 2), (8, 'D6', 2), (10, 'C6', 2), (12, 'A5', 4)],     # Fmaj7
    [(0, 'B5', 3), (3, 'D6', 3), (6, 'F6', 2), (8, 'E6', 2), (10, 'D6', 2), (12, 'B5', 4)],     # G7
    [(0, 'G5', 3), (3, 'B5', 3), (6, 'D6', 2), (8, 'E6', 4), (12, 'D6', 2), (14, 'B5', 2)],     # Em7
    [(0, 'C6', 12)],                                                                           # Am7 (길게, 비브라토)
]
ECHO = 3   # 메아리: 3칸 늦게, 작게

# ---------------------------------------------------------------- 프로젝트·악기
line(0, 'Project', TempoMode='FamiStudio', Name='Oudou Skeleton', Author='Da.D', Expansions='VRC6')

def inst(name, envs, exp=None, **kw):
    line(1, 'Instrument', Name=name, Expansion=exp, **kw)
    for t, vals in envs:
        v = vals.split(',')
        line(2, 'Envelope', Type=t, Length=len(v), Values=vals)

inst('Lead',  [('Volume', '13,12,11,11,10,10,9,9'), ('DutyCycle', '1')])
inst('Echo',  [('Volume', '6,5,5,4,4,3'), ('DutyCycle', '0')])
inst('Kick',  [('Volume', '15'), ('Arpeggio', '0,-5,-10,-15,-20,-24')])
inst('Hat',   [('Volume', '7,4,2,1,0')])
inst('Snare', [('Volume', '12,10,8,6,5,4,3,2,1,0')])
inst('Pad',   [('Volume', '6,8,9,9,8,8,7,7,6,6,5,5,4'), ('DutyCycle', '4')], exp='VRC6')
inst('Bass',  [('Volume', '15,13,12,11,10,10,9')], exp='VRC6', Vrc6SawMasterVolume='Full')

# ---------------------------------------------------------------- 곡
NBARS = 8
line(1, 'Song', Name='Oudou', Length=NBARS, LoopPoint=0, PatternLength=ROWS, BeatLength=4,
     NoteLength=NL, Groove=NL, GroovePaddingMode='Middle')

def note(t_row, val, dur_rows, ins, **kw):
    line(4, 'Note', Time=t_row * NL, Value=val, Duration=dur_rows * NL, Instrument=ins, **kw)

def channel(ctype, patterns, order):
    """patterns: {이름: [(칸, 음, 길이칸, 악기, {효과})...]}, order: 마디별 패턴 이름"""
    line(2, 'Channel', Type=ctype)
    for name, notes in patterns.items():
        line(3, 'Pattern', Name=name)
        for n in sorted(notes, key=lambda x: x[0]):
            r, v, d, ins, *fx = n
            fx = fx[0] if fx else {}
            if v is None:
                line(4, 'Note', Time=r * NL, **fx)
            else:
                d = min(d, ROWS - r)           # 마디 밖으로 넘치지 않게
                note(r, v, d, ins, **fx)
    for i, name in enumerate(order):
        line(3, 'PatternInstance', Time=i, Pattern=name)

bar_chord = [CHORDS[i % 4] for i in range(NBARS)]

# Square1: 멜로디
mel = {}
for b, ns in enumerate(MEL):
    p = [(r, v, d, 'Lead') for r, v, d in ns]
    if b == 0:
        p[0] = (*p[0], {'VibratoSpeed': 0, 'VibratoDepth': 0})   # 되돌아올 때 비브라토 끔
    if b == 7:
        p.append((4, None, 0, None, {'VibratoSpeed': 6, 'VibratoDepth': 3}))
    mel[f'Mel{b+1}'] = p
channel('Square1', mel, [f'Mel{b+1}' for b in range(NBARS)])

# Square2: 메아리 (넘치는 음은 다음 마디 앞으로, 8마디째는 1마디째로)
echo = {f'Echo{b+1}': [] for b in range(NBARS)}
for b, ns in enumerate(MEL):
    for r, v, d in ns:
        t = b * ROWS + r + ECHO
        bb, rr = (t // ROWS) % NBARS, t % ROWS
        echo[f'Echo{bb+1}'].append((rr, v, min(d, 3), 'Echo'))
channel('Square2', echo, [f'Echo{b+1}' for b in range(NBARS)])

# Triangle: 킥 (짧게, 음높이 내려감)
kick = {'Kick': [(0, 'C4', 1, 'Kick'), (10, 'C4', 1, 'Kick')],
        'KickFill': [(0, 'C4', 1, 'Kick'), (8, 'C4', 1, 'Kick')]}
channel('Triangle', kick, ['Kick'] * (NBARS - 1) + ['KickFill'])

# Noise: 하이햇 8분, 스네어 2·4박, 8마디째 끝 필인
# 노이즈 음: (값 & 15) ^ 15 = 주기. F2(30) → 주기 1(높은 쉬익), C2(25) → 주기 6(스네어)
beat = [(r, 'F2', 1, 'Hat') for r in range(0, 16, 2) if r not in (4, 12)] + [(4, 'C2', 2, 'Snare'), (12, 'C2', 2, 'Snare')]
fill = [(r, 'F2', 1, 'Hat') for r in range(0, 12, 2) if r != 4] + [(4, 'C2', 2, 'Snare')] + [(r, 'C2', 1, 'Snare') for r in (12, 13, 14, 15)]
channel('Noise', {'Beat': beat, 'Fill': fill}, ['Beat'] * (NBARS - 1) + ['Fill'])

# DPCM: 비움
line(2, 'Channel', Type='DPCM')

# VRC6 Square1/2: 패드 (1박 머리 + 2박 뒤 엇박)
def pad(tbl):
    return {c: [(0, tbl[c], 6, 'Pad'), (6, tbl[c], 8, 'Pad')] for c in CHORDS}
channel('VRC6Square1', pad(PAD_LO), bar_chord)
channel('VRC6Square2', pad(PAD_HI), bar_chord)

# VRC6 Saw: 베이스 (8분 옥타브 + 5도)
bass = {c: [(0, ROOT[c], 3, 'Bass'), (3, ROOT[c], 1, 'Bass'), (4, OCT[c], 2, 'Bass'), (6, ROOT[c], 2, 'Bass'),
            (8, ROOT[c], 3, 'Bass'), (11, ROOT[c], 1, 'Bass'), (12, OCT[c], 2, 'Bass'), (14, FIFTH[c], 2, 'Bass')]
        for c in CHORDS}
channel('VRC6Saw', bass, bar_chord)

import fsfix
out = fsfix.fix(out)    # 펄스·VRC6 는 FamiStudio 이름으로 한 옥타브 내려 적음
open(sys.argv[1], 'w', encoding='utf-8', newline='\r\n').write('\n'.join(out) + '\n')
print(len(out), 'lines')

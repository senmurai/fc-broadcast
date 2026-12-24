# FamiStudio 음 이름 보정
# FamiStudio 는 음 값 1("C0")을 실제 C1(32.7Hz)로 울린다(NesApu.cs: freqC1 * 2^((i-1)/12)).
# 그래서 펄스·VRC6 는 이름보다 한 옥타브 높게 들린다. 삼각파는 칩이 한 옥타브 낮게 내므로 이름 = 실제 음.
# 생성기는 "실제로 들릴 음"으로 곡을 쓰고, 파일에 쓸 때 펄스·VRC6 채널만 한 옥타브 내려 적는다. 노이즈는 주기 번호라 그대로.
import re
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
SHIFT = {'Square1', 'Square2', 'VRC6Square1', 'VRC6Square2', 'VRC6Saw'}
def _sh(n, k):
    v = int(n[-1]) * 12 + NAMES.index(n[:-1]) + k
    return NAMES[v % 12] + str(v // 12)
def fix(lines):
    ch = None; out = []
    for l in lines:
        m = re.search(r'Channel Type="(\w+)"', l)
        if m: ch = m.group(1)
        if ch in SHIFT and l.strip().startswith('Note '):
            l = re.sub(r'(Value|SlideTarget)="([A-G]#?\d)"', lambda m: f'{m.group(1)}="{_sh(m.group(2), -12)}"', l)
        out.append(l)
    return out
# 미리듣기·MIDI 용: 파일 속 이름 → 실제 음 (표준 이름 기준 반음 수, C4 = 48)
def real(n, ch):
    v = int(n[-1]) * 12 + NAMES.index(n[:-1])
    return v + 12 if ch in SHIFT else v

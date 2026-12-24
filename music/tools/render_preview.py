# FamiStudio Text → 대충 미리듣기 WAV (실제 FamiStudio/실기 소리와 다름. 음표·리듬·화음 확인용)
# 2A03 펄스·삼각·노이즈 + VRC6 펄스·톱니. 엔벨로프(음량·듀티·아르페지오·피치), 음표 아르페지오, 미끄럼(대략)
# 사용: python3 render_preview.py song.txt out.wav [반복 횟수]
import sys, re, wave, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fsfix
import numpy as np

CPU = 1789773.0
FPS = CPU / 29780.5
SR = 44100
NAMES = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B']
def nv(n): return int(n[-1]) * 12 + NAMES.index(n[:-1])
def freq(v): return 440.0 * 2 ** ((v - 57) / 12)
attr = lambda l: {k: v.replace('""', '"') for k, v in re.findall(r'(\w+)="((?:[^"]|"")*)"', l)}

src = open(sys.argv[1], encoding='utf-8').read().splitlines()
loops = int(sys.argv[3]) if len(sys.argv) > 3 else 2
insts, arps, chans = {}, {}, {}
song = None; ins = None; ch = None; pat = None
for l in src:
    obj = l.strip().split(' ')[0]; a = attr(l)
    if obj == 'Instrument': ins = insts[a['Name']] = {'exp': a.get('Expansion'), 'env': {}}
    elif obj == 'Envelope':
        ins['env'][a['Type']] = ([int(x) for x in a['Values'].split(',')], int(a.get('Loop', -1)))
    elif obj == 'Arpeggio': arps[a['Name']] = ([int(x) for x in a['Values'].split(',')], int(a.get('Loop', -1)))
    elif obj == 'Song': song = a
    elif obj == 'Channel': ch = chans[a['Type']] = {'pats': {}, 'inst': {}}
    elif obj == 'Pattern': pat = ch['pats'][a['Name']] = {}
    elif obj == 'Note' and 'Value' in a and a['Value'] not in ('Stop', 'Release'):
        pat[int(a['Time'])] = a
    elif obj == 'PatternInstance': ch['inst'][int(a['Time'])] = a['Pattern']

NL = int(song['NoteLength']); PL = int(song['PatternLength']) * NL
LEN = int(song['Length']); LP = int(song['LoopPoint'])
order = list(range(LEN)) + list(range(max(LP, 0), LEN)) * (loops - 1)
nframes = len(order) * PL

def env_at(e, i, default):
    if e is None: return default
    vals, loop = e
    if i < len(vals): return vals[i]
    if loop >= 0: return vals[loop + (i - loop) % (len(vals) - loop)]
    return vals[-1]

NOISE_P = [4, 8, 16, 32, 64, 96, 128, 160, 202, 254, 380, 508, 762, 1016, 2034, 4068]
lfsr = np.zeros(32767, np.float32); r = 1
for i in range(32767):
    lfsr[i] = r & 1
    r = (r >> 1) | (((r ^ (r >> 1)) & 1) << 14)

GAIN = {'Square1': .11, 'Square2': .11, 'Triangle': .16, 'Noise': .07, 'VRC6Square1': .10, 'VRC6Square2': .10, 'VRC6Saw': .13}
spf = SR / FPS
total = int(nframes * spf) + SR
mix = np.zeros(total, np.float32)

for ctype, c in chans.items():
    if ctype not in GAIN or not c['inst']: continue
    phase = 0.0; cur = None; noise_pos = 0.0; chvol = 15
    for f in range(nframes):
        pi, t = order[f // PL], f % PL
        pn = c['inst'].get(pi)
        if pn and t in c['pats'][pn]:
            a = c['pats'][pn][t]
            if 'Volume' in a: chvol = int(a['Volume'])
            cur = {'v': fsfix.real(a['Value'], ctype), 'start': f, 'dur': int(a.get('Duration', PL)), 'ins': insts.get(a.get('Instrument')),
                   'arp': arps.get(a.get('Arpeggio')), 'slide': fsfix.real(a['SlideTarget'], ctype) if 'SlideTarget' in a else None}
        s0 = int(f * spf); s1 = int((f + 1) * spf); n = s1 - s0
        if cur is None or f - cur['start'] >= cur['dur'] or cur['ins'] is None: continue
        i = f - cur['start']; E = cur['ins']['env']
        vol = env_at(E.get('Volume'), i, 15) * chvol / 15
        if vol <= 0: continue
        duty = env_at(E.get('DutyCycle'), i, 0)
        arp = env_at(cur['arp'], i, 0) if cur['arp'] else env_at(E.get('Arpeggio'), i, 0)
        pitch = env_at(E.get('Pitch'), i, 0)
        v = cur['v'] + arp
        if cur['slide'] is not None:
            k = min(1.0, i / max(1, min(cur['dur'], 12)))
            v = v + (cur['slide'] - cur['v']) * k
        fr = freq(v)
        div = {'Triangle': 32, 'VRC6Saw': 14}.get(ctype, 16)
        per = CPU / (div * fr) - 1 + pitch
        fr = CPU / (div * (per + 1))
        if ctype == 'Noise':
            p = NOISE_P[(int(round(cur['v'] + arp)) & 15) ^ 15]
            pos = noise_pos + np.arange(n) * (CPU / SR) / p
            noise_pos = pos[-1] + (CPU / SR) / p
            w = lfsr[(pos.astype(np.int64)) % 32767] * 2 - 1
        else:
            ph = phase + np.arange(n) * fr / SR
            phase = (ph[-1] + fr / SR) % 1.0
            x = ph % 1.0
            if ctype in ('Square1', 'Square2'):
                w = np.where(x < [0.125, 0.25, 0.5, 0.75][duty & 3], 1.0, -1.0)
            elif ctype.startswith('VRC6Square'):
                w = np.where(x < (duty + 1) / 16, 1.0, -1.0)
            elif ctype == 'Triangle':
                w = np.floor(np.abs(x * 2 - 1) * 15.99) / 7.5 - 1; vol = 15
            else:
                w = np.floor(x * 7) / 3 - 1
        mix[s0:s1] += w.astype(np.float32) * GAIN[ctype] * vol / 15

# 아주 약한 저역·고역 정리 (DC 제거)
mix -= np.convolve(mix, np.ones(400) / 400, 'same')
mix = np.clip(mix * 1.05, -1, 1)          # 고정 배율(판끼리 음량 비교 가능하게)
with wave.open(sys.argv[2], 'wb') as wf:
    wf.setnchannels(1); wf.setsampwidth(2); wf.setframerate(SR)
    wf.writeframes((mix * 32767).astype(np.int16).tobytes())
print(f'{nframes / FPS:.1f}s')

# FamiStudio Text 뼈대 → MIDI (FL Studio 등에서 열기용). 채널마다 트랙 하나, 드럼(Noise·Triangle 킥)은 MIDI 10번 채널
import sys, re, os, mido
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import fsfix
NAMES = ['C','C#','D','D#','E','F','F#','G','G#','A','A#','B']
def midi_note(n):          # FamiStudio C4 = MIDI 60
    return (int(n[-1]) + 1) * 12 + NAMES.index(n[:-1])
txt = open(sys.argv[1], encoding='utf-8').read().splitlines()
attr = lambda l: dict(re.findall(r'(\w+)="((?:[^"]|"")*)"', l))
song = None; chans = []; cur = None; pat = None
for l in txt:
    obj = l.strip().split(' ')[0]; a = attr(l)
    if obj == 'Song': song = a
    elif obj == 'Channel': cur = {'type': a['Type'], 'pats': {}, 'order': []}; chans.append(cur)
    elif obj == 'Pattern': pat = cur['pats'].setdefault(a['Name'], [])
    elif obj == 'Note' and 'Value' in a and a['Value'] not in ('Stop', 'Release'): pat.append((int(a['Time']), a['Value'], int(a['Duration']), a.get('Instrument')))
    elif obj == 'PatternInstance': cur['order'].append(a['Pattern'])
NL = int(song['NoteLength']); PL = int(song['PatternLength']) * NL
TPQ = 480; FR = TPQ / (NL * int(song['BeatLength']))    # 프레임 → 틱 (4분음표 = 한 박)
bpm = 3600 / (NL * int(song['BeatLength']))
mf = mido.MidiFile(ticks_per_beat=TPQ)
t0 = mido.MidiTrack(); mf.tracks.append(t0)
t0.append(mido.MetaMessage('set_tempo', tempo=mido.bpm2tempo(bpm)))
t0.append(mido.MetaMessage('time_signature', numerator=4, denominator=4))
DRUM = {'Hat': 42, 'OHat': 46, 'Snare': 38, 'Kick': 36, 'Tom': 45, 'Ride': 51, 'Chick': 44, 'Ghost': 38}
ch_no = 0
for c in chans:
    if not c['order']: continue
    drum = c['type'] in ('Noise', 'Triangle') and all(n[3] in DRUM for p in c['pats'].values() for n in p)
    mch = 9 if drum else ch_no; ch_no += 0 if drum else 1
    if ch_no == 9: ch_no = 10
    ev = []
    for i, pn in enumerate(c['order']):
        for t, v, d, ins in c['pats'][pn]:
            key = DRUM[ins] if drum else fsfix.real(v, c['type']) + 12
            s = round((i * PL + t) * FR); e = round((i * PL + t + d) * FR)
            ev += [(s, 1, key), (e, 0, key)]
    tr = mido.MidiTrack(); mf.tracks.append(tr)
    tr.append(mido.MetaMessage('track_name', name=c['type']))
    last = 0
    for t, on, key in sorted(ev, key=lambda x: (x[0], x[1])):
        tr.append(mido.Message('note_on' if on else 'note_off', channel=mch, note=key, velocity=100 if on else 0, time=t - last)); last = t
mf.save(sys.argv[2]); print(len(mf.tracks) - 1, 'tracks', round(bpm, 2), 'bpm')

# music/ — 곡 뼈대 (FamiStudio Text)

- `tools/gen_*.py` 가 FamiStudio Text(.txt)를 만든다. `skeleton/*.txt` 가 결과.
- FamiStudio: 파일 → 가져오기(Import) → .txt. Version 을 비워 두어 어느 버전에서도 읽힌다.
- 가져온 뒤 고쳐서 `.fms` 로 저장하는 것이 원본. 카트에는 FamiStudio Music Code(ca65)로 내보낸다(`음악_제작_규격.md`).

## oudou_skeleton.txt — 王道進行 Fmaj7 → G7 → Em7 → Am7

- C장조, 112.5 BPM(한 칸 8프레임), 한 패턴 = 한 마디, 8마디 루프(약 17초), 2A03 + VRC6.
- Square1 멜로디(Lead, 25%) / Square2 메아리(3칸 늦게, 작게) / Triangle 킥(아르페지오로 음높이 내림)
- Noise 하이햇 8분·스네어 2·4박, 8마디째 필인 / DPCM 비움
- VRC6 펄스 1·2 패드(3도·7도, 윗소리 E→F→D→C), VRC6 톱니파 베이스(8분 옥타브 + 5도)

## FL Studio 에서 만들 때 (MIDI 경유)

- `tools/txt2mid.py a.txt a.mid` : 뼈대를 MIDI로(채널마다 트랙 하나, 드럼은 MIDI 10번 채널, 킥 36·스네어 38·햇 42).
- FL 에서 고친 뒤 MIDI 로 내보내 FamiStudio → 가져오기 → MIDI. 트랙 = FC 채널 하나, 한 트랙에 동시에 한 음만.
- 악기(엔벨로프·듀티)·노이즈 음색은 가져온 뒤 FamiStudio 에서 다시 지정(MIDI 가져오기는 빈 악기를 만듦).

## kyokko.txt — 「極光の階段」(Claude 작곡, 오리지널)

- D단조 150 BPM(한 칸 6프레임), 인트로 4 + A 8 + B 8 + C 8(잔잔한 쉼) + A' 8(클라이맥스), A부터 반복(첫 바퀴 약 58초, 반복 51초).
- 앞 20마디(인트로·A·B)는 처음 판과 같은 데이터. C·A' 도 같은 악기만 씀(12/24 Da.D 의견: 처음 판 음색·키·인트로가 좋음).
- C: 북·킥 빠짐, 리드 한 옥타브 아래 긴 음(음량 효과 9), 아르페지오는 마디에 한 번, 베이스 반 마디 긴 음. 끝 마디 스네어 롤로 점점 크게 → A'.
- A': A 그대로 + B 의 위 아르페지오 층(VRC6 펄스2)을 다시 얹음. 끝나면 A로.
- 빠른 아르페지오 화음(VRC6 펄스1, 2프레임마다 한 음, 반 마디마다 다시 침), B 부분은 VRC6 펄스2가 한 옥타브 위 내리는 아르페지오.
- 리드(50%)는 긴 음에 자동 비브라토(피치 엔벨로프, 14프레임 뒤 시작), 마디 끝 미끄럼 2곳. Square2 메아리.
- 톱니파 16분 구동 베이스, 삼각파 킥·탐 필인, 노이즈 햇·오픈햇·스네어.
- 진행: 인트로 Dm(add9) B♭maj7 C Asus4 / A·A': Dm B♭maj7 Gm7 A7 Dm F C Asus4 / B: B♭maj7 C7 Am7 Dm7 Gm7 C7 Fmaj7 A7 / C: B♭maj7 Am7 Gm7 Fmaj7 B♭maj7 Am7 Gm7 Asus4
- `tools/render_preview.py` 로 대충 미리듣기 WAV (실제 소리와 다름).

## lounge.txt — 「放送室ラウンジ」(Claude 작곡, 오리지널, 팝 재즈)

- F장조 120 BPM 스윙. 한 박 = 6칸(앞 8분 4칸 + 뒤 8분 2칸), 한 칸 5프레임, 한 마디 24칸. BeatLength 6.
- 인트로 4 + A 8 + B(브리지) 8 + A' 8, A부터 반복(첫 바퀴 56초, 반복 48초).
- 진행: 인트로 B♭maj7 Am7 Gm7 C7 / A: Fmaj7 D7 Gm7 C7 Am7 D7 Gm7·C7 F6 / B: B♭maj7 B♭m7·E♭7 Am7 D7 Gm7 C7 Am7·D7 Gm7·C7 / A' 끝: Gm7·F♯7(트라이톤 대리)
- Square1 리드(50%, 늦은 비브라토), Square2 메아리, 삼각파 워킹 베이스(코드 바뀌기 전 반음 접근, 자동 생성),
  노이즈 스윙 라이드·2·4박 하이햇·고스트·셋잇단 필, VRC6 펄스1·2 컴핑(3도·7도 가까운 자리, 찰스턴), VRC6 톱니파 혼(A 앞당김 찌르기, B 긴 배경음).

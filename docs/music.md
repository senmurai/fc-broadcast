# 音楽室: 오늘의 곡 배포 + 받은 곡 저장 (12/26)

## 흐름
1. FamiStudio 에서 **Music Code (ca65 .s)** 로 내보냄 (엔진 4.5.5, 카트에 켠 기능만 사용 — 아래).
2. 작성 도구 660 탭에서 곡 파일을 올리고 제목(ja)을 적어 커밋 → `content/music/<id>.s` + `songs.json`.
3. 워크플로 `build-broadcast` 가 `scripts/build/music.mjs` 로 변환 → `dist/music/mXXXX.sg`, `dist/music/today.bin`.
   - 「きょうの曲」 = `songs.json` 의 **마지막 곡**.
   - ca65/ld65 로 $8000 에 조립해 보고, 카트 엔진에 없는 기능을 요구하면 넣지 않음(로그에 남음).
   - 제목은 **18열**(전각 약 9자)까지. 넘치면 끝을 줄이고 「…」.
4. 카트는 받기마다 `today.bin` 을 보고, 아직 없는 곡이면 ESP 플래시 **SAVE 경로(0)** 의 빈 번호에 받아 CRC 확인 후 저장(자동).
   - 저장은 **시스템 다음**: ESP 남은 공간이 약 576KB 이상일 때만. 모자라면 조용히 건너뜀.
   - 최대 `SG_MAX`(지금 30, cart/src/song.s 상수). 다 차면 660 「いっぱい」, 661 「いっぱいです。1曲以上けしてね」. 자동 삭제 없음.
   - 사용자가 지운 오늘 곡은 켜 있는 동안 다시 받지 않음(끄고 켜면 다시 받음).
5. 661 保存した曲: ↑↓ 고르기(8곡씩 쪽), A 듣기/멈춤, ←→ 「けす？」 → A 지우기, B 취소·660 으로.
   - 받는 중에 누른 「듣기」는 받기가 끝나면 틀고, 「지우기」는 표시를 남겨 두었다가 다시 A.

## 파일 형식
- `.sg`: `'FCSG'` 판(1) 플래그(bit0 반복) 곡 번호 u16 · CRC32(본문) u32 @8 · 제목 조각 길이 u16 @12 · 곡 데이터 길이 u16 @14 · 본문 = 제목 조각(put_phrase 형식) + 곡 데이터($8000 기준).
- `today.bin`(14B): `'FCTD'` 1 0 · 곡 번호 u16 @6 · CRC32(.sg 전체) u32 @8 · .sg 크기 u16 @12. 곡이 없으면 번호 0.
- 곡 번호 = crc32(id) & $FFFF, 파일 이름 `music/m` + 16진 4자리 + `.sg`.

## 카트 쪽
- PRG-RAM 뱅크 15(SG_RAM): $8000 곡 데이터, $A000 목록 표(8B × 30), $A100 661 제목 8줄, $B800 오늘 곡 제목, $BC00 듣는 곡 제목.
- 엔진(MODS)은 NMI 에서 `mus_ext` 일 때 뱅크 15 를 $8000 에 잠깐 놓고 갱신 후 되돌림(prg_lo/prg_hi 그림자를 먼저 씀).
- USER 31 = today.bin. 경로는 `fpath`(보통 2, 곡은 0).
- 알람·おやすみ 가 끼어들면 듣던 곡(받은 곡 포함)을 기억했다가 다시 틂(`mus_code`/`mus_resume`).

## 엔진에 켠 기능 (곡이 이 밖의 것을 쓰면 안 됨)
VRC6(EXP_RAINBOW), RELEASE_NOTES, VOLUME_TRACK, PITCH_TRACK, SLIDE_NOTES, VIBRATO, ARPEGGIO, DUTYCYCLE_EFFECT. DPCM 없음.

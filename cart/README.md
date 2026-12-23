# 카트 프로그램 (6502, Rainbow mapper 682)

- 만들기: `cart/build.sh` (Node 22 + cc65 + Google Chrome 필요) → `cart/build/fcteletext.nes`
- 자원: `cart/tools/gen_assets.mjs`가 목업(renderer)에서 페이지를 그려 ROM 자료를 만든다.
  - 넣는 페이지: 100 메뉴, 주제 페이지 전부(200~800), 681~683 (시험용. 실기에서 680~683·실시간 페이지는 받아 온 파일로 바뀜)
  - 페이지마다 본문 `.pg` + 머리줄·바닥줄 타일. 바닥줄은 커서 위치마다 하나(바닥줄 `A:번호`가 바뀜), 게이트 페이지는 「고르기 전」 바닥줄 하나 더
  - 게이트 페이지에서 고르기 전·뒤로 본문 안내 줄(예: 「Aで選ぶ」↔「Bで選択をやめる」)이 바뀌면 그 두 줄을 따로 들고 있다가 바꿔 쓴다
  - 16KB 뱅크에 차례로 채우고, PRG 크기(2의 거듭제곱)와 링커 설정(`build/rainbow.cfg`)도 만든다. 지금 256KB
  - 페이지 표(번호·뱅크·주소·위 페이지·주제 앞뒤·격자/게이트 표시)를 `build/assets.s`에
- 조작(목업과 같게):
  - 메뉴(100·650): ↑↓ 줄 이동(돌아감), ←→ 왼쪽·오른쪽 칸
  - 목록(680·800 등): ↑↓ 이동(돌아감)
  - 게이트 페이지(650·660·750·800): 처음엔 커서 없음 → A로 고르기 시작, B로 그만. 고르기 전에는 ←→ 주제 이동
  - 주제 페이지: ←→ 앞뒤 주제(설정 ↔ 天気予報 돌아감), B 100 메뉴. 하위 페이지(681~683): B 680
  - A: 링크된 페이지로(ROM에 있는 것만. 651 운세 같은 계산 페이지는 아직)
  - SELECT 지금 받기(시험), START 통신 실패(시험)
- 받기·연결 상태 규칙: `docs/cart_ux.md`.
- 시험용: RAM `$07F0`에 버튼 값을 쓰면 눌린 것으로 친다(에뮬레이터 스크립트용, 실기에서는 늘 0).
- 실행: Mesen 2(본판은 Rainbow 지원, Wi-Fi 제외).

## 받기 (cart/src/net.s)
- 켤 때: ESP 준비 확인 → ESP 플래시에 저장해 둔 페이지를 PRG-RAM에 읽음(오프라인이어도 지난번 내용) → 받기 1회
- 받기 = Wi-Fi 확인 → SNTP(UDP, ntp.nict.jp:123)로 시각 → `manifest.bin` → 680~683과 오늘 날짜의 기념일 680·683 중 rev가 다른 것만 받음 → 크기·CRC 확인 → 색인 저장
- 언제: 켤 때, 매시 00분·30분, SELECT. 실패하면 30초→1분→2분→5분 뒤 다시(전파 아이콘 ×, 「通信エラー」)
- 보고 있는 페이지가 바뀌면: SELECT로 받았으면 바로 다시 그림, 자동이면 「更新あり」(다른 페이지로 갔다 오면 새 내용)
- 시각을 아직 못 맞췄으면 날짜·시각 숫자는 빈칸
- ESP 플래시(USER 폴더, 자동 모드 번호): 0 색인, 1 manifest, 2~13 페이지(슬롯마다 2개를 번갈아). 받은 파일 번호 f는 PRG-RAM 뱅크 f-2(16KB)에 둔다
- 받는 동안(보통 몇 초)은 버튼을 받지 않음. 시계·알림은 돎

## 받기 시험 (Wi-Fi 없는 Mesen 본판에서)
`cart/test/esp_fake.lua`가 Lua로 ESP 흉내를 낸다($4190~$4194, $4800/$4900 버퍼). 파일은 dist 폴더에서 읽고, NTP는 PC 시각으로 답한다.
```
mkdir -p /tmp/m3/dist /tmp/m3/flash && cp dist/*.pg dist/manifest.bin /tmp/m3/dist/
cp dist/p680ja1224.pg /tmp/m3/dist/p680ja.pg && node cart/test/make_test_dist.mjs   # 받은 판이 ROM 판과 다르게 보이도록
xvfb-run -a Mesen --testrunner cart/build/fcteletext.nes cart/test/esp_fake.lua
ESP_OFFLINE=1 xvfb-run -a Mesen --testrunner ...   # 저장된 파일로 오프라인 시작
```
Mesen 설정 `settings.json`에 `"AllowIoOsAccess": true` 필요.

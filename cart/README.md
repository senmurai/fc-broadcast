# 카트 프로그램 (6502, Rainbow mapper 682)

- 만들기: `cart/build.sh` (Node 22 + cc65 + Google Chrome 필요) → `cart/build/fcteletext.nes`
- 자원: `cart/tools/gen_assets.mjs`가 `dist/p680~683ja.pg`와 목업(renderer)에서 머리줄·바닥줄·숫자·아이콘·알림 글을 만든다.
- 실행: Mesen 2(본판은 Rainbow 지원, Wi-Fi 제외). 조작: ↑↓ 선택, A 들어가기, B 돌아가기, SELECT 지금 받기(시험), START 통신 실패(시험).
- 받기·연결 상태 규칙: `docs/cart_ux.md`.
- 시험용: RAM `$07F0`에 버튼 값을 쓰면 눌린 것으로 친다(에뮬레이터 스크립트용, 실기에서는 늘 0).

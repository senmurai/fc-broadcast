# 300 交通情報 (ODPT) — 따로 관리하는 기능

2026-12-26 추가. 받을 수 있는 노선이 적어서 나중에 뺄 수도 있으므로, 코드를 한곳에 모으고 스위치 하나로 뺄 수 있게 했다.

## 데이터
- 출처: 公共交通オープンデータセンター(ODPT) `odpt:TrainInformation`. 키는 GitHub Secrets `ODPT_KEY`(채팅·커밋에 넣지 않음).
- 실시간 운행정보를 주는 곳(12/26 확인): 東京メトロ 10 · 都営 6 · 横浜市営 2 · 多摩モノレール · りんかい線 · つくばエクスプレス = 21노선. 세이부·JR東日本 등은 노선 목록만 있고 운행정보 없음 → 넣지 않음(화면에 따로 언급하지 않음). 다른 API는 나중에 찾아봄.
- 노선 목록·순서·이름·색·상태 글의 기준은 목업 `LINES`(ja, `odpt` 필드)와 `TSTAT`. 순서 = 카트의 노선 번호.
- 상태 번호: 0 平常運転 · 1 遅延 · 2 ダイヤ乱れ · 3 一部見合せ · 4 見合わせ · 5 運休 · 6 情報あり · 255 정보 없음(「－」). ODPT `trainInformationStatus`(일본어)에서 `scripts/traffic/traffic_ja.mjs` 의 `statusCode()` 가 바꿈.

## 파일
| 어디 | 무엇 |
|---|---|
| `scripts/traffic/traffic_ja.mjs` | 수집 → `dist/realtime/ja/traffic.json`, `dist/rt/ja/traffic.rt`, 전광판 조각 `dist/rt/ja/tNN.st` |
| `.github/workflows/realtime-ja.yml` | 「교통」 단계(10분마다, 지진과 같이) + 681 交通 램프(`status_ja.mjs`, 실패 1~2회 遅れ, 3회 이상 停止) |
| 목업 `index.html` | `LINES`·`OPS`·`TSTAT`, 300·310·311 화면, 전광판 `tl`, `FC_EXPORT.lines()/setLines()` |
| `cart/src/traffic.s` | 카트 전부: 받기(MODN), 300·310·311 그리기·버튼(MODZ) |
| `cart/tools/gen_assets.mjs` | `TRAFFIC` 스위치, 300·310·311 템플릿과 글 조각, 표(`tr_colr` 등) |
| 카트 연결(.if TRAFFIC) | main.s(포함·FAR tr_pages·FAR tr_input), net.s(fetch_tr·전광판 다시 받기·cur_changed), idle.s(전광판 조각 6개 더·순서 `st_ord`), region.s(처음 값·설정 94~99바이트), status.s(850 交通 줄), nav.s(311 커서) |

### `traffic.rt` (kind 4, 6장 공통 머리 16바이트 뒤)
`[노선 수 N][시][분][예약]` + 노선마다 상태 1바이트. 시각은 ODPT `dc:date` 중 가장 늦은 것(JST).

### 전광판 조각 `tNN.st` (kind 3, key = 노선 번호)
평상시가 아닌 노선만 만들고, 평상시로 돌아오면 지움. 「◆【交通】東京メトロ東西線　遅延」 — 見合わせ·運休는 빨강, 나머지 노랑.
카트는 고른 노선(최대 6)만 받는다. 받는 순서: 地震 → 정지 공지 → 交通 → 기념일 → 새 호 → 한마디. 조각 버퍼(약 7.5KB)가 차면 뒤쪽이 빠진다.

## 카트 화면
- 300: 고른 노선 최대 6줄(색 막대·이름·상태 오른쪽 맞춤), 하나도 없으면 「路線をえらんでね」. A → 310.
- 310: 東京メトロ / 都営 / 横浜市営 / その他 + 고른 수(하늘). A → 311.
- 311: 그 회사 노선(8줄씩 쪽 단위), A·←→ 로 ●○(최대 6, 바뀐 칸만 다시 그림), B → 310. 바꿨으면 나갈 때 받기(전광판 조각).
- 고른 노선은 설정 파일 94~99바이트(노선 번호+1). 처음 값: 多摩モノレール·東京メトロ丸ノ内線·都営大江戸線.

## 떼어내는 방법
1. 카트: `TRAFFIC=0 sh cart/build.sh` → traffic.s 와 모든 연결 코드가 빠짐(300 은 목업 그대로의 그림만, 310·311 없음, 설정 파일은 94바이트).
   영구히 뺄 때는 `gen_assets.mjs` 의 `TRAFFIC` 기본값을 바꾸거나 위 표의 `.if TRAFFIC` 블록과 `traffic.s` 를 지운다.
2. 수집: `realtime-ja.yml` 의 「교통」 단계와 `scripts/traffic/` 을 지우고, `status_ja.mjs` 의 train 을 `'prep'` 으로.
3. 목업: 300 페이지·310·311 과 `LINES`(ja)·`TSTAT`·전광판 `tl` 을 지우거나 메뉴에서 뺌(메뉴_정렬_기준 변경 기록에 한 줄).

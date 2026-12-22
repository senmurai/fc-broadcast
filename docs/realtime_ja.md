# 일본어 실시간 데이터 (지진·날씨)

GitHub Actions `realtime-ja`가 정해진 시간마다 기상청 데이터를 받아 `dist/realtime/ja/`에 JSON으로 저장한다.
**내용이 바뀐 경우에만** 커밋한다. 카트용 바이너리(format.md type 5)는 카트 쪽 표시가 정해지면 이 JSON에서 만든다.

| 파일 | 내용 | 주기 | 출처 |
|---|---|---|---|
| `quake.json` | 최근 지진 10개 (진도 1 이상) | 10분 | 気象庁防災情報XML (`eqvol.xml`, `eqvol_l.xml`) |
| `wx_<지역코드>.json` | 전국 一次細分区域(약 140곳)별 오늘·내일·모레, 6시간 강수확률, 기온, 주간 7일, 지금 기온 | 1시간 | 気象庁 `bosai/forecast`, `bosai/amedas` |
| `wx_regions.json` | 都道府県(府県予報区) → 地域 목록 | 1시간 | 気象庁 `common/const/area.json`, `forecast/const/forecast_area.json` |

공개 주소: `https://senmurai.github.io/fc-broadcast/dist/realtime/ja/quake.json` 등.

## 출처 표기 (화면 24행)
- 지진·날씨 모두 「気象庁HPより加工」. JSON의 `source`에 들어 있다.
- 기상청 자신의 예보를 그대로 전하므로 예보업무 허가 대상이 아니다. 예보 내용을 바꾸거나 자체 예보를 섞지 않는다.

## quake.json
- `latest` = `list[0]` (가장 최근). `lat`/`lon`/`depth`(km) = 진앙 좌표(지도용, 震度速報만 있으면 null).
  각 항목의 `show`가 목업 400 화면 글자 그대로:
  `when` 「12月22日　21時01分ごろ」, `date` 「12/22」, `area` 진앙, `maxInt` 「3」「5弱」, `mag` 「M3.3」, `tsunami` 「津波の心配はありません」, `ticker` 전광판용 한 줄.
- 같은 지진은 `震源・震度に関する情報` > `震源に関する情報` > `震度速報` 순으로 자세한 것을 쓴다. 取消 전문이 오면 지운다. 訓練·試験 전문은 무시.
- `state/quake_seen.json`: 이미 읽은 전문 주소(최근 400개). 같은 전문을 매번 다시 받지 않기 위한 것.

## wx_<지역코드>.json  (예: `wx_130010.json` = 東京都　東京地方)
- `days[3]`: 오늘·내일·모레 `code`(기상청 날씨 코드), `k`(아이콘: sun/sunc/cloud/rain/snow), `text`.
- `pops[]`: 6시간 강수확률 `{time, pop}` → 카트가 지금 시각에 맞는 칸(지금/저녁/밤)을 고른다.
- `temps[]`: 날짜별 `lo`/`hi` (발표 시각에 따라 오늘 최고가 없을 수 있음).
- `week[7]`: 주간 `{date, day, wd, k, hi, lo, pop}`. 첫날 비어 있는 값은 단기 예보로 채운다.
- `now`: 아메다스 지금 기온 `{temp, time}` (받지 못하면 `null`).
- 지역은 기상청 상수 파일에서 자동으로 만든다(손으로 추가할 필요 없음). 기온 지점은 그 지역의 첫 아메다스 지점. 한 지역의 값이 JSON에 없으면 같은 府県予報区의 첫 지역 값으로 대신한다(주간 예보는 더 넓은 단위라 흔함).
- 카트의 지역 고르기: 都道府県 → 地域 두 단계(`wx_regions.json`의 `groups`).

## 주의
- 기상청 forecast/amedas JSON은 화면 표시용이라 예고 없이 바뀔 수 있다. 실패하면 **이전 파일을 그대로 두고** 로그만 남긴다.
- GitHub 예약 실행은 수 분~수십 분 늦을 수 있다. 지진은 「속보」가 아니라 「최근 지진 기록」으로 보여 준다(시각 표시 필수).
- 손으로 돌리기: 저장소 → Actions → realtime-ja → Run workflow (quake / weather / both).

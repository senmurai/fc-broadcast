; =====================================================================
;  통신 (Rainbow Net, ESP8266)  — main.s 에서 .include
;   net_init   : ESP 켜기·준비 확인, 저장해 둔 페이지 읽기(전원 켜자마자 지난번 내용으로)
;   net_sync   : Wi-Fi 확인 → SNTP 시각 → manifest → 바뀐 680~683(+오늘 기념일 680·683) 받기
;  받는 동안은 net_idle 로 시계·알림만 돌린다(버튼은 무시).
;  저장(ESP 플래시, USER 폴더, 자동 모드 파일 번호):
;   0 = 색인(슬롯마다 14바이트 × 6), 1 = manifest, 2~13 = 페이지(슬롯마다 2개를 번갈아 씀)
;  PRG-RAM 256KB = 16KB × 16. 페이지 파일 번호 f 는 PRG-RAM 뱅크 f-2 에 그대로 읽어 둔다.
;  슬롯: 0~3 = 680~683, 4 = 기념일 680, 5 = 기념일 683
; =====================================================================

ESP_CFG  = $4190
ESP_RX   = $4191
ESP_TX   = $4192
ESP_RXA  = $4193
ESP_TXA  = $4194
RXBUF    = $4800
TXBUF    = $4900

C_ESP_GET_STATUS = 0
C_WIFI_GET_STATUS = 9
C_SERVER_SET_PROTOCOL = 22
C_SERVER_SET_SETTINGS = 24
C_SERVER_CONNECT = 28
C_SERVER_DISCONNECT = 29
C_SERVER_SEND_MESSAGE = 30
C_FILE_OPEN = 39
C_FILE_CLOSE = 40
C_FILE_SET_CUR = 44
C_FILE_READ = 45
C_FILE_WRITE = 46
C_FILE_DOWNLOAD = 53
R_READY = 0
R_WIFI_STATUS = 4
R_MESSAGE_FROM_SERVER = 13
R_FILE_DATA = 22
R_FILE_DOWNLOAD = 27

NSLOT = 6
IDXSZ = 14                 ; valid, fid, rev×4, crc×4, mmdd×2, size×2
I_VALID = 0
I_FID = 1
I_REV = 2
I_CRC = 6
I_MMDD = 10
I_SIZE = 12
TODO_MAX = 6
TODOSZ = 28                ; slot, rev×4, crc×4, size×2, name×16, (예비)

.segment "ZEROPAGE"
nptr:     .res 2
nrem:     .res 2
crc:      .res 4
ntmo:     .res 2
nwant:    .res 1
nslot:    .res 1
nt:       .res 4           ; 시각 계산용
nr:       .res 3
nofs:     .res 1
ntofs:    .res 1
mcrc:     .res 4

.segment "BSS"
esp_ok:   .res 1
ntodo:    .res 1
nchanged: .res 1           ; 이번에 바뀐 슬롯 비트
ncount:   .res 1
nleft:    .res 1
year:     .res 1           ; 2000년부터
issue_lo: .res 1
issue_hi: .res 1
sync_req: .res 1
clock_ok: .res 1           ; SNTP 로 맞춘 적 있음
retry_s:  .res 2           ; 다시 시도까지 남은 초(0 = 없음)
backoff:  .res 1
in_sync:  .res 1           ; do_sync 안(받는 중)
nest:     .res 1           ; $80 = 받는 도중 끼어든 조작을 처리 중
esp_missed: .res 1         ; 끼어든 조작이 통신을 못 함 → 끝나고 저장·다시 그리기
main_lo:  .res 1
main_hi:  .res 1
upd_note: .res 1           ; 1 = 보고 있는 페이지에 새 내용 있음(「更新あり」)

.segment "WRAM"
idx:      .res NSLOT*IDXSZ
item:     .res 32
todo:     .res TODO_MAX*TODOSZ

.segment "CODE"

.segment "MODN"
base_url: .byte "https://senmurai.github.io/fc-broadcast/dist/"
BASE_LEN = * - base_url
ntp_host: .byte "ntp.nict.jp"
NTP_LEN = * - ntp_host
.segment "CODE"
retry_tab_lo: .byte <30, <60, <120, <300
retry_tab_hi: .byte >30, >60, >120, >300
mdays:    .byte 31,28,31,30,31,30,31,31,30,31,30,31

; 자정에 하루 넘기기 (tick_clock). 윤년은 year % 4 (2000~2099)
.segment "MODN"
day_next:
  inc day_d
  ldx day_m
  lda mdays-1,x
  cpx #2
  bne :+
  lda year
  and #3
  bne :+
  lda #29
: cmp day_d
  bcs @x
  lda #1
  sta day_d
  inc day_m
  lda day_m
  cmp #13
  bcc @x
  lda #1
  sta day_m
  inc year
@x:
  rts
.segment "CODE"

; ---------------------------------------------------------------------
; 기다리는 동안 한 프레임: 시계·알림만 (MODN 에서만 부름, 12/26 코어 정리)
.segment "MODN"
net_idle:
  jsr wait_nmi
  jsr tick_clock
  jsr tick_note
  jsr idle_clock_main
  FAR snd_tick
  jsr mus_tick              ; 받는 동안에도 곡이 끊기지 않게
  lda in_sync               ; 받는 동안에도 메뉴를 움직일 수 있게(통신을 쓰는 일은 받기가 끝난 뒤)
  beq :+                    ; 받기 밖(설정 저장 등)에서는 버튼을 main 에 남겨 둠
  jsr read_pad
  FAR net_input
: jmp tk_prep

; TXBUF 에 만든 메시지 보내기. X = 다음에 쓸 자리(= 길이 + 1). 실패하면 C = 1
.segment "MODN"
tx_send:
  bit nest                 ; 받는 도중 끼어든 조작은 통신하지 않음
  bmi esp_busy
  dex
  stx TXBUF
  ldy #0
  ldx #0
: bit ESP_TX               ; 앞 메시지가 다 나갔는지
  bmi :+
  inx
  bne :-
  iny
  bne :-
  sec
  rts
: sta ESP_TX
  ldy #0
  ldx #0
: bit ESP_TX
  bmi :+
  inx
  bne :-
  iny
  bne :-
  sec
  rts
: clc
  rts

; 답 기다리기: A = 바라는 명령, ntmo = 프레임 수. 다른 명령이 오면 버리고 계속. 시간 넘으면 C = 1
rx_wait:
  bit nest
  bmi esp_busy
  sta nwant
@loop:
  bit ESP_RX
  bpl @none
  lda RXBUF+1
  cmp nwant
  beq @got
  sta ESP_RX               ; 다른 메시지는 버림
  jmp @loop
@none:
  lda ntmo
  ora ntmo+1
  beq @tmo
  lda ntmo
  bne :+
  dec ntmo+1
: dec ntmo
  jsr net_idle
  jmp @loop
@tmo:
  sec
  rts
@got:
  clc
  rts

rx_ack:
  bit nest
  bmi :+
  sta ESP_RX
: rts
esp_busy:
  lda #1
  sta esp_missed
  sec
  rts

; 한 바이트짜리 명령(A) 보내기
tx_cmd1:
  sta TXBUF+1
  ldx #2
  jmp tx_send

set_tmo:                   ; A = 아래, X = 위
  sta ntmo
  stx ntmo+1
  rts

; --- CRC-32
crc_init:
  lda #$FF
  sta crc
  sta crc+1
  sta crc+2
  sta crc+3
  rts
crc_byte:                  ; A = 바이트 (X 망가짐)
  eor crc
  tax
  lda crc+1
  eor crc_t0,x
  sta crc
  lda crc+2
  eor crc_t1,x
  sta crc+1
  lda crc+3
  eor crc_t2,x
  sta crc+2
  lda crc_t3,x
  sta crc+3
  rts
; 끝난 CRC(반전 전)와 (nptr),y.. 4바이트(작은 끝) 비교. 같으면 Z = 1
crc_cmp:
  ldx #0
: lda crc,x
  eor #$FF
  cmp (nptr),y
  bne @no
  iny
  inx
  cpx #4
  bne :-
  lda #0
@no:
  rts

; ---------------------------------------------------------------------
; 파일 (ESP 플래시, USER, 자동 모드)
file_open:                 ; A = 파일 번호
  sta TXBUF+4
  lda #C_FILE_OPEN
  sta TXBUF+1
  lda #0                   ; ESP 플래시, 자동 모드
  sta TXBUF+2
  lda fpath                ; 경로(song.s)
  sta TXBUF+3
  ldx #5
  jmp tx_send

file_close:
  lda #C_FILE_CLOSE
  jmp tx_cmd1

; A 바이트 읽기 → RXBUF+3.., 받은 수 = A(Z). 실패 C = 1
file_read:
  sta TXBUF+2
  lda #C_FILE_READ
  sta TXBUF+1
  ldx #3
  jsr tx_send
  bcs :+
  lda #<120
  ldx #>120
  jsr set_tmo
  lda #R_FILE_DATA
  jsr rx_wait
  bcs :+
  lda RXBUF+2
  clc
: rts

; 열린 파일을 (nptr) 에 nrem 바이트 읽으며 CRC. 모자라면 C = 1
file_read_all:
  jsr crc_init
@loop:
  lda nrem
  ora nrem+1
  beq @done
  lda nrem+1
  bne :+
  lda nrem
  cmp #240
  bcc :++
: lda #240
: jsr file_read
  bcs @fail
  beq @short
  sta ncount
  ldy #0
: lda RXBUF+3,y
  sta (nptr),y
  jsr crc_byte
  iny
  cpy ncount
  bne :-
  jsr rx_ack
  clc
  lda nptr
  adc ncount
  sta nptr
  bcc :+
  inc nptr+1
: sec
  lda nrem
  sbc ncount
  sta nrem
  bcs @loop
  dec nrem+1
  jmp @loop
@short:
  jsr rx_ack
@fail:
  sec
  rts
@done:
  clc
  rts

; 받기: (src) = 이름(16바이트, 0으로 끝날 수 있음), A = 저장할 파일 번호. 성공 C = 0
download:
  pha
  lda #C_FILE_DOWNLOAD
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #0
: lda base_url,x
  sta TXBUF+4,x
  inx
  cpx #BASE_LEN
  bne :-
  ldy #0
: lda (src),y
  beq :+
  sta TXBUF+4,x
  inx
  iny
  cpy #24
  bne :-
: stx TXBUF+3              ; URL 길이
  txa
  clc
  adc #4
  tax
  lda fpath                ; 경로: 보통 USER(2), 받은 곡은 SAVE(0) (song.s)
  sta TXBUF,x
  inx
  pla
  sta TXBUF,x
  inx
  jsr tx_send
  bcs @f
  lda #<1800               ; 30초
  ldx #>1800
  jsr set_tmo
  lda #R_FILE_DOWNLOAD
  jsr rx_wait
  bcs @f
  lda RXBUF+2
  pha
  jsr rx_ack
  pla
  cmp #1                   ; 0 = 성공
  rts
@f:
  sec
  rts

; ---------------------------------------------------------------------
; PRG-RAM 뱅크 A 를 $8000 에
.segment "CODE"
map_ram:                   ; (그림자 먼저: NMI 가 곡 뱅크를 놓았다 되돌릴 때 맞게)
  sta prg_lo
  sta PRG8_LO
  lda #$80
  sta prg_hi
  sta PRG8_HI
  rts
map_rom_cur:               ; 지금 페이지의 ROM 뱅크로 되돌리기
  ldx pidx
  lda t_bank,x
  sta prg_lo
  sta PRG8_LO
  lda #0
  sta prg_hi
  sta PRG8_HI
  rts

; 슬롯 X 의 색인 위치 → Y
idx_of:
  lda #0
  cpx #0
  beq :++
  stx tmp
: clc
  adc #IDXSZ
  dec tmp
  bne :-
: tay
  rts

; ---------------------------------------------------------------------
.segment "MODN"
net_init:
  lda #0
  sta esp_ok
  sta ESP_RXA              ; 받기 $4800
  lda #1
  sta ESP_TXA              ; 보내기 $4900
  sta ESP_CFG
  lda #C_ESP_GET_STATUS
  jsr tx_cmd1
  bcs @no
  lda #<300
  ldx #>300
  jsr set_tmo
  lda #R_READY
  jsr rx_wait
  bcs @no
  jsr rx_ack
  lda #1
  sta esp_ok
  jsr lang_check           ; 저장된 언어가 다른 판이면 그쪽으로(lang.s)
  jsr load_saved
  jsr rg_load_saved
  jsr bd_load              ; 伝言板 글·문구(파일 23)
  jmp mb_read              ; 音楽室 뮤직박스(파일 32, song.s)
@no:
  rts

; 색인과 페이지 파일을 PRG-RAM 에 (전원 켤 때)
load_saved:
  lda #0
  jsr file_open
  bcs @end
  lda #NSLOT*IDXSZ
  jsr file_read
  bcs @end
  cmp #NSLOT*IDXSZ
  bne @bad
  ldx #0
: lda RXBUF+3,x
  sta idx,x
  inx
  cpx #NSLOT*IDXSZ
  bne :-
  jsr rx_ack
  jsr file_close
  ldx #0
@slot:
  stx nslot
  jsr idx_of
  lda idx+I_VALID,y
  beq @next
  jsr load_slot_file
  bcc @next
  ldx nslot
  jsr idx_of
  lda #0
  sta idx+I_VALID,y        ; 깨진 것은 버림
@next:
  ldx nslot
  inx
  cpx #NSLOT
  bne @slot
  jmp map_rom_cur
@bad:
  jsr rx_ack
  lda #0
  ldx #NSLOT*IDXSZ-1
: sta idx,x
  dex
  bpl :-
@end:
  jmp file_close

; 슬롯 nslot 의 파일(색인 fid)을 PRG-RAM 뱅크 fid-2 에 읽고 CRC 확인. 맞으면 C = 0
load_slot_file:
  ldx nslot
  jsr idx_of
  sty nofs
  lda idx+I_FID,y
  jsr file_open
  bcs @f
  ldy nofs
  lda idx+I_FID,y
  sec
  sbc #2
  jsr map_ram
  ldy nofs
  lda idx+I_SIZE,y
  sta nrem
  lda idx+I_SIZE+1,y
  sta nrem+1
  lda #<$8000
  sta nptr
  lda #>$8000
  sta nptr+1
  jsr file_read_all
  php
  jsr file_close
  plp
  bcs @f
  lda #<(idx+I_CRC)
  clc
  adc nofs
  sta nptr
  lda #>(idx+I_CRC)
  adc #0
  sta nptr+1
  ldy #0
  jsr crc_cmp
  bne @f
  clc
  rts
@f:
  sec
  rts

; ---------------------------------------------------------------------
; 결과: A = 0 새 내용 받음(nchanged), 1 최신, 2 실패
net_sync:
  lda #0
  sta nchanged
  lda esp_ok
  bne :+
  jsr net_init             ; 아직 준비 안 됐으면 다시
  lda esp_ok
  bne :+
  jmp @err
: ; --- Wi-Fi
  lda #C_WIFI_GET_STATUS
  jsr tx_cmd1
  jcs @err1
  lda #<120
  ldx #>120
  jsr set_tmo
  lda #R_WIFI_STATUS
  jsr rx_wait
  jcs @err1
  lda RXBUF+2
  pha
  jsr rx_ack
  pla
  cmp #2
  bne @err1
  jsr sntp                 ; 시각(실패해도 계속)
  jsr st_query             ; SSID·저장 공간(850)
  jsr fetch_manifest
  ldx #RX_BC
  jsr rx_mark
  bcs @err1
  jsr fetch_todo
  bcs @err1
  jsr fetch_regions        ; 지역 목록(처음 한 번). 실패해도 계속
  jsr fetch_wx
  ldx #RX_WX
  jsr rx_mark
  bcs @err1
  jsr fetch_quake
  ldx #RX_QK
  jsr rx_mark
  bcs @err1
.if TRAFFIC
  jsr fetch_tr             ; 교통(실패해도 계속)
  ldx #RX_TR
  jsr rx_mark
.endif
  jsr sg_sync              ; 音楽室: 저장한 곡 목록·오늘 곡 (song.s, 실패해도 계속)
  ; 전광판 조각: 처음, 무엇이 바뀌었을 때, 매시 0~9분
  lda tk_on
  beq :+
  lda nchanged
  bne :+
.if TRAFFIC
  lda tr_chg               ; 교통이 바뀌었거나 고른 노선이 바뀜
  ora tr_selchg
  bne :+
.endif
  lda min
  cmp #10
  bcs :++
: jsr fetch_strips
.if TRAFFIC
  lda #0
  sta tr_selchg
.endif
:
  FAR sg_after             ; 받는 중이라 못 틀었던 곡
  jsr map_rom_cur
  lda nchanged
  bne :+
  lda #1
  rts
: lda #0
  rts
@err1:
  jsr map_rom_cur
@err:
  lda #2
  rts

; ---------------------------------------------------------------------
; SNTP (UDP, ntp.nict.jp:123)
sntp:
  lda #C_SERVER_SET_PROTOCOL
  sta TXBUF+1
  lda #2                   ; UDP
  sta TXBUF+2
  ldx #3
  jsr tx_send
  jcs @f
  lda #C_SERVER_SET_SETTINGS
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  lda #123
  sta TXBUF+3
  lda #NTP_LEN
  sta TXBUF+4
  ldx #0
: lda ntp_host,x
  sta TXBUF+5,x
  inx
  cpx #NTP_LEN
  bne :-
  ldx #5+NTP_LEN
  jsr tx_send
  bcs @f
  lda #C_SERVER_CONNECT
  jsr tx_cmd1
  bcs @f
  lda #C_SERVER_SEND_MESSAGE
  sta TXBUF+1
  lda #0
  ldx #47
: sta TXBUF+3,x
  dex
  bpl :-
  lda #$1B                 ; LI 0, 버전 3, 클라이언트
  sta TXBUF+2
  ldx #50
  jsr tx_send
  bcs @f
  lda #<180
  ldx #>180
  jsr set_tmo
  lda #R_MESSAGE_FROM_SERVER
  jsr rx_wait
  bcs @off
  lda RXBUF
  cmp #49                  ; 명령 1 + 48바이트
  bcc :+
  lda RXBUF+2+43
  sta nt
  lda RXBUF+2+42
  sta nt+1
  lda RXBUF+2+41
  sta nt+2
  lda RXBUF+2+40
  sta nt+3
  jsr rx_ack
  jsr set_clock
  jmp @off
: jsr rx_ack
@off:
  lda #C_SERVER_DISCONNECT
  jsr tx_cmd1
@f:
  rts

; nt = 1900년부터의 초(NTP) → 일본 시각으로 day_m, day_d, hour, min, secs, year
set_clock:
  lda nt+3
  pha                      ; 위 비트 0 이면 2036년 이후(다음 시대)
  ; +9시간
  clc
  lda nt
  adc #<32400
  sta nt
  lda nt+1
  adc #>32400
  sta nt+1
  lda nt+2
  adc #0
  sta nt+2
  lda nt+3
  adc #0
  sta nt+3
  ; nt / 86400 → nt(날 수), nr(나머지 초)
  lda #0
  sta nr
  sta nr+1
  sta nr+2
  ldx #32
@div:
  asl nt
  rol nt+1
  rol nt+2
  rol nt+3
  rol nr
  rol nr+1
  rol nr+2
  lda nr
  sec
  sbc #<86400
  tay
  lda nr+1
  sbc #>86400
  sta tmp
  lda nr+2
  sbc #^86400
  bcc :+
  sta nr+2
  lda tmp
  sta nr+1
  sty nr
  inc nt
: dex
  bne @div
  pla
  bmi @era0
  ; 2^32초 = 49710일 + 23296초
  clc
  lda nr
  adc #<23296
  sta nr
  lda nr+1
  adc #>23296
  sta nr+1
  lda nr+2
  adc #0
  sta nr+2
  jsr rem_wrap
  clc
  lda nt
  adc #<49710
  sta nt
  lda nt+1
  adc #>49710
  sta nt+1
@era0:
  ; 2000-01-01 부터의 날 수 = 날 수 - 36524
  sec
  lda nt
  sbc #<36524
  sta nt
  lda nt+1
  sbc #>36524
  sta nt+1
  bcs :+
  rts                      ; 2000년 전: 이상한 값
: ; 해
  lda #0
  sta year
@yl:
  lda year
  and #3
  bne :+
  lda #<366
  ldx #>366
  bne :++
: lda #<365
  ldx #>365
: sta tmp
  stx tmp+1
  lda nt+1
  cmp tmp+1
  bcc @ydone
  bne :+
  lda nt
  cmp tmp
  bcc @ydone
: sec
  lda nt
  sbc tmp
  sta nt
  lda nt+1
  sbc tmp+1
  sta nt+1
  inc year
  jmp @yl
@ydone:
  ; 달
  ldx #0
@ml:
  lda mdays,x
  cpx #1
  bne :+
  lda year
  and #3
  bne :+
  lda #29
  bne :++
: lda mdays,x
: sta tmp
  lda nt+1
  bne :+
  lda nt
  cmp tmp
  bcc @mdone
: sec
  lda nt
  sbc tmp
  sta nt
  lda nt+1
  sbc #0
  sta nt+1
  inx
  jmp @ml
@mdone:
  inx
  stx day_m
  ldx nt
  inx
  stx day_d
  ; 시·분·초
  ldx #0
@h:
  lda nr
  sec
  sbc #<3600
  tay
  lda nr+1
  sbc #>3600
  sta tmp
  lda nr+2
  sbc #0
  bcc @hdone
  sta nr+2
  lda tmp
  sta nr+1
  sty nr
  inx
  jmp @h
@hdone:
  stx hour
  ldx #0
@m:
  lda nr
  sec
  sbc #60
  tay
  lda nr+1
  sbc #0
  bcc @mdone2
  sta nr+1
  sty nr
  inx
  jmp @m
@mdone2:
  stx min
  lda nr
  sta secs
  lda #0
  sta frames
  lda #1
  sta clock_ok
  jsr build_time
  lda upd
  ora #1
  sta upd
  rts

rem_wrap:                  ; nr >= 86400 이면 빼고 날 +1
  lda nr
  sec
  sbc #<86400
  tay
  lda nr+1
  sbc #>86400
  sta tmp
  lda nr+2
  sbc #^86400
  bcc :+
  sta nr+2
  lda tmp
  sta nr+1
  sty nr
  inc nt
  bne :+
  inc nt+1
: rts

; ---------------------------------------------------------------------
; manifest 받아서 todo 만들기. 실패 C = 1
mf_name: .byte "manifest.bin", 0
fetch_manifest:
  lda #0
  sta ntodo
  lda #<mf_name
  sta src
  lda #>mf_name
  sta src+1
  lda #1
  jsr download
  jcs @f
  lda #1
  jsr file_open
  jcs @f
  lda #32
  jsr file_read
  jcs @fc
  cmp #32
  jne @bad
  lda RXBUF+3
  cmp #'F'
  bne @bad
  lda RXBUF+4
  cmp #'C'
  bne @bad
  lda RXBUF+5
  cmp #'M'
  bne @bad
  lda RXBUF+6
  cmp #'F'
  bne @bad
  lda RXBUF+7
  cmp #1
  bne @bad
  lda RXBUF+3+5
  sta nleft
  lda RXBUF+3+10
  sta issue_lo
  lda RXBUF+3+11
  sta issue_hi
  ldx #3                   ; items_crc
: lda RXBUF+3+16,x
  sta mcrc,x
  dex
  bpl :-
  jsr rx_ack
  jsr crc_init
@items:
  lda nleft
  beq @check
  lda #32
  jsr file_read
  bcs @fc
  cmp #32
  bne @bad
  ldy #0
: lda RXBUF+3,y
  sta item,y
  jsr crc_byte
  iny
  cpy #32
  bne :-
  jsr rx_ack
  jsr consider_item
  dec nleft
  jmp @items
@check:
  jsr file_close
  ; CRC 비교
  lda #<mcrc
  sta nptr
  lda #>mcrc
  sta nptr+1
  ldy #0
  jsr crc_cmp
  bne @f
  clc
  rts
@bad:
  jsr rx_ack
@fc:
  jsr file_close
@f:
  sec
  rts

; item 하나: 필요하면 todo 에 넣기
consider_item:
  lda item+1               ; 이 판의 언어만(0 = 日本語, 1 = 한국어)
  cmp #LANG_ID
  bne @no
  lda item+0
  cmp #1
  beq @page
  cmp #6
  beq @special
@no:
  rts
@page:
  lda item+3
  cmp #>680
  bne @no
  lda item+2
  sec
  sbc #<680
  cmp #4
  bcs @no
  sta nslot
  jmp @cmp
@special:
  ; id = 월×100+일 이 오늘인지
  jsr today_mmdd           ; tmp = 오늘
  lda item+2
  cmp tmp
  bne @no
  lda item+3
  cmp tmp+1
  bne @no
  lda item+16+3            ; 이름 "p680ja1224.pg" 의 4번째 글자
  cmp #'0'
  beq :+
  cmp #'3'
  bne @no
  lda #5
  bne :++
: lda #4
: sta nslot
@cmp:
  ldx nslot
  jsr idx_of
  lda idx+I_VALID,y
  beq @add
  ldx #0
: lda idx+I_REV,y
  cmp item+4,x
  bne @add
  iny
  inx
  cpx #4
  bne :-
  lda nslot
  cmp #4
  bcc @no                  ; 680~683 같은 rev
  ldx nslot
  jsr idx_of
  lda idx+I_MMDD,y
  cmp item+2
  bne @add
  lda idx+I_MMDD+1,y
  cmp item+3
  beq @no
@add:
  lda ntodo
  cmp #TODO_MAX
  bcs @no2
  ; todo 자리 = ntodo × 28 → nptr
  asl
  asl
  sta tmp                  ; ×4
  asl
  asl
  asl                      ; ×32
  sec
  sbc tmp                  ; ×28
  clc
  adc #<todo
  sta nptr
  lda #>todo
  adc #0
  sta nptr+1
  ldy #0
  lda nslot
  sta (nptr),y             ; +0 슬롯
  ldx #4
: iny
  lda item,x               ; +1..4 rev
  sta (nptr),y
  inx
  cpx #8
  bne :-
  ldx #12
: iny
  lda item,x               ; +5..8 crc
  sta (nptr),y
  inx
  cpx #16
  bne :-
  iny
  lda item+8               ; +9,10 크기
  sta (nptr),y
  iny
  lda item+9
  sta (nptr),y
  ldx #16
: iny
  lda item,x               ; +11..26 이름
  sta (nptr),y
  inx
  cpx #32
  bne :-
  inc ntodo
@no2:
  rts

; 오늘 → tmp(16비트) = 월×100+일
.segment "CODE"
today_mmdd:
  lda #0
  sta tmp+1
  ldx day_m
  lda #0
: dex
  bmi :+
  clc
  adc #100
  bcc :-
  inc tmp+1
  jmp :-
: clc
  adc day_d
  bcc :+
  inc tmp+1
: sta tmp
  rts

; todo 받기
.segment "MODN"
fetch_todo:
  lda #0
  sta nleft
@loop:
  lda nleft
  cmp ntodo
  bne :+
  jmp save_idx
: ; X = 자리
  asl
  asl
  sta tmp
  asl
  asl
  asl
  sec
  sbc tmp
  sta ntofs                ; todo 자리
  tax
  lda todo,x
  sta nslot
  ; 파일 번호: 지금 쓰는 것과 다른 쪽
  ldx nslot
  jsr idx_of
  sty nofs
  lda nslot
  asl
  clc
  adc #2
  sta nt+2                 ; 첫 후보
  lda idx+I_VALID,y
  beq :+
  lda idx+I_FID,y
  cmp nt+2
  bne :+
  inc nt+2
: ; 이름 주소 → src
  lda ntofs
  clc
  adc #<(todo+11)
  sta src
  lda #>(todo+11)
  adc #0
  sta src+1
  lda nt+2
  jsr download
  jcs @f
  lda nt+2
  jsr file_open
  jcs @f
  lda nt+2
  sec
  sbc #2
  jsr map_ram
  ldx ntofs
  lda todo+9,x
  sta nrem
  lda todo+10,x
  sta nrem+1
  lda #<$8000
  sta nptr
  lda #>$8000
  sta nptr+1
  jsr file_read_all
  php
  jsr file_close
  plp
  bcs @f
  lda ntofs
  clc
  adc #<(todo+5)
  sta nptr
  lda #>(todo+5)
  adc #0
  sta nptr+1
  ldy #0
  jsr crc_cmp
  bne @f
  ; 색인 고치기
  ldy nofs
  lda #1
  sta idx+I_VALID,y
  lda nt+2
  sta idx+I_FID,y
  ldx ntofs
  lda todo+1,x
  sta idx+I_REV,y
  lda todo+2,x
  sta idx+I_REV+1,y
  lda todo+3,x
  sta idx+I_REV+2,y
  lda todo+4,x
  sta idx+I_REV+3,y
  lda todo+5,x
  sta idx+I_CRC,y
  lda todo+6,x
  sta idx+I_CRC+1,y
  lda todo+7,x
  sta idx+I_CRC+2,y
  lda todo+8,x
  sta idx+I_CRC+3,y
  lda todo+9,x
  sta idx+I_SIZE,y
  lda todo+10,x
  sta idx+I_SIZE+1,y
  jsr today_mmdd
  ldy nofs
  lda tmp
  sta idx+I_MMDD,y
  lda tmp+1
  sta idx+I_MMDD+1,y
  ldx nslot
  lda bit_tab,x
  ora nchanged
  sta nchanged
  inc nleft
  jmp @loop
@f:
  jsr save_idx             ; 그때까지 받은 것은 남김
  sec
  rts
.segment "CODE"
bit_tab: .byte 1,2,4,8,16,32,64,128

.segment "MODN"
save_idx:
  lda nchanged
  beq @end
  lda #0
  jsr file_open
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  lda #C_FILE_WRITE
  sta TXBUF+1
  ldx #0
: lda idx,x
  sta TXBUF+2,x
  inx
  cpx #NSLOT*IDXSZ
  bne :-
  ldx #2+NSLOT*IDXSZ
  jsr tx_send
  jsr file_close
@end:
  clc
  rts

; ---------------------------------------------------------------------
; 페이지 pidx 의 본문이 받은 것(PRG-RAM)에 있으면 그 뱅크를 $8000 에 놓고 C = 1
;  680·683 은 오늘 날짜의 기념일 판이 있으면 그것
.segment "CODE"
ram_page:
  ldx pidx
  lda t_no_hi,x
  cmp #>680
  bne @no
  lda t_no_lo,x
  sec
  sbc #<680
  cmp #4
  bcs @no
  sta nslot
  ; 기념일 판
  cmp #0
  beq @sp
  cmp #3
  bne @plain
  lda #5
  bne :+
@sp:
  lda #4
: tax
  jsr idx_of
  lda idx+I_VALID,y
  beq @plain
  sty nofs
  jsr today_mmdd
  ldy nofs
  lda idx+I_MMDD,y
  cmp tmp
  bne @plain
  lda idx+I_MMDD+1,y
  cmp tmp+1
  bne @plain
  jmp @use
@plain:
  ldx nslot
  jsr idx_of
  lda idx+I_VALID,y
  beq @no
@use:
  lda idx+I_FID,y
  sec
  sbc #2
  jsr map_ram
  sec
  rts
@no:
  clc
  rts

; 보고 있는 페이지가 이번에 바뀐 슬롯을 쓰는지 (Z = 0 이면 바뀜)
cur_changed:
  lda pidx                 ; 660·661: 오늘 곡이 바뀜 / 661 제목을 못 읽었음
  cmp #MUS_IDX
  bne :+
  lda sg_chg
  rts
: cmp #SL_IDX
  bne :+
  lda sg_chg
  ora sg_tpend
  rts
:
.if TRAFFIC
  lda pidx
  cmp #TR_IDX
  bne :+
  lda tr_chg
  rts
:
.endif
  lda pidx
  cmp #WX_IDX
  bne :+
  lda nchanged
  and #64
  rts
: lda pidx
  cmp #QK_IDX
  bne :+
  lda nchanged
  and #128
  rts
: ldx pidx
  lda t_no_hi,x
  cmp #>680
  bne @no
  lda t_no_lo,x
  sec
  sbc #<680
  cmp #4
  bcs @no
  tax
  lda bit_tab,x
  cpx #0
  bne :+
  ora #16
: cpx #3
  bne :+
  ora #32
: and nchanged
  rts
@no:
  lda #0
  rts

; ---------------------------------------------------------------------
; 받기 한 번 + 알림·전파 아이콘·다시 시도 (manual: A = 1 이면 SELECT 로 부른 것)
do_sync:
  bit nest                 ; 받는 도중의 SELECT 등은 무시
  bpl :+
  rts
: sta tmp+1
  pha
  lda #2                   ; 받는 중
  sta sig
  lda #0
  jsr show_note
  lda #0
  sta note_t
  lda prg_lo               ; 끼어든 조작이 쓸 $8000 (지금 페이지)
  sta main_lo
  lda prg_hi
  sta main_hi
  inc in_sync
  FAR net_sync
  sta ncount
  lda #0
  sta in_sync
  FAR net_after            ; 받는 동안 미룬 저장·다시 그리기
  pla
  sta tmp+1
  lda ncount
  cmp #2
  beq @err
  lda #0
  sta sig
  sta backoff
  sta retry_s
  sta retry_s+1
  lda ncount
  bne @latest
  ; 새 내용: 보고 있는 페이지가 바뀌었으면 SELECT 면 바로 다시 그리기, 자동이면 「更新あり」
  jsr cur_changed
  beq @done_new
  lda tmp+1
  bne @reload
  lda #1
  sta upd_note
  lda #5                   ; 更新あり (계속 표시)
  jsr show_note
  lda #0
  sta note_t
  rts
@reload:
  lda #0
  sta upd_note
  jsr load_page
@done_new:
  lda #1                   ; 受信完了
  bne @note2
@latest:
  lda tmp+1
  beq :+                   ; 자동이면 조용히
  lda #4                   ; 最新です
  bne @note2
: lda upd_note
  beq :+
  lda #5
  jsr show_note
  lda #0
  sta note_t
  rts
: lda #$FF
  jmp show_note
@note2:
  jsr show_note
  lda #120
  sta note_t
  lda #$FF
  sta note_next
  rts
@err:
  lda #1
  sta sig
  lda #3                   ; 通信エラー
  jsr show_note
  lda #150
  sta note_t
  lda #$FF
  sta note_next
  ldx backoff
  lda retry_tab_lo,x
  sta retry_s
  lda retry_tab_hi,x
  sta retry_s+1
  cpx #3
  bcs :+
  inc backoff
: rts

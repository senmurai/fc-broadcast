; =====================================================================
;  받은 곡(きょうの曲)을 저장해 두고 듣기  (main.s 에서 .include)
;   서버: dist/music/today.bin(오늘의 곡 번호) + dist/music/mXXXX.sg (scripts/build/music.mjs)
;   - 받기마다 today.bin 을 보고 아직 없는 곡이면 ESP 플래시 SAVE 경로(0)의 빈 번호에 받아 둠(곡 데이터 CRC 확인)
;   - 시스템 우선: ESP 남은 공간이 SG_RESERVE 보다 적거나 SG_MAX 곡이 차면 저장하지 않음(660·661 에 안내)
;   - 지우는 것은 사용자만(661 에서 ←→ 「けす？」 → A). 자동으로 지우지 않음
;   - 들을 때는 곡 데이터를 PRG-RAM 뱅크 SG_RAM 의 $8000 에 읽고, NMI 가 엔진을 돌릴 때만 그 뱅크를 $8000 에 놓음(music.s)
;  PRG-RAM 뱅크 SG_RAM(16K): $8000~$9FFF 곡 데이터 / $A000 곡 표 / $A100~ 661 쪽 제목 8개 / $B800 오늘 곡 제목 / $BC00 듣는 곡 제목
; =====================================================================

SG_RAM   = 15
SG_PATH  = 0               ; ESP FILE_PATHS::SAVE
SG_MAX   = 30              ; 저장 곡 수 상한(바꿔도 됨, 표는 64까지)
SG_RES   = $09             ; 남은 공간 ≥ $090000(약 576KB)일 때만 저장 (시스템용 여유 512KB + 곡)
TD_FID   = 31              ; USER 경로: today.bin
SG_TAB   = $A000           ; 곡마다 8바이트: 파일 번호, 곡 번호(2), 플래그, 제목 길이(2), 데이터 길이(2)
SG_TT    = $A100           ; 661 한 쪽(8줄) 제목 — 줄마다 482바이트
SG_TTD   = $B800           ; 오늘 곡 제목
SG_TPL   = $BC00           ; 듣고 있는 곡 제목
SG_IDS   = $B600           ; 찾기용 임시(파일 번호 목록)
SG_TTL   = 482             ; 제목 조각 최대(1 + 30열 × 16)

C_FILE_DELETE   = 43
C_FILE_GET_LIST = 49
R_FILE_DELETE   = 20
R_FILE_LIST     = 21

.segment "WRAM"
fpath:    .res 1           ; ESP 파일 경로(보통 2 = USER, 곡은 0 = SAVE). net.s download·file_open 이 씀
sg_n:     .res 1           ; 저장한 곡 수
sg_scan:  .res 1           ; 1 = 켠 뒤 목록을 읽었음
sg_today: .res 1           ; 오늘 곡의 표 번호($FF 없음)
sg_play:  .res 1           ; 듣고 있는 곡의 표 번호($FF 내장곡·정지)
sg_ld:    .res 1           ; $8000 에 읽어 둔 곡의 파일 번호($FF 없음)
sg_warn:  .res 1           ; 1 = 꽉 참, 2 = 공간 부족 (오늘 곡을 저장 못 함)
sg_idx:   .res 1           ; 661 목록 위치
sg_top:   .res 1
sg_del:   .res 1           ; 661 「けす？」 줄($FF 없음)
sg_tpend: .res 1           ; 661 제목을 못 읽음(받는 중) → 받기 뒤 다시 그림
sg_pend:  .res 1           ; 받는 중이라 못 튼 곡(표 번호+1)
sg_t:     .res 4
sg_x:     .res 1
sg_skip:  .res 2           ; 사용자가 지운 오늘 곡 번호(다시 받지 않음, 끄면 잊음)
sg_chg:   .res 1           ; 이번 받기에서 오늘 곡·저장 목록이 바뀜(660·661 다시 그리기)
sg_nbuf:  .res 15          ; "music/mXXXX.sg"

; ---------------------------------------------------------------------
.segment "MODN"
td_name:  .byte "music/today.bin", 0
sg_name:  .byte "music/m0000.sg", 0     ; (RAM 으로 복사해 고침)
sg_hex:   .byte "0123456789ABCDEF"

sg_init:                   ; 켤 때
  lda #2
  sta fpath
  lda #$FF
  sta sg_today
  sta sg_play
  sta sg_ld
  sta sg_del
  lda #0
  sta sg_n
  sta sg_scan
  sta sg_warn
  sta sg_skip
  sta sg_skip+1
  sta sg_tpend
  sta sg_pend
  rts

; 표 X 의 주소 → gp (뱅크 SG_RAM 이 $8000 에 있을 때)
sg_ent:
  txa
  asl
  asl
  asl
  sta gp
  lda #>SG_TAB
  sta gp+1
  rts

; 받기 때마다 (net.s): 처음이면 저장한 곡 목록 읽기 → 오늘 곡 확인·받기
sg_sync:
  lda #0
  sta sg_chg
  lda #SG_RAM
  jsr map_ram
  lda sg_scan
  bne :+
  jsr sg_scan_all
  bcs @x
  lda #1
  sta sg_scan
: jsr sg_today_chk
@x:
  lda #2
  sta fpath
  rts

; SAVE 경로의 파일 목록 → 머리를 읽어 표 만들기
sg_scan_all:
  lda #C_FILE_GET_LIST
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  lda #SG_PATH
  sta TXBUF+3
  ldx #4
  jsr tx_send
  bcs @f
  lda #<120
  ldx #>120
  jsr set_tmo
  lda #R_FILE_LIST
  jsr rx_wait
  bcs @f
  ldx RXBUF+2              ; 개수
  cpx #65
  bcc :+
  ldx #64
: stx sg_t
  ldy #0
: cpy sg_t
  beq :+
  lda RXBUF+3,y
  sta SG_IDS,y
  iny
  bne :-
: jsr rx_ack
  lda #0
  sta sg_n
  sta sg_t+1
@one:
  ldy sg_t+1
  cpy sg_t
  beq @ok
  lda SG_IDS,y
  jsr sg_head              ; 머리 읽기 → 맞으면 표에 넣음
  inc sg_t+1
  lda sg_n
  cmp #SG_MAX
  bcc @one
@ok:
  clc
  rts
@f:
  sec
  rts

; 파일 A 의 머리 16바이트를 읽어 맞으면 표 끝에 넣음 (C = 0 넣음). 제목 조각은 sg_t+2 = 1 이면 SG_TTD 에도
sg_head:
  sta sg_t+3
  lda #SG_PATH
  sta fpath
  lda sg_t+3
  jsr file_open
  bcs @f
  lda #16
  jsr file_read
  bcs @fc
  cmp #16
  bne @bad
  lda RXBUF+3
  cmp #'F'
  bne @bad
  lda RXBUF+3+2
  cmp #'S'
  bne @bad
  ldx sg_n
  jsr sg_ent
  ldy #0
  lda sg_t+3
  sta (gp),y
  iny
  lda RXBUF+3+6
  sta (gp),y
  iny
  lda RXBUF+3+7
  sta (gp),y
  iny
  lda RXBUF+3+5
  sta (gp),y
  iny
  lda RXBUF+3+12
  sta (gp),y
  iny
  lda RXBUF+3+13
  sta (gp),y
  iny
  lda RXBUF+3+14
  sta (gp),y
  iny
  lda RXBUF+3+15
  sta (gp),y
  jsr rx_ack
  jsr file_close
  inc sg_n
  lda #2
  sta fpath
  clc
  rts
@bad:
  jsr rx_ack
@fc:
  jsr file_close
@f:
  lda #2
  sta fpath
  sec
  rts

; 곡 번호(sg_t, sg_t+1)를 표에서 찾기 → X (C = 1 있음)
sg_find:
  ldx #0
: cpx sg_n
  beq @no
  jsr sg_ent
  ldy #1
  lda (gp),y
  cmp sg_t
  bne @n
  iny
  lda (gp),y
  cmp sg_t+1
  beq @yes
@n:
  inx
  bne :-
@no:
  clc
  rts
@yes:
  sec
  rts

; 오늘 곡: today.bin → 표에 있으면 그것, 없으면(자리·공간이 있으면) 받아서 저장
sg_today_chk:
  lda #2
  sta fpath
  lda #<td_name
  sta src
  lda #>td_name
  sta src+1
  lda #TD_FID
  jsr download
  jcs @x
  lda #TD_FID
  jsr file_open
  jcs @x
  lda #14
  jsr file_read
  bcs @fc
  cmp #14
  bne @bad
  lda RXBUF+3
  cmp #'F'
  bne @bad
  lda RXBUF+3+6
  sta sg_t
  lda RXBUF+3+7
  sta sg_t+1
  jsr rx_ack
  jsr file_close
  lda sg_t
  ora sg_t+1
  beq @x                   ; 오늘 곡 없음
  jsr sg_find
  bcc @new
  cpx sg_today
  beq @x
  stx sg_today
  inc sg_chg
  jmp sg_ttd_load          ; 제목 다시
@new:
  lda sg_today             ; 오늘 곡이 바뀌었는데 아직 없음 → 「きょうの曲はまだ」
  cmp #$FF
  beq :+
  lda #$FF
  sta sg_today
  inc sg_chg
: lda sg_t                 ; 오늘 곡을 사용자가 지웠으면 다시 받지 않음(켜 있는 동안)
  cmp sg_skip
  bne :+
  lda sg_t+1
  cmp sg_skip+1
  beq @x
: lda #0
  sta sg_warn
  lda sg_n
  cmp #SG_MAX
  bcc :+
  lda #1                   ; 꽉 참
  sta sg_warn
  inc sg_chg
  rts
: jsr sg_space
  bcc :+
  lda #2                   ; 공간 부족
  sta sg_warn
  rts
: jmp sg_get
@bad:
  jsr rx_ack
@fc:
  jsr file_close
@x:
  rts

; ESP 남은 공간이 충분하면 C = 0
sg_space:
  lda #C_FILE_GET_FS_INFO
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  bcs @no
  lda #<120
  ldx #>120
  jsr set_tmo
  lda #R_FILE_FS_INFO
  jsr rx_wait
  bcs @no
  lda RXBUF
  cmp #27
  bcc @bad
  lda RXBUF+10             ; 남은 공간(8바이트, 큰 쪽부터)
  ora RXBUF+11
  ora RXBUF+12
  ora RXBUF+13
  ora RXBUF+14
  bne @ok
  lda RXBUF+15
  cmp #SG_RES
  bcc @bad
@ok:
  jsr rx_ack
  clc
  rts
@bad:
  jsr rx_ack
@no:
  sec
  rts

; 오늘 곡(sg_t = 곡 번호) 받기 → 빈 파일 번호에 저장, CRC 확인, 표에 넣기
sg_get:
  ldy #0                   ; 이름 "music/mXXXX.sg"
: lda sg_name,y
  sta sg_nbuf,y
  iny
  cpy #15
  bne :-
  lda sg_t+1
  lsr
  lsr
  lsr
  lsr
  tax
  lda sg_hex,x
  sta sg_nbuf+7
  lda sg_t+1
  and #$0F
  tax
  lda sg_hex,x
  sta sg_nbuf+8
  lda sg_t
  lsr
  lsr
  lsr
  lsr
  tax
  lda sg_hex,x
  sta sg_nbuf+9
  lda sg_t
  and #$0F
  tax
  lda sg_hex,x
  sta sg_nbuf+10
  ; 빈 파일 번호: 표에 없는 가장 작은 번호
  lda #0
  sta sg_t+2
@try:
  ldx #0
: cpx sg_n
  beq @free
  jsr sg_ent
  ldy #0
  lda (gp),y
  cmp sg_t+2
  beq @used
  inx
  bne :-
@used:
  inc sg_t+2
  bne @try
@free:
  lda #<sg_nbuf
  sta src
  lda #>sg_nbuf
  sta src+1
  lda #SG_PATH
  sta fpath
  lda sg_t+2
  jsr download
  bcs @f
  ; 확인: 머리 → 표 끝에 임시로, 몸 전체 CRC
  lda sg_t+2
  jsr sg_head
  bcs @del
  ldx sg_n
  dex
  jsr sg_ent               ; 곡 번호가 맞는지
  ldy #1
  lda (gp),y
  cmp sg_t
  bne @undo
  iny
  lda (gp),y
  cmp sg_t+1
  bne @undo
  ldx sg_n
  dex
  jsr sg_verify
  bcs @undo
  ldx sg_n
  dex
  stx sg_today
  inc sg_chg
  jmp sg_ttd_load
@undo:
  dec sg_n
@del:
  lda sg_t+2
  jsr sg_rm
@f:
  lda #2
  sta fpath
  rts

; 표 X 의 파일 전체 CRC 확인 (C = 0 맞음)
sg_verify:
  jsr sg_ent
  lda #SG_PATH
  sta fpath
  ldy #0
  lda (gp),y
  jsr file_open
  bcs @f
  jsr sg_bodylen           ; nrem = 제목 + 데이터
  lda #16
  jsr sg_seek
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
  bcs @fc
  beq @short
  sta ncount
  ldy #0
: lda RXBUF+3,y
  jsr crc_byte
  iny
  cpy ncount
  bne :-
  jsr rx_ack
  sec
  lda nrem
  sbc ncount
  sta nrem
  bcs @loop
  dec nrem+1
  jmp @loop
@short:
  jsr rx_ack
@fc:
  jsr file_close
@f:
  lda #2
  sta fpath
  sec
  rts
@done:
  jsr file_close
  ; 머리 CRC 다시 읽기
  ldy #0
  lda (gp),y
  jsr file_open
  bcs @f
  lda #12
  jsr file_read
  bcs @fc
  ldx #0
: lda crc,x
  eor #$FF
  cmp RXBUF+3+8,x
  bne @bad
  inx
  cpx #4
  bne :-
  jsr rx_ack
  jsr file_close
  lda #2
  sta fpath
  clc
  rts
@bad:
  jsr rx_ack
  jmp @fc

; gp 의 표 칸 → nrem = 제목 길이 + 데이터 길이
sg_bodylen:
  ldy #4
  lda (gp),y
  ldy #6
  clc
  adc (gp),y
  sta nrem
  ldy #5
  lda (gp),y
  ldy #7
  adc (gp),y
  sta nrem+1
  rts

; 열린 파일의 읽기 위치를 A(+ sg_t+3 위 바이트 없음) 로
sg_seek:
  sta TXBUF+2
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  ldx #3
  jmp tx_send
sg_seek16:                 ; A = 아래, X = 위
  sta TXBUF+2
  stx TXBUF+3
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  ldx #4
  jmp tx_send

; 파일 A 지우기 (SAVE 경로)
sg_rm:
  sta TXBUF+4
  lda #C_FILE_DELETE
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  lda #SG_PATH
  sta TXBUF+3
  ldx #5
  jsr tx_send
  bcs :+
  lda #<120
  ldx #>120
  jsr set_tmo
  lda #R_FILE_DELETE
  jsr rx_wait
  bcs :+
  jsr rx_ack
: lda #2
  sta fpath
  rts

; 표 X 의 제목 조각 → (sg_t+2, sg_t+3) 주소로 읽기. C = 1 실패(받는 중 등)
sg_title:
  bit nest                 ; 받는 도중: fpath 를 건드리지 않고 실패
  bpl :+
  sec
  rts
: jsr sg_ent
  lda #SG_PATH
  sta fpath
  ldy #0
  lda (gp),y
  jsr file_open
  bcs @f
  lda #16
  jsr sg_seek
  bcs @f
  ldy #4
  lda (gp),y
  sta nrem
  ldy #5
  lda (gp),y
  sta nrem+1
  lda nrem+1               ; 482 넘으면 자름
  cmp #>SG_TTL
  bcc :+
  lda #<SG_TTL
  sta nrem
  lda #>SG_TTL
  sta nrem+1
: lda sg_t+2
  sta nptr
  lda sg_t+3
  sta nptr+1
  jsr file_read_all
  php
  jsr file_close
  plp
  lda #2
  sta fpath
  rts
@f:
  lda #2
  sta fpath
  sec
  rts

; 오늘 곡 제목 → SG_TTD
sg_ttd_load:
  ldx sg_today
  cpx #$FF
  beq :+
  lda #<SG_TTD
  sta sg_t+2
  lda #>SG_TTD
  sta sg_t+3
  jsr sg_title
  bcc :+
  lda #0                   ; 못 읽으면 빈 제목
  sta SG_TTD
: rts

; 표 X 의 곡을 $8000 에 읽고 틀기 (C = 1 실패: 받는 중 등 → 부른 쪽이 sg_pend 에 남김)
sg_play_x:
  bit nest                 ; 받는 도중(끼어든 조작)에는 ESP 를 못 씀 → C = 1 (sg_pend 로 끝나고 틂)
  bpl :+
  sec
  rts
: stx sg_x
  lda #SG_RAM
  jsr map_ram
  ldx sg_x
  jsr sg_ent
  ldy #0                   ; 이미 읽어 둔 곡이면 바로
  lda (gp),y
  cmp sg_ld
  beq @go
  jsr mus_stop_any
  lda #$FF
  sta sg_ld
  lda #SG_PATH
  sta fpath
  ldy #0
  lda (gp),y
  jsr file_open
  jcs @f
  ldy #4                   ; 읽기 위치 = 16 + 제목 길이
  lda (gp),y
  clc
  adc #16
  pha
  iny
  lda (gp),y
  adc #0
  tax
  pla
  jsr sg_seek16
  bcs @fc
  ldy #6
  lda (gp),y
  sta nrem
  iny
  lda (gp),y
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
  lda #<SG_TPL             ; 제목도 (못 읽어도 곡은 틂)
  sta sg_t+2
  lda #>SG_TPL
  sta sg_t+3
  ldx sg_x
  jsr sg_title
  bcc :+
  lda #0
  sta SG_TPL
: ldx sg_x
  jsr sg_ent
  ldy #0
  lda (gp),y
  sta sg_ld
@go:
  lda #2
  sta fpath
  lda sg_x
  sta sg_play
  FAR mus_play_ext         ; (뱅크 SG_RAM 이 $8000 에 있는 채로)
  jsr map_rom_cur
  lda #0
  sta sg_pend
  clc
  rts
@fc:
  jsr file_close
@f:
  lda #2
  sta fpath
  jsr map_rom_cur
  sec
  rts

mus_stop_any:
  lda mus_on
  beq :+
  FAR mus_stop_m
: rts

; ---------------------------------------------------------------------
.segment "MODX"
; 지금 나오는 곡 → A = 0(정지) 또는 곡 코드+1 (코드: 내장곡 번호, 받은 곡은 $80 | 표 번호)
mus_code:
  lda mus_on
  beq @x
  lda mus_ext
  beq :+
  lda sg_play
  ora #$80
  clc
  adc #1
  rts
: lda mus_song
  clc
  adc #1
@x:
  rts

; mus_code 값으로 다시 틀기 (받은 곡은 데이터가 남아 있으면 통신 없이)
mus_resume:
  beq @x
  sec
  sbc #1
  bmi :+
  jmp mus_play
: and #$7F
  tax
  FAR sg_play_x
@x:
  rts

; ---------------------------------------------------------------------
.segment "MODN"
; 661 한 쪽(sg_top 부터 8곡)의 제목 → SG_TT + i×482. C = 1 이면 못 읽음(받는 중)
sg_titles8:
  lda #SG_RAM
  jsr map_ram
  lda #0
  sta sg_t+1               ; 줄
  lda #<SG_TT
  sta sg_t+2
  lda #>SG_TT
  sta sg_t+3
@row:
  lda sg_t+1
  cmp #8
  beq @ok
  clc
  adc sg_top
  cmp sg_n
  bcs @ok
  tax
  lda sg_t+2
  pha
  lda sg_t+3
  pha
  jsr sg_title
  pla
  sta sg_t+3
  pla
  sta sg_t+2
  bcs @f
  lda sg_t+2
  clc
  adc #<SG_TTL
  sta sg_t+2
  lda sg_t+3
  adc #>SG_TTL
  sta sg_t+3
  inc sg_t+1
  bne @row
@ok:
  jsr map_rom_cur
  clc
  rts
@f:
  jsr map_rom_cur
  sec
  rts

; 표 X 의 곡 지우기 (C = 1 실패). 표를 앞으로 당기고 오늘·듣는 곡 번호도 맞춤
sg_del_x:
  bit nest                 ; 받는 도중엔 지우지 않음(「けす？」 그대로, 끝나고 다시 A)
  bpl :+
  sec
  rts
: stx sg_x
  lda #SG_RAM
  jsr map_ram
  ldx sg_x
  jsr sg_ent
  lda sg_x                 ; 오늘 곡을 지움 → 번호 기억
  cmp sg_today
  bne :+
  ldy #1
  lda (gp),y
  sta sg_skip
  iny
  lda (gp),y
  sta sg_skip+1
: ldy #0
  lda (gp),y
  sta sg_t
  cmp sg_ld                ; 읽어 둔 곡이면 끄고 비움
  bne :+
  lda mus_ext
  beq :+
  jsr mus_stop_any
: lda sg_t
  cmp sg_ld
  bne :+
  lda #$FF
  sta sg_ld
: lda sg_t
  jsr sg_rm
  ; 표 당기기: X+1.. → X..
  lda sg_x
  asl
  asl
  asl
  tay
@mv:
  lda SG_TAB+8,y
  sta SG_TAB,y
  iny
  cpy #<(SG_MAX*8)
  bne @mv
  dec sg_n
  lda sg_today
  jsr @fix
  sta sg_today
  lda sg_play
  jsr @fix
  sta sg_play
  lda #0
  sta sg_warn              ; 자리가 생김 → 다음 받기에서 오늘 곡을 다시 시도
  jsr map_rom_cur
  clc
  rts
@fix:                      ; A = 표 번호 → 지운 칸이면 $FF, 뒤면 하나 앞으로
  cmp #$FF
  beq :++
  cmp sg_x
  bne :+
  lda #$FF
  rts
: bcc :+
  sec
  sbc #1
: rts

; ---------------------------------------------------------------------
.segment "MODZ"
; A = 숫자(0~99) → 그 페이지의 숫자 조각 표(lo X, hi Y 의 시작 번호 sg_t+2)로 그리기는 각 페이지에서

; 660: 상태 줄, ♪ 자리, 오늘 곡 줄, 저장 곡 수 (load_page 안)
sg_660:
  lda #1
  sta tcol
  lda #4
  sta trow
  lda mus_on
  bne :+
  lda #1                   ; 파랑 「停止中」
  jsr set_color
  lda #<ph660_stop
  ldx #>ph660_stop
  jsr put_phrase
  jmp @rows
: lda #6
  jsr set_color
  lda mus_ext
  bne @ext
  lda #<ph660_s0           ; 「♪ 내장곡 이름」
  ldx #>ph660_s0
  jsr put_phrase
  ldx #0                   ; 목록 줄 앞 ♪ (흰색)
  jsr sg_note
  jmp @rows
@ext:
  lda #<ph660_note         ; 「♪ 받은 곡 이름」
  ldx #>ph660_note
  jsr put_phrase
  lda #SG_TC
  sta tcol
  lda #SG_RAM
  jsr map_ram
  lda #<SG_TPL
  ldx #>SG_TPL
  jsr put_phrase
  jsr map_rom_cur
  lda sg_play
  cmp sg_today
  bne @rows
  ldx #4                   ; 오늘 곡 줄 앞 ♪
  jsr sg_note
@rows:
  ; 오늘 곡 줄: 제목(흰) + 「きょう」(하늘) 또는 「きょうの曲はまだ」
  lda #7
  jsr set_color
  lda links+4
  clc
  adc #4
  sta tcol
  lda links+5
  sta trow
  lda sg_today
  cmp #$FF
  bne :+
  ldx #1
  jsr ph660x
  jmp @cnt
: lda #SG_RAM
  jsr map_ram
  lda #<SG_TTD
  ldx #>SG_TTD
  jsr put_phrase
  jsr map_rom_cur
  lda #5
  jsr set_color
  lda #SG_RC_KYO
  sta tcol
  ldx #0
  jsr ph660x
@cnt:
  ; 저장 곡 수: 「N曲」(하늘) 또는 「いっぱい」(노랑)
  lda links+9
  sta trow
  lda sg_n
  cmp #SG_MAX
  bcc :+
  lda #6
  jsr set_color
  lda #SG_RC_FULL
  sta tcol
  ldx #3
  jmp ph660x
: lda #5
  jsr set_color
  lda sg_n
  ldx #30-SG_W_KYOKU-1     ; 한 자리
  cmp #10
  bcc :+
  dex                      ; 두 자리
: stx tcol
  lda sg_n
  jsr sg_num660
  ldx #2
  jmp ph660x

; 링크 X/4 의 줄 앞(커서 + 2)에 흰 ♪
sg_note:
  lda links,x              ; (set_color 가 X 를 씀 → 자리 먼저)
  clc
  adc #2
  sta tcol
  lda links+1,x
  sta trow
  lda #7
  jsr set_color
  lda #<ph660_note
  ldx #>ph660_note
  jmp put_phrase

ph660x:                    ; X = ph660_x 번호
  lda ph660_x_lo,x
  pha
  lda ph660_x_hi,x
  tax
  pla
  jmp put_phrase

sg_num660:                 ; A = 0~99 (숫자 조각 4~13)
  ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: pha
  txa
  beq :+
  clc
  adc #4
  tax
  jsr ph660x
: pla
  clc
  adc #4
  tax
  jmp ph660x

; 660 에서 A (main.s): 0 = 내장곡, 1 = 오늘 곡 재생/정지, 2 = 661 (보통 링크 → C = 0)
sg_660a:
  lda sel
  cmp #2
  bne :+
  lda #0
  sta sg_idx
  sta sg_top
  lda #$FF
  sta sg_del
  clc
  rts
: cmp #1
  beq :+
  FAR mus_toggle
  sec
  rts
: ldx sg_today
  cpx #$FF
  beq @x
  jsr sg_toggle_x
@x:
  jsr load_page
  sec
  rts

; 표 X 곡 재생/정지 토글
sg_toggle_x:
  lda mus_on
  beq @play
  lda mus_ext
  beq @play
  cpx sg_play
  bne @play
  FAR mus_stop_m
  lda #$FF
  sta sg_play
  rts
@play:
  stx sg_x
  FAR sg_play_x
  bcc :+
  ldx sg_x                 ; 받는 중 → 끝나면 틂
  inx
  stx sg_pend
: rts

; ---------------------------------------------------------------------
; 661 保存した曲 (load_page 안)
sl_overlay:
  ; 수 「n/MAX」 (29열에서 끝나게)
  lda sg_n
  cmp #SG_MAX
  lda #5
  bcc :+
  lda #6
: jsr set_color
  lda #4
  sta trow
  lda sg_n                 ; 글자 수 = 자리 수 + 1 + 2
  ldx #29-4
  cmp #10
  bcc :+
  dex
: stx tcol
  lda sg_n
  jsr sl_num
  ldx #10                  ; /
  jsr ph661x
  lda #SG_MAX
  jsr sl_num
  ; 줄
  lda sg_n
  sec
  sbc sg_top
  cmp #9
  bcc :+
  lda #8
: sta nlinks
  lda sg_idx
  sec
  sbc sg_top
  sta sel
  lda #0
  sta sg_tpend
  FAR sg_titles8
  bcc :+
  lda #1
  sta sg_tpend
: lda #0
  sta sg_t+1
@row:
  lda sg_t+1
  cmp nlinks
  beq @rows_end
  asl
  asl
  tax
  lda links,x
  clc
  adc #4
  sta tcol
  lda links+1,x
  sta trow
  lda sg_tpend
  bne @mark
  lda #7
  jsr set_color
  lda #SG_RAM
  jsr map_ram
  ldx sg_t+1               ; 제목 = SG_TT + 줄 × 482
  lda #<SG_TT
  sta gq
  lda #>SG_TT
  sta gq+1
: dex
  bmi :+
  lda gq
  clc
  adc #<SG_TTL
  sta gq
  lda gq+1
  adc #>SG_TTL
  sta gq+1
  jmp :-
: lda gq
  ldx gq+1
  jsr put_phrase
  jsr map_rom_cur
@mark:
  lda sg_t+1               ; 듣는 중 ♪
  clc
  adc sg_top
  sta sg_t+3
  lda mus_on
  beq :+
  lda mus_ext
  beq :+
  lda sg_t+3
  cmp sg_play
  bne :+
  lda sg_t+1
  asl
  asl
  tax
  jsr sl_note
: lda sg_t+3               ; 「けす？」
  cmp sg_del
  bne :+
  jsr sl_delmark
: inc sg_t+1
  jmp @row
@rows_end:
  lda sg_n                 ; 없으면 「保存した曲はありません」
  bne :+
  lda #7
  jsr set_color
  lda #4
  sta tcol
  lda #6
  sta trow
  ldx #15
  jsr ph661x
: ; 안내 줄
  lda #4
  jsr set_color
  lda #1
  sta tcol
  lda #22
  sta trow
  ldx #12
  lda sg_del
  cmp #$FF
  beq :+
  ldx #13
: jsr ph661x
  ; ▲▼
  lda #5
  jsr set_color
  lda sg_top
  beq :+
  ldx #0
  lda #G_UP
  jsr tb_put
  jsr tb_end
  lda #4
  sta trow
  lda #30
  sta tcol
  jsr put_tbuf
: lda sg_top
  clc
  adc #8
  cmp sg_n
  bcs :+
  ldx #0
  lda #G_DOWN
  jsr tb_put
  jsr tb_end
  lda #22
  sta trow
  lda #30
  sta tcol
  jsr put_tbuf
: lda sg_n                 ; 꽉 참
  cmp #SG_MAX
  bcc :+
  lda #6
  jsr set_color
  lda #1
  sta tcol
  lda #24
  sta trow
  ldx #14
  jsr ph661x
: rts

sl_note:                   ; X = 링크×4
  lda links,x              ; (set_color 가 X 를 씀 → 자리 먼저)
  clc
  adc #2
  sta tcol
  lda links+1,x
  sta trow
  lda #7
  jsr set_color
  ldx #16
  jmp ph661x

sl_delmark:                ; 줄 sg_t+1 의 「けす？」(빨강)
  lda #2
  jsr set_color
  lda sg_t+1
  asl
  asl
  tax
  lda links+1,x
  sta trow
  lda #SL_RC_DEL
  sta tcol
  ldx #11
  jmp ph661x

ph661x:
  lda ph661_lo,x
  pha
  lda ph661_hi,x
  tax
  pla
  jmp put_phrase

sl_num:                    ; A = 0~99
  ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: pha
  txa
  beq :+
  tax
  jsr ph661x
: pla
  tax
  jmp ph661x

; 661 버튼
sl_input:
  lda sg_del               ; 「けす？」 중: A 지우기, 다른 버튼은 취소
  cmp #$FF
  beq @norm
  lda padnew
  and #BTN_A
  beq @notA
  ldx sg_del
  FAR sg_del_x
  bcc :+
  rts                      ; 받는 중: 그대로
: lda #$FF
  sta sg_del
  lda sg_idx               ; 위치 맞추기
  cmp sg_n
  bcc @fixtop
  lda sg_n
  beq @fixtop0
  sec
  sbc #1
  sta sg_idx
  jmp @fixtop
@fixtop0:
  lda #0
  sta sg_idx
@fixtop:
  lda sg_idx
  and #$F8
  sta sg_top
  jmp load_page
@notA:
  lda padnew
  beq @x
  lda #$FF
  sta sg_del
  lda padnew
  and #BTN_B
  beq @norm                ; B 는 취소만
  jmp load_page
@norm:
  lda padnew
  and #BTN_B
  beq :+
  ldx #MUS_IDX             ; 660 의 「保存した曲」 줄로
  stx pidx
  lda #2
  sta sel
  jmp load_page
: lda sg_n
  beq @x
  lda padnew
  and #BTN_UP
  beq @dn
  lda sg_idx
  bne :+
  lda sg_n
: sec
  sbc #1
  sta sg_idx
  jmp @moved
@dn:
  lda padnew
  and #BTN_DOWN
  beq @lr
  ldx sg_idx
  inx
  cpx sg_n
  bcc :+
  ldx #0
: stx sg_idx
  jmp @moved
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @a
  lda sg_idx
  sta sg_del
  lda sg_idx               ; 그 줄만: 「けす？」 + 안내 줄 (페이지 다시 그리기로 단순하게)
  jmp load_page
@a:
  lda padnew
  and #BTN_A
  beq @x
  ldx sg_idx
  jsr sg_toggle_x
  jmp load_page
@x:
  rts
@moved:
  lda sg_top
  pha
  lda sg_idx
  and #$F8
  sta sg_top
  pla
  cmp sg_top
  bne :+
  lda sg_idx
  sec
  sbc sg_top
  sta sel
  jmp cursor_moved
: lda #0
  sta sel
  jmp load_page

; 받기가 끝난 뒤(net.s): 못 틀었던 곡 다시
sg_after:
  lda sg_pend
  beq :+
  ldx sg_pend
  dex
  lda #0
  sta sg_pend
  FAR sg_play_x
: rts

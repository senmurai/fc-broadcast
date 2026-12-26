; =====================================================================
;  새 곡 받기·저장해 두고 듣기  (main.s 에서 .include)
;   서버: dist/music/today.bin(새 곡 번호·길이·제목) + dist/music/mXXXX.sg (scripts/build/music.mjs)
;   - 받기(sync)마다 today.bin 만 받음. 660 에 새 곡 줄(작은 「new」·길이)을 보이고, 사용자가 고르면(A) 그때 곡을 받아
;     ESP 플래시 SAVE 경로(0)의 빈 번호에 저장(CRC 확인)하고 틂. 자동으로 받지 않음(12/26 Da.D)
;   - 시스템 우선: ESP 남은 공간이 SG_RES 보다 적거나 SG_MAX 곡이 차면 받지 않음(661 로 안내)
;   - 지우는 것은 사용자만(661 에서 ←→ 「けす？」 → A)
;   - 들을 때는 곡 데이터를 PRG-RAM 뱅크 SG_RAM 의 $9000 에 읽고, NMI 가 엔진을 돌릴 때만 그 뱅크를 $8000 에 놓음(music.s)
;  메모리(12/26 고침): 뱅크 15 의 앞 4K($8000~$8FFF)는 작업 RAM($7000, 4K 뱅크 60)과 같은 자리 → 곡 데이터는 $9000~$BFFF(12K)만.
;   곡 표·제목은 뱅크 12(지진 목록과 같은 뱅크)의 뒤 8K: $A000 표 / $A100 파일 번호 목록 / $A200 새 곡 제목 / $A400 듣는 곡 제목 / $A600~ 661 쪽 제목 8개
; =====================================================================

SG_RAM   = 15              ; 곡 데이터 뱅크
SG_DATA  = $9000           ; 곡 데이터 자리(음악 변환기 SG_BASE 와 같아야 함)
SG_DMAX  = $30             ; 곡 데이터 최대 $3000(12K, 위 바이트)
SG_MRAM  = 12              ; 표·제목 뱅크(지진 목록은 앞 8K)
SG_PATH  = 0               ; ESP FILE_PATHS::SAVE
SG_MAX   = 30              ; 저장 곡 수 상한(바꿔도 됨, 표는 64까지)
SG_RES   = $09             ; 남은 공간 ≥ $090000(약 576KB)일 때만 저장 (시스템용 여유 512KB + 곡)
TD_FID   = 31              ; USER 경로: today.bin
MB_FID   = 32              ; USER 경로: 뮤직박스 상태 4바이트(장착 종류·곡 번호 2·숨긴 내장곡)
SG_TAB   = $A000           ; 곡마다 8바이트: 파일 번호, 곡 번호(2), 플래그, 제목 길이(2), 데이터 길이(2)
SG_IDS   = $A100           ; 찾기용 임시(파일 번호 목록)
SG_TTD   = $A200           ; 새 곡 제목(today.bin)
SG_TPL   = $A400           ; 듣고 있는 곡 제목
SG_TT    = $A600           ; 661 한 쪽(8줄) 제목 — 줄마다 482바이트(~$B510)
SG_TTL   = 482             ; 제목 조각 최대(1 + 30열 × 16)

C_FILE_DELETE   = 43
C_FILE_GET_LIST = 49
R_FILE_DELETE   = 20
R_FILE_LIST     = 21

.segment "WRAM"
fpath:    .res 1           ; ESP 파일 경로(보통 2 = USER, 곡은 0 = SAVE). net.s download·file_open 이 씀
sg_n:     .res 1           ; 저장한 곡 수
sg_scan:  .res 1           ; 1 = 켠 뒤 목록을 읽었음
sg_today: .res 1           ; 새 곡(today.bin)이 저장돼 있으면 그 표 번호($FF 아직 안 받음·없음)
sg_tno:   .res 2           ; 새 곡 번호(0 = 없음)
sg_dlreq: .res 1           ; 비트 0 = 새 곡 받기, 비트 1 = 장착·숨김 저장 (메인 루프가 sg_dl_run)
ld_kind:  .res 1           ; 장착한 곡: 0 없음 / 1 내장곡 / 2 저장한 곡
ld_i:     .res 1           ; 그 번호(내장곡 번호 또는 표 번호)
ld_pend:  .res 1           ; 1 = 켤 때 읽은 저장 곡 번호(ld_no)를 목록을 읽은 뒤 찾아 장착
ld_no:    .res 2
mb_hide:  .res 1           ; 661 에서 지운(숨긴) 내장곡 비트
mb_tmp:   .res 1
mb_r:     .res 1
mb_n:     .res 1           ; 661 줄 수
sl_sv0:   .res 1           ; 661 이 쪽 첫 저장 곡 번호(제목 읽기)
sg_play:  .res 1           ; 듣고 있는 곡의 표 번호($FF 내장곡·정지)
sg_ld:    .res 1           ; $9000 에 읽어 둔 곡의 파일 번호($FF 없음)
sg_warn:  .res 1           ; 1 = 꽉 참, 2 = 공간 부족 (새 곡을 받지 못함)
sg_idx:   .res 1           ; 661 목록 위치
sg_top:   .res 1
sg_del:   .res 1           ; 661 「けす？」 줄($FF 없음)
sg_tpend: .res 1           ; 661 제목을 못 읽음(받는 중) → 받기 뒤 다시 그림
sg_pend:  .res 1           ; 받는 중이라 못 튼 곡(표 번호+1)
sg_t:     .res 4
sg_x:     .res 1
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
  sta sg_tno
  sta sg_tno+1
  sta sg_dlreq
  sta ld_kind
  sta ld_pend
  sta mb_hide
  sta sg_tpend
  sta sg_pend
  rts

; 표 X 의 주소 → gp (뱅크 SG_MRAM 이 $8000 에 있을 때)
sg_ent:
  txa
  asl
  asl
  asl
  sta gp
  lda #>SG_TAB
  sta gp+1
  rts

; 받기 때마다 (net.s): 처음이면 저장한 곡 목록 읽기 → 새 곡 정보(today.bin)
sg_sync:
  lda #0
  sta sg_chg
  lda #SG_MRAM
  jsr map_ram
  lda sg_scan
  bne :+
  jsr sg_scan_all
  bcs @x
  lda #1
  sta sg_scan
  jsr mb_resolve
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
  lda RXBUF+3+4            ; 판 2 만($9000 기준). 판 1($8000, 12/26 첫 판)은 버림 — 그 번호는 빈 자리로 보고 다시 받을 때 덮어씀
  cmp #2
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

; 새 곡 정보: today.bin(USER 31) → sg_tno·sg_tsec·SG_TTD(제목), 저장돼 있으면 sg_today. 곡 자체는 받지 않음
;  today.bin 판 2: 'FCTD' 2 0 · 곡 번호 u16 @6 · CRC u32 @8 · .sg 크기 u16 @12 · 길이(초) u16 @14 · 제목 길이 u16 @16 · 제목 @18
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
  lda #18
  jsr file_read
  jcs @fc
  cmp #18
  jne @bad
  lda RXBUF+3
  cmp #'F'
  jne @bad
  lda RXBUF+3+4
  cmp #2
  jne @bad
  lda RXBUF+3+6
  sta sg_t
  lda RXBUF+3+7
  sta sg_t+1
  lda RXBUF+3+16
  sta nrem
  lda RXBUF+3+17
  sta nrem+1
  jsr rx_ack
  lda sg_t                 ; 바뀌었으면 660 다시 그리기
  cmp sg_tno
  bne :+
  lda sg_t+1
  cmp sg_tno+1
  beq :++
: inc sg_chg
: lda sg_t
  sta sg_tno
  lda sg_t+1
  sta sg_tno+1
  lda nrem+1               ; 제목은 482 바이트까지
  cmp #>SG_TTL
  bcc @tl
  bne @cap
  lda nrem
  cmp #<SG_TTL+1
  bcc @tl
@cap:
  lda #<SG_TTL
  sta nrem
  lda #>SG_TTL
  sta nrem+1
@tl:
  lda #0                   ; 못 읽으면 빈 제목
  sta SG_TTD
  lda nrem
  ora nrem+1
  beq :+
  lda #<SG_TTD
  sta nptr
  lda #>SG_TTD
  sta nptr+1
  jsr file_read_all
  bcc :+
  lda #0
  sta SG_TTD
: jsr file_close
  ldx #$FF                 ; 저장돼 있나
  lda sg_tno
  ora sg_tno+1
  beq :+
  lda sg_tno
  sta sg_t
  lda sg_tno+1
  sta sg_t+1
  jsr sg_find
  bcs :+
  ldx #$FF
: cpx sg_today
  beq @x
  stx sg_today
  inc sg_chg
  rts
@bad:
  jsr rx_ack
@fc:
  jsr file_close
@x:
  rts

; 새 곡 받기 (메인 루프가 sg_dlreq 를 보고 FAR 로): 자리·공간 확인 → 받기·확인·저장 → 틀기
sg_dl_run:
  lda sg_dlreq
  and #2
  beq :+
  jsr mb_write
: lda sg_dlreq
  ldx #0
  stx sg_dlreq
  and #1
  bne :+
  rts
: lda sg_tno
  ora sg_tno+1
  bne :+
  rts
: lda sg_today
  cmp #$FF
  beq :+
  rts                      ; 이미 있음
: lda sig                  ; 머리줄 「받는 중」
  pha
  lda #2
  sta sig
  lda prg_lo               ; 끼어든 조작이 쓸 $8000 (지금 페이지)
  sta main_lo
  lda prg_hi
  sta main_hi
  inc in_sync
  lda #SG_MRAM
  jsr map_ram
  lda #0
  sta sg_warn
  lda sg_n
  cmp #SG_MAX
  bcc :+
  lda #1                   ; 꽉 참
  sta sg_warn
  bne @end
: jsr sg_space
  bcc :+
  lda #2                   ; ESP 공간 부족
  sta sg_warn
  bne @end
: lda sg_tno
  sta sg_t
  lda sg_tno+1
  sta sg_t+1
  jsr sg_get
  ldx sg_today
  cpx #$FF
  beq @end
  stx ld_i                 ; 받은 곡을 장착하고 틂
  lda #2
  sta ld_kind
  jsr sg_play_x
  jsr mb_write
@end:
  lda #2
  sta fpath
  jsr map_rom_cur
  lda #0
  sta in_sync
  pla
  sta sig
  FAR net_after            ; 받는 동안 미룬 저장·다시 그리기
  lda mode900
  bne @x
  lda pidx
  cmp #SL_IDX
  bne :+
  lda ld_kind
  cmp #2
  bne :+
  lda ld_i
  cmp sg_today
  bne :+
  FAR mb_go660             ; 고른 새 곡이 장착됨 → 660
  rts
: lda pidx
  cmp #MUS_IDX
  beq :+
  cmp #SL_IDX
  bne @x
: jmp load_page
@x:
  rts

; 뮤직박스 상태 → USER 32 (장착 종류, 곡 번호 2, 숨긴 내장곡)
mb_write:
  lda sg_dlreq
  and #$FD
  sta sg_dlreq
  lda #0
  sta TXBUF+3
  sta TXBUF+4
  lda ld_kind
  sta TXBUF+2
  cmp #1
  bne :+
  lda ld_i
  sta TXBUF+3
: cmp #2
  bne :+
  lda #SG_MRAM
  jsr map_ram
  ldx ld_i
  jsr sg_ent
  ldy #1
  lda (gp),y
  sta TXBUF+3
  iny
  lda (gp),y
  sta TXBUF+4
  jsr map_rom_cur
: lda mb_hide
  sta TXBUF+5
  ldx #3
: lda TXBUF+2,x            ; (file_open 이 TXBUF 를 쓰므로 잠깐 옮김)
  sta sg_t,x
  dex
  bpl :-
  lda #2
  sta fpath
  lda #MB_FID
  jsr file_open
  bcs @x
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  lda #C_FILE_WRITE
  sta TXBUF+1
  ldx #3
: lda sg_t,x
  sta TXBUF+2,x
  dex
  bpl :-
  ldx #6
  jsr tx_send
  jmp file_close
@x:
  rts

; 켤 때(net.s): USER 32 → 장착·숨김. 저장 곡은 목록을 읽은 뒤(mb_resolve) 찾음
mb_read:
  lda #2
  sta fpath
  lda #MB_FID
  jsr file_open
  bcs @x
  lda #4
  jsr file_read
  bcs @fc
  cmp #4
  bne @ack
  lda #0                   ; 내장곡은 늘 있음(숨김 없앰, 12/26 Da.D) — 예전 판이 저장한 숨김 비트는 무시
  sta mb_hide
  lda RXBUF+3
  cmp #1
  bne :+
  lda RXBUF+3+1
  cmp #MUS_NSONG
  bcs @ack
  sta ld_i
  lda #1
  sta ld_kind
  bne @ack
: cmp #2
  bne @ack
  lda RXBUF+3+1
  sta ld_no
  lda RXBUF+3+2
  sta ld_no+1
  lda #1
  sta ld_pend
@ack:
  jsr rx_ack
@fc:
  jsr file_close
@x:
  rts

; 목록을 읽은 뒤: 켤 때 장착돼 있던 저장 곡을 찾아 장착(제목도)
mb_resolve:
  lda ld_pend
  beq @x
  lda #0
  sta ld_pend
  lda ld_no
  sta sg_t
  lda ld_no+1
  sta sg_t+1
  jsr sg_find
  bcc @x
  stx ld_i
  lda #2
  sta ld_kind
  lda #<SG_TPL
  sta sg_t+2
  lda #>SG_TPL
  sta sg_t+3
  jsr sg_title
  bcc @x
  lda #0
  sta SG_TPL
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
  lda #2
  sta fpath
  rts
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

; 표 X 의 곡을 뱅크 SG_RAM 의 $9000 에 읽고 틀기 (C = 1 실패: 받는 중 등 → 부른 쪽이 sg_pend 에 남김)
sg_play_x:
  bit nest                 ; 받는 도중(끼어든 조작)에는 ESP 를 못 씀 → C = 1 (sg_pend 로 끝나고 틂)
  bpl :+
  sec
  rts
: stx sg_x
  lda #SG_MRAM
  jsr map_ram
  ldx sg_x
  jsr sg_ent
  ldy #0                   ; 이미 읽어 둔 곡이면 바로
  lda (gp),y
  cmp sg_ld
  jeq @go
  ldy #7                   ; 데이터가 12K 넘으면 틀지 않음(작업 RAM 보호)
  lda (gp),y
  cmp #SG_DMAX
  bcc :+
  jne @f
  dey
  lda (gp),y
  jne @f
: jsr mus_stop_any
  lda #$FF
  sta sg_ld
  lda #SG_PATH
  sta fpath
  ldx sg_x
  jsr sg_ent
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
  lda #SG_RAM              ; 데이터 뱅크로 바꿔 읽기
  jsr map_ram
  lda #<SG_DATA
  sta nptr
  lda #>SG_DATA
  sta nptr+1
  jsr file_read_all
  php
  jsr file_close
  lda #SG_MRAM
  jsr map_ram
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
  lda #SG_RAM              ; 엔진이 머리를 읽도록 데이터 뱅크를 놓고
  jsr map_ram
  FAR mus_play_ext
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
; 661 한 쪽의 저장 곡(sl_sv0 부터 8곡) 제목 → SG_TT + i×482. C = 1 이면 못 읽음(받는 중)
sg_titles8:
  lda #SG_MRAM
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
  adc sl_sv0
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
  lda #SG_MRAM
  jsr map_ram
  ldx sg_x
  jsr sg_ent
  ldy #0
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
  lda ld_kind              ; 장착한 저장 곡
  cmp #2
  bne :+
  lda ld_i
  jsr @fix
  sta ld_i
  cmp #$FF
  bne :+
  lda #0
  sta ld_kind
: lda sg_dlreq             ; 장착 상태 저장
  ora #2
  sta sg_dlreq
  lda #0
  sta sg_warn              ; 자리가 생김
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
; =====================================================================
;  660 = 뮤직박스(장착한 곡 하나를 ▶/■), 661 = 曲をえらぶ(내장곡 → 새 곡 → 저장한 곡). 12/26 Da.D
;   장착: ld_kind 0 없음 / 1 내장곡(ld_i = 번호) / 2 저장한 곡(ld_i = 표 번호). USER 32 에 저장(켤 때 되살림)
;   내장곡도 661 에서 지울 수 있음 = 숨김(mb_hide 비트, 저장). 새 곡(아직 안 받음)은 못 지움
; =====================================================================

; 보이는 내장곡 수 → A
mb_nbv:
  lda mb_hide
  sta mb_tmp
  ldy #0
  ldx #MUS_NSONG
@l:
  lsr mb_tmp
  bcs :+
  iny
: dex
  bne @l
  tya
  rts

; 아직 안 받은 새 곡이 있으면 A = 1 (Z = 0)
mb_nnew:
  lda sg_tno
  ora sg_tno+1
  beq :+
  lda sg_today
  cmp #$FF
  bne @no
  lda #1
  rts
@no:
  lda #0
: rts

; 661 줄 수 → A
mb_total:
  jsr mb_nbv
  clc
  adc sg_n
  sta mb_n
  jsr mb_nnew
  clc
  adc mb_n
  sta mb_n
  rts

; 곡이 하나라도 있나(새 곡 빼고) → Z = 0 있음
mb_any:
  jsr mb_nbv
  clc
  adc sg_n
  rts

; 661 줄 A → X = 종류(0 내장곡, 1 새 곡, 2 저장한 곡), Y = 번호
sl_row:
  sta mb_r
  lda mb_hide
  sta mb_tmp
  ldy #0
@b:
  cpy #MUS_NSONG
  beq @nb
  lsr mb_tmp
  bcs @hid
  lda mb_r
  beq @isb
  dec mb_r
@hid:
  iny
  bne @b
@isb:
  ldx #0
  rts
@nb:
  jsr mb_nnew
  beq @sv
  lda mb_r
  bne :+
  ldx #1
  ldy #0
  rts
: dec mb_r
@sv:
  ldy mb_r
  ldx #2
  rts

; 종류 X·번호 Y 의 곡이 나오고 있나 → C = 1
mb_rowplay:
  lda mus_on
  beq @no
  cpx #0
  bne :+
  lda mus_ext
  bne @no
  cpy mus_song
  bne @no
  sec
  rts
: cpx #2
  bne @no
  lda mus_ext
  beq @no
  cpy sg_play
  bne @no
  sec
  rts
@no:
  clc
  rts

; 장착한 곡이 나오고 있나 → C = 1
mb_isplay:
  ldx ld_kind
  beq @no
  dex                      ; 1 → 0(내장곡), 2 → 1 → 2 로
  beq :+
  ldx #2
: ldy ld_i
  jmp mb_rowplay
@no:
  clc
  rts

; 장착한 곡 틀기 (mus_toggle·660 에서)
mb_play:
  lda ld_kind
  cmp #1
  bne :+
  lda ld_i
  FAR mus_play_m
  rts
: cmp #2
  bne @x
  ldx ld_i
  FAR sg_play_x
  bcc @x
  ldx ld_i                 ; 받는 중 → 끝나면 틂
  inx
  stx sg_pend
@x:
  rts

mb_save_req:               ; 장착·숨김을 USER 32 에 (메인 루프가 sg_dl_run 에서)
  lda sg_dlreq
  ora #2
  sta sg_dlreq
  rts

sl_prep:                   ; 661 처음 위치
  lda #0
  sta sg_idx
  sta sg_top
  lda #$FF
  sta sg_del
  rts

; 661 → 660(커서는 장착한 곡 줄)
mb_go660:
  lda #MUS_IDX
  sta pidx
  lda #0
  sta sel
  ldy rs_n                 ; 쌓인 660 커서도 0
  dey
  bmi :+
  lda rs_pg,y
  cmp #MUS_IDX
  bne :+
  lda #0
  sta rs_sel,y
: jmp load_page

; ---------------------------------------------------------------------
; 660 (load_page 안): 장착한 곡 줄·new·곡 수·알림 줄
sg_660:
  lda links                ; 첫 줄: ▶/■ + 곡 이름, 없으면 「曲をえらんでね」/「曲がありません」
  clc
  adc #2
  sta tcol
  lda links+1
  sta trow
  lda #7
  jsr set_color
  lda ld_kind
  beq @empty
  jsr mb_isplay
  ldx #0                   ; ▶
  bcc :+
  ldx #1                   ; ■
: jsr ph660x
  lda #SG_TC
  sta tcol
  lda links+1
  sta trow
  lda ld_kind
  cmp #1
  bne @sv
  ldx ld_i
  lda ph660_s_lo,x
  pha
  lda ph660_s_hi,x
  tax
  pla
  jsr put_phrase
  jmp @r1
@sv:
  lda #SG_MRAM
  jsr map_ram
  lda #<SG_TPL
  ldx #>SG_TPL
  jsr put_phrase
  jsr map_rom_cur
  jmp @r1
@empty:
  lda #SG_TC2
  sta tcol
  jsr mb_any
  beq :+
  ldx #3                   ; 曲をえらんでね
  bne :++
: ldx #15                  ; 曲がありません
: jsr ph660x
@r1:
  jsr mb_nnew              ; 「曲をえらぶ」 앞 작은 new
  beq :+
  lda links+4
  clc
  adc #2
  sta tcol
  lda links+5
  sta trow
  lda #6
  jsr set_color
  ldx #14
  jsr ph660x
: lda links+5              ; 곡 수 「N曲」(하늘)
  sta trow
  lda #5
  jsr set_color
  jsr mb_any
  sta mb_tmp
  ldx #30-SG_W_KYOKU-1
  cmp #10
  bcc :+
  dex
: stx tcol
  lda mb_tmp
  jsr sg_num660
  ldx #2
  jsr ph660x
  lda #4                   ; 22행 알림(노랑): 다 참 > 새 곡
  sta tcol
  lda #22
  sta trow
  lda #6
  jsr set_color
  lda sg_n
  cmp #SG_MAX
  bcc :+
  ldx #17
  jmp ph660x
: jsr mb_nnew
  beq :+
  ldx #16
  jmp ph660x
: rts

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

; 660 에서 A (main.s): 첫 줄 = 장착한 곡 재생/정지(비었으면 661 로), 둘째 줄 = 661 (보통 링크 → C = 0)
sg_660a:
  lda sel
  beq @row0
  jsr sl_prep
  clc
  rts
@row0:
  lda ld_kind
  beq @empty
  jsr mb_isplay
  bcc :+
  FAR mus_stop_m
  jmp @rd
: jsr mb_play
@rd:
  jsr load_page
  sec
  rts
@empty:
  jsr mb_any
  beq @x
  lda #1                   ; → 「曲をえらぶ」 링크로
  sta sel
  jsr sl_prep
  clc
  rts
@x:
  sec
  rts

; ---------------------------------------------------------------------
; 661 曲をえらぶ (load_page 안)
sl_overlay:
  ; 「保存n/30」 (29열에서 끝나게)
  lda sg_n
  cmp #SG_MAX
  lda #5
  bcc :+
  lda #6
: jsr set_color
  lda #4
  sta trow
  lda sg_n
  ldx #29-SL_W_HOZON-4
  cmp #10
  bcc :+
  dex
: stx tcol
  ldx #17
  jsr ph661x
  lda sg_n
  jsr sl_num
  ldx #10                  ; /
  jsr ph661x
  lda #SG_MAX
  jsr sl_num
  ; 줄 수
  jsr mb_total
  sec
  sbc sg_top
  bcs :+
  lda #0
: cmp #9
  bcc :+
  lda #8
: sta nlinks
  lda sg_idx
  sec
  sbc sg_top
  sta sel
  ; 이 쪽의 저장한 곡 제목(첫 저장 곡 번호부터 8개)
  lda #0
  sta sl_sv0
  lda nlinks
  beq :+
  lda sg_top
  jsr sl_row
  cpx #2
  bne :+
  sty sl_sv0
: lda #0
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
  jeq @rows_end
  clc
  adc sg_top
  sta sg_t+3               ; 줄 번호
  jsr sl_row
  stx sg_t                 ; 종류
  sty sg_t+2               ; 번호
  lda sg_t+1
  asl
  asl
  tax
  lda links,x
  clc
  adc #4
  sta tcol
  lda links+1,x
  sta trow
  lda #7
  jsr set_color
  lda sg_t
  bne :+
  lda sg_t+2               ; 내장곡 이름 (조각 19~)
  clc
  adc #19
  tax
  jsr ph661x
  jmp @mark
: cmp #1
  bne @saved
  lda #SG_MRAM             ; 새 곡: 제목 + 작은 new(노랑)
  jsr map_ram
  lda #<SG_TTD
  ldx #>SG_TTD
  jsr put_phrase
  jsr map_rom_cur
  lda sg_t+1
  asl
  asl
  tax
  lda links,x
  clc
  adc #2
  sta tcol
  lda links+1,x
  sta trow
  lda #6
  jsr set_color
  ldx #18
  jsr ph661x
  jmp @next
@saved:
  lda sg_tpend
  bne @mark
  lda #SG_MRAM
  jsr map_ram
  lda sg_t+2               ; 제목 = SG_TT + (번호 - sl_sv0) × 482
  sec
  sbc sl_sv0
  tax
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
  ldx sg_t                 ; 나오는 곡 ♪
  ldy sg_t+2
  jsr mb_rowplay
  bcc :+
  lda sg_t+1
  asl
  asl
  tax
  jsr sl_note
: lda sg_t+3               ; 「けす？」
  cmp sg_del
  bne @next
  jsr sl_delmark
@next:
  inc sg_t+1
  jmp @row
@rows_end:
  lda nlinks               ; 곡이 없으면 「曲がありません」
  bne :+
  lda #7
  jsr set_color
  lda #4
  sta tcol
  lda #6
  sta trow
  ldx #15
  jsr ph661x
: lda #4                   ; 안내 줄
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
  lda #5                   ; ▲▼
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
: jsr mb_total
  sta mb_tmp
  lda sg_top
  clc
  adc #8
  cmp mb_tmp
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
  jsr mb_total
  lda sg_del               ; 「けす？」 중: A 지우기, 다른 버튼은 취소
  cmp #$FF
  jeq @norm
  lda padnew
  and #BTN_A
  jeq @notA
  lda sg_del
  jsr sl_row
  cpx #2
  bne @bi
  tya                      ; 저장한 곡
  tax
  FAR sg_del_x
  bcc @deld
  rts                      ; 받는 중: 그대로
@bi:
  cpx #0
  bne @deld
  lda mb_bit,y             ; 내장곡: 숨김
  ora mb_hide
  sta mb_hide
  lda ld_kind
  cmp #1
  bne :+
  cpy ld_i
  bne :+
  lda #0
  sta ld_kind
: ldx #0
  jsr mb_rowplay
  bcc :+
  FAR mus_stop_m
: jsr mb_save_req
@deld:
  lda #$FF
  sta sg_del
  jsr mb_total             ; 위치 맞추기
  lda sg_idx
  cmp mb_n
  bcc @fix
  lda mb_n
  beq :+
  sec
  sbc #1
: sta sg_idx
@fix:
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
  lda #MUS_IDX             ; 660 의 「曲をえらぶ」 줄로
  sta pidx
  lda #1
  sta sel
  jmp load_page
: lda mb_n
  beq @x
  lda padnew
  and #BTN_UP
  beq @dn
  lda sg_idx
  bne :+
  lda mb_n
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
  cpx mb_n
  bcc :+
  ldx #0
: stx sg_idx
  jmp @moved
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @a
  lda sg_idx               ; 지울 수 있는 것은 저장한 곡만(내장곡·아직 안 받은 새 곡은 못 지움, 12/26 Da.D)
  jsr sl_row
  cpx #2
  bne @x
  lda sg_idx
  sta sg_del
  jmp load_page
@a:
  lda padnew
  and #BTN_A
  beq @x
  jmp sl_pick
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

mb_bit: .byte 1,2,4,8,16,32,64,128

; 661 에서 A: 그 곡을 장착하고 틀고 660 으로 (새 곡은 받기부터 — 끝나면 sg_dl_run 이 장착·660)
sl_pick:
  lda sg_idx
  jsr sl_row
  cpx #1
  bne @nn
  lda sg_n                 ; 새 곡: 꽉 찼으면 그대로(안내는 화면에)
  cmp #SG_MAX
  bcs @x
  lda sg_dlreq
  ora #1
  sta sg_dlreq
@x:
  rts
@nn:
  sty ld_i
  cpx #0
  bne @sv
  lda #1
  sta ld_kind
  jsr mb_isplay
  bcs @go
  lda ld_i
  FAR mus_play_m
  jmp @go
@sv:
  lda #2
  sta ld_kind
  jsr mb_isplay
  bcs @go
  jsr mb_play
@go:
  jsr mb_save_req
  jmp mb_go660

; 받기가 끝난 뒤(net.s): 못 틀었던 곡 다시 (660·661 이면 다시 그림)
sg_after:
  lda sg_pend
  beq @x
  ldx sg_pend
  dex
  lda #0
  sta sg_pend
  FAR sg_play_x
  lda mode900
  bne @x
  lda pidx
  cmp #MUS_IDX
  beq :+
  cmp #SL_IDX
  bne @x
: jmp load_page
@x:
  rts

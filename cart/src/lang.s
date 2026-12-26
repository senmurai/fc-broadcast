; ---------------------------------------------------------------------
; 화면 언어(12/27): 롬 앞 256KB = 일본어판, 뒤 256KB = 한국어판(같은 코드, gen_assets.mjs 가 언어별로)
;  ESP USER 파일 33 = 언어 1바이트(0 日本語, 1 한국어). 켤 때 일본어판이 먼저 뜨고, 다르면 그 판으로 건너감
;  800 「言語」: A·←→ → 파일에 쓰고, 받아 둔 언어별 자료(페이지·날씨·지진·전광판·교통…)를 지우고 다른 판으로 다시 시작
;  함께 쓰는 것(지우지 않음): 22 설정, 23 伝言板, 32 뮤직박스, SAVE 경로 곡
LANG_FID = 33
.segment "MODN"
lg_del: .byte 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,24,25,26,27,28,29,30,31,$FF

; 켤 때(esp_ok 뒤): 저장된 언어가 이 판과 다르면 건너감
lang_check:
  lda #2
  sta fpath
  lda #LANG_FID
  jsr file_open
  bcs @x
  lda #1
  jsr file_read
  bcs @c
  ldx #$FF                 ; 빈 파일 = 아직 안 정함
  cmp #1
  bne :+
  ldx RXBUF+3
: txa
  pha
  jsr rx_ack               ; (받은 것을 다 읽었다고 알려야 다음 응답이 옴)
  jsr file_close
  pla
  cmp #2
  bcs @x
  cmp #LANG_ID
  beq @x
  jmp lang_jump
@c:
  jmp file_close
@x:
  rts

; 800 「言語」 A·←→: 다른 언어로
lang_toggle:
  bit nest                 ; 받는 도중이면 안 함(끝난 뒤 다시 누르면 됨)
  bmi @x
  lda #2
  sta fpath
  lda #LANG_FID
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
  lda #LANG_ID
  eor #1
  sta TXBUF+2
  ldx #3
  jsr tx_send
  jsr file_close
  ldx #0                   ; 언어별 받은 자료 지우기
@d:
  lda lg_del,x
  bmi @go
  txa
  pha
  lda lg_del,x
  sta TXBUF+4
  lda #C_FILE_DELETE
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  lda #2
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
: pla
  tax
  inx
  bne @d
@go:
  lda #LANG_ID
  eor #1
  jmp lang_jump
@x:
  rts

; A = 판(0/1) 로 건너가기: RAM 에 작은 코드를 두고 $E000·$C000 을 그 판 것으로 바꾼 뒤 그 판의 reset
lang_jump:
  sei
  tay
  lda #0
  sta PPUCTRL
  sta PPUMASK
  ldx #lgj_n-1
: lda lgj,x
  sta $0180,x
  dex
  bpl :-
  tya
  asl
  asl
  asl
  asl
  asl                      ; 판 × 32 = 8K 뱅크 시작
  pha
  clc
  adc #3
  sta $0180+lgj_e-lgj+1    ; 코어
  pla
  clc
  adc #2
  sta $0180+lgj_c-lgj+1    ; 페이지 모듈(MODP, reset2)
  jmp $0180
lgj:
lgj_e: lda #0
  sta PRGE_LO
lgj_c: lda #0
  sta PRGC_LO
  jmp ($FFFC)
lgj_n = * - lgj

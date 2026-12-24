; =====================================================================
;  테레코(스프라이트)  (main.s 에서 .include, 예비 모듈 MODX)
;   전신: 750 (8, 80), 759 알람 (8, 40). 얼굴: 680 이스터에그(가끔 1/6, 미리보기 칸 196, 64)
;   680 표정: 오늘 기념일 판을 받았으면 기쁨, 통신이 끊겼으면 곤란, 그 밖 보통
;   스프라이트 CHR 은 뱅크 1 로 바꿔 테레코 타일 + 커서($FF)를 올리고, 스프라이트 팔레트도 목업 CHARA_PAL 로.
;   커서는 팔레트 2(목업과 같음)
; =====================================================================

.segment "BSS"
ch_on:    .res 1
ch_x:     .res 1
ch_y:     .res 1

.segment "MODX"
; A = 모양(0 전신, 1 기쁨, 2 보통, 3 곤란), ch_x·ch_y. load_page 안(화면 꺼짐)에서
ch_show:
  pha
  ; 타일 → CHR 뱅크 1
  lda #1
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  lda #<ch_tiles
  sta src
  lda #>ch_tiles
  sta src+1
  lda #<(CH_NT*16)
  sta cnt
  lda #>(CH_NT*16)
  sta cnt+1
  jsr copy_to_ppu
  lda #$0F                 ; 커서 타일($FF)
  sta PPUADDR
  lda #$F0
  sta PPUADDR
  ldx #0
: lda cursor_tile,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  lda #1
  sta CHR1_LO
  ; 스프라이트 팔레트
  lda #$3F
  sta PPUADDR
  lda #$10
  sta PPUADDR
  ldx #0
: lda ch_pal,x
  sta PPUDATA
  inx
  cpx #16
  bne :-
  ; OAM (4번부터)
  pla
  tay
  lda ch_v_lo,y
  sta gp
  lda ch_v_hi,y
  sta gp+1
  ldy #0
  lda (gp),y
  sta pcnt
  iny
  ldx #4
@e:
  lda (gp),y               ; dx
  clc
  adc ch_x
  sta oam+3,x
  iny
  lda (gp),y               ; dy
  clc
  adc ch_y
  sec
  sbc #1
  sta oam,x
  iny
  lda (gp),y               ; 타일
  sta oam+1,x
  iny
  lda (gp),y               ; 팔레트
  sta oam+2,x
  iny
  inx
  inx
  inx
  inx
  dec pcnt
  bne @e
  lda #1
  sta ch_on
  rts

; 750 / 759 / 680 에서 (load_page 안)
ch_overlay:
  lda pidx
  cmp #ALM_IDX
  bne :+
  lda #8
  sta ch_x
  lda #80
  sta ch_y
  lda #0
  jmp ch_show
: cmp #RING_IDX
  bne :+
  lda #8
  sta ch_x
  lda #40
  sta ch_y
  lda #0
  jmp ch_show
: cmp #BC_IDX
  bne @no
  ; 680: 가끔(1/6) — 들어간 순간의 프레임·초로
  lda frames
  clc
  adc secs
: cmp #6
  bcc :+
  sbc #6
  bcs :-
: cmp #0
  bne @no
  lda #196
  sta ch_x
  lda #64
  sta ch_y
  lda #3                   ; 곤란: 통신 끊김
  ldx sig
  cpx #1
  beq :+
  jsr ch_happy             ; 기쁨: 오늘 기념일 판
  bcc :+
  lda #2
: jmp ch_show
@no:
  rts

; 오늘 날짜의 기념일 680 을 받아 두었으면 C = 0, A = 1
ch_happy:
  ldx #4
  jsr idx_of
  lda idx+I_VALID,y
  beq @n
  sty pw
  jsr today_mmdd
  ldy pw
  lda idx+I_MMDD,y
  cmp tmp
  bne @n
  lda idx+I_MMDD+1,y
  cmp tmp+1
  bne @n
  lda #1
  clc
  rts
@n:
  sec
  rts

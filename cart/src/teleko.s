; =====================================================================
;  테레코(스프라이트)  (main.s 에서 .include, 예비 모듈 MODX)
;   전신: 750 (8, 80), 759 알람 (8, 40). 얼굴: 680 이스터에그(가끔 1/6, 미리보기 칸 196, 64)
;   680 표정: 오늘 기념일 판을 받았으면 기쁨, 통신이 끊겼으면 곤란, 그 밖 보통
;   스프라이트 CHR 은 뱅크 1 로 바꿔 테레코 타일 + 커서($FF)를 올리고, 스프라이트 팔레트도 목업 CHARA_PAL 로.
;   커서는 팔레트 2(목업과 같음)
; =====================================================================

.segment "BSS"
ch_on:    .res 1
ch_bank:  .res 1
ch_b2:    .res 1
ch_toff:  .res 1           ; 테레코 타일을 올릴 CHR 뱅크(보통 1, 900 은 0 — 1 은 큰 시계·전광판이 씀)
ch_x:     .res 1
ch_y:     .res 1

.segment "MODX"
; A = 모양(0 전신, 1 기쁨, 2 보통, 3 곤란), ch_x·ch_y. load_page 안(화면 꺼짐)에서
ch_show:
  pha
  ; 타일 → CHR 뱅크 ch_bank (0 이면 1 로: 리셋 직후 0 이라)
  lda ch_bank
  bne :+
  lda #1
: cmp #$80
  bne :+
  lda #7                   ; $80 = 900 용 뱅크 7 (0·1 은 900 배경이 씀 — 0 에 올리면 전광판 가장자리에 비침)
: sta CHR0_LO
  sta ch_b2
  ldx #0                   ; 900(뱅크 0)은 타일 0 이 빈칸이라 64번부터
  cmp #0
  bne :+
  ldx #64
  stx ch_dirty0            ; 페이지로 돌아갈 때 뱅크 0 을 다시 비움(load_page)
: stx ch_toff
  txa
  lsr
  lsr
  lsr
  lsr
  sta PPUADDR
  txa
  asl
  asl
  asl
  asl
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
  lda ch_b2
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
  ; OAM (4번부터). 전신(0)은 ch_v0 [dx,dy,타일,팔레트], 얼굴(1~3)은 ch_fpos [dx,dy] + ch_ftN [타일|팔레트<<6]
  pla
  tay
  bne @face
  lda #<ch_v0
  sta gp
  lda #>ch_v0
  sta gp+1
  lda #$FF                 ; 타일·팔레트가 (gp) 안에 있음
  sta tmp
  bne @go
@face:
  lda ch_ft_lo-1,y
  sta nr
  lda ch_ft_hi-1,y
  sta nr+1
  lda #<ch_fpos
  sta gp
  lda #>ch_fpos
  sta gp+1
  lda #0                   ; (nr) 의 tmp 번째
  sta tmp
@go:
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
  lda tmp
  bmi @full
  sty pw
  tay
  lda (nr),y
  inc tmp
  ldy pw
  pha
  rol                      ; 팔레트 = 위 2비트
  rol
  rol
  and #3
  sta oam+2,x
  pla
  and #$3F
  bpl @tile
@full:
  lda (gp),y               ; 타일
  iny
  pha
  lda (gp),y               ; 팔레트
  sta oam+2,x
  iny
  pla
@tile:
  clc
  adc ch_toff
  sta oam+1,x
  inx
  inx
  inx
  inx
  dec pcnt
  bne @e
  lda #1
  sta ch_on
  rts

; 750 / 759 / 680 에서 (load_page 안). 그 뒤 680~683 이면 「읽음」 표시
ch_overlay:
  jsr ch_ov
  lda pidx
  sec
  sbc #BC_IDX
  cmp #4
  bcs :++
  cmp #3                   ; 683 → 今日の絵도 읽음
  lda rd_flags
  ora #8
  bcc :+
  ora #4
: sta rd_flags
: rts

; 새 호를 아직 안 읽었으면 C = 1 (새 호 조각이 있고 680~683 을 안 열었음)
ch_unread:
  lda st_have
  and #8
  beq :+
  lda rd_flags
  and #8
  bne :+
  sec
  rts
: clc
  rts

ch_ov:
  lda pidx
  cmp #ALM_IDX
  bne :+
  lda #8
  sta ch_x
  lda #72
  sta ch_y
  lda #0
  jmp ch_show
: cmp #RING_IDX
  beq @ring
  cmp #JH_IDX
  beq @ring
  cmp #OYA_IDX
  bne :+
@ring:
  lda #8
  sta ch_x
  lda #40
  sta ch_y
  lda #0
  jmp ch_show
: cmp #OYE_IDX
  bne :+
  lda #8
  sta ch_x
  lda #96
  sta ch_y
  lda #0
  jmp ch_show
: cmp #BC_IDX
  bne @no
  lda idx+I_VALID          ; 680 을 아직 안 받았으면(롬의 「받기 전」 판) 미리보기 칸이 없음 → 안 나옴(12/26)
  beq @no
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
  jsr ch_unread            ; 기쁨: 새 호를 안 읽음 또는 오늘 기념일 (목업 eggMood)
  lda #1
  bcs @sh
  jsr ch_happy
  bcc @sh
  lda st_have              ; 곤란: 정지 공지
  and #2
  beq :+
  lda #3
  bne @sh
: lda #2
@sh:
  jmp ch_show
@no:
  rts

; 900 (idle_redraw 안, 화면 꺼짐): 알릴 것이 있으면 시계 옆에 얼굴
;   늘 나옴. 정지 공지(stop.st) → 곤란, 오늘 기념일(special.st 또는 기념일 680) → 기쁨, 그 밖 보통
ch_900:
  lda st_have
  and #2
  beq :+
  lda #3
  bne @show
: lda st_have
  and #4
  bne :+
  jsr ch_unread            ; 새 호를 안 읽음 → 기쁨
  bcs :+
  jsr ch_happy
  lda #2                   ; 보통(늘 나옴)
  bcs @show
: lda #1
@show:
  pha
  lda clk_addr             ; 시계 열·행
  and #31
  sta ch_x
  lda clk_addr+1
  and #3
  asl
  asl
  asl
  sta ch_y
  lda clk_addr
  lsr
  lsr
  lsr
  lsr
  lsr
  ora ch_y
  asl                      ; 행 × 8
  asl
  asl
  sta ch_y
  lda ch_x                 ; 오른쪽에 5열이 남으면 오른쪽(시계 17열 + 1열 띄움), 아니면 왼쪽
  cmp #32-17-6+1
  bcs :+
  adc #18
  bne :++
: sec
  sbc #6
: asl
  asl
  asl
  sta ch_x
  lda #$80
  sta ch_bank
  pla
  jsr ch_show
  lda #1
  sta ch_bank
@x:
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

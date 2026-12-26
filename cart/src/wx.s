; =====================================================================
;  200 天気予報 — 받은 w<구역>.rt 값을 조각으로 얹기  (main.s 에서 .include)
;   fetch_wx  : rt/ja/w130010.rt 받기 → wxbuf (ESP 파일 14)
;   wx_overlay: load_page 안(화면 꺼짐)에서 조각 타일 올리고 칸 채우기
;  조각 표는 gen_assets.mjs + dyn_weather.mjs 가 200 페이지와 같은 뱅크에 만든다.
;  구역은 지금 東京(130010) 고정. 800 설정에서 고르게 되면 바꿈.
; =====================================================================

.segment "ZEROPAGE"
pp:       .res 2
pw:       .res 1
ph:       .res 1
pxy:      .res 2           ; 네임테이블 안 위치(0~959)
ph32:     .res 1
ttmp2:    .res 1
ttmp3:    .res 1
prow:     .res 1
pcol:     .res 1
pcnt:     .res 1
pbase:    .res 1

.segment "BSS"
wx_len:   .res 1
wx_ok:    .res 1
wx_crc:   .res 4           ; 지난번 본문 CRC (바뀌었는지 보기)
wx_i:     .res 1
wx_e:     .res 1           ; 주간 항목 위치

.segment "WRAM"
wxbuf:    .res 128

WX_SEG_NOTE = 0            ; wx_name 은 MODN 에서만 씀(12/26 코어 정리)
.segment "MODN"

wx_name: .byte "rt/ja/w130010.rt"   ; 날씨는 숫자뿐이라 한국어판도 ja 것을 받음(12/27)
WX_FID = 14

; 받기. 성공 C = 0, 바뀌면 nchanged 의 bit6
.segment "MODN"
fetch_wx:
  lda #<rg_name             ; 고른 구역(region.s)
  sta src
  lda #>rg_name
  sta src+1
  lda #WX_FID
  jsr download
  jcs @f
  lda #WX_FID
  jsr file_open
  jcs @f
  lda #128
  jsr file_read
  jcs @fc
  sta wx_len
  cmp #24
  bcc @bad
  ; 머리 확인
  lda RXBUF+3
  cmp #'F'
  bne @bad
  lda RXBUF+3+3
  cmp #'T'
  bne @bad
  lda RXBUF+3+5
  cmp #3                   ; 날씨
  bne @bad
  ; 본문 CRC
  jsr crc_init
  ldy #16
: lda RXBUF+3,y
  jsr crc_byte
  iny
  cpy wx_len
  bne :-
  ldy #0
  ldx #0
: lda crc,x
  eor #$FF
  cmp RXBUF+3+12,x
  bne @bad
  inx
  cpx #4
  bne :-
  ; 지난번과 같은지
  ldx #0
  ldy #0
: lda RXBUF+3+12,x
  cmp wx_crc,x
  beq :+
  iny
: sta wx_crc,x
  inx
  cpx #4
  bne :--
  ldx #0
: lda RXBUF+3,x
  sta wxbuf,x
  inx
  cpx wx_len
  bne :-
  lda wx_ok
  beq :+                   ; 처음 받은 것도 「바뀜」
  cpy #0
  beq @same
: lda #1
  sta wx_ok
  lda nchanged
  ora #64
  sta nchanged
@same:
  jsr rx_ack
  jsr file_close
  clc
  rts
@bad:
  jsr rx_ack
@fc:
  jsr file_close
@f:
  sec
  rts

; ---------------------------------------------------------------------
; 조각 하나 놓기: pp = 조각(nt w*h 바이트, 그다음 ext w*h 바이트), pw, ph, pxy
.segment "MODP"
put_piece:
  ldx #0                   ; 줄
  ldy #0                   ; pp 안 위치
@row:
  ; PPU 주소 = $2000 + pxy + 줄*32
  lda pxy+1
  ora #$20
  sta PPUADDR
  lda pxy
  sta PPUADDR
  txa
  pha
  ldx pw
: lda (pp),y
  sta PPUDATA
  iny
  dex
  bne :-
  pla
  tax
  ; pxy += 32
  clc
  lda pxy
  adc #32
  sta pxy
  bcc :+
  inc pxy+1
: inx
  cpx ph
  bne @row
  ; ext: 위치를 처음으로 되돌려 같은 순서로
  sec
  lda pxy
  sbc ph32
  sta pxy
  lda pxy+1
  sbc #0
  sta pxy+1
  ldx #0
@erow:
  clc
  lda pxy
  sta tmp
  lda pxy+1
  adc #>EXT
  sta tmp+1
  sty ttmp2
  txa
  pha
  ldx pw
  lda #0
  sta ttmp3
: ldy ttmp2
  lda (pp),y
  ldy ttmp3
  sta (tmp),y
  inc ttmp2
  inc ttmp3
  dex
  bne :-
  ldy ttmp2
  pla
  tax
  clc
  lda pxy
  adc #32
  sta pxy
  bcc :+
  inc pxy+1
: inx
  cpx ph
  bne @erow
  rts

; 조각 고르기: A = 값 번호, X = 종류 → pp, pw, ph.  (pxy 는 부르는 쪽이)
pick:
  tay
  lda kind_lo_lo,x
  sta tmp
  lda kind_lo_hi,x
  sta tmp+1
  lda (tmp),y
  pha
  lda kind_hi_lo,x
  sta tmp
  lda kind_hi_hi,x
  sta tmp+1
  lda (tmp),y
  sta pp+1
  pla
  sta pp
  lda kind_w,x
  sta pw
  lda kind_h,x
  sta ph
  ; ph*32 (ext 되돌리기용)
  asl
  asl
  asl
  asl
  asl
  sta ph32
  rts

K_DATE = 0
K_WD = 1
K_ICON = 2
K_HI = 3
K_LO = 4
K_POP = 5
K_NICON = 6
K_NT = 7
K_NPOP = 8
kind_lo_lo: .byte <wx_date_lo, <wx_wd_lo, <wx_icon_lo, <wx_hi_lo, <wx_lo_lo, <wx_pop_lo, <wx_nicon_lo, <wx_nt_lo, <wx_npop_lo
kind_lo_hi: .byte >wx_date_lo, >wx_wd_lo, >wx_icon_lo, >wx_hi_lo, >wx_lo_lo, >wx_pop_lo, >wx_nicon_lo, >wx_nt_lo, >wx_npop_lo
kind_hi_lo: .byte <wx_date_hi, <wx_wd_hi, <wx_icon_hi, <wx_hi_hi, <wx_lo_hi, <wx_pop_hi, <wx_nicon_hi, <wx_nt_hi, <wx_npop_hi
kind_hi_hi: .byte >wx_date_hi, >wx_wd_hi, >wx_icon_hi, >wx_hi_hi, >wx_lo_hi, >wx_pop_hi, >wx_nicon_hi, >wx_nt_hi, >wx_npop_hi
kind_w:   .byte 2,2,2,3,3,4,2,5,8
kind_h:   .byte 2,2,2,2,2,2,2,2,2

; 놓기: A = 값, X = 종류, 열 = col, 줄 = row
place:
  jsr pick
  ; pxy = row*32 + col
  lda prow
  sta pxy
  lda #0
  sta pxy+1
  .repeat 5
  asl pxy
  rol pxy+1
  .endrepeat
  lda pxy
  clc
  adc pcol
  sta pxy
  bcc :+
  inc pxy+1
: jmp put_piece

; 기온 s8 → 조각 번호 (0x80 = 없음)
temp_idx:
  cmp #$80
  beq @none
  pha
  sec
  sbc #<WX_TMIN            ; v - TMIN
  cmp #WX_TN
  bcc @ok
  ; 범위 밖: 영하 쪽은 가장 낮은 값, 위쪽은 가장 높은 값
  pla
  bmi :+
  lda #WX_TN-1
  rts
: lda #0
  rts
@ok:
  tax
  pla
  txa
  rts
@none:
  lda #WX_TN
  rts

; 강수확률 0~100 → 0~10, 255 = 없음(11)
pop_idx:
  cmp #101
  bcc :+
  lda #11
  rts
: ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: txa
  rts

; ---------------------------------------------------------------------
wx_overlay:
  lda wx_ok
  bne :+
  rts
: ; 조각 타일 → CHR (본문 타일 뒤, WX_BASE 부터)
  lda #<dyn200
  sta src
  lda #>dyn200
  sta src+1
  lda #<WX_BASE
  sta tmp
  lda #>WX_BASE
  sta tmp+1                ; tmp = 지금 타일 번호(0~1023)
  lda #<WX_N
  sta cnt
  lda #>WX_N
  sta cnt+1
@tile:
  lda cnt
  ora cnt+1
  beq @tiles_done
  ; 뱅크 = 4 + 번호/256, 주소 = (번호 & 255) * 16
  lda tmp+1
  clc
  adc #4
  sta CHR0_LO
  lda tmp
  lsr
  lsr
  lsr
  lsr
  sta PPUADDR
  lda tmp
  asl
  asl
  asl
  asl
  sta PPUADDR
  ldy #0
: lda (src),y
  sta PPUDATA
  iny
  cpy #16
  bne :-
  clc
  lda src
  adc #16
  sta src
  bcc :+
  inc src+1
: inc tmp
  bne :+
  inc tmp+1
: lda cnt
  bne :+
  dec cnt+1
: dec cnt
  jmp @tile
@tiles_done:
  ; --- 머리: wxbuf+16 지금 기온, +17 관측 시, +18 D, +19 P
  ; 주간 위치 = 20 + 6D + 4P
  lda wxbuf+18
  asl
  clc
  adc wxbuf+18
  asl                      ; 6D
  sta tmp
  lda wxbuf+19
  asl
  asl
  clc
  adc tmp
  adc #20
  sta wx_e                 ; N 위치
  tax
  lda wxbuf,x
  cmp #8
  bcc :+
  lda #7
: sta wx_i                 ; 그릴 날 수(최대 7)
  inc wx_e                 ; 첫 항목
  lda #0
  sta pcnt
@day:
  lda pcnt
  cmp wx_i
  bne :+
  jmp @now
: ; col = 2 + 4i
  asl
  asl
  clc
  adc #2
  sta pbase
  ; 날짜 [1]
  ldx wx_e
  lda wxbuf+1,x
  beq :+
  cmp #32
  bcs :+
  sec
  sbc #1
  jmp :++
: lda #31
: ldx #K_DATE
  ldy #6
  jsr place_at1
  ; 요일 [2]
  ldx wx_e
  lda wxbuf+2,x
  cmp #7
  bcc :+
  lda #7
: ldx #K_WD
  ldy #8
  jsr place_at1
  ; 아이콘 [3]
  ldx wx_e
  lda wxbuf+3,x
  cmp #6
  bcc :+
  lda #0
: ldx #K_ICON
  ldy #10
  jsr place_at1
  ; 최고 [4]
  ldx wx_e
  lda wxbuf+4,x
  jsr temp_idx
  ldx #K_HI
  ldy #13
  jsr place_at1
  ; 최저 [5]
  ldx wx_e
  lda wxbuf+5,x
  jsr temp_idx
  ldx #K_LO
  ldy #15
  jsr place_at1
  ; 강수 [6]
  ldx wx_e
  lda wxbuf+6,x
  jsr pop_idx
  ldx #K_POP
  ldy #17
  sty prow
  ldy pbase
  sty pcol
  jsr place
  ; 다음
  lda wx_e
  clc
  adc #7
  sta wx_e
  inc pcnt
  jmp @day

@now:
  ; 아이콘 = 오늘(D 첫 항목 [2])
  lda wxbuf+18
  beq :+
  lda wxbuf+20+2
  cmp #6
  bcc :++
: lda #0
: ldx #K_NICON
  ldy #13
  sty pcol
  ldy #21
  sty prow
  jsr place
  ; 기온
  lda wxbuf+16
  jsr temp_idx
  ldx #K_NT
  ldy #16
  sty pcol
  ldy #21
  sty prow
  jsr place
  ; 강수: P 칸 중 오늘·지금 시 이하의 마지막. 없으면 첫 칸
  lda #255
  sta pcnt                 ; 고른 값
  lda wxbuf+19
  beq @np
  sta wx_i
  lda wxbuf+18
  asl
  clc
  adc wxbuf+18
  asl
  clc
  adc #20
  tax                      ; 첫 P 칸
  lda wxbuf+3,x
  sta pcnt
@ploop:
  lda wxbuf,x
  cmp day_m
  bne @pnext
  lda wxbuf+1,x
  cmp day_d
  bne @pnext
  lda hour
  cmp wxbuf+2,x            ; 지금 시 >= 칸의 시
  bcc @pnext
  lda wxbuf+3,x
  sta pcnt
@pnext:
  inx
  inx
  inx
  inx
  dec wx_i
  bne @ploop
@np:
  lda pcnt
  jsr pop_idx
  ldx #K_NPOP
  ldy #22
  sty pcol
  ldy #21
  sty prow
  jsr place
  ; 「週間予報　」 뒤 지역 이름: 글자 타일은 조각 타일 뒤에
  lda #<(WX_BASE+WX_N)
  sta z:dyn
  lda #>(WX_BASE+WX_N)
  sta z:dyn+1
  jmp rg_on_200

; 주간 칸: col = pbase + 1, row = Y
place_at1:
  sty prow
  ldy pbase
  iny
  sty pcol
  jmp place

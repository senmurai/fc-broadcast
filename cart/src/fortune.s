; =====================================================================
;  651 今日の運勢  (main.s 에서 .include)
;   순위: 날짜로 고정(모든 카트가 같은 날 같은 순위). 별·행운 색·물건·한마디: 열 때마다(누른 프레임으로 섞음)
;   문구 조각(별자리·색·물건·한마디)은 gen_assets 가 651 페이지 뱅크에 넣는다.
; =====================================================================

G_DAI = 52
G_I = 53
G_STAR = 54
G_STAR0 = 55

.segment "BSS"
fsign:    .res 1
fseed:    .res 2
frank:    .res 1
fstars:   .res 4
fcol:     .res 1
fitem:    .res 1
fmsg:     .res 1
forder:   .res 12
ft_back:  .res 1

.segment "CODE"
.segment "MODP"
star_col: .byte 6,3,4,6           ; 総合 노랑, 恋愛 분홍, 仕事 초록, 金運 노랑

; 16비트 xorshift → A
rand8:
  lda fseed+1
  lsr
  lda fseed
  ror
  eor fseed+1
  sta fseed+1
  ror
  eor fseed
  sta fseed
  eor fseed+1
  sta fseed+1
  rts

; 0 ~ A-1 의 난수 (rand8 × A 의 위 바이트)
rand_mod:
  sta ttmp2
  jsr rand8
  sta ttmp3
  lda #0
  ldx #8
  lsr ttmp3
: bcc :+
  clc
  adc ttmp2
: ror
  ror ttmp3                ; 다음 비트가 C 로
  dex
  bne :--
  rts

; 날짜 씨앗 → fseed (0 이면 안 됨)
date_seed:
  lda day_d
  sta fseed
  lda day_m
  asl
  asl
  asl
  asl
  asl
  ora fseed
  eor #$C3
  sta fseed
  lda day_m
  lsr
  lsr
  lsr
  sta fseed+1
  lda year
  asl
  ora fseed+1
  eor #$A5
  sta fseed+1
  ora fseed
  bne :+
  inc fseed
: rts

; 650 에서 A: fsign = sel, 값 만들기
fortune_roll:
  lda sel
  sta fsign
  ; --- 순위(날짜): 0~11 섞기
  jsr date_seed
  ldx #11
: txa
  sta forder,x
  dex
  bpl :-
  ldx #11
@sh:
  stx ttmp
  txa
  clc
  adc #1
  jsr rand_mod             ; j = 0..i
  tay
  ldx ttmp
  lda forder,x
  pha
  lda forder,y
  sta forder,x
  pla
  sta forder,y
  dex
  bne @sh
  ldx #0
: lda forder,x
  cmp fsign
  beq :+
  inx
  cpx #12
  bne :-
: inx
  stx frank
  ; --- 나머지(누른 순간): 날짜 씨앗에 프레임·초·별자리를 섞음
  lda frames
  eor fseed
  sta fseed
  lda secs
  asl
  asl
  eor fsign
  eor fseed+1
  sta fseed+1
  ora fseed
  bne :+
  inc fseed
: ldx #0
: stx ttmp
  lda #5
  jsr rand_mod
  clc
  adc #1
  ldx ttmp
  sta fstars,x
  inx
  cpx #4
  bne :-
  lda #PH_COL_N
  jsr rand_mod
  sta fcol
  lda #PH_ITEM_N
  jsr rand_mod
  sta fitem
  lda #PH_MSG_N
  jsr rand_mod
  sta fmsg
  rts

; 문구 조각(1비트, [열][열마다 16바이트]) 쓰기: A/X = 주소
put_phrase:
  sta gp
  stx gp+1
  ldy #0
  lda (gp),y
  beq @end
  sta ttmp
  inc gp
  bne :+
  inc gp+1
: lda gp
  clc
  adc #8
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  jsr put_col
  clc
  lda gp
  adc #16
  sta gp
  bcc :+
  inc gp+1
: dec ttmp
  bne :--
@end:
  rts

; load_page 안(651 의 ROM 뱅크가 $8000)
ft_overlay:
  ; 별자리 (노랑) 「今日の運勢　」 뒤
  lda #6
  jsr set_color
  lda #13
  sta tcol
  lda #4
  sta trow
  ldy fsign
  lda ph_sign_lo,y
  ldx ph_sign_hi,y
  jsr put_phrase
  ; 순위 「第3位」 (3위까지 노랑)
  lda #7
  ldx frank
  cpx #4
  bcs :+
  lda #6
: jsr set_color
  ldx #0
  lda #G_DAI
  jsr tb_put
  lda frank
  clc
  jsr tb_num
  lda #G_I
  jsr tb_put
  jsr tb_end
  lda #2
  sta tcol
  lda #7
  sta trow
  jsr put_tbuf
  ; 별 4줄
  lda #0
  sta pcnt
@st:
  ldx pcnt
  lda star_col,x
  jsr set_color
  ldx pcnt
  lda fstars,x
  sta ttmp
  ldx #0
  ldy #0
: lda #G_STAR
  cpy ttmp
  bcc :+
  lda #G_STAR0
: sta tbuf,x
  inx
  iny
  cpy #5
  bne :--
  jsr tb_end
  lda #10
  sta tcol
  lda pcnt
  asl
  clc
  adc #10
  sta trow
  jsr put_tbuf
  inc pcnt
  lda pcnt
  cmp #4
  bne @st
  ; 행운의 색 (그 색으로)
  ldy fcol
  lda ph_col_c,y
  jsr set_color
  lda #20
  sta tcol
  lda #19
  sta trow
  ldy fcol
  lda ph_col_lo,y
  ldx ph_col_hi,y
  jsr put_phrase
  ; 행운의 물건 (흰)
  lda #7
  jsr set_color
  lda #20
  sta tcol
  lda #21
  sta trow
  ldy fitem
  lda ph_item_lo,y
  ldx ph_item_hi,y
  jsr put_phrase
  ; 한마디 (초록)
  lda #4
  jsr set_color
  lda #2
  sta tcol
  lda #23
  sta trow
  ldy fmsg
  lda ph_msg_lo,y
  ldx ph_msg_hi,y
  jmp put_phrase

; 651 에서 B 로 650 에 돌아왔으면 그 별자리에 커서, 고르는 중 상태로
ft_on_go:
  lda ft_back
  beq @no
  lda #0
  sta ft_back
  lda pidx
  cmp #FM_IDX
  bne @no
  lda fsign
  sta sel
  lda #1
  sta act
@no:
  rts

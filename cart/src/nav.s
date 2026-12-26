; =====================================================================
;  조작 보조 (MODX)
;   net_input   : 받는 동안(net_idle)에도 버튼 처리. 통신을 쓰는 일은 막고(esp_busy) 끝난 뒤 net_after 가 처리
;   ret_push / ret_restore : A 로 들어간 페이지에서 돌아올 때 커서(sel·act)를 되살리는 작은 스택
;   set_from_topic : 900 에서 메뉴로 나갈 때 보고 있던 주제에 커서
;   val_marks   : 값 줄(←→ 로 바뀌는 줄)에 커서가 있으면 값 양쪽에 ◀ ▶ (OAM 62·63)
; =====================================================================

.segment "BSS"
RS_MAX = 4
rs_n:     .res 1
rs_pg:    .res RS_MAX
rs_sel:   .res RS_MAX
rs_act:   .res RS_MAX
nsv_buf:  .res 40

.segment "MODX"
; 받는 도중 끼어든 조작이 망가뜨릴 수 있는 임시 ZP(받기 코드가 기다리는 사이에도 들고 있을 수 있는 것)
nsv_tab:
  .byte ptr, ptr+1, src, src+1, cnt, cnt+1, tmp, tmp+1, ttmp, far_vec, far_vec+1
  .byte tmp2, tmp2+1, stab, stab+1, asct, asct+1
  .byte tcol, trow, tpal, tk, gp, gp+1, gq, gq+1
  .byte pp, pp+1, pw, ph, pxy, pxy+1, ph32, ttmp2, ttmp3, prow, pcol, pcnt, pbase
NSV = * - nsv_tab
.assert NSV <= 40, error, "nsv_buf"

net_input:
  bit nest
  bmi @x
  lda padnew
  beq @x
  ldx #NSV-1
: ldy nsv_tab,x
  lda a:$0000,y
  sta nsv_buf,x
  dex
  bpl :-
  lda prg_lo               ; 받기 코드의 $8000 (PRG-RAM 등)
  pha
  lda prg_hi
  pha
  lda main_lo              ; 화면 쪽 $8000 으로 (그림자 먼저: NMI 가 곡 뱅크를 놓았다 되돌릴 때 맞게)
  sta prg_lo
  sta PRG8_LO
  lda main_hi
  sta prg_hi
  sta PRG8_HI
  lda #$80
  sta nest
  lda mode900              ; 900 에서는 아무 버튼 → 메뉴
  beq :+
  jsr exit_900
  jmp :++
: jsr handle_input
: lda #0
  sta nest
  lda prg_lo               ; 페이지가 바뀌었으면 그 뱅크를 기억
  sta main_lo
  lda prg_hi
  sta main_hi
  pla
  sta prg_hi
  sta PRG8_HI
  pla
  sta prg_lo
  sta PRG8_LO   ; (그림자 먼저)
  ldx #NSV-1
: ldy nsv_tab,x
  lda nsv_buf,x
  sta a:$0000,y
  dex
  bpl :-
@x:
  rts

; do_sync: 받기가 끝난 뒤. 끼어든 조작이 통신을 못 했으면 설정 저장 + 지금 페이지 다시 그리기
net_after:
  lda esp_missed
  beq @x
  lda #0
  sta esp_missed
  lda ncount
  pha
  FAR rg_save
  FAR bd_save
  lda mode900
  bne :+
  jsr load_page
: pla
  sta ncount
@x:
  rts

; A 로 다른 페이지에 들어갈 때(X = 갈 곳, 그대로 둠): 지금 페이지·커서를 쌓음
ret_push:
  ldy rs_n
  cpy #RS_MAX
  bcc @put
  ldy #0                   ; 가득 차면 가장 오래된 것 버림
: lda rs_pg+1,y
  sta rs_pg,y
  lda rs_sel+1,y
  sta rs_sel,y
  lda rs_act+1,y
  sta rs_act,y
  iny
  cpy #RS_MAX-1
  bne :-
@put:
  lda pidx
  sta rs_pg,y
  lda sel
  sta rs_sel,y
  lda act
  sta rs_act,y
  iny
  sty rs_n
  rts

; load_page(menu_restore 뒤): 쌓인 것 중 지금 페이지가 있으면 그 커서로(C = 1 이면 menu_restore 가 이미 맞춤)
ret_restore:
  php
  ldy rs_n
@f:
  dey
  bmi @none
  lda rs_pg,y
  cmp pidx
  bne @f
  sty rs_n                 ; 그 위는 버림
  plp
  bcs @x
  lda pidx                 ; 자기 커서 처리가 있는 페이지
  cmp #RL_IDX
  beq @x
  cmp #AL_IDX
  beq @x
  cmp #FM_IDX
  beq @x
  cmp #SL_IDX
  beq @x
.if TRAFFIC
  cmp #TL_IDX
  beq @x
.endif
  lda rs_sel,y
  cmp nlinks
  bcc :+
  lda #0
: sta sel
  lda rs_act,y
  sta act
@x:
  rts
@none:
  plp
  rts

; 900 → 메뉴: 보던 페이지의 주제(부모가 메뉴인 페이지)에 커서
set_from_topic:
  ldx pidx
@l:
  lda t_parent,x
  cmp #$FF
  beq @n                   ; 메뉴 자신
  cmp #IDX_MENU
  beq @t
  tax
  jmp @l
@t:
  stx menu_from
@n:
  rts

; 값 줄 표: 페이지, 줄(sel, $FF = 모든 줄), ◀ 의 x. ▶ 는 x = 242
vm_tab:
  .byte SET_IDX, 0, 184    ; 言語
  .byte SET_IDX, 5, 198    ; 待受までの時間
  .byte ALM_IDX, 0, 206    ; アラーム
  .byte ALM_IDX, 1, 190    ; 時刻
  .byte ALM_IDX, 2, 206    ; 時報
  .byte ALM_IDX, 3, 86     ; 音
  .byte OYE_IDX, 0, 206    ; おやすみ通知
  .byte OYE_IDX, 1, 190    ; お知らせ時刻
  .byte GE_IDX, $FF, 140   ; 510 収集日の設定(모든 줄)
  .byte BM_IDX, $FF, 198   ; 840 2Pブックマーク(모든 줄)
  .byte $FF

val_marks:
  lda #$FF
  sta oam+248
  sta oam+252
  lda oam                  ; 커서가 안 보이면 없음
  cmp #$F0
  bcs @x
  lda pidx                 ; 510 묻기 창이 떠 있으면 없음
  cmp #GE_IDX
  bne :+
  lda ge_ask
  bne @x
:
  ldx #0
@lp:
  lda vm_tab,x
  cmp #$FF
  beq @x
  cmp pidx
  bne @nx
  lda vm_tab+1,x
  cmp #$FF
  beq @hit
  cmp sel
  beq @hit
@nx:
  inx
  inx
  inx
  bne @lp
@hit:
  lda vm_tab+2,x
  cpx #5*3                 ; 750 音: チャイム 는 짧아서 ◀ 를 오른쪽으로
  bne :+
  ldy al_snd
  bne :+
  lda #166
: sta oam+251
  lda #242
  sta oam+255
  lda oam
  sta oam+248
  sta oam+252
  lda #$FF                 ; 커서와 같은 ▶ (◀ 는 좌우 뒤집기)
  sta oam+249
  sta oam+253
  lda oam+2
  sta oam+254
  ora #$40
  sta oam+250
@x:
  rts

; ---------------------------------------------------------------------
; 840 2P ブックマーク: 십자 4방향(↑↓←→)에 페이지 번호. 설정 파일 41~48바이트(아래·위)
.segment "BSS"
bm_lo:    .res 4
bm_hi:    .res 4

.segment "MODX"
; 고를 수 있는 페이지(0 = なし). 목업 BM_LIST 와 같은 순서
bm_list_lo:
  .byte <0, <100, <200, <300, <400, <401, <500, <510, <650, <651, <660, <680, <681, <682, <683, <700, <701, <750, <800, <810, <821, <830, <850, <900
bm_list_hi:
  .byte >0, >100, >200, >300, >400, >401, >500, >510, >650, >651, >660, >680, >681, >682, >683, >700, >701, >750, >800, >810, >821, >830, >850, >900
BM_N = * - bm_list_hi
bm_def_lo: .byte <681, <100, <682, <683
bm_def_hi: .byte >681, >100, >682, >683

bm_defaults:
  ldx #3
: lda bm_def_lo,x
  sta bm_lo,x
  lda bm_def_hi,x
  sta bm_hi,x
  dex
  bpl :-
  rts

; ←→·A: sel 줄의 값을 목록에서 앞뒤로. 저장하고 다시 그림
bm_step:
  ldx sel
  ldy #BM_N-1              ; 지금 값의 목록 위치(없으면 0 = なし)
: lda bm_list_lo,y
  cmp bm_lo,x
  bne :+
  lda bm_list_hi,y
  cmp bm_hi,x
  beq :++
: dey
  bpl :--
  iny
: lda padnew
  and #BTN_LEFT
  beq @up
  dey
  bpl @set
  ldy #BM_N-1
  bne @set
@up:
  iny
  cpy #BM_N
  bcc @set
  ldy #0
@set:
  lda bm_list_lo,y
  sta bm_lo,x
  lda bm_list_hi,y
  sta bm_hi,x
  lda #120                 ; 2초 뒤 저장
  sta sv_due
  stx pcnt                 ; 그 줄 값 칸만
  jsr vc_begin
  jsr bm_val
  jmp vc_end

; load_page 안: 값 4줄(6·8·10·12행, 30열 끝에 맞춤, 하늘색) 「P681」 / 「-」
bm_overlay:
  jsr vc_reset
  lda #0
  sta pcnt
@row:
  lda pcnt
  asl
  clc
  adc #6
  sta trow
  lda #26                  ; 값 칸 26~29열
  sta tcol
  lda #4
  jsr vc_rsv
  jsr vc_begin
  jsr bm_val
  jsr vc_end_now
  inc pcnt
  lda pcnt
  cmp #4
  bne @row
  rts

; 840 값 칸 pcnt: 「P681」 / 「-」 (하늘, 30열 끝)
bm_val:
  lda #5
  jsr set_color
  ldy pcnt
  ldx #0
  lda bm_lo,y
  ora bm_hi,y
  bne :+
  lda #G_DASH
  jsr tb_put
  jmp @end
: lda #G_P
  jsr tb_put
  ldy pcnt                 ; 백의 자리(16비트 빼기)
  lda bm_lo,y
  sta ttmp2
  lda bm_hi,y
  ldy #0
@h:
  pha
  lda ttmp2
  sec
  sbc #100
  sta ttmp3
  pla
  sbc #0
  bcc @h2
  pha
  lda ttmp3
  sta ttmp2
  pla
  iny
  bne @h
@h2:
  tya
  jsr tb_put
  lda ttmp2
  ldy #0
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: pha
  tya
  jsr tb_put
  pla
  jsr tb_put
@end:
  jsr tb_end
  lda #30
  jmp put_tbuf_right

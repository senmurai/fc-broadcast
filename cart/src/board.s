; =====================================================================
;  700 伝言板 / 701 伝言を書く / 702 この伝言を  (main.s 에서 .include, 예비 모듈 MODX)
;   글 = (정해진 글 번호, 보낸 사람 번호) 최대 8개, 새 글이 맨 위. 설정 파일(ESP 22)에 함께 저장
;   문구 조각(bdt_*, bds_*)은 gen_assets 가 MODX 에
; =====================================================================

.segment "BSS"
bd_n:     .res 1
bd_p:     .res 8
bd_s:     .res 8
bd_sel:   .res 1           ; 702 에서 다루는 글
bd_snd:   .res 1           ; 701 보낸 사람

.segment "MODX"

; 처음 값(리셋에서, rg_defaults 가 부름)
bd_defaults:
  ldx #BD_DEF_N
  stx bd_n
  beq :++                  ; 기본 글 없음
  dex
: lda bd_def_p,x
  sta bd_p,x
  lda bd_def_s,x
  sta bd_s,x
  dex
  bpl :-
: lda #0
  sta bd_snd
  rts

; 700 그리기 + 링크 표(커서 0열)
bd_overlay:
  ; 「＋ 新しく書く」 (하늘)
  lda #5
  jsr set_color
  lda #2
  sta tcol
  lda #4
  sta trow
  lda #<bd_new
  ldx #>bd_new
  jsr put_phrase
  lda #0
  sta links
  lda #4
  sta links+1
  lda #<701
  sta links+2
  lda #>701
  sta links+3
  ; 글
  ldx #0
@m:
  cpx bd_n
  bne :+
  jmp @done
: stx pbase
  txa
  asl
  clc
  adc #7
  sta trow
  lda #2
  sta tcol
  lda #7
  jsr set_color
  ldx pbase
  ldy bd_p,x
  lda bdt_lo,y
  ldx bdt_hi,y
  jsr put_phrase
  ; 「 - 보낸 사람」 (노랑)
  lda #6
  jsr set_color
  inc tcol
  ldx #0
  lda #G_DASH
  jsr tb_put
  jsr tb_end
  jsr put_tbuf
  inc tcol
  ldx pbase
  ldy bd_s,x
  lda bds_lo,y
  ldx bds_hi,y
  jsr put_phrase
  ; 링크 (→ 702)
  lda pbase
  clc
  adc #1
  asl
  asl
  tax
  lda #0
  sta links,x
  lda trow
  sta links+1,x
  lda #<702
  sta links+2,x
  lda #>702
  sta links+3,x
  ldx pbase
  inx
  jmp @m
@done:
  inx
  stx nlinks
  rts

; 701: 差出人 값 (하늘, 30열 끝)
bw_overlay:
  lda #5
  jsr set_color
  ldy bd_snd
  lda bds_lo,y
  ldx bds_hi,y
  sta gp
  stx gp+1
  ldy #0
  lda (gp),y
  sta tmp
  lda #30
  sec
  sbc tmp
  sta tcol
  lda #6
  sta trow
  ldy bd_snd
  lda bds_lo,y
  ldx bds_hi,y
  jmp put_phrase

; 700 에서 A: 고른 글 번호 기억
bd_on_a:
  lda sel
  sec
  sbc #1
  sta bd_sel
  rts

; 701 / 702 버튼
bd_input:
  lda pidx
  cmp #BW_IDX
  beq @w
  ; --- 702: A 消す / もどる, B 700
  lda padnew
  and #BTN_A
  beq @ab
  lda sel
  jne @back
  ; 지우기: bd_sel 뒤를 당김
  ldx bd_sel
  cpx bd_n
  jcs @back
: inx
  cpx bd_n
  bcs :+
  lda bd_p,x
  sta bd_p-1,x
  lda bd_s,x
  sta bd_s-1,x
  jmp :-
: dec bd_n
  FAR rg_save
  jmp @back
@ab:
  lda padnew
  and #BTN_B
  jne @back
  jmp @ud
@w:
  ; --- 701: ←→ 보낸 사람(0번 줄), A 정해진 글 올리기, B 700
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @wa
  lda sel
  bne @wa
  lda padnew
  and #BTN_RIGHT
  beq :+
  ldx bd_snd
  inx
  cpx #BD_NSND
  bcc :++
  ldx #0
  beq :++
: ldx bd_snd
  dex
  bpl :+
  ldx #BD_NSND-1
: stx bd_snd
  jmp load_page
@wa:
  lda padnew
  and #BTN_A
  beq @wb
  lda sel
  beq @wb
  ; 맨 위에 넣기(8개 넘으면 맨 아래 버림)
  ldx bd_n
  cpx #8
  bcc :+
  ldx #7
: stx tmp
: cpx #0
  beq :+
  lda bd_p-1,x
  sta bd_p,x
  lda bd_s-1,x
  sta bd_s,x
  dex
  jmp :-
: lda sel
  sec
  sbc #1
  sta bd_p
  lda bd_snd
  sta bd_s
  ldx tmp
  inx
  stx bd_n
  FAR rg_save
  jmp @back
@wb:
  lda padnew
  and #BTN_B
  bne @back
@ud:
  ; ↑↓ 는 보통 목록처럼
  lda padnew
  and #(BTN_UP|BTN_DOWN)
  beq @x
  lda padnew
  and #BTN_UP
  beq :+
  lda sel
  bne @dec
  lda nlinks
@dec:
  sec
  sbc #1
  sta sel
  jmp cursor_moved
: ldx sel
  inx
  cpx nlinks
  bcc :+
  ldx #0
: stx sel
  jmp cursor_moved
@x:
  rts
@back:
  lda #BD_IDX
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jmp load_page

; 900: 최신 글 한 줄(봉투 + 「글 - 보낸 사람」), trow 는 부르는 쪽이
bd_line_900:
  lda bd_n
  bne :+
  rts
: ; 봉투(분홍) 1열: 위 타일 = 봉투, 아래 = 빈칸
  lda #3
  jsr set_color
  lda #1
  sta tcol
  lda #<bd_env
  sta gp
  lda #>bd_env
  sta gp+1
  lda #<(bd_env+8)          ; 아래 타일은 빈칸
  sta gq
  lda #>(bd_env+8)
  sta gq+1
  jsr put_col
  lda #3
  sta tcol
  lda #7
  jsr set_color
  ldy bd_p
  lda bdt_lo,y
  ldx bdt_hi,y
  jsr put_phrase
  inc tcol
  ldx #0
  lda #G_DASH
  jsr tb_put
  jsr tb_end
  jsr put_tbuf
  inc tcol
  ldy bd_s
  lda bds_lo,y
  ldx bds_hi,y
  jmp put_phrase

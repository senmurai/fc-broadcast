; =====================================================================
;  500 ごみ収集 / 510 収集日の設定 / 900 날짜 줄의 오늘 종류  (main.s 에서 .include, 페이지 모듈)
;   gb[요일*2 + j] = 종류 번호(0 없음 … GB_NT-1). 설정 파일(ESP 22)에 함께 저장
;   짧은 이름(gbs_*, 색 gbs_col)은 MODP, 510 의 긴 이름(gbl_*)은 510 페이지 뱅크
; =====================================================================

.segment "BSS"
gb:       .res 14
gl_idx:   .res 1
gl_top:   .res 1
gb_wd:    .res 1
gb_n:     .res 1
gl_wd:    .res 1
gb_p:     .res 2

.segment "MODP"
gb_cx:    .byte 23,2,9,16,2,9,16           ; 요일(0 = 日) → 칸 왼쪽 열 (목업 GB_WEEK)
gb_cy:    .byte 14,7,7,7,14,14,14

; 문구 조각(A/X)의 열 수 → A
ph_cols:
  sta gp
  stx gp+1
  ldy #0
  lda (gp),y
  rts

; 500 그리기
gb_overlay:
  jsr weekday
  sta gb_wd
  ldx #0
@day:
  stx pbase                ; 요일
  lda #0
  sta gb_n
  lda #0
  sta pcnt                 ; j
@slot:
  lda pbase
  asl
  ora pcnt
  tax
  lda gb,x
  beq @next
  pha
  tay
  lda gbs_col,y
  jsr set_color
  pla
  tay
  lda gbs_lo,y
  ldx gbs_hi,y
  sta gb_p
  stx gb_p+1
  jsr ph_cols              ; 가운데: 칸 7열
  sta tmp
  lda #7
  sec
  sbc tmp
  lsr
  ldx pbase
  clc
  adc gb_cx,x
  sta tcol
  lda gb_n
  asl
  clc
  adc gb_cy,x
  adc #2
  sta trow
  lda gb_p
  ldx gb_p+1
  jsr put_phrase
  inc gb_n
@next:
  inc pcnt
  lda pcnt
  cmp #2
  bne @slot
  lda gb_n
  bne :+
  lda #7                   ; 없는 날 「―」
  jsr set_color
  ldx pbase
  lda gb_cx,x
  clc
  adc #2
  sta tcol
  lda gb_cy,x
  clc
  adc #2
  sta trow
  lda #<gb_dash
  ldx #>gb_dash
  jsr put_phrase
: ldx pbase
  inx
  cpx #7
  beq :+
  jmp @day
: ; 오늘 칸: 흰 테두리(스프라이트 24개 = 위·아래 7개씩 + 양옆 5줄)
  ldx gb_wd
  lda gb_cx,x
  asl
  asl
  asl
  sta gb_p                 ; X0
  lda gb_cy,x
  asl
  asl
  asl
  sec
  sbc #5                   ; 맨 위 y - 1 (OAM)
  sta gb_p+1
  ldy #4
  ; 위·아래 줄
  ldx #0
@hz:
  lda gb_p+1
  sta oam,y
  clc
  adc #48
  sta oam+28,y             ; 아래 줄은 7개 뒤 (7×4)
  lda #$F1
  cpx #0
  bne :+
  lda #$F0
: cpx #6
  bne :+
  lda #$F2
: sta oam+1,y
  clc
  adc #5                   ; F0→F5, F1→F6, F2→F7
  sta oam+29,y
  lda #0
  sta oam+2,y
  sta oam+30,y
  txa
  asl
  asl
  asl
  clc
  adc gb_p
  sta oam+3,y
  sta oam+31,y
  iny
  iny
  iny
  iny
  inx
  cpx #7
  bne @hz
  ; 양옆(5줄)
  tya
  clc
  adc #28
  tay
  ldx #1
@vt:
  txa
  asl
  asl
  asl
  clc
  adc gb_p+1
  sta oam,y
  sta oam+4,y
  lda #$F3
  sta oam+1,y
  lda #$F4
  sta oam+5,y
  lda #0
  sta oam+2,y
  sta oam+6,y
  lda gb_p
  sta oam+3,y
  clc
  adc #48
  sta oam+7,y
  tya
  clc
  adc #8
  tay
  inx
  cpx #6
  bne @vt
  rts

; ---------------------------------------------------------------------
; 510: 오늘부터 7일 × 2칸 목록
gl_on_go:
  lda pidx
  cmp #GE_IDX
  bne :+
  lda #0
  sta gl_idx
  sta gl_top
: rts

; 항목 k(A) → 요일 X, 칸 j(Y), 날짜 A
gl_item:
  pha
  and #1
  tay
  pla
  lsr
  sta tmp                  ; 며칠 뒤
  clc
  adc gb_wd
  jsr mod7
  tax
  ; 날짜 = 오늘 + d (달 넘김)
  lda day_d
  clc
  adc tmp
  sta tmp
  stx tmp+1
  ldx day_m
  lda mdays-1,x
  cpx #2
  bne @set
  lda year
  and #3
  bne @f28
  lda #29
  bne @set
@f28:
  lda #28
@set:
  sta pcnt                 ; 이달 날 수
  lda tmp
  cmp pcnt
  beq :+
  bcc :+
  sec
  sbc pcnt
: ldx tmp+1
  rts

; 「24日（木）」 → tbuf (A = 날짜, X = 요일)
gl_label:
  pha
  txa
  pha
  ldx #0
  pla
  sta ttmp
  pla
  clc
  jsr tb_num
  lda #G_HI
  jsr tb_put
  lda #25
  jsr tb_put
  ldy ttmp
  lda wd_glyph,y
  jsr tb_put
  lda #26
  jsr tb_put
  jmp tb_end

ge_overlay:
  jsr weekday
  sta gb_wd
  lda #14
  sec
  sbc gl_top
  cmp #8
  bcc :+
  lda #8
: sta nlinks
  lda gl_idx
  sec
  sbc gl_top
  sta sel
  lda #0
  sta pbase                ; 줄
@row:
  lda pbase
  asl
  clc
  adc #6
  sta trow
  lda pbase
  clc
  adc gl_top
  sta pw                   ; 항목 k
  jsr gl_item              ; X 요일, Y 칸, A 날짜
  sty gb_n
  stx gl_wd
  jsr gl_label
  lda #7
  jsr set_color
  lda #4
  sta tcol
  lda gb_n
  bne :+
  jsr put_tbuf             ; 1칸: 날짜 + 「 1」
  inc tcol
  lda #1
  jmp :++
: jsr tbuf_cols            ; 2칸: 같은 폭만큼 띄우고 「 2」
  clc
  adc #5
  sta tcol
  lda #2
: ldx #0
  clc
  jsr tb_num
  jsr tb_end
  jsr put_tbuf
  ; 오른쪽: 종류 이름(하늘)
  lda #5
  jsr set_color
  lda gl_wd
  asl
  ora gb_n
  tax
  ldy gb,x
  lda gbl_lo,y
  ldx gbl_hi,y
  sta gb_p
  stx gb_p+1
  jsr ph_cols
  sta tmp
  lda #30
  sec
  sbc tmp
  sta tcol
  lda gb_p
  ldx gb_p+1
  jsr put_phrase
  inc pbase
  lda pbase
  cmp nlinks
  beq :+
  jmp @row
: ; ▲▼
  lda #5
  jsr set_color
  lda gl_top
  beq :+
  ldx #0
  lda #G_UP
  jsr tb_put
  jsr tb_end
  lda #30
  sta tcol
  lda #4
  sta trow
  jsr put_tbuf
: lda gl_top
  bne :+
  ldx #0
  lda #G_DOWN
  jsr tb_put
  jsr tb_end
  lda #30
  sta tcol
  lda #22
  sta trow
  jsr put_tbuf
: rts

; 510 버튼: ↑↓ 이동(14칸, 돌아감), ←→ 종류 바꾸기, B 500
ge_input:
  lda padnew
  and #BTN_UP
  beq @dn
  ldx gl_idx
  bne :+
  ldx #14
: dex
  stx gl_idx
  jmp @moved
@dn:
  lda padnew
  and #BTN_DOWN
  beq @lr
  ldx gl_idx
  inx
  cpx #14
  bcc :+
  ldx #0
: stx gl_idx
  jmp @moved
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @b
  jsr weekday
  sta gb_wd
  lda gl_idx
  jsr gl_item
  stx ttmp2
  tya
  sta gb_n
  lda ttmp2
  asl
  ora gb_n
  tax
  lda padnew
  and #BTN_RIGHT
  beq :+
  inc gb,x
  lda gb,x
  cmp #GB_NT
  bcc @sv
  lda #0
  sta gb,x
  jmp @sv
: dec gb,x
  bpl @sv
  lda #GB_NT-1
  sta gb,x
@sv:
  FAR rg_save
  jmp load_page
@b:
  lda padnew
  and #BTN_B
  beq @sel
  ldx pidx
  stx menu_from
  lda t_parent,x
  sta pidx
  lda #0
  sta sel
  jsr reset_act
  jmp load_page
@sel:
  lda padnew
  and #BTN_SELECT
  beq :+
  lda #1
  jmp do_sync
: rts
@moved:
  ; 한 쪽(8줄 = 4일)씩: 쪽이 바뀔 때만 다시 그림
  lda #0
  ldx gl_idx
  cpx #8
  bcc :+
  lda #8
: cmp gl_top
  beq :+
  sta gl_top
  jmp load_page
: lda gl_idx
  sec
  sbc gl_top
  sta sel
  jmp cursor_moved

; 900: 날짜(tbuf) + 오늘 종류를 한 줄 가운데에 (trow 는 부르는 쪽이)
gb_date_line:
  jsr weekday
  sta gb_wd
  jsr tbuf_cols
  sta pw                   ; 날짜 폭
  sta pcnt                 ; 전체 폭
  lda #0
  sta gb_n
@w:
  lda gb_wd
  asl
  ora gb_n
  tax
  ldy gb,x
  beq :++
  lda gbs_lo,y
  ldx gbs_hi,y
  jsr ph_cols
  sec                      ; +1 (사이)
  adc pcnt
  sta pcnt
  lda gb_n                 ; 첫 종류 앞에는 한 칸 더
  bne :+
  inc pcnt
:
: inc gb_n
  lda gb_n
  cmp #2
  bne @w
  lda pcnt
  lsr
  sta tmp
  lda #16
  sec
  sbc tmp
  sta tcol
  lda #7
  jsr set_color
  jsr put_tbuf
  inc tcol
  inc tcol
  lda #0
  sta gb_n
@t:
  lda gb_wd
  asl
  ora gb_n
  tax
  ldy gb,x
  beq @tn
  sty pw
  lda gbs_col,y
  jsr set_color
  ldy pw
  lda gbs_lo,y
  ldx gbs_hi,y
  jsr put_phrase
  inc tcol
@tn:
  inc gb_n
  lda gb_n
  cmp #2
  bne @t
  rts

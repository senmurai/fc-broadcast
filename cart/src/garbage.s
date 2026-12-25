; =====================================================================
;  500 ごみ収集 / 510 収集日の設定 / 900 날짜 줄의 오늘 종류  (main.s 에서 .include, 페이지 모듈)
;   gb[요일*2 + j] = 종류 번호(0 없음 … GB_NT-1). 설정 파일(ESP 22)에 함께 저장
;   짧은 이름(gbs_*, 색 gbs_col)은 MODP, 510 의 긴 이름(gbl_*)은 510 페이지 뱅크
;   「この日だけ」(12/25): go_m/go_d/go_t[요일*2 + j] = 그 날짜(월·일)에만 쓰는 종류. go_d = 0 이면 없음.
;     오늘부터 7일 안의 그 요일 날짜와 월·일이 같을 때만 쓰고, 다르면(날짜가 지남) 지움. 510 에서 A → 「毎週くり返す / この日だけ」
; =====================================================================

.segment "BSS"
gb:       .res 14
gl_idx:   .res 1
gl_top:   .res 1
gb_wd:    .res 1
gb_n:     .res 1
gl_wd:    .res 1
gb_p:     .res 2
go_m:     .res 14
go_d:     .res 14
go_t:     .res 14
ge_ask:   .res 1           ; 1 = 510 묻기 창
ge_asel:  .res 1           ; 0 毎週, 1 この日だけ
ge_x:     .res 1
ge_r:     .res 1
ge_one:   .res 1
ge_dd:    .res 1
ge_ry:    .res 1
ge_t0:    .res 2
gr_j:     .res 1
gr_n:     .res 1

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
  jsr gb_eff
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
  sta ge_ask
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
  FAR vc_reset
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
  ; 오른쪽: 종류 이름 + この日だけ 「1回」 = 값 칸(18~29열), 줄 번호 = 칸 번호
  lda #18
  sta tcol
  lda #12
  FAR vc_rsv
  FAR vc_begin
  jsr ge_val
  FAR vc_end_now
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
: lda ge_ask
  beq :+
  jmp ge_box
: rts

; 510 버튼: ↑↓ 이동(14칸, 돌아감), ←→ 종류 바꾸기, B 500
ge_input:
  lda ge_ask
  beq @norm
  jmp ge_ask_input
@norm:
  lda padnew               ; A: 「毎週くり返す / この日だけ」 묻기
  and #BTN_A
  beq :+
  jsr ge_cur_x
  jsr gb_eff
  sty ge_asel              ; 지금 この日だけ 면 그쪽에 커서
  lda #1
  sta ge_ask
  jmp load_page
: lda padnew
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
  jsr ge_cur_x
  jsr gb_eff               ; この日だけ 가 있으면 그것을 바꿈
  ldx ge_x
  cpy #0
  beq @wk
  lda padnew
  and #BTN_RIGHT
  beq :+
  inc go_t,x
  lda go_t,x
  cmp #GB_NT
  bcc @sv
  lda #0
  sta go_t,x
  jmp @sv
: dec go_t,x
  bpl @sv
  lda #GB_NT-1
  sta go_t,x
  jmp @sv
@wk:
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
  lda #120                 ; 2초 뒤 저장
  sta sv_due
  jmp ge_upd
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
@sel:                      ; SELECT 는 대기화면(idle_tick)
  rts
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
  jsr gb_eff
  tay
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
  jsr gb_eff
  tay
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

; ---------------------------------------------------------------------
; 그날 종류: X = 요일*2 + j → A = 종류(Z 맞춤), Y = 1 이면 この日だけ. gb_wd(오늘 요일)가 맞아 있어야 함
;   pcnt·tmp 는 그대로 둠(부르는 쪽이 씀)
gb_eff:
  stx ge_x
  lda go_d,x
  bne :+
  ldy #0
  lda gb,x
  rts
: lda pcnt
  pha
  lda tmp
  pha
  lda tmp+1
  pha
  txa                      ; 며칠 뒤 = (요일 - 오늘) mod 7 → 항목 k = 며칠*2 + j
  lsr
  sec
  sbc gb_wd
  bcs :+
  adc #7
: asl
  sta ge_r
  txa
  and #1
  ora ge_r
  jsr gl_item              ; A = 날짜
  sta ge_dd
  ldx ge_x
  cmp go_d,x
  bne @old
  ldy day_m                ; 달: 오늘보다 날짜가 작으면 다음 달
  lda ge_dd
  cmp day_d
  bcs :+
  iny
  cpy #13
  bcc :+
  ldy #1
: tya
  cmp go_m,x
  bne @old
  lda go_t,x
  sta ge_r
  lda #1
  bne @ret
@old:
  lda #0                   ; 지난 날짜: 지움(다음 저장 때 반영)
  sta go_d,x
  lda gb,x
  sta ge_r
  lda #0
@ret:
  sta ge_one
  pla
  sta tmp+1
  pla
  sta tmp
  pla
  sta pcnt
  ldx ge_x
  ldy ge_one
  lda ge_r
  rts

; 510 커서 줄 → X = 요일*2 + j (gb_wd 도 맞춤)
ge_cur_x:
  jsr weekday
  sta gb_wd
  lda gl_idx
  jsr gl_item
  stx ttmp2
  sty gb_n
  lda ttmp2
  asl
  ora gb_n
  tax
  rts

; 묻기 창 버튼: ↑↓ 고르기, A 결정, B 그만
ge_ask_input:
  lda padnew
  and #(BTN_UP|BTN_DOWN)
  beq :+
  lda ge_asel
  eor #1
  sta ge_asel
  sta sel
  jmp cursor_moved
: lda padnew
  and #BTN_B
  beq :+
  lda #0
  sta ge_ask
  jmp load_page
: lda padnew
  and #BTN_A
  bne :+
  rts
: lda #0
  sta ge_ask
  jsr ge_cur_x
  jsr gb_eff               ; Y = 지금 この日だけ 인가
  ldx ge_x
  lda ge_asel
  beq @weekly
  cpy #0                   ; この日だけ: 이미 있으면 그대로
  bne @sv
  lda gb,x
  sta go_t,x
  lda gl_idx
  jsr gl_item              ; A = 날짜
  ldx ge_x
  sta go_d,x
  ldy day_m
  cmp day_d
  bcs :+
  iny
  cpy #13
  bcc :+
  ldy #1
: tya
  sta go_m,x
  jmp @sv
@weekly:
  cpy #0                   ; 毎週: この日だけ 의 종류를 매주 설정으로
  beq @sv
  lda go_t,x
  sta gb,x
  lda #0
  sta go_d,x
@sv:
  FAR rg_save
  jmp load_page

; 묻기 창 그리기 (ge_overlay 끝에서). 17열 × 6줄, 고른 줄 아래(아래쪽이면 위)
ge_box:
  lda gl_idx
  sec
  sbc gl_top
  asl
  clc
  adc #8
  cmp #17
  bcc :+
  sbc #8
: sta ge_ry
  lda #7
  jsr set_color
  ; 타일: 빈칸 1 + 테두리 8 (box_tiles: TL T TR L R BL B BR)
  lda dyn
  sta ge_t0
  lda dyn+1
  sta ge_t0+1
  lda #<ge_zero
  sta src
  lda #>ge_zero
  sta src+1
  jsr up_tile
  jsr ge_inc
  lda #<box_tiles
  sta src
  lda #>box_tiles
  sta src+1
  ldx #8
: txa
  pha
  jsr up_tile
  jsr ge_inc
  clc
  lda src
  adc #8
  sta src
  bcc :+
  inc src+1
: pla
  tax
  dex
  bne :--
  ; 네임테이블: 줄 r(0~5), 열 c(0~16)
  lda #0
  sta pw                   ; r
@r:
  lda ge_ry
  clc
  adc pw
  sta trow
  lda #0
  sta pcnt                 ; c
@c:
  lda pcnt
  clc
  adc #13
  sta tcol
  ; 타일 번호(빈칸 0, TL 1 T 2 TR 3 L 4 R 5 BL 6 B 7 BR 8)
  ldy #0
  lda pw
  bne :+
  ldy #2
  bne @h
: cmp #5
  bne @mid
  ldy #7
@h:
  lda pcnt
  bne :+
  dey
  jmp @put
: cmp #16
  bne @put
  iny
  jmp @put
@mid:
  lda pcnt
  bne :+
  ldy #4
  bne @put
: cmp #16
  bne @put
  ldy #5
@put:
  tya
  clc
  adc ge_t0
  sta tmp2
  lda ge_t0+1
  adc #0
  sta tmp2+1
  jsr ge_nt
  inc pcnt
  lda pcnt
  cmp #17
  bne @c
  inc pw
  lda pw
  cmp #6
  bne @r
  ; 글: 「毎週くり返す」 「この日だけ」 (흰)
  lda #7
  jsr set_color
  lda #16
  sta tcol
  ldx ge_ry
  inx
  stx trow
  lda #<gbo_w
  ldx #>gbo_w
  jsr put_phrase
  lda #16
  sta tcol
  lda ge_ry
  clc
  adc #3
  sta trow
  lda #<gbo_d
  ldx #>gbo_d
  jsr put_phrase
  ; 커서: 링크 2개를 창 안으로
  lda #14
  sta links
  sta links+4
  ldx ge_ry
  inx
  stx links+1
  inx
  inx
  stx links+5
  lda #2
  sta nlinks
  lda ge_asel
  sta sel
  rts

.segment "CODE"            ; (12/25 MODP 자리: 작은 도우미는 코어로)
ge_inc:
  inc dyn
  bne :+
  inc dyn+1
: rts

; nt_put 이지만 타일 번호 = tmp2 (16비트)
ge_nt:
  lda dyn
  pha
  lda dyn+1
  pha
  lda tmp2
  sta dyn
  lda tmp2+1
  sta dyn+1
  jsr nt_put
  pla
  sta dyn+1
  pla
  sta dyn
  rts

ge_zero: .byte 0,0,0,0,0,0,0,0
.segment "MODP"

; 510 값 칸 내용: gl_wd(요일)·gb_n(칸) 의 종류 이름(하늘, 30열 끝) + この日だけ 면 바로 앞 「1回」(노랑)
ge_val:
  lda #5
  jsr set_color
  lda gl_wd
  asl
  ora gb_n
  tax
  jsr gb_eff
  sty ge_one
  tay
  lda gbl_lo,y
  ldx gbl_hi,y
  sta gb_p
  stx gb_p+1
  jsr ph_cols
  sta tmp
  sta ge_dd                ; (put_phrase 가 tmp 를 씀)
  lda #30
  sec
  sbc tmp
  sta tcol
  lda gb_p
  ldx gb_p+1
  jsr put_phrase
  lda ge_one               ; この日だけ: 종류 앞에 노란 「1回」
  beq :+
  lda #6
  jsr set_color
  lda #30
  sec
  sbc ge_dd
  sec
  sbc #3                   ; 바로 앞(값 줄 ◀ 와 겹치지 않게)
  sta tcol
  lda #<gbo_once
  ldx #>gbo_once
  jsr put_phrase
:
  rts

; ←→ 뒤: 커서 줄의 값 칸만 다시 그림(화면 그대로)
ge_upd:
  jsr ge_cur_x
  lda ttmp2
  sta gl_wd
  lda gl_idx
  sec
  sbc gl_top
  tax
  FAR vc_begin
  jsr ge_val
  FAR vc_end
  rts
.segment "MODP"

; 알람 화면(759) 줄: 「きょうは可燃・生ごみの日」(초록). tcol·trow 는 부르는 쪽이. 오늘 없으면 C = 0
gb_ring_line:
  jsr weekday
  sta gb_wd
  asl
  tax
  jsr gb_eff
  bne @y
  lda gb_wd
  asl
  ora #1
  tax
  jsr gb_eff
  bne @y
  clc
  rts
@y:
  lda #4
  jsr set_color
  lda #<ph759_3            ; 「きょうは」
  ldx #>ph759_3
  jsr put_phrase
  lda #0
  sta gr_j
  sta gr_n
@j:
  lda gb_wd
  asl
  ora gr_j
  tax
  jsr gb_eff
  beq @n
  pha
  lda gr_n
  beq :+
  lda #<ph759_5            ; 「・」
  ldx #>ph759_5
  jsr put_phrase
: pla
  tay
  lda gbs_lo,y
  ldx gbs_hi,y
  jsr put_phrase
  inc gr_n
@n:
  inc gr_j
  lda gr_j
  cmp #2
  bne @j
  lda #<ph759_4            ; 「の日」
  ldx #>ph759_4
  jsr put_phrase
  sec
  rts


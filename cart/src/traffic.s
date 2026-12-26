; =====================================================================
;  300 交通情報 (ODPT 6사 21노선)  (main.s 에서 .if TRAFFIC 일 때만 .include)
;   - rt/ja/traffic.rt (kind 4): 노선마다 상태 번호 → tr_st (ESP 파일 24)
;   - 300: 고른 노선(최대 6) 색 막대·이름·상태 / 310: 회사별 고른 수 / 311: 노선 고르기(●○, 8줄씩 쪽 단위)
;   - 900 전광판: 고른 노선 중 평상시가 아닌 것의 rt/ja/tNN.st (ESP 파일 25~30, idle.s fetch_strips)
;   - 고른 노선은 설정 파일 94~99바이트(노선 번호+1, 0 = 빈칸, 앞에서부터 채움)
;   노선 이름·상태 글은 gen_assets 가 300·311 페이지 뱅크에(ph300_*, ph311_*), 표(색·회사 범위)는 MODZ 에.
;   떼어낼 때: gen_assets 를 TRAFFIC=0 으로 빌드하면 이 파일과 연결 코드가 모두 빠짐 (docs/traffic.md)
; =====================================================================

TR_FID   = 24
TRS_FID0 = 25              ; 전광판 조각 6개: 25~30
TR_MAXN  = 24

.segment "WRAM"
tr_sel:   .res 6           ; 고른 노선 번호+1
tr_st:    .res TR_MAXN     ; 상태(255 = 정보 없음)
tr_n:     .res 1           ; 받은 노선 수
tr_ok:    .res 1
tr_crc:   .res 4
tr_chg:   .res 1           ; 이번 받기에서 바뀜
tr_selchg: .res 1          ; 고른 노선이 바뀜 → 다음 받기에서 전광판 조각 다시
tr_dirty: .res 1           ; 311 에서 바꿈(나갈 때 받기)
tr_op:    .res 1           ; 311 에서 보는 회사
tr_idx:   .res 1           ; 311 목록 안 위치
tr_top:   .res 1
tr_cnt:   .res 1           ; 311 회사 안 노선 수
tr_tmp:   .res 1
trs_name: .res 13          ; "rt/ja/tNN.st"
st_slot:  .res 1           ; 전광판 조각 자리(idle.s st_ord)

; ---------------------------------------------------------------------
.segment "MODN"
tr_fname: .byte "rt/ja/traffic.rt", 0   ; 숫자뿐이라 한국어판도 ja 것
trs_head: .byte "rt/", LANGS, "/t"

; 처음 값(rg_defaults): 多摩モノレール·丸ノ内線·大江戸線
tr_defaults:
  ldx #5
: lda tr_def,x
  sta tr_sel,x
  dex
  bpl :-
  lda #0
  sta tr_ok
  sta tr_n
  rts

; 받기. 성공 C = 0. 바뀌면 tr_chg = 1
fetch_tr:
  lda #0
  sta tr_chg
  lda #<tr_fname
  sta src
  lda #>tr_fname
  sta src+1
  lda #TR_FID
  jsr download
  jcs @f
  lda #TR_FID
  jsr file_open
  jcs @f
  lda #64
  jsr file_read
  jcs @fc
  sta tr_tmp               ; 길이
  cmp #20
  jcc @bad
  lda RXBUF+3
  cmp #'F'
  jne @bad
  lda RXBUF+3+3
  cmp #'T'
  jne @bad
  lda RXBUF+3+5
  cmp #4                   ; 교통
  jne @bad
  jsr crc_init
  ldy #16
: lda RXBUF+3,y
  jsr crc_byte
  iny
  cpy tr_tmp
  bne :-
  ldx #0
: lda crc,x
  eor #$FF
  cmp RXBUF+3+12,x
  jne @bad
  inx
  cpx #4
  bne :-
  ldx #0                   ; 지난번과 같은지
  ldy #0
: lda RXBUF+3+12,x
  cmp tr_crc,x
  beq :+
  iny
: sta tr_crc,x
  inx
  cpx #4
  bne :--
  lda tr_ok
  beq :+
  cpy #0
  jeq @same
: lda RXBUF+3+16           ; 노선 수
  cmp #TR_MAXN+1
  bcc :+
  lda #TR_MAXN
: sta tr_n
  ldx #0
: cpx tr_n
  beq :+
  lda RXBUF+3+20,x
  sta tr_st,x
  inx
  bne :-
: lda #1
  sta tr_ok
  sta tr_chg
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

; 전광판 조각 6~11번째(pcnt 5~10): 고른 노선이 평상시가 아니면 src = "rt/ja/tNN.st". 아니면 C = 1(건너뜀)
trs_prep:
  lda st_slot
  sec
  sbc #5
  tax
  lda tr_sel,x
  beq @skip
  sec
  sbc #1
  sta tr_tmp
  lda tr_ok
  beq @skip
  ldx tr_tmp
  cpx tr_n
  bcs @skip
  lda tr_st,x
  beq @skip                ; 平常運転
  cmp #TR_NST
  bcs @skip                ; 정보 없음
  ldx #6
: lda trs_head,x
  sta trs_name,x
  dex
  bpl :-
  lda tr_tmp               ; 두 자리
  ldx #'0'
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: stx trs_name+7
  ora #'0'
  sta trs_name+8
  lda #'.'
  sta trs_name+9
  lda #'s'
  sta trs_name+10
  lda #'t'
  sta trs_name+11
  lda #0
  sta trs_name+12
  lda #<trs_name
  sta src
  lda #>trs_name
  sta src+1
  clc
  rts
@skip:
  sec
  rts

; 조각 파일 번호: pcnt 0~4 → 16~20, 5~10 → 25~30
st_fid:
  lda st_slot
  cmp #5
  bcs :+
  adc #ST_FID0
  rts
: adc #TRS_FID0-5-1        ; (C = 1)
  rts

; 설정 파일에서(94~99바이트) — X = RXBUF 안 위치
tr_load:
  ldy #0
: lda RXBUF+3+94,y
  cmp #TR_N+1
  bcc :+
  lda #0
: sta tr_sel,y
  iny
  cpy #6
  bne :--
  rts

; ---------------------------------------------------------------------
.segment "MODZ"

; load_page 에서: 300·310·311 이면 그리기
tr_pages:
  lda pidx
  cmp #TR_IDX
  jeq tr_overlay
  cmp #TO_IDX
  jeq to_overlay
  cmp #TL_IDX
  bne :+
  jmp tl_overlay
: rts

; 버튼: 311 이면 처리하고 C = 1. 310 의 A 는 회사를 기억하고 C = 0(보통 링크 이동)
tr_input:
  lda pidx
  cmp #TL_IDX
  bne :+
  jsr tl_input
  sec
  rts
: cmp #TO_IDX
  bne :+
  lda padnew
  and #BTN_A
  beq :+
  jsr to_a
: clc
  rts

; 300: 고른 노선 줄 (load_page 안, 화면 꺼짐)
tr_overlay:
  lda #0
  sta tr_tmp               ; 줄
@row:
  ldx tr_tmp
  lda tr_sel,x
  bne :+
  jmp @end
: sec
  sbc #1
  sta pbase                ; 노선 번호
  txa
  asl
  clc
  adc #7
  sta trow
  ; 색 막대
  ldx pbase
  lda tr_colr,x
  jsr set_color
  lda #1
  sta tcol
  lda #<ph300_bar
  ldx #>ph300_bar
  jsr put_phrase
  ; 이름(흰)
  lda #7
  jsr set_color
  lda #3
  sta tcol
  ldx pbase
  lda ph300_hi,x
  tay
  lda ph300_lo,x
  tax
  tya
  jsr put_ph_ax
  ; 상태
  lda #$FF
  ldx tr_ok
  beq :+
  ldx pbase
  cpx tr_n
  bcs :+
  lda tr_st,x
: cmp #TR_NST
  bcc @st
  lda #7                   ; 정보 없음 「－」
  jsr set_color
  lda #29
  sta tcol
  ldx #TR_N+TR_NST+1
  jmp @put
@st:
  tax
  lda tr_scol,x
  sta tcol
  lda tr_stc,x
  stx pcol
  jsr set_color
  lda pcol
  clc
  adc #TR_N
  tax
@put:
  lda ph300_hi,x
  tay
  lda ph300_lo,x
  tax
  tya
  jsr put_ph_ax
  inc tr_tmp
  lda tr_tmp
  cmp #6
  beq @end
  jmp @row
@end:
  lda tr_tmp               ; 하나도 없으면 「路線をえらんでね」
  bne :+
  lda #7
  jsr set_color
  lda #3
  sta tcol
  lda #7
  sta trow
  ldx #TR_N+TR_NST
  lda ph300_hi,x
  tay
  lda ph300_lo,x
  tax
  tya
  jsr put_ph_ax
: rts

; put_phrase: X = 아래, A = 위 (표에서 꺼낸 순서대로)
put_ph_ax:
  pha
  txa
  tay
  pla
  tax
  tya
  jmp put_phrase

; 310: 회사별 고른 수(하늘, 오른쪽)
to_overlay:
  lda #0
  sta pcol                 ; 회사
@op:
  jsr tr_count             ; A = 그 회사에서 고른 수
  beq @next
  pha
  lda #5
  jsr set_color
  lda #29
  sta tcol
  lda pcol
  asl
  clc
  adc #6
  sta trow
  pla
  tax
  lda ph310_hi,x
  tay
  lda ph310_lo,x
  tax
  tya
  jsr put_ph_ax
@next:
  inc pcol
  lda pcol
  cmp #TR_NOP
  bne @op
  rts

; 회사 pcol 에서 고른 노선 수 → A (Z 플래그도)
tr_count:
  lda #0
  sta tr_tmp
  ldx #0
@l:
  lda tr_sel,x
  beq @n
  sec
  sbc #1
  ldy pcol
  cmp tr_opst,y
  bcc @n
  cmp tr_opst+1,y
  bcs @n
  inc tr_tmp
@n:
  inx
  cpx #6
  bne @l
  lda tr_tmp
  rts

; 310 에서 A: 고른 회사로 311 준비 (그다음은 보통 링크 이동)
to_a:
  lda sel
  sta tr_op
  lda #0
  sta tr_idx
  sta tr_top
  rts

; 311: 회사 이름 + 노선 목록 8줄 + ●○(값 칸)
tl_overlay:
  ldx tr_op
  lda tr_opst+1,x
  sec
  sbc tr_opst,x
  sta tr_cnt
  ; 제목(노랑)
  lda #6
  jsr set_color
  lda #1
  sta tcol
  lda #4
  sta trow
  lda tr_op
  clc
  adc #TR_N
  tax
  lda ph311_hi,x
  tay
  lda ph311_lo,x
  tax
  tya
  jsr put_ph_ax
  FAR vc_reset
  ; 줄
  lda tr_cnt
  sec
  sbc tr_top
  cmp #9
  bcc :+
  lda #8
: sta nlinks
  lda tr_idx
  sec
  sbc tr_top
  sta sel
  lda #0
  sta tr_tmp
@row:
  lda tr_tmp
  cmp nlinks
  beq @marks
  asl
  clc
  adc #6
  sta trow
  lda #7
  jsr set_color
  lda #4
  sta tcol
  jsr tl_line              ; X = 노선 번호
  lda ph311_hi,x
  tay
  lda ph311_lo,x
  tax
  tya
  jsr put_ph_ax
  lda #5                   ; ●○ 값 칸(28~29열)
  jsr set_color
  lda #28
  sta tcol
  lda #2
  FAR vc_rsv
  FAR vc_begin
  jsr tl_mark
  FAR vc_end_now
  inc tr_tmp
  jmp @row
@marks:
  lda #5
  jsr set_color
  lda tr_top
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
: lda tr_top
  clc
  adc #8
  cmp tr_cnt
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
: rts

; 화면 줄 tr_tmp 의 노선 번호 → X
tl_line:
  lda tr_tmp
  clc
  adc tr_top
  ldx tr_op
  clc
  adc tr_opst,x
  tax
  rts

; 그 노선을 골랐는지: tr_sel 안 위치 → Y, C = 1 이면 있음 (X = 노선 번호, 그대로)
tl_find:
  stx pcol
  inc pcol                 ; 번호+1
  ldy #0
: lda tr_sel,y
  cmp pcol
  beq @y
  iny
  cpy #6
  bne :-
  clc
  rts
@y:
  sec
  rts

; ●○ 그리기 (값 칸 안, tcol·trow 는 칸 자리)
tl_mark:
  jsr tl_line
  jsr tl_find
  ldx #TR_N+TR_NOP         ; ●
  bcs :+
  inx                      ; ○
: lda ph311_hi,x
  tay
  lda ph311_lo,x
  tax
  tya
  jmp put_ph_ax

; 311 버튼
tl_input:
  lda padnew
  and #BTN_UP
  beq @dn
  lda tr_idx
  bne :+
  lda tr_cnt
: sec
  sbc #1
  sta tr_idx
  jmp @moved
@dn:
  lda padnew
  and #BTN_DOWN
  beq @a
  ldx tr_idx
  inx
  cpx tr_cnt
  bcc :+
  ldx #0
: stx tr_idx
  jmp @moved
@a:
  lda padnew
  and #(BTN_A|BTN_LEFT|BTN_RIGHT)
  beq @b
  ; 보이기/숨기기
  lda tr_idx
  sec
  sbc tr_top
  sta tr_tmp
  jsr tl_line
  jsr tl_find
  bcc @add
@del:                      ; Y 자리를 빼고 앞으로 당김
  lda tr_sel+1,y
  sta tr_sel,y
  iny
  cpy #5
  bne @del
  lda #0
  sta tr_sel+5
  jmp @chg
@add:
  ldy #0
: lda tr_sel,y
  beq :+
  iny
  cpy #6
  bne :-
  rts                      ; 6개 다 참
: lda pcol
  sta tr_sel,y
@chg:
  lda #1
  sta tr_dirty
  lda #120                 ; 2초 뒤 저장
  sta sv_due
  ldx tr_tmp               ; 그 줄 ●○ 만 다시
  FAR vc_begin
  lda #5
  jsr set_color
  jsr tl_mark
  FAR vc_end
  rts
@b:
  lda padnew
  and #BTN_B
  beq @x
  lda tr_dirty             ; 바꿨으면 전광판 조각 다시 받기
  beq :+
  lda #0
  sta tr_dirty
  lda #1
  sta tr_selchg
  sta sync_req
: ldx #TO_IDX
  stx pidx
  lda tr_op
  sta sel
  lda #1
  sta act
  jmp load_page
@x:
  rts
@moved:
  lda tr_top
  pha
  lda tr_idx
  and #$F8                 ; 8줄씩 쪽 단위
  sta tr_top
  pla
  cmp tr_top
  bne :+
  lda tr_idx
  sec
  sbc tr_top
  sta sel
  jmp cursor_moved
: lda #0
  sta sel
  jmp load_page

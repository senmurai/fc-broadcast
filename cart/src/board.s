; =====================================================================
;  700 伝言板 / 701 伝言を書く / 702 この伝言を / 703 文句を作る / 704 なまえ  (MODN)
;   글 = (문구 10자, 이름 2자) 최대 8개, 새 글이 맨 위. 문구 6개(새 문구가 맨 위, 맨 아래는 밀려 사라짐)
;   글자는 かな 글꼴 번호(kana.s). ESP 파일 23 에 저장(160바이트)
; =====================================================================

BD_FID = 23
BD_VER = 1

.segment "BSS"
bd_n:     .res 1
bd_sel:   .res 1           ; 702 에서 다루는 글

.segment "WRAM"
bd_blk:                    ; 파일에 그대로 쓰는 묶음(158바이트)
bd_name:  .res 2           ; 지난번 이름
bd_pre:   .res 60          ; 문구 6 × 10
bd_txt:   .res 80          ; 글 8 × 10
bd_nm:    .res 16          ; 글 8 × 2
BD_BLK = * - bd_blk

.segment "MODN"

; 처음 값(리셋에서, rg_defaults 가 부름)
bd_defaults:
  lda #0
  sta bd_n
  sta bd_name
  sta bd_name+1
  FAR kn_defaults
  rts

; 저장한 글·문구 읽기(net_init 뒤 rg_load_saved 가 부름)
bd_load:
  lda #BD_FID
  jsr file_open
  bcs @x
  lda #BD_BLK+2
  jsr file_read
  bcs @c
  cmp #BD_BLK+2
  bcc @ack
  lda RXBUF+3
  cmp #BD_VER
  bne @ack
  lda RXBUF+4
  cmp #9
  bcs @ack
  sta bd_n
  ldx #0
: lda RXBUF+5,x
  sta bd_blk,x
  inx
  cpx #BD_BLK
  bne :-
@ack:
  jsr rx_ack
@c:
  jsr file_close
@x:
  rts

bd_save:
  lda #BD_FID
  jsr file_open
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  lda #C_FILE_WRITE
  sta TXBUF+1
  lda #BD_VER
  sta TXBUF+2
  lda bd_n
  sta TXBUF+3
  ldx #0
: lda bd_blk,x
  sta TXBUF+4,x
  inx
  cpx #BD_BLK
  bne :-
  ldx #BD_BLK+4
  jsr tx_send
  jmp file_close

.segment "MODY"              ; 전언판 화면·입력(ESP 를 쓰는 bd_load·bd_save 만 MODN)
; X = 글 번호 → kstr 에 문구, Y = 이름 위치
bd_kstr_txt:
  txa
  asl
  sta kput_i
  asl
  asl
  adc kput_i               ; ×10
  tax
  ldy #0
: lda bd_txt,x
  sta kstr,y
  inx
  iny
  cpy #10
  bne :-
  lda #0
  sta kstr+10
  rts
bd_kstr_nm:
  txa
  asl
  tax
  lda bd_nm,x
  sta kstr
  lda bd_nm+1,x
  sta kstr+1
  lda #0
  sta kstr+2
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
  jsr bd_kstr_txt
  FAR kput
  ; 「 - 이름」 (노랑)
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
  jsr bd_kstr_nm
  FAR kput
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

; 701: 문구 6줄(흰, 4열, 8·10·…·18행)
bw_overlay:
  lda #7
  jsr set_color
  lda #0
  sta pbase
@l:
  lda pbase
  asl
  clc
  adc #8
  sta trow
  lda #4
  sta tcol
  lda pbase
  asl
  sta kput_i
  asl
  asl
  adc kput_i
  tax
  ldy #0
: lda bd_pre,x
  sta kstr,y
  inx
  iny
  cpy #10
  bne :-
  lda #0
  sta kstr+10
  FAR kput
  inc pbase
  lda pbase
  cmp #6
  bne @l
  rts

; 703·704 그리기
kn_overlay:
  FAR kn_draw
  lda pidx                 ; 704(이름)는 글자 종류 키 없음
  cmp #KN2_IDX
  bne :+
  rts
: ; 글자 종류 키 3개(24행, 1+6c 열). 지우기·결정은 B·START
  lda #24
  sta trow
  lda #0
  sta kput_i
@f:
  ldx kput_i
  lda #6                   ; 노랑
  cpx #4
  bne :+
  lda #4                   ; 決定 초록
: cpx #3
  bcs @fc
  ldy pidx
  cpy #KN2_IDX
  bne :+
  lda #1                   ; 704: 글자 종류 키는 흐림
  bne @fc
: cpx kn_mode
  bne @fc
  lda #5                   ; 지금 모드 하늘색
@fc:
  jsr set_color
  lda kput_i
  asl
  adc kput_i
  asl
  adc #1
  sta tcol
  ldy kput_i
  ldx kn_fk_hi,y
  lda kn_fk_lo,y
  jsr put_phrase
  inc kput_i
  lda kput_i
  cmp #3
  bne @f
  rts



; 700 에서 A: 고른 글 번호 기억
bd_on_a:
  lda sel
  sec
  sbc #1
  sta bd_sel
  rts

; 701 / 702 / 703 / 704 버튼
bd_input:
  lda pidx
  cmp #KN_IDX
  bne :+
  jmp kn_input
: cmp #KN2_IDX
  bne :+
  jmp kn_input
: cmp #BW_IDX
  beq @w
  ; --- 702: A 消す / もどる, B 700
  lda padnew
  and #BTN_A
  beq @ab
  lda sel
  jne @back
  ; 지우기: bd_sel 뒤를 당김
  lda bd_sel
  cmp bd_n
  jcs @back
  asl
  sta tmp
  asl
  asl
  adc tmp
  tax                      ; 문구 위치
: cpx #70
  bcs :+
  lda bd_txt+10,x
  sta bd_txt,x
  inx
  bne :-
: lda bd_sel
  asl
  tax
: cpx #14
  bcs :+
  lda bd_nm+2,x
  sta bd_nm,x
  inx
  bne :-
: dec bd_n
  FAR bd_save
  jmp @back
@ab:
  lda padnew
  and #BTN_B
  jne @back
  jmp @ud
@w:
  ; --- 701: A = 0번 줄 문구 만들기(703), 문구 → 이름(704). B 700
  lda padnew
  and #BTN_A
  beq @wb
  lda sel
  bne :+
  lda #0                   ; 703: かな 부터
  ldx #KN_IDX
  jmp kn_open
: sec
  sbc #1
  sta kn_pick
  lda bd_name              ; 704: 지난번 이름을 넣어 둠
  sta kn_buf
  lda bd_name+1
  sta kn_buf+1
  ldx #0
  lda bd_name
  beq :+
  inx
  lda bd_name+1
  beq :+
  inx
: stx kn_len
  lda #2
  ldx #KN2_IDX
  jmp kn_open2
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

; 키보드 열기: A = 모드, X = 페이지 (kn_open 은 글자 비움)
kn_open:
  ldy #0
  sty kn_len
kn_open2:
  sta kn_mode
  stx pidx
  ldy #0                   ; 이름은 A 에서
  cmp #2
  bne :+
  iny
: sty kn_r
  lda #0
  sta kn_c
  sta sel
  lda #1
  sta act
  jmp load_page

; 703·704 커서(▶, 키 왼쪽)
kn_cursor:
  lda kn_r
  cmp #5
  bne :+
  lda kn_c                 ; 기능 키: x = 1 + 6c, 24행
  asl
  adc kn_c
  asl
  adc #1
  ldx #24
  bne @p
: lda kn_c
  asl
  adc kn_c
  adc #1
  pha
  lda kn_r
  asl
  adc kn_r
  adc #9
  tax
  pla
@p:
  asl
  asl
  asl
  sec
  sbc #8
  sta oam+3
  txa
  asl
  asl
  asl
  clc
  adc #3
  sta oam
  lda #$FF
  sta oam+1
  lda #0
  sta oam+2
  rts

; 703·704 버튼
kn_input:
  lda padnew
  bne :+
  rts
: and #(BTN_UP|BTN_DOWN)
  beq @lr
  jsr kn_rows              ; tmp = 첫 줄, tmp+1 = 끝 줄
  ldx kn_r
  lda padnew
  and #BTN_UP
  beq :+
  dex
  cpx tmp
  bpl @rs
  ldx tmp+1
  bne @rs
: inx
  cpx tmp+1
  beq @rs
  bcc @rs
  ldx tmp
@rs:
  stx kn_r
  jmp @clamp
@lr:
  lda padnew
  and #(BTN_LEFT|BTN_RIGHT)
  beq @a
  jsr kn_ncol
  sta tmp
  ldx kn_c
  lda padnew
  and #BTN_LEFT
  beq :+
  dex
  bpl @cs
  ldx tmp
  dex
  bne @cs
: inx
  cpx tmp
  bcc @cs
  ldx #0
@cs:
  stx kn_c
@clamp:
  jsr kn_ncol
  cmp kn_c
  beq :+
  bcs :++
: sec
  sbc #1
  sta kn_c
: jmp kn_cursor
@a:
  lda padnew
  and #BTN_START
  beq :+
  jmp kn_done
: lda padnew
  and #BTN_B
  beq @aa
  lda kn_len
  bne @del
  ; 비어 있으면 701 로(704 는 고르던 문구에)
  ldx #0
  lda pidx
  cmp #KN2_IDX
  bne :+
  ldx kn_pick
  inx
: stx sel
  lda #BW_IDX
  sta pidx
  lda #1
  sta act
  jmp load_page
@del:
  dec kn_len
  jmp kn_redraw
@aa:
  lda padnew
  and #BTN_A
  bne :+
  rts
: lda kn_r
  cmp #5
  bne @ch
  lda kn_c                 ; 글자 종류 키(703 만)
  sta kn_mode
  jmp load_page
@ch:
  lda kn_r                 ; 키 번호 = 줄*10 + 열
  asl
  sta tmp
  asl
  asl
  adc tmp
  adc kn_c
  FAR kn_key
  cmp #K_DAK
  beq @mk
  cmp #K_HAN
  beq @mk
  cmp #K_SMALL
  beq @mk
  sta tmp
  ldx pidx
  cpx #KN2_IDX
  bne @ph
  cmp #27                  ; 이름: A~Z 2자까지
  bcs @x
  ldx kn_len
  cpx #2
  bcs @x
  bcc @put
@ph:
  ldx kn_len               ; 문구: 10자, 20열까지
  cpx #10
  bcs @x
  FAR kwidth
  cmp #KN_MAXCOL+1
  bcs @x
  lda tmp
  ldx kn_len
@put:
  sta kn_buf,x
  inc kn_len
  jmp kn_redraw
@mk:
  FAR kn_mark
  jmp kn_redraw
@x:
  rts

; 움직일 수 있는 줄: tmp = 첫 줄, tmp+1 = 끝 줄 (703: 0~5, 704: A~Z 의 1~3)
kn_rows:
  ldx #0
  ldy #5
  lda pidx
  cmp #KN2_IDX
  bne :+
  inx
  ldy #3
: stx tmp
  sty tmp+1
  rts
; 지금 줄의 칸 수 → A (기능 키 3, 704 의 U~Z 줄 6, 나머지 10)
kn_ncol:
  lda kn_r
  cmp #5
  bne :+
  lda #3
  rts
: cmp #3
  bne :+
  lda pidx
  cmp #KN2_IDX
  bne :+
  lda #6
  rts
: lda #10
  rts

; 입력 줄만 다시(NMI 가 몇 열씩 올림)
kn_redraw:
  FAR kin_build
  lda #0
  sta kq_d0
  lda kin_n
  sta kq_n
  rts

; 決定
kn_done:
  lda kn_len
  bne :+
  rts
: lda pidx
  cmp #KN2_IDX
  beq @name
  ; 703: 문구를 맨 위에(맨 아래는 밀려 사라짐) → 701, 새 문구에 커서
  ldx #49
: lda bd_pre,x
  sta bd_pre+10,x
  dex
  bpl :-
  ldx #0
: lda #0
  cpx kn_len
  bcs :+
  lda kn_buf,x
: sta bd_pre,x
  inx
  cpx #10
  bne :--
  FAR bd_save
  lda #BW_IDX
  sta pidx
  lda #1
  sta sel
  sta act
  jmp load_page
@name:
  ; 704: 글을 맨 위에 → 700, 새 글에 커서
  lda kn_buf
  sta bd_name
  lda #0
  ldx kn_len
  cpx #2
  bcc :+
  lda kn_buf+1
: sta bd_name+1
  ldx #69                  ; 글 7개를 한 칸 아래로
: lda bd_txt,x
  sta bd_txt+10,x
  dex
  bpl :-
  ldx #13
: lda bd_nm,x
  sta bd_nm+2,x
  dex
  bpl :-
  lda kn_pick
  asl
  sta tmp
  asl
  asl
  adc tmp
  tax
  ldy #0
: lda bd_pre,x
  sta bd_txt,y
  inx
  iny
  cpy #10
  bne :-
  lda bd_name
  sta bd_nm
  lda bd_name+1
  sta bd_nm+1
  ldx bd_n
  cpx #8
  bcs :+
  inc bd_n
: FAR bd_save
  lda #0
  sta rs_n                 ; 700 으로 돌아갈 때 예전 커서를 되살리지 않게
  lda #BD_IDX
  sta pidx
  lda #1
  sta sel
  jsr reset_act
  jmp load_page

; 900: 최신 글 한 줄(봉투 + 「글 - 이름」), trow 는 부르는 쪽이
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
  ldx #0
  jsr bd_kstr_txt
  FAR kput
  inc tcol
  ldx #0
  lda #G_DASH
  jsr tb_put
  jsr tb_end
  jsr put_tbuf
  inc tcol
  ldx #0
  jsr bd_kstr_nm
  FAR kput
  rts

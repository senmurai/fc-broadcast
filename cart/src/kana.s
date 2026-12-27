; =====================================================================
;  伝言板 かな 글꼴·키보드 그리기 (MODS2, $C000) — 목업 703·704 와 같은 배치
;   글자 번호: 0 = 끝, 1~26 = A~Z, 그다음 かな·カナ·숫자·기호 (gen_assets 가 kf_* 표를 만듦)
;   kput      : kstr(최대 10자) 를 (tcol, trow) 에 지금 색으로
;   kn_draw   : 703·704 화면(입력 줄 예약, 키 50개, 기능 키 5개, 704 는 문구 미리보기)
;   kin_build : 입력 줄(kn_buf + 「_」)을 kchr(2비트 타일)로 → NMI 가 몇 열씩 올림(kq_*)
; =====================================================================

.segment "WRAM"
kstr:     .res BD_PL+1     ; 문구 바이트(일본어판 10, 한국어판 20 — 한글 음절은 2바이트)
.if LANG_KO
kin1 = vcbuf               ; 한국어판: 입력 줄 1비트는 값 칸 버퍼를 빌려 씀(703 에서는 값 칸을 안 씀, WRAM 자리)
.else
kin1:     .res 21*16       ; 입력 줄 1비트(열마다 위 8 + 아래 8)
.endif
kchr:     .res 21*32       ; 입력 줄 2비트 타일(열마다 위 16 + 아래 16)
kgs:      .res 32          ; 반각 글자를 4px 옮긴 2열(키 칸 가운데)

.segment "BSS"
kn_r:     .res 1
kn_c:     .res 1
kn_mode:  .res 1           ; 0 かな 1 カナ 2 英数
kn_len:   .res 1
kn_buf:   .res BD_PL+2
kn_pick:  .res 1           ; 704: 고른 문구
kcols:    .res 1
kput_i:   .res 1
ksum:     .res 1
kin_c0:   .res 1           ; 입력 줄 첫 열
kin_n:    .res 1           ; 입력 줄 열 수
kin_tk:   .res 1           ; 입력 줄 색 번호(팔레트 안)
kq_base:  .res 2           ; 입력 줄 첫 타일(dyn)
kq_d0:    .res 1           ; NMI 가 올릴 다음 열
kq_n:     .res 1           ; 남은 열 수 (0 = 없음)

.segment "MODS2"
; A = 글자 번호 → gp = 글자 데이터(열 수 다음), kcols
k_ptr:
  tay
  lda kf_lo,y
  sta gp
  lda kf_hi,y
  sta gp+1
  ldy #0
  lda (gp),y
  sta kcols
  inc gp
  bne :+
  inc gp+1
: rts

k_col:                     ; gp 위 8 + 아래 8 → put_col
  lda gp
  clc
  adc #8
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  jmp put_col

; 글자 하나 (A = 번호), 보통 폭
kglyph:
  jsr k_ptr
kg_go:
  jsr k_col
  dec kcols
  bne :+
  rts
: lda gp
  clc
  adc #16
  sta gp
  bcc :+
  inc gp+1
: jmp k_col

; 키 칸 글자: 반각은 4px 옮겨 2열로(목업 dx 4)
kgrid:
  pha
  jsr k_ptr
  lda kcols
  cmp #2
  bne :+
  pla
  jmp kglyph
: pla
  ldy #15
: lda (gp),y
  lsr
  lsr
  lsr
  lsr
  sta kgs,y
  lda (gp),y
  asl
  asl
  asl
  asl
  sta kgs+16,y
  dey
  bpl :-
  lda #<kgs
  sta gp
  lda #>kgs
  sta gp+1
  jsr k_col
  lda #<(kgs+16)
  sta gp
  lda #>(kgs+16)
  sta gp+1
  jmp k_col

kput:
  ldx #0
@l:
  stx kput_i
  lda kstr,x
  beq @x
.if LANG_KO
  bpl @one                 ; $80 이상 = 한글 음절(2바이트)
  jsr k_hgx
  jsr kg_go
  ldx kput_i
  inx
  inx
  cpx #BD_PL
  bcc @l
  rts
@one:
.endif
  jsr kglyph
  ldx kput_i
  inx
  cpx #BD_PL
  bne @l
@x:
  rts
.if LANG_KO
; kstr[x], kstr[x+1] = 음절 → hgbuf, gp = hgbuf, kcols = 2
k_hgx:
  and #$7F
  sta hg_s+1
  lda kstr+1,x
  sta hg_s
k_hg:
  jsr hg_make
  lda #<hgbuf
  sta gp
  lda #>hgbuf
  sta gp+1
  lda #2
  sta kcols
  rts
.endif

.if LANG_KO
; 한국어판: kn_buf + 조합 중 글자의 열 수 → A
kwidth_ko:
  ldx #0
  stx ksum
@l:
  cpx kn_len
  bcs @hc
  stx kput_i
  lda kn_buf,x
  bpl :+
  inc kput_i               ; 음절 = 2열
  lda #2
  bne @add
: jsr k_ptr
  lda kcols
@add:
  clc
  adc ksum
  sta ksum
  ldx kput_i
  inx
  bne @l
@hc:
  lda hc_c
  and hc_v                 ; 둘 다 $FF 이면 없음
  bmi :+
  lda ksum                 ; 조합 중(낱자도 음절도 2열)
  clc
  adc #2
  rts
: lda ksum
  rts
.endif
; kn_buf 의 열 수 → A. A 에 글자 번호를 주면 그 글자까지 더한 폭(0 = 더하지 않음)
kwidth:
  ldx #0
  stx ksum
  tax
  beq :+
  jsr k_ptr
  lda kcols
  sta ksum
: ldx #0
@l:
  cpx kn_len
  beq @x
  stx kput_i
  lda kn_buf,x
  jsr k_ptr
  lda ksum
  clc
  adc kcols
  sta ksum
  ldx kput_i
  inx
  bne @l
@x:
  lda ksum
  rts

; A = 키 번호(줄*10+열) → 지금 모드의 글자 번호
kn_key:
  ldx kn_mode
  clc
  adc kn_mtab,x
  tax
  lda kn_tab,x
  rts
kn_mtab: .byte 0, 50, 100   ; 한국어판은 0 한글, 1 영숫자

.if !LANG_KO
; A = 「゛」「゜」「小」 번호: kn_buf 마지막 글자를 바꿈(목업 KMARK)
kn_mark:
  ldx kn_len
  bne :+
  rts
: dex
  stx kput_i
  cmp #K_DAK
  bne @h
  ldy #KM_DN-1             ; 濁点: か→が, が→か
: lda km_df,y
  cmp kn_buf,x
  beq @d1
  dey
  bpl :-
  ldy #KM_DN-1
: lda km_dt,y
  cmp kn_buf,x
  beq @d0
  dey
  bpl :-
  ldy #KM_HN-1             ; ぱ → ば (は 를 거쳐)
: lda km_ht,y
  cmp kn_buf,x
  beq :+
  dey
  bpl :-
  rts
: lda km_hf,y              ; ぱ 의 바탕(は)
  ldy #KM_DN-1
: cmp km_df,y
  beq @d1
  dey
  bpl :-
  rts
@d1:
  lda km_dt,y
  sta kn_buf,x
  rts
@d0:
  lda km_df,y
  sta kn_buf,x
  rts
@h:
  cmp #K_HAN
  bne @s
  ldy #KM_HN-1             ; 半濁点: は·ば → ぱ, ぱ → は
: lda km_hf,y
  cmp kn_buf,x
  beq @h1
  dey
  bpl :-
  ldy #KM_HN-1
: lda km_ht,y
  cmp kn_buf,x
  beq @h0
  dey
  bpl :-
  rts
@h1:
  lda km_ht,y
  sta kn_buf,x
  rts
@h0:
  lda km_hf,y
  sta kn_buf,x
  rts
@s:
  ldy #KM_SN-1             ; 小: や → ゃ
: lda km_sf,y
  cmp kn_buf,x
  beq @s1
  dey
  bpl :-
  ldy #KM_SN-1
: lda km_st,y
  cmp kn_buf,x
  beq @s0
  dey
  bpl :-
  rts
@s1:
  lda km_st,y
  sta kn_buf,x
  rts
@s0:
  lda km_sf,y
  sta kn_buf,x
  rts

.endif
; 처음 문구 6개 → bd_pre
kn_defaults:
  ldx #KN_NPRE*BD_PL-1
: lda kn_pre,x
  sta bd_pre,x
  dex
  bpl :-
  rts

; ---------------------------------------------------------------------
; 703·704 그리기 (load_page 안, 화면 꺼짐)
kn_draw:
  lda pidx
  cmp #KN2_IDX
  bne @in
  ; 704: 6행에 고른 문구(흰) + 「 -」, 이름은 그 뒤
  lda #7
  jsr set_color
  lda #1
  sta tcol
  lda #6
  sta trow
  lda kn_pick
  MUL_PL kput_i            ; × BD_PL
  tax
  ldy #0
: lda bd_pre,x
  sta kstr,y
  inx
  iny
  cpy #BD_PL
  bne :-
  lda #0
  sta kstr+BD_PL
  jsr kput
  inc tcol
  ldx #0
  lda #G_DASH
  jsr tb_put
  jsr tb_end
  jsr put_tbuf
  inc tcol
  lda #6                   ; 이름(노랑) 2자 + 커서
  jsr set_color
  lda #3
  bne @rsv
@in:
  lda #7                   ; 703: 문구(흰) 20열 + 커서
  jsr set_color
  lda #1
  sta tcol
  lda #6
  sta trow
  lda #21
@rsv:
  ; 입력 줄 예약: 빈 타일 kin_n 열(위·아래)
  sta kin_n
  lda tcol
  sta kin_c0
  lda tk
  sta kin_tk
  lda dyn
  sta kq_base
  lda dyn+1
  sta kq_base+1
  lda #<kchr               ; NMI 가 올릴 원본 = 입력 줄
  sta kq_src
  lda #>kchr
  sta kq_src+1
  lda #0
  sta kq_n
  ldy #15
: sta kgs,y
  dey
  bpl :-
  lda kin_n
  sta kput_i
: lda #<kgs
  sta gp
  lda #>kgs
  sta gp+1
  jsr k_col
  dec kput_i
  bne :-
  jsr kin_build
  jsr kin_flush            ; 화면이 꺼져 있으니 바로 다 올림
  ; 키 50개(9·12·15·18·21행, 1+3c 열)
  lda #0
  sta kput_i
@k:
  lda kput_i
  jsr kn_key
  pha
  ; 색: 704 는 A~Z 만 흰, 나머지 파랑(흐림)
  ldx #7
  lda pidx
  cmp #KN2_IDX
  bne :+
  pla
  pha
  cmp #27
  bcc :+
  pla                      ; 704: A~Z 밖의 키는 그리지 않음
  jmp @kn
: txa
  jsr set_color
  lda kput_i               ; 줄·열
  ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: sta kcols                ; 열
  asl
  adc kcols
  adc #1
  sta tcol
  txa
  asl
  stx kcols
  adc kcols
  adc #9
  sta trow
  pla
  jsr kgrid
@kn:
  inc kput_i
  lda kput_i
  cmp #50
  bne @k
  rts

; kn_buf + 「_」 → kin1 → kchr, 바뀐 열(kq_d0 부터)을 NMI 가 올리게
kin_build:
  ldx #0                   ; kin1 비우기
  txa
: sta kin1,x
  sta kin1+21*16-256,x
  inx
  bne :-
  ldx #0
  stx kcols+0
  stx kgs                  ; 지금 열
@c:
  cpx kn_len
  beq @us
  stx kput_i
  lda kn_buf,x
.if LANG_KO
  bpl @c1
  and #$7F
  sta hg_s+1
  lda kn_buf+1,x
  sta hg_s
  inc kput_i
  jsr k_hg
  jsr kin_chg
  jmp @c2
@c1:
.endif
  jsr kin_ch
@c2:
  ldx kput_i
  inx
  bne @c
@us:
.if LANG_KO
  jsr hc_code              ; 조합 중 글자
  beq @us2
  cmp #1
  beq :+
  lda hg_s+1
  and #$7F
  sta hg_s+1
  jsr k_hg
  jsr kin_chg
  jmp @us2
: lda hg_s
  jsr kin_ch
@us2:
.endif
  lda #K_US
  jsr kin_ch
  ; 1비트 → 2비트(kin_tk: bit0 = 판 0, bit1 = 판 1)
  ldx #0                   ; 열
@cv:
  txa
  asl
  asl
  asl
  asl
  sta tmp                  ; kin1 위치(열*16), 21열 = 336 → 16비트
  lda #0
  sta tmp+1
  txa
  lsr
  lsr
  lsr
  lsr
  sta tmp+1
  stx kput_i
  ; kchr 위치 = 열*32
  txa
  asl
  asl
  asl
  asl
  asl
  sta src
  txa
  lsr
  lsr
  lsr
  sta src+1
  lda #<kin1
  clc
  adc tmp
  sta gp
  lda #>kin1
  adc tmp+1
  sta gp+1
  lda #<kchr
  clc
  adc src
  sta gq
  lda #>kchr
  adc src+1
  sta gq+1
  ; 위 타일: 판0 = kin1[0..7], 판1 = 같은 것 / 아래 타일: kin1[8..15]
  ldy #0
@b:
  lda (gp),y
  sta tmp
  tya
  pha
  and #8                   ; 0 = 위, 8 = 아래
  asl                      ; 0 / 16
  sta src
  pla
  pha
  and #7
  ora src
  tay                      ; kchr 안 위치(판0)
  lda kin_tk
  lsr
  lda #0
  bcc :+
  lda tmp
: sta (gq),y
  tya
  ora #8
  tay
  lda kin_tk
  and #2
  beq :+
  lda tmp
: sta (gq),y
  pla
  tay
  iny
  cpy #16
  bne @b
  ldx kput_i
  inx
  cpx kin_n
  bne @cv
  rts

; 글자 하나를 kin1 의 지금 열(kgs)에. 넘치면 버림
kin_ch:
  jsr k_ptr
kin_chg:
@col:
  lda kgs
  cmp kin_n
  bcs @x
  asl
  asl
  asl
  asl
  sta tmp
  lda kgs
  lsr
  lsr
  lsr
  lsr
  sta tmp+1
  lda #<kin1
  clc
  adc tmp
  sta src
  lda #>kin1
  adc tmp+1
  sta src+1
  ldy #15
: lda (gp),y
  sta (src),y
  dey
  bpl :-
  inc kgs
  lda gp
  clc
  adc #16
  sta gp
  bcc :+
  inc gp+1
: dec kcols
  bne @col
@x:
  rts

; 화면이 꺼진 동안: kchr 전부 올리기
kin_flush:
  lda #0
  sta kq_d0
  lda kin_n
  sta kq_n
: jsr kq_cols
  lda kq_n
  bne :-
  rts

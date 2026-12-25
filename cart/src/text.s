; =====================================================================
;  카트 글자 쓰기 (main.s 에서 .include)
;  1비트 글자(ROM 글꼴 또는 받은 글자 조각)를 지금 페이지 팔레트의 한 색으로 CHR-RAM 에 올리고
;  네임테이블·확장 속성을 쓴다. 화면이 꺼져 있을 때(load_page 안)만 부른다.
;  타일 자리: 본문 타일 뒤(dyn = 0~1023, CHR 뱅크 4 + dyn/256)
; =====================================================================

G_TSUKI = 10
G_HI = 11
G_JI = 12
G_FUN = 13
G_GO = 14
G_RO = 15
G_M = 16
G_DOT = 17
G_FUKA = 18
G_SA = 19
G_K = 20
G_SMALLM = 21
G_JAKU = 22
G_KYOU = 23
G_DASH = 24
G_UP = 49
G_DOWN = 50
G_DOT_MARK = 51
G_END = $FF

.segment "ZEROPAGE"
dyn:      .res 2           ; 다음 타일 번호
tcol:     .res 1
trow:     .res 1
tpal:     .res 1           ; 팔레트 << 6
tk:       .res 1           ; 팔레트 안 색 번호 1~3
gp:       .res 2           ; 위 8바이트
gq:       .res 2           ; 아래 8바이트

.segment "WRAM"
palcopy:  .res 12          ; 지금 페이지 팔레트 1~3 (각 4바이트, 첫 바이트는 바탕)
tbuf:     .res 24          ; 글자 번호 줄(끝 $FF)

.segment "CODE"
nes_col:  .byte $0F,$12,$16,$24,$2A,$2C,$28,$30   ; K B R M G C Y W
pal0_col: .byte $12,$28,$30

; 색(0~7) → tpal, tk. 못 찾으면 팔레트 0 흰색
set_color:
  tax
  lda nes_col,x
  sta ttmp3
  ldx #0
: lda pal0_col,x
  cmp ttmp3
  beq @p0
  inx
  cpx #3
  bne :-
  ldx #0                   ; 팔레트 1~3: palcopy 0~11 (4의 배수 자리는 바탕)
@p:
  txa
  and #3
  beq @skip
  lda palcopy,x
  cmp ttmp3
  beq @pn
@skip:
  inx
  cpx #12
  bne @p
  lda #0                   ; 못 찾음: 흰색
  sta tpal
  lda #3
  sta tk
  rts
@p0:
  inx
  stx tk
  lda #0
  sta tpal
  rts
@pn:
  txa
  and #3
  sta tk
  txa
  lsr
  lsr
  clc
  adc #1
  lsr
  ror
  ror
  and #$C0
  sta tpal
  rts

; 한 열(위·아래 타일) 쓰기: gp, gq → (tcol, trow), tcol += 1
put_col:
  bit vc_cap               ; 값 칸 모드: CHR 대신 vcbuf 에(화면을 끄지 않고 NMI 가 올림)
  bpl :+
  jmp vc_col
:
  lda gp
  sta src
  lda gp+1
  sta src+1
  jsr up_tile
  lda trow
  pha
  jsr nt_put
  inc trow
  inc dyn
  bne :+
  inc dyn+1
: lda gq
  sta src
  lda gq+1
  sta src+1
  jsr up_tile
  jsr nt_put
  pla
  sta trow
  inc dyn
  bne :+
  inc dyn+1
: inc tcol
  rts

; src 8바이트(1비트) → CHR 타일 dyn, 색 번호 tk
up_tile:
  lda dyn+1
  clc
  adc #4
  sta CHR0_LO
  lda dyn
  lsr
  lsr
  lsr
  lsr
  sta PPUADDR
  lda dyn
  asl
  asl
  asl
  asl
  sta PPUADDR
  ldy #0
: lda tk
  lsr
  lda #0
  bcc :+
  lda (src),y
: sta PPUDATA
  iny
  cpy #8
  bne :--
  ldy #0
: lda tk
  and #2
  beq :+
  lda (src),y
: sta PPUDATA
  iny
  cpy #8
  bne :--
  rts

; 네임테이블·확장 속성 (tcol, trow) ← dyn
nt_put:
  lda trow
  lsr
  lsr
  lsr
  ora #$20
  sta tmp+1
  lda trow
  asl
  asl
  asl
  asl
  asl
  ora tcol
  sta tmp
  lda tmp+1
  sta PPUADDR
  lda tmp
  sta PPUADDR
  lda dyn
  sta PPUDATA
  ; 확장 속성 $5000 + 위치
  lda tmp+1
  and #$03
  ora #>EXT
  sta tmp+1
  lda dyn+1
  clc
  adc #4
  ora tpal
  ldy #0
  sta (tmp),y
  rts

; 글꼴 글자 하나 (A = 번호)
put_glyph:
  tax
  lda font_lo,x
  sta gp
  lda font_hi,x
  sta gp+1
  ldy #0
  lda (gp),y
  sta ttmp2                ; 열 수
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
  dec ttmp2
  beq :+
  lda gp
  clc
  adc #16
  sta gp
  bcc :++
  inc gp+1
  bcs :++
: rts
: lda gp
  clc
  adc #8
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  jmp put_col

; tbuf 쓰기
put_tbuf:
  ldx #0
: lda tbuf,x
  cmp #G_END
  beq :+
  txa
  pha
  lda tbuf,x
  jsr put_glyph
  pla
  tax
  inx
  bne :-
: rts

; tbuf 의 열 수 → A
tbuf_cols:
  ldx #0
  lda #0
  sta ttmp2
: ldy tbuf,x
  cpy #G_END
  beq :+
  lda font_lo,y
  sta gp
  lda font_hi,y
  sta gp+1
  ldy #0
  lda (gp),y
  clc
  adc ttmp2
  sta ttmp2
  inx
  bne :-
: lda ttmp2
  rts

; 오른쪽 맞춤: 끝 열 A(그 열 바로 앞까지) 에서 tbuf 를
put_tbuf_right:
  pha
  jsr tbuf_cols
  sta ttmp2
  pla
  sec
  sbc ttmp2
  sta tcol
  jmp put_tbuf

; tbuf 에 숫자 넣기: A = 값, X = tbuf 위치, C = 1 이면 두 자리 채움. X 는 다음 자리로
tb_num:
  sta ttmp3
  lda #0
  rol
  sta ttmp2                ; 두 자리 채움
  lda ttmp3
  ldy #0
: cmp #100
  bcc :+
  sbc #100
  iny
  bne :-
: sta ttmp3
  cpy #0
  beq @t
  tya
  sta tbuf,x
  inx
  lda #1
  sta ttmp2
@t:
  lda ttmp3
  ldy #0
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: sta ttmp3
  cpy #0
  bne @tw
  lda ttmp2
  beq @o
@tw:
  tya
  sta tbuf,x
  inx
@o:
  lda ttmp3
  sta tbuf,x
  inx
  rts
tb_put:                    ; A = 글자 번호 → tbuf,x
  sta tbuf,x
  inx
  rts
tb_end:
  lda #G_END
  sta tbuf,x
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

; ASCII 한 글자(A) 쓰기 (여러 모듈에서 씀)
put_ascii:                 ; asct = 그 페이지의 ASCII 표(아래 95, 위 95)
  sec
  sbc #32
  cmp #95
  bcc :+
  lda #'?'-32
: tay
  lda (asct),y
  sta gp
  tya
  clc
  adc #95
  tay
  lda (asct),y
  sta gp+1
  clc
  lda gp
  adc #8
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  jmp put_col


; ---------------------------------------------------------------------
; 값 칸(12/25): 페이지를 다시 그리지 않고 값만 바꾸기
;   vc_rsv(MODX)가 칸마다 전용 타일을 깔아 두고, 값은 put_col 대신 vc_col 이 vcbuf(2비트)에 그림.
;   vc_end 가 kq_* 로 NMI 에 맡김(한 프레임 3열). 색은 확장 속성($5000)에 바로 씀
.segment "ZEROPAGE"
vcp:      .res 2
nqp:      .res 2           ; NMI 전용
.segment "WRAM"
vcbuf:    .res 23*32
nq_buf:   .res 5*36        ; 줄마다 [주소 위, 주소 아래, 타일 17, 확장 속성 17]
.segment "BSS"
vc_cap:   .res 1           ; $80 = 값 칸 모드
vc_t:     .res 1
vc_e:     .res 1
vc_e2:    .res 1
vc_b:     .res 1
vc_base:  .res 2           ; 칸 첫 타일
vc_c0:    .res 1
vc_n:     .res 1
kq_src:   .res 2
nq_n:     .res 1           ; 남은 네임테이블 줄
nq_i:     .res 1
sv_due:   .res 1
.segment "CODE"
vc_col:
  lda tcol
  sec
  sbc vc_c0
  cmp vc_n
  bcc :+
  inc tcol                 ; 칸 밖
  rts
: sta vc_t
  asl                      ; 타일 = vc_base + 2*열 → 확장 속성 값(위·아래 타일이 뱅크 경계를 넘을 수 있어 따로)
  clc
  adc vc_base
  sta vc_b
  lda vc_base+1
  adc #0
  clc
  adc #4
  ora tpal
  sta vc_e
  inc vc_b
  bne :+
  clc
  adc #1
: sta vc_e2
  lda vc_t                 ; vcbuf + 32*열
  lsr
  lsr
  lsr
  sta vcp+1
  lda vc_t
  asl
  asl
  asl
  asl
  asl
  clc
  adc #<vcbuf
  sta vcp
  lda vcp+1
  adc #>vcbuf
  sta vcp+1
  ldy #0
@t:
  lda (gp),y               ; 위 8줄 → 0~7(판0)·8~15(판1)
  sty vc_t
  jsr @pl
  ldy vc_t
  lda (gq),y               ; 아래 8줄 → 16~
  pha
  tya
  ora #16
  tay
  pla
  jsr @pl
  ldy vc_t
  iny
  cpy #8
  bne @t
  ; 확장 속성: (tcol, trow), (tcol, trow+1)
  lda trow
  lsr
  lsr
  lsr
  ora #>EXT
  sta vcp+1
  lda trow
  asl
  asl
  asl
  asl
  asl
  ora tcol
  sta vcp
  ldy #0
  lda vc_e
  sta (vcp),y
  ldy #32
  lda vc_e2
  sta (vcp),y
@x:
  inc tcol
  rts
@pl:                       ; A = 1비트 줄, Y = 자리 → 판0 (vcp),y / 판1 (vcp),y+8 (색 tk)
  sta vc_b
  lda tk
  lsr
  bcc :+
  lda vc_b
  sta (vcp),y
: lda tk
  and #2
  beq :+
  tya
  clc
  adc #8
  tay
  lda vc_b
  sta (vcp),y
: rts

; NMI: nq_buf 의 줄을 한 프레임 한 줄 — 네임테이블 17 + 확장 속성 17 (같은 프레임이라 어긋나지 않음)
nq_rows:
  ldx nq_i
  lda nq_buf,x
  sta PPUADDR
  and #$03
  ora #>EXT
  sta nqp+1
  lda nq_buf+1,x
  sta PPUADDR
  sta nqp
  ldy #0
: lda nq_buf+2,x
  sta PPUDATA
  lda nq_buf+19,x
  sta (nqp),y
  inx
  iny
  cpy #17
  bne :-
  lda nq_i
  clc
  adc #36
  sta nq_i
  dec nq_n
  rts

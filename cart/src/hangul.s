; =====================================================================
;  한국어판 伝言板 한글(12/27, MODS2): 음절 번호(0~11171) → hgbuf 32바이트(2열 × 위8·아래8, 1비트)
;   예외(완성형 중 조각으로 잘 안 맞는 글자)는 통째로, 그 밖은 초성·중성·종성 조각을 겹쳐서(tools/hangul.mjs)
;   글꼴 자리: 칸 g → 16K 뱅크 HG_BANK + g/512, $8000 + (g mod 512)*32. 읽는 동안만 $8000 을 바꿨다 되돌림
;  그리고 두벌식 자모 조합(목업 hgKey·hgBack 과 같은 규칙): hc_c(초성 0~18, $FF 없음) hc_v(중성, $FF) hc_t(종성 0 = 없음)
; =====================================================================
.segment "WRAM"
kn_sv:  .res 4           ; 넘치면 되돌릴 kn_len·조합 상태(board.s)
hgbuf:    .res 32
hg_s:     .res 2           ; 음절 번호
hg_g:     .res 2           ; 칸 번호
hg_sv:    .res 2           ; 바꾸기 전 $8000 (prg_lo, prg_hi)
hg_i:     .res 1
hc_c:     .res 1
hc_v:     .res 1
hc_t:     .res 1
hg_c:     .res 1
hg_v:     .res 1
hg_t:     .res 1
hg_q:     .res 6           ; 초·중·종 조각 칸 번호

.segment "MODS2"
; hg_s → hgbuf
hg_make:
  ldx #31
  lda #0
: sta hgbuf,x
  dex
  bpl :-
  lda prg_lo
  sta hg_sv
  lda prg_hi
  sta hg_sv+1
  ; 예외 찾기: 상위 바이트 h 의 칸 [exb[h], exb[h+1]) 에서 하위 바이트를 차례로(표는 536자라 16비트 시작점)
  ldx hg_s+1
  lda hg_exbl+1,x
  sec
  sbc hg_exbl,x
  sta hg_i                 ; 이 칸의 수(<256)
  beq @dec
  lda #<hg_exl
  clc
  adc hg_exbl,x
  sta gp
  lda #>hg_exl
  adc hg_exbh,x
  sta gp+1
  ldy #0
@ex:
  lda (gp),y
  cmp hg_s
  beq @found
  bcs @dec                 ; 지나침
  iny
  cpy hg_i
  bne @ex
  beq @dec
@found:
  tya                      ; 칸 = HG_EX0 + exb[h] + y
  clc
  adc hg_exbl,x
  sta hg_g
  lda hg_exbh,x
  adc #0
  sta hg_g+1
  lda hg_g
  clc
  adc #<HG_EX0
  sta hg_g
  lda hg_g+1
  adc #>HG_EX0
  sta hg_g+1
  jsr hg_or
  jmp hg_rest
@dec:
  ; c = s / 588, v = (s % 588) / 28, t = s % 28
  lda hg_s
  sta tmp
  lda hg_s+1
  sta tmp+1
  ldx #0
: lda tmp
  sec
  sbc #<588
  tay
  lda tmp+1
  sbc #>588
  bcc :+
  sta tmp+1
  sty tmp
  inx
  bne :-
: stx hg_c
  ldx #0
  lda tmp
  ldy tmp+1
: cpy #0
  bne @sub
  cmp #28
  bcc :+
@sub:
  sec
  sbc #28
  bcs @nb
  dey
@nb:
  inx
  bne :-
: stx hg_v
  sta hg_t
  ; 조각 번호 표는 글꼴 첫 뱅크 앞쪽($8000~)에 있음 → 표 뱅크를 걸고 세 번호를 먼저 읽음(hg_or 가 뱅크를 바꾸므로)
  lda #HG_BANK
  sta prg_lo
  sta PRG8_LO
  lda #0
  sta prg_hi
  sta PRG8_HI
  ; 초성: c*42 + v*2 + (받침 1)
  lda hg_v
  asl
  ldx hg_t
  beq :+
  ora #1
: ldx hg_c
  clc
  adc hg_c42l,x
  sta gp
  lda hg_c42h,x
  adc #0
  sta gp+1
  lda #<hgt_cp
  ldx #>hgt_cp
  jsr hg_rd
  sta hg_q
  stx hg_q+1
  ; 중성: v*6 + kvc[c] (+3 받침)
  lda hg_v
  asl
  sta tmp                  ; v*2
  asl                      ; v*4
  clc
  adc tmp
  ldx hg_c
  adc hg_kvc,x
  ldx hg_t
  beq :+
  clc
  adc #3
: asl
  tax
  lda hgt_vp,x
  sta hg_q+2
  lda hgt_vp+1,x
  sta hg_q+3
  ; 종성: t*21 + v
  ldx hg_t
  beq :+
  lda hg_v
  clc
  adc hg_t21l,x
  sta gp
  lda hg_t21h,x
  adc #0
  sta gp+1
  lda #<hgt_tp
  ldx #>hgt_tp
  jsr hg_rd
  sta hg_q+4
  stx hg_q+5
: ldx #0
@pc:
  cpx #4
  bcc :+
  bne hg_rest              ; 6: 끝
  lda hg_t                 ; 4: 받침이 있을 때만
  beq hg_rest
: lda hg_q,x
  sta hg_g
  lda hg_q+1,x
  sta hg_g+1
  txa
  pha
  jsr hg_or
  pla
  tax
  inx
  inx
  bne @pc
hg_rest:
  lda hg_sv
  sta prg_lo
  sta PRG8_LO
  lda hg_sv+1
  sta prg_hi
  sta PRG8_HI
  rts

; 표 읽기: gp = 번호, A·X = 표 주소(2바이트씩: 아래·위) → A = 아래, X = 위
hg_rd:
  asl gp
  rol gp+1
  clc
  adc gp
  sta gp
  txa
  adc gp+1
  sta gp+1
  ldy #1
  lda (gp),y
  tax
  dey
  lda (gp),y
  rts
; 칸 hg_g 를 hgbuf 에 겹침
hg_or:
  lda hg_g+1
  lsr                      ; g / 512 = (상위 / 2)
  clc
  adc #HG_BANK
  sta prg_lo
  sta PRG8_LO
  lda #0
  sta prg_hi
  sta PRG8_HI
  ; 주소 = $8000 + (g & 511) * 32
  lda hg_g
  sta gp
  lda hg_g+1
  and #1
  sta gp+1
  ldx #5
: asl gp
  rol gp+1
  dex
  bne :-
  lda gp+1
  ora #$80
  sta gp+1
  ldy #31
: lda (gp),y
  ora hgbuf,y
  sta hgbuf,y
  dey
  bpl :-
  rts

; ---- 자모 조합 ----
; 조합 중 글자 → kn_buf 끝에 붙임(끝난 글자), 비움
hc_commit:
  jsr hc_code              ; A = 바이트 수(0/1/2), hg_s = 바이트
  beq @e
  ldx kn_len
  cmp #1
  beq :+
  lda hg_s+1
  sta kn_buf,x
  inx
: lda hg_s
  sta kn_buf,x
  inx
  stx kn_len
@e:
  lda #$FF
  sta hc_c
  sta hc_v
  lda #0
  sta hc_t
  rts

; 조합 중 글자의 바이트: A = 수(0 없음 / 1 낱자 / 2 음절). 2 이면 hg_s+1 = 첫 바이트, hg_s = 둘째. 1 이면 hg_s = 글자 번호
hc_code:
  lda hc_c
  bmi @nc
  ldx hc_v
  bmi @c1
  ; 음절 = (c*21 + v)*28 + t
  lda #0
  sta hg_s+1
  lda hc_c
  sta hg_s
  ldx #20                  ; c*21 = c + c*20
  lda #0
  sta tmp
  sta tmp+1
: lda tmp
  clc
  adc hc_c
  sta tmp
  bcc :+
  inc tmp+1
: dex
  bpl :--
  lda tmp                  ; + v
  clc
  adc hc_v
  sta tmp
  bcc :+
  inc tmp+1
: lda #0                   ; × 28 = ×32 - ×4
  sta hg_s
  sta hg_s+1
  ldx #28
: lda hg_s
  clc
  adc tmp
  sta hg_s
  lda hg_s+1
  adc tmp+1
  sta hg_s+1
  dex
  bne :-
  lda hg_s
  clc
  adc hc_t
  sta hg_s
  lda hg_s+1
  adc #0
  ora #$80
  sta hg_s+1
  lda #2
  rts
@c1:
  ldx hc_c
  lda hg_cc,x
  sta hg_s
  lda #1
  rts
@nc:
  ldx hc_v
  bmi @none
  lda hg_vc,x
  sta hg_s
  lda #1
  rts
@none:
  lda #0
  rts

; A = 키 글자 번호(자모) → 조합. 끝난 글자는 kn_buf 에
hc_key:
  tax
  lda hg_kty,x
  cmp #2
  beq @vow
  lda hg_kix,x             ; 자음(초성 번호)
  sta hg_i
  ; 초+중, 받침 없음 → 받침으로
  lda hc_c
  bmi @newc
  lda hc_v
  bmi @newc
  lda hc_t
  bne @dbl
  ldx hg_i
  lda hg_c2j,x
  bmi @newc
  sta hc_t
  rts
@dbl:
  ldx #HG_NDB-1            ; 받침 + 자음 → 겹받침
: lda hg_dba,x
  cmp hc_t
  bne :+
  lda hg_dbb,x
  cmp hg_i
  bne :+
  lda hg_dbr,x
  sta hc_t
  rts
: dex
  bpl :--
@newc:
  jsr hc_commit
  lda hg_i
  sta hc_c
  rts
@vow:
  lda hg_kix,x
  sta hg_i
  lda hc_c
  bmi @newv
  lda hc_v
  bpl :+
  lda hg_i                 ; 초성만 → 중성 붙임
  sta hc_v
  rts
: lda hc_t
  beq @newv
  ; 받침을 다음 글자 초성으로(겹받침은 뒤쪽만)
  ldx #HG_NDB-1
: lda hg_dbr,x
  cmp hc_t
  beq @split
  dex
  bpl :-
  ldx hc_t
  lda hg_j2c,x
  pha
  lda #0
  sta hc_t
  jmp @mv
@split:
  lda hg_dba,x
  sta hc_t
  lda hg_dbb,x
  pha
@mv:
  jsr hc_commit
  pla
  sta hc_c
  lda hg_i
  sta hc_v
  rts
@newv:
  jsr hc_commit
  lda hg_i
  sta hc_v
  rts

; B: 조합 중이면 한 단계 되돌림. C = 1 이면 조합 중 글자가 없었음
hc_back:
  lda hc_t
  beq @t0
  ldx #HG_NDB-1
: lda hg_dbr,x
  cmp hc_t
  beq :+
  dex
  bpl :-
  lda #0
  sta hc_t
  clc
  rts
: lda hg_dba,x
  sta hc_t
  clc
  rts
@t0:
  lda hc_v
  bmi @v0
  lda hc_c
  bmi @clr
  lda #$FF
  sta hc_v
  clc
  rts
@v0:
  lda hc_c
  bmi @none
@clr:
  lda #$FF
  sta hc_c
  sta hc_v
  clc
  rts
@none:
  sec
  rts

; kn_buf 마지막 글자의 바이트 수 → A (1/2)
kn_lastlen:
  ldx #0
  lda #0
  sta hg_i
@l:
  cpx kn_len
  bcs @x
  lda #1
  sta hg_i
  lda kn_buf,x
  bpl :+
  lda #2
  sta hg_i
  inx
: inx
  bne @l
@x:
  lda hg_i
  rts

; A = 글자 번호 → A = 종류(0 그 밖, 1 자음, 2 모음)
hc_kind:
  tax
  lda hg_kty,x
  rts

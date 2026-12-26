; ---------------------------------------------------------------------
; 롬 페이지 본문 풀기(12/27): 판 2 .pg 는 네임테이블 704B·확장 속성 704B 를 따로 RLE 로 줄여 둠
;  묶음: 앞 바이트 c < $80 → 뒤 c+1 바이트 그대로 / c >= $80 → 다음 바이트를 (c & $7F)+1 번
;  in : src = 네임테이블 묶음 시작, PPUADDR = $2080
;  out: 네임테이블 → PPU, 속성 → EXT+128, src = 묶음 끝(링크 표 자리)
.segment "WRAM"
rl_m:     .res 1           ; bit7 = 메모리(tmp)로, 0 = PPU 로
rl_v:     .res 1
.segment "MODY"
load_body:
  ldy #4                   ; 판 2 = 롬 판(압축). 받은 판은 1(압축 없음)
  lda (ptr),y
  cmp #2
  beq rle_body
  lda #<704
  sta cnt
  lda #>704
  sta cnt+1
  jsr copy_to_ppu
  lda #<(EXT+128)
  sta tmp
  lda #>(EXT+128)
  sta tmp+1
  ldx #<704
  ldy #>704
  jmp copy_src_to_tmp
rle_body:
  lda #0
  jsr rl_go
  lda #<(EXT+128)
  sta tmp
  lda #>(EXT+128)
  sta tmp+1
  lda #$80
rl_go:
  sta rl_m
  lda #<704
  sta cnt
  lda #>704
  sta cnt+1
@next:
  lda cnt
  ora cnt+1
  beq @done
  ldy #0
  lda (src),y
  jsr rl_inc
  tax
  bmi @run
  inx
@lit:
  ldy #0
  lda (src),y
  jsr rl_inc
  jsr rl_put
  dex
  bne @lit
  beq @next
@run:
  txa
  and #$7F
  tax
  inx
  ldy #0
  lda (src),y
  jsr rl_inc
  sta rl_v
@r:
  lda rl_v
  jsr rl_put
  dex
  bne @r
  beq @next
@done:
  rts
rl_inc:
  inc src
  bne :+
  inc src+1
: rts
rl_put:
  bit rl_m
  bmi :+
  sta PPUDATA
  jmp @dec
: ldy #0
  sta (tmp),y
  inc tmp
  bne @dec
  inc tmp+1
@dec:
  lda cnt
  bne :+
  dec cnt+1
: dec cnt
  rts

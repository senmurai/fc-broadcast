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

; ---------------------------------------------------------------------
; 머리줄·바닥줄 타일(12/27): FC_BANK 의 공용 묶음에서 페이지 목록(.word 타일 주소 × t_fn)대로 PPU 에
;  in: PPUADDR·CHR 뱅크는 load_page 가 맞춰 둠. $8000 을 FC_BANK 로 바꾸므로 뒤에 map_rom_cur
load_fc:
  jsr fc_own
  ldx pidx
  lda t_fcl_lo,x
  sta tmp
  lda t_fcl_hi,x
  sta tmp+1
  lda t_fn,x
  tax
  beq @d
@l:
  ldy #0
  lda (tmp),y
  sta src
  iny
  lda (tmp),y
  cmp #$C0                 ; $C000~ = 일본어판 FC 뱅크의 타일(한국어판, 12/27)
  bcc @own
  and #$BF
  sta src+1
  lda #JA_FC_BANK
  jsr fc_map
  jmp @cp
@own:
  sta src+1
@cp:
  ldy #0
: lda (src),y
  sta PPUDATA
  iny
  cpy #16
  bne :-
  jsr fc_own               ; 목록은 제 FC 뱅크에 있으므로 되돌림
  lda tmp
  clc
  adc #2
  sta tmp
  bcc :+
  inc tmp+1
: dex
  bne @l
@d:
  rts
fc_own:
  lda #FC_BANK
fc_map:
  sta prg_lo
  sta PRG8_LO
  lda #0
  sta prg_hi
  sta PRG8_HI
  rts

; ---------------------------------------------------------------------
; 본문 타일(12/27): in src = 타일 자리(받은 판) 또는 타일 번호 목록(롬 판 2), cnt = 타일 수
;  받은 판 1: 타일 16바이트 × cnt 그대로 / 롬 판 2: 2바이트 번호 × cnt → 공용 묶음(뱅크마다 1024개, 뱅크 번호는 pt_bk 표)
load_tiles:
  ldy #4
  lda (ptr),y
  cmp #2
  beq pool_tiles
  ldx #4
  ; cnt *= 16
  .repeat 4
  asl cnt
  rol cnt+1
  .endrepeat
@bank_loop:
  stx CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  ; 이번 뱅크에 넣을 양 = min(cnt, 4096)
  lda cnt+1
  cmp #$10
  bcc @last
  txa
  pha
  lda cnt
  pha
  lda cnt+1
  pha
  lda #0
  sta cnt
  lda #$10
  sta cnt+1
  jsr copy_to_ppu
  pla
  sec
  sbc #$10
  sta cnt+1
  pla
  sta cnt
  pla
  tax
  inx
  lda cnt
  ora cnt+1
  bne @bank_loop
  rts
@last:
  jsr copy_to_ppu
  rts

.segment "WRAM"
pt_b:     .res 1           ; 지금 CHR 뱅크
pt_n:     .res 1
.segment "MODY"
pool_tiles:
  lda #4
  sta pt_b
@bank:
  lda pt_b
  sta CHR0_LO
  lda #0
  sta PPUADDR
  sta PPUADDR
  sta pt_n                 ; 이 CHR 뱅크에 넣은 수(256개면 다음 뱅크)
@t:
  lda cnt
  ora cnt+1
  beq @done
  ldy #0
  lda (src),y              ; 번호 아래(뱅크를 바꾸기 전에 둘 다 읽음)
  sta tmp
  iny
  lda (src),y              ; 번호 위
  pha
  lsr
  lsr
  tax
  lda pt_bk,x              ; 묶음 뱅크(한국어판은 앞쪽이 일본어판 뱅크)
  sta prg_lo               ; 그림자 먼저(NMI 의 음악 엔진이 되돌릴 때 씀)
  sta PRG8_LO
  lda #0
  sta prg_hi
  sta PRG8_HI
  pla
  and #3
  sta tmp+1
  .repeat 4
  asl tmp
  rol tmp+1
  .endrepeat
  lda tmp+1
  ora #$80
  sta tmp+1
  ldy #0
: lda (tmp),y
  sta PPUDATA
  iny
  cpy #16
  bne :-
  jsr map_rom_cur          ; 페이지 뱅크로 되돌림
  lda src
  clc
  adc #2
  sta src
  bcc :+
  inc src+1
: lda cnt
  bne :+
  dec cnt+1
: dec cnt
  inc pt_n
  bne @t
  inc pt_b
  jmp @bank
@done:
  jmp map_rom_cur

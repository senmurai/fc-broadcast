; =====================================================================
;  400 災害情報 — 받은 quake.rt 로 최신 지진 쓰기 + 지도 표시(스프라이트)
;   fetch_quake : rt/ja/quake.rt → ESP 파일 15 → PRG-RAM 뱅크 12
;   qk_overlay  : load_page 안(화면 꺼짐). 글꼴(text.s)과 받은 글자 조각으로 씀
; =====================================================================

QK_FID = 15
QK_RAM = 12
QBASE = $8000

.segment "ZEROPAGE"
stab:     .res 2           ; 글자 조각 표 머리([개수][타일 수])

.segment "BSS"
qk_ok:    .res 1
qk_len:   .res 2
qk_crc:   .res 4
qk_tiles: .res 2           ; 글자 조각 타일 시작 주소
qk_ring:  .res 1           ; 깜빡이는 고리의 y (0 = 없음)
qk_wrap:  .res 1
qk_max:   .res 1           ; 쓸 최대 열 수(줄 수 × 15)
qk_flat:  .res 1           ; 1 = 줄바꿈 없이 한 줄로(앞 줄의 채움 칸은 건너뜀)

.segment "CODE"
.segment "MODN"
qk_name: .byte "rt/", LANGS, "/quake.rt", 0

fetch_quake:
  lda #<qk_name
  sta src
  lda #>qk_name
  sta src+1
  lda #QK_FID
  jsr download
  bcc :+
  rts
: lda #QK_FID
  jsr file_open
  bcc :+
  rts
: lda #QK_RAM
  jsr map_ram
  lda #<QBASE
  sta nptr
  lda #>QBASE
  sta nptr+1
  lda #0
  sta qk_len
  sta qk_len+1
@rd:
  lda #240
  jsr file_read
  jcs @fail
  beq @eof0
  sta ncount
  ldy #0
: lda RXBUF+3,y
  sta (nptr),y
  iny
  cpy ncount
  bne :-
  jsr rx_ack
  clc
  lda nptr
  adc ncount
  sta nptr
  bcc :+
  inc nptr+1
: clc
  lda qk_len
  adc ncount
  sta qk_len
  bcc :+
  inc qk_len+1
: lda qk_len+1
  cmp #$1F                 ; 8KB 가까이면 너무 큼(뒤 8K 는 음악실 표·제목, song.s SG_MRAM)
  jcs @fail
  lda ncount
  cmp #240
  beq @rd
  jmp @eof
@eof0:
  jsr rx_ack
@eof:
  jsr file_close
  ; 확인: "FCRT", kind 1, 본문 CRC
  lda QBASE
  cmp #'F'
  jne @bad
  lda QBASE+5
  cmp #1
  jne @bad
  lda qk_len+1
  bne :+
  lda qk_len
  cmp #18
  bcc @bad
: jsr crc_init
  lda #<(QBASE+16)
  sta nptr
  lda #>(QBASE+16)
  sta nptr+1
  sec
  lda qk_len
  sbc #16
  sta nrem
  lda qk_len+1
  sbc #0
  sta nrem+1
@c:
  lda nrem
  ora nrem+1
  beq @cdone
  ldy #0
  lda (nptr),y
  jsr crc_byte
  inc nptr
  bne :+
  inc nptr+1
: lda nrem
  bne :+
  dec nrem+1
: dec nrem
  jmp @c
@cdone:
  lda #<(QBASE+12)
  sta nptr
  lda #>(QBASE+12)
  sta nptr+1
  ldy #0
  jsr crc_cmp
  bne @bad
  ; 바뀌었는지
  ldx #0
  ldy #0
: lda QBASE+12,x
  cmp qk_crc,x
  beq :+
  iny
: sta qk_crc,x
  inx
  cpx #4
  bne :--
  lda qk_ok
  beq :+
  cpy #0
  beq @same
: lda #1
  sta qk_ok
  lda nchanged
  ora #128
  sta nchanged
@same:
  clc
  rts
@fail:
  jsr file_close
@bad:
  lda #0
  sta qk_ok                ; RAM 이 덮였으므로 못 씀(다음 받기까지)
  sec
  rts

; ---------------------------------------------------------------------
; 글자 조각 표 위치: QBASE+18+건수*16 → [개수][타일 수] 뒤 조각들, 그 뒤 타일
; 조각 A(아래)/X(위) 주소 → gp 를 조각 머리로
.segment "CODE"
str_find:
  sta ttmp2
  stx ttmp3
  jsr str_first
@l:
  lda ttmp2
  ora ttmp3
  beq @done
  jsr str_next
  lda ttmp2
  bne :+
  dec ttmp3
: dec ttmp2
  jmp @l
@done:
  rts
str_first:                 ; gp = 첫 조각 = stab + 4
  clc
  lda stab
  adc #4
  sta gp
  lda stab+1
  adc #0
  sta gp+1
  rts
str_next:                  ; gp += 1 + cols*4
  ldy #0
  lda (gp),y
  sta tmp
  lda #0
  sta tmp+1
  asl tmp
  rol tmp+1
  asl tmp
  rol tmp+1
  sec                      ; +1
  lda gp
  adc tmp
  sta gp
  lda gp+1
  adc tmp+1
  sta gp+1
  rts

; 타일 시작 = 모든 조각 뒤
; 지진 파일의 글자 조각 표 위치 → stab, 타일 시작도
qk_stab:
  lda QBASE+16
  asl
  asl
  asl
  asl
  clc
  adc #<(QBASE+18)
  sta stab
  lda #>(QBASE+18)
  adc #0
  sta stab+1
; stab 의 표에서 타일 시작(모든 조각 뒤) → qk_tiles
str_tiles_base:
  lda stab
  sta tmp
  lda stab+1
  sta tmp+1
  ldy #0
  lda (tmp),y
  sta ttmp2
  iny
  lda (tmp),y
  sta ttmp3
  jsr str_first
@l:
  lda ttmp2
  ora ttmp3
  beq @done
  jsr str_next
  lda ttmp2
  bne :+
  dec ttmp3
: dec ttmp2
  jmp @l
@done:
  lda gp
  sta qk_tiles
  lda gp+1
  sta qk_tiles+1
  rts

; 조각 쓰기: A/X = 조각 번호, (tcol, trow) 에서 시작, 15열마다 다음 줄(tcol 은 처음 열로)
put_str:
  jsr str_find
  ldy #0
  lda (gp),y
  bne :+
  rts
: sta qk_wrap+0            ; (임시) 열 수
  lda gp
  sta cnt
  lda gp+1
  sta cnt+1                ; cnt = 조각 머리
  lda tcol
  pha
  lda #0
  sta ncount               ; 지금 열
@col:
  lda ncount
  cmp qk_wrap
  beq :+
  cmp qk_max
  bne :++
: pla
  rts
: ; 15열마다 줄바꿈
  lda qk_flat
  bne @nowrap
  lda ncount
  beq @nowrap
  ldx #0
: cmp #15
  bcc :+
  sbc #15
  bne :-
  ; 15의 배수
  pla
  pha
  sta tcol
  inc trow
  inc trow
  jmp @nowrap
:
@nowrap:
  ; 위 타일 번호 = (cnt)+1+c*2, 아래 = +1+cols*2+c*2
  lda ncount
  asl
  clc
  adc #1
  tay
  lda (cnt),y
  sta tmp
  iny
  lda (cnt),y
  sta tmp+1
  jsr tile_addr
  sta gp
  stx gp+1
  lda qk_wrap
  asl
  clc
  adc ncount
  adc ncount
  adc #1
  tay
  lda (cnt),y
  sta tmp
  iny
  lda (cnt),y
  sta tmp+1
  jsr tile_addr
  sta gq
  stx gq+1
  ; 둘 다 0번(빈칸)이면 쓰지 않음
  lda gp
  cmp qk_tiles
  bne @put
  lda gp+1
  cmp qk_tiles+1
  bne @put
  lda gq
  cmp qk_tiles
  bne @put
  lda gq+1
  cmp qk_tiles+1
  bne @put
  lda qk_flat              ; 한 줄 모드: 두 줄 조각의 앞 줄 채움 칸은 자리도 차지하지 않음
  beq :+
  lda qk_wrap
  cmp #16
  bcc :+
  lda ncount
  cmp #15
  bcc @nx
: inc tcol
  jmp @nx
@put:
  jsr put_col
@nx:
  inc ncount
  jmp @col

; tmp = 타일 번호 → A/X = qk_tiles + 번호*8
tile_addr:
  asl tmp
  rol tmp+1
  asl tmp
  rol tmp+1
  asl tmp
  rol tmp+1
  clc
  lda tmp
  adc qk_tiles
  pha
  lda tmp+1
  adc qk_tiles+1
  tax
  pla
  rts

; ---------------------------------------------------------------------
QE = QBASE+18              ; 첫 건
.segment "MODP"
qk_overlay:
  lda qk_ok
  bne :+
  rts
: lda QBASE+16
  bne :+
  rts
: lda #QK_RAM
  jsr map_ram
  jsr qk_stab
  ; --- 날짜 「12月19日」 (흰)
  lda #7
  jsr set_color
  ldx #0
  lda QE+1
  clc
  jsr tb_num
  lda #G_TSUKI
  jsr tb_put
  lda QE+2
  clc
  jsr tb_num
  lda #G_HI
  jsr tb_put
  jsr tb_end
  lda #17
  sta tcol
  lda #8
  sta trow
  jsr put_tbuf
  ; --- 「22時41分ごろ」
  ldx #0
  lda QE+3
  clc
  jsr tb_num
  lda #G_JI
  jsr tb_put
  lda QE+4
  sec
  jsr tb_num
  lda #G_FUN
  jsr tb_put
  lda #G_GO
  jsr tb_put
  lda #G_RO
  jsr tb_put
  jsr tb_end
  lda #17
  sta tcol
  lda #10
  sta trow
  jsr put_tbuf
  ; --- 진앙 (노랑, 15열 줄바꿈)
  lda #6
  jsr set_color
  lda #17
  sta tcol
  lda #12
  sta trow
  lda #30
  sta qk_max
  lda #0
  sta qk_flat
  lda QE+11
  ldx QE+12
  jsr put_str
  ; --- 최대진도 (노랑, 오른쪽 맞춤)
  lda QE+5
  jsr tb_mi
  jmp @mi_done
@mi_done:
  lda #16
  sta trow
  lda #31
  jsr put_tbuf_right
  ; --- 규모 「M4.2」 (흰)
  lda #7
  jsr set_color
  lda QE+6
  cmp #255
  beq @nomag
  ldx #0
  lda #G_M
  jsr tb_put
  lda QE+6
  ldy #0
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: pha
  tya
  clc
  jsr tb_num
  lda #G_DOT
  jsr tb_put
  pla
  jsr tb_put
  jsr tb_end
  lda #17
  sta tcol
  lda #18
  sta trow
  jsr put_tbuf
@nomag:
  ; --- 깊이 「深さ70km」 (오른쪽 맞춤)
  lda QE+7
  cmp #255
  beq @nodep
  ldx #0
  lda #G_FUKA
  jsr tb_put
  lda #G_SA
  jsr tb_put
  lda QE+7
  clc
  jsr tb_num
  lda #G_K
  jsr tb_put
  lda #G_SMALLM
  jsr tb_put
  jsr tb_end
  lda #18
  sta trow
  lda #31
  jsr put_tbuf_right
@nodep:
  ; --- 쓰나미 문구 (초록)
  lda QE+13
  and QE+14
  cmp #$FF
  beq @nots
  lda #4
  jsr set_color
  lda #17
  sta tcol
  lda #20
  sta trow
  lda #15
  sta qk_max
  lda QE+13
  ldx QE+14
  jsr put_str
@nots:
  ; --- 지도 표시: 최신 = 깜빡이는 고리, 다음 4건 = 점
  lda #0
  sta qk_ring
  ldx #4                   ; OAM 자리
  ldy #0                   ; 건
@spr:
  cpy QBASE+16
  bcs @sdone
  cpy #5
  bcs @sdone
  tya
  asl
  asl
  asl
  asl
  sta tmp
  txa
  pha
  ldx tmp
  lda QE+8,x               ; 지도 x
  sta tmp
  lda QE+9,x               ; 지도 y
  sta tmp+1
  pla
  tax
  lda tmp
  cmp #255
  beq @snext
  lda tmp+1
  sec
  sbc #4                   ; y-3, OAM 은 한 줄 위
  sta oam,x
  cpy #0
  bne :+
  sta qk_ring
: lda #$FD                 ; 고리
  cpy #0
  beq :+
  lda #$FE                 ; 점
: sta oam+1,x
  lda #0
  sta oam+2,x
  lda tmp
  sec
  sbc #3
  sta oam+3,x
  inx
  inx
  inx
  inx
@snext:
  iny
  jmp @spr
@sdone:
  jmp map_rom_cur

; 고리 깜빡임(매 프레임 부름): 32프레임마다 보였다 숨었다
.segment "CODE"
qk_blink:
  lda qk_ring
  beq @no
  lda pidx
  cmp #QK_IDX
  bne @no
  lda frames
  and #16
  beq :+
  lda #$FF
  sta oam+4
  rts
: lda qk_ring
  sta oam+4
@no:
  rts

; ---------------------------------------------------------------------
; 401 これまでの地震: 7건까지 「12/19  진앙(18열까지)  진도」
.segment "MODP"
ql_overlay:
  lda qk_ok
  bne :+
  rts
: lda #QK_RAM
  jsr map_ram
  jsr qk_stab
  lda #0
  sta pcnt
@row:
  lda pcnt
  cmp QBASE+16
  bcc :+
  jmp @done
: cmp #7
  bcc :+
  jmp @done
: ; 항목 위치 → pbase (QE 에서)
  asl
  asl
  asl
  asl
  sta pbase
  ; 줄 = 8 + 2i
  lda pcnt
  asl
  clc
  adc #8
  sta trow
  ; 날짜 (흰)
  lda #7
  jsr set_color
  ldy pbase
  ldx #0
  lda QE+1,y
  clc
  jsr tb_num
  lda #34                  ; /
  jsr tb_put
  ldy pbase
  lda QE+2,y
  clc
  jsr tb_num
  jsr tb_end
  lda #2
  sta tcol
  jsr put_tbuf
  ; 진앙 (흰, 한 줄 18열)
  lda #8
  sta tcol
  lda #18+LANG_KO*2        ; 한국어판은 20열(진도는 30열 끝)
  sta qk_max
  lda #1
  sta qk_flat
  ldy pbase
  lda QE+11,y
  ldx QE+12,y
  jsr put_str
  lda #0
  sta qk_flat
  ; 진도 (노랑, 30열 끝 맞춤)
  lda #6
  jsr set_color
  ldy pbase
  lda QE+5,y
  jsr tb_mi
  lda #30
  jsr put_tbuf_right
  inc pcnt
  jmp @row
@done:
  jmp map_rom_cur

; 진도 번호(0 없음, 1~4, 5弱 5強 6弱 6強, 7) → tbuf (끝 표시까지)
tb_mi:
  ldx #0
  cmp #0
  bne :+
  lda #G_DASH
  jsr tb_put
  jmp tb_end
: cmp #5
  bcs :+
  clc
  jsr tb_num
  jmp tb_end
: cmp #9
  bne :+
  lda #7
  jsr tb_put
  jmp tb_end
: sec
  sbc #5
  pha
  lsr
  clc
  adc #5
  jsr tb_put
  pla
  and #1
  beq :+
  lda #G_KYOU
  jsr tb_put
  jmp tb_end
: lda #G_JAKU
  jsr tb_put
  jmp tb_end

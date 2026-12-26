; =====================================================================
;  지역 고르기 (821 都道府県 → 823 구역) 와 지역 이름 표시  (main.s 에서 .include)
;   - wregions.rt(약 16KB)를 처음 한 번 받아 ESP 파일 21 + PRG-RAM 뱅크 14 에
;   - 고른 구역 코드는 ESP 파일 22 에 저장(4바이트). 처음은 130010(東京地方)
;   - 날씨 파일 이름 rt/ja/w<코드>.rt, 200 「週間予報　東京」, 800 오른쪽, 900 지역 이름에 씀
; =====================================================================

RG_RAM  = 14
RG_FID  = 21
SET_FID = 22
RBASE   = $8000
RG_PREFS = RBASE+18

.segment "BSS"
rg_ok:    .res 1
rg_code:  .res 4
rg_pi:    .res 1           ; 고른 都道府県 번호
rg_ai:    .res 1           ; 그 안의 구역 번호
rg_tiles: .res 2
rg_stab:  .res 2
rd_len:   .res 2
dl_idx:   .res 1           ; 목록 안 위치(전체)
dl_top:   .res 1           ; 화면 맨 위 항목
dl_n:     .res 1
dl_pref:  .res 1           ; 823 에서 보는 都道府県

.segment "WRAM"
pref_lo:  .res 64
pref_hi:  .res 64
rg_name:  .res 17          ; "rt/ja/w130010.rt" + 0

.segment "CODE"
.segment "MODN"
rg_fname: .byte "rt/", LANGS, "/wregions.rt", 0
.segment "CODE"
pow10_0:  .byte <100000, <10000, <1000, <100, <10
pow10_1:  .byte >100000, >10000, >1000, >100, >10
pow10_2:  .byte ^100000, ^10000, ^1000, ^100, ^10

; ---------------------------------------------------------------------
.segment "MODN"            ; (12/25 코어 자리: FAR rg_defaults)
; 처음 값(리셋에서): 東京地方
rg_defaults:
  lda #<130010
  sta rg_code
  lda #>130010
  sta rg_code+1
  lda #^130010
  sta rg_code+2
  lda #0
  sta rg_code+3
  sta rg_ok
  lda #2                   ; 대기까지 2분
  sta idle_i
  jsr idle_set
  lda #0                   ; 알람 7:00 꺼짐, 시보 꺼짐, 소리 차임
  sta al_on
  sta al_m
  sta al_jiho
  sta al_snd
  lda #7
  sta al_h
  lda #1                   ; おやすみ通知 23:00 켜짐
  sta oy_on
  lda #23
  sta oy_h
  lda #0
  sta oy_m
  FAR bm_defaults          ; 2P 북마크 ↑681 ↓100 ←682 →683
  FAR bd_defaults          ; 伝言板 기본 글
  ldx #13                  ; ごみ この日だけ 없음
  lda #0
: sta go_d,x
  dex
  bpl :-
  ldx #13                  ; ごみ: 목업 기본값
: lda gb_def,x
  sta gb,x
  dex
  bpl :-
.if TRAFFIC
  jsr tr_defaults          ; 交通: 고른 노선 처음 값
.endif
  jmp rg_make_name

.segment "MODN"            ; (12/26 코어 자리: MODP 의 dl_input 은 FAR)
; rg_code → rg_name "rt/ja/w" + 6자리 + ".rt"
rg_make_name:
  ldx #0
: lda wx_name,x            ; "rt/ja/w" 머리를 복사
  sta rg_name,x
  inx
  cpx #7
  bne :-
  lda rg_code
  sta nt
  lda rg_code+1
  sta nt+1
  lda rg_code+2
  sta nt+2
  ldy #0                   ; 자릿수 표 위치
@dig:
  lda #'0'
  sta rg_name,x
@sub:
  lda nt
  sec
  sbc pow10_0,y
  sta nr
  lda nt+1
  sbc pow10_1,y
  sta nr+1
  lda nt+2
  sbc pow10_2,y
  bcc @nd
  sta nt+2
  lda nr+1
  sta nt+1
  lda nr
  sta nt
  inc rg_name,x
  jmp @sub
@nd:
  inx
  iny
  cpy #5
  bne @dig
  lda nt
  ora #'0'
  sta rg_name,x
  inx
  lda #'.'
  sta rg_name,x
  inx
  lda #'r'
  sta rg_name,x
  inx
  lda #'t'
  sta rg_name,x
  inx
  lda #0
  sta rg_name,x
  rts

; ---------------------------------------------------------------------
; ESP 파일 A 를 PRG-RAM 뱅크 X 의 $8000 부터 끝까지 읽기 → rd_len. 실패 C = 1
.segment "MODN"
read_to_bank:
  stx nofs
  jsr file_open
  bcs @f
  lda #<$8000
  sta nptr
  lda #>$8000
  sta nptr+1
  lda #0
  sta rd_len
  sta rd_len+1
@rd:
  lda #240
  jsr file_read
  bcs @fc
  beq @eof0
  sta ncount
  lda nofs                 ; (기다리는 동안 뱅크가 바뀔 수 있어 매번)
  jsr map_ram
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
  lda rd_len
  adc ncount
  sta rd_len
  bcc :+
  inc rd_len+1
: lda nptr+1
  cmp #$C0
  bcs @fc                  ; 16KB 넘음
  lda ncount
  cmp #240
  beq @rd
  jmp @eof
@eof0:
  jsr rx_ack
@eof:
  jsr file_close
  lda nofs
  jsr map_ram
  clc
  rts
@fc:
  jsr file_close
@f:
  sec
  rts

; $8000 의 .rt 확인: "FCRT", kind = A, 본문 CRC. 맞으면 C = 0
rt_check:
  cmp RBASE+5
  bne @bad
  lda RBASE
  cmp #'F'
  bne @bad
  lda rd_len+1
  bne :+
  lda rd_len
  cmp #20
  bcc @bad
: jsr crc_init
  lda #<(RBASE+16)
  sta nptr
  lda #>(RBASE+16)
  sta nptr+1
  sec
  lda rd_len
  sbc #16
  sta nrem
  lda rd_len+1
  sbc #0
  sta nrem+1
@c:
  lda nrem
  ora nrem+1
  beq @cd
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
@cd:
  lda #<(RBASE+12)
  sta nptr
  lda #>(RBASE+12)
  sta nptr+1
  ldy #0
  jsr crc_cmp
  bne @bad
  clc
  rts
@bad:
  sec
  rts

; ---------------------------------------------------------------------
; 켤 때: 저장된 지역 목록·설정 읽기
rg_load_saved:
  ; 설정(구역 코드)
  lda #SET_FID
  jsr file_open
  jcs @fail                ; (전에는 :+ 가 아래 북마크 줄로 가던 것을 바로잡음)
  lda #94+TRAFFIC*6        ; (交通: 94~99바이트 고른 노선)
  jsr file_read
  jcs @fail
  cmp #4
  jcc @ack
  pha
.if TRAFFIC
  cmp #100                 ; 交通 고른 노선(94~99바이트)
  bcc :+
  jsr tr_load
:
  pla
  pha
.endif
  cmp #94                  ; ごみ この日だけ(52~93바이트: 월 14·일 14·종류 14)
  bcc @nogo
  ldx #13
: lda RXBUF+3+52,x
  sta go_m,x
  lda RXBUF+3+66,x
  sta go_d,x
  lda RXBUF+3+80,x
  cmp #GB_NT
  bcc :+
  lda #0
  sta go_d,x
: sta go_t,x
  dex
  bpl :--
@nogo:
  pla
  pha
  cmp #52                  ; おやすみ通知(49~51바이트)
  bcc :+
  lda RXBUF+3+49
  and #1
  sta oy_on
  lda RXBUF+3+50
  cmp #24
  bcs :+
  sta oy_h
  lda RXBUF+3+51
  cmp #60
  bcs :+
  sta oy_m
: pla
  pha
  cmp #49
  bcc :++
  ldx #7                   ; 2P 북마크(아래·위 × 4)
: lda RXBUF+3+41,x
  sta bm_lo,x              ; bm_lo 4 + bm_hi 4 가 이어져 있음
  dex
  bpl :-
: pla
  pha
  cmp #41
  bcc :+
  lda RXBUF+3+40           ; 알람 소리
  and #1
  sta al_snd
:                          ; (23~39바이트는 예전 伝言板 자리. 지금은 파일 23 — bd_load)
  pla
  pha
  cmp #23
  bcc :+
  ldx #13
@gbcp:
  lda RXBUF+3+9,x
  cmp #GB_NT
  bcs :+
  sta gb,x
  dex
  bpl @gbcp
: pla
  pha
  cmp #9
  bcc @noal
  lda RXBUF+3+5
  and #1
  sta al_on
  lda RXBUF+3+6
  cmp #24
  bcs @noal
  sta al_h
  lda RXBUF+3+7
  cmp #60
  bcs @noal
  sta al_m
  lda RXBUF+3+8
  and #1
  sta al_jiho
@noal:
  pla
  cmp #4
  beq :+                   ; 옛 4바이트 판
  lda RXBUF+3+4
  cmp #7
  bcs :+
  sta idle_i
  jsr idle_set
: ldx #3
@cp:
  lda RXBUF+3,x
  sta rg_code,x
  dex
  bpl @cp
@ack:
  jsr rx_ack
@fail:
  jsr file_close
  jsr rg_make_name
  ; 지역 목록
  lda #RG_FID
  ldx #RG_RAM
  jsr read_to_bank
  bcs @no
  lda #2
  jsr rt_check
  bcs @no
  jsr rg_index
@no:
  jmp map_rom_cur

; 받기(아직 없을 때만, net_sync 에서)
fetch_regions:
  lda rg_ok
  beq :+
  clc
  rts
: lda #<rg_fname
  sta src
  lda #>rg_fname
  sta src+1
  lda #RG_FID
  jsr download
  bcs @f
  lda #RG_FID
  ldx #RG_RAM
  jsr read_to_bank
  bcs @f
  lda #2
  jsr rt_check
  bcs @f
  jsr rg_index
  clc
  rts
@f:
  sec
  rts

; 都道府県 위치 표, 글자 조각 표, 지금 코드의 번호 찾기 (뱅크 14 가 $8000 에 있을 때)
rg_index:
  lda #<RG_PREFS
  sta gp
  lda #>RG_PREFS
  sta gp+1
  ldx #0
@p:
  cpx RBASE+16
  beq @pend
  cpx #64
  beq @pend
  lda gp
  sta pref_lo,x
  lda gp+1
  sta pref_hi,x
  ; 구역 코드 비교
  ldy #2
  lda (gp),y               ; 구역 수
  sta ttmp2
  lda gp
  clc
  adc #4
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  ldy #0
  sty ttmp3                ; 구역 번호
@a:
  lda ttmp3
  cmp ttmp2
  beq @anext
  ldy #0
  lda (gq),y
  cmp rg_code
  bne :+
  iny
  lda (gq),y
  cmp rg_code+1
  bne :+
  iny
  lda (gq),y
  cmp rg_code+2
  bne :+
  stx rg_pi
  lda ttmp3
  sta rg_ai
: clc
  lda gq
  adc #8
  sta gq
  bcc :+
  inc gq+1
: inc ttmp3
  jmp @a
@anext:
  lda gq
  sta gp
  lda gq+1
  sta gp+1
  inx
  jmp @p
@pend:
  ; 글자 조각 표 = 都道府県 뒤
  lda gp
  sta stab
  sta rg_stab
  lda gp+1
  sta stab+1
  sta rg_stab+1
  jsr str_tiles_base
  lda qk_tiles
  sta rg_tiles
  lda qk_tiles+1
  sta rg_tiles+1
  lda #1
  sta rg_ok
  rts

; 그리기 준비: 뱅크 14, 표 위치
.segment "MODP"
rg_prep:
  lda #RG_RAM
  jsr map_ram
  lda rg_stab
  sta stab
  lda rg_stab+1
  sta stab+1
  lda rg_tiles
  sta qk_tiles
  lda rg_tiles+1
  sta qk_tiles+1
  lda #1
  sta qk_flat
  lda #64
  sta qk_max
  rts

; 都道府県 X 의 머리 → gp
pref_ptr:
  lda pref_lo,x
  sta gp
  lda pref_hi,x
  sta gp+1
  rts
; 都道府県 X, 구역 Y 의 항목 → gq
area_ptr:
  jsr pref_ptr
  tya
  asl
  asl
  asl                      ; ×8
  clc
  adc #4
  adc gp
  sta gq
  lda gp+1
  adc #0
  sta gq+1
  rts

; 조각 번호(A/X)의 열 수 → A
str_cols:
  jsr str_find
  ldy #0
  lda (gp),y
  rts

; 오른쪽 끝 A 에 맞춰 조각(nt = 번호) 쓰기
put_str_right:
  sta ttmp
  lda nt
  ldx nt+1
  jsr str_cols
  sta tmp
  lda ttmp
  sec
  sbc tmp
  sta tcol
  lda nt
  ldx nt+1
  jmp put_str

; 지금 고른 구역의 짧은 이름 조각 번호 → nt
cur_short:
  ldx rg_pi
  ldy rg_ai
  jsr area_ptr
  ldy #6
  lda (gq),y
  sta nt
  iny
  lda (gq),y
  sta nt+1
  rts

; ---------------------------------------------------------------------
; 200: 「週間予報　」 뒤에 짧은 이름 (노랑)
rg_on_200:
  lda rg_ok
  bne :+
  rts
: lda #6
  jsr set_color
  jsr rg_prep
  jsr cur_short
  lda #11
  sta tcol
  lda #4
  sta trow
  lda nt
  ldx nt+1
  jsr put_str
  jmp map_rom_cur

; 800: 오른쪽 값들 (하늘) — Wi-Fi SSID, 대기까지 시간, 지역 짧은 이름
rg_on_800:
  lda #5
  jsr set_color
  ; Wi-Fi (10행): SSID 를 30열 끝에 맞춤
  lda #<asc800
  sta z:asct
  lda #>asc800
  sta z:asct+1
  lda #10
  sta trow
  lda ssid_len
  bne :+
  lda #29
  sta tcol
  lda #'-'
  jsr put_ascii
  jmp @idle
: lda #30
  sec
  sbc ssid_len
  sta tcol
  lda #0
  sta pcnt
: ldx pcnt
  lda ssid,x
  jsr put_ascii
  inc pcnt
  lda pcnt
  cmp ssid_len
  bne :-
@idle:
  ; 대기까지 시간 (16행): 값 칸 26~29열
  FAR vc_reset
  lda #26
  sta tcol
  lda #16
  sta trow
  lda #4
  FAR vc_rsv
  FAR vc_begin
  jsr rg_idle_val
  FAR vc_end_now
  jmp rg_800b
; 「2分」 / 「OFF」 (하늘, 30열 끝)
rg_idle_val:
  lda #5
  jsr set_color
  ldx #0
  ldy idle_i
  lda idle_mins,y
  bne :+
  lda #56                  ; O
  jsr tb_put
  lda #57                  ; F
  jsr tb_put
  lda #57
  jsr tb_put
  jmp :++
: clc
  jsr tb_num
  lda #G_FUN
  jsr tb_put
: jsr tb_end
  lda #30
  jmp put_tbuf_right
rg_800b:
  lda #5
  jsr set_color
  lda rg_ok
  bne :+
  rts
: lda #5
  jsr set_color
  jsr rg_prep
  jsr cur_short
  lda #8
  sta trow
  lda #30
  jsr put_str_right
  jmp map_rom_cur

; 900: 지역 이름(都道府県　구역), 가운데. 줄 = trow (부르는 쪽이). 없으면 C = 1
rg_on_900:
  lda rg_ok
  bne :+
  sec
  rts
: lda #6
  jsr set_color
  jsr rg_prep
  ldx rg_pi
  jsr pref_ptr
  ldy #0
  lda (gp),y
  sta nr                   ; 都道府県 조각
  iny
  lda (gp),y
  sta nr+1
  ldx rg_pi
  ldy rg_ai
  jsr area_ptr
  ldy #4
  lda (gq),y
  sta nt                   ; 구역 이름 조각
  iny
  lda (gq),y
  sta nt+1
  ; 같은 조각이면 하나만
  lda nt
  cmp nr
  bne :+
  lda nt+1
  cmp nr+1
  bne :+
  lda #0
  sta pcnt                 ; 구역 이름 쓰지 않음
  lda nr
  ldx nr+1
  jsr str_cols
  jmp @w
: lda #1
  sta pcnt
  lda nr
  ldx nr+1
  jsr str_cols
  sta ttmp
  lda nt
  ldx nt+1
  jsr str_cols
  clc
  adc ttmp
  adc #2                   ; 「　」
@w:
  lsr
  sta tmp
  lda #16
  sec
  sbc tmp
  sta tcol
  lda nr
  ldx nr+1
  jsr put_str
  lda pcnt
  beq :+
  inc tcol
  inc tcol
  lda nt
  ldx nt+1
  jsr put_str
: jsr map_rom_cur
  clc
  rts

; ---------------------------------------------------------------------
; 821 / 823 목록 그리기 (load_page 안)
dl_overlay:
  lda #0
  sta nlinks
  lda rg_ok
  bne :+
  rts
: jsr rg_prep
  lda pidx
  cmp #RL_IDX
  beq :+
  ; 823: 제목 줄 都道府県 이름(노랑) 「地域　東京都」
  lda #6
  jsr set_color
  ldx dl_pref
  jsr pref_ptr
  ldy #0
  lda (gp),y
  pha
  iny
  lda (gp),y
  tax
  pla
  ldy #7
  sty tcol
  ldy #4
  sty trow
  jsr put_str
  ldx dl_pref
  jsr pref_ptr
  ldy #2
  lda (gp),y
  jmp :++
: lda RBASE+16
: sta dl_n
  ; 화면 안 항목 수
  lda dl_n
  sec
  sbc dl_top
  cmp #9
  bcc :+
  lda #8
: sta nlinks
  lda dl_idx
  sec
  sbc dl_top
  sta sel
  lda #0
  sta pcnt
@row:
  lda pcnt
  cmp nlinks
  bne :+
  jmp @marks
: clc
  adc dl_top
  sta pbase                ; 항목 번호
  lda pcnt
  asl
  clc
  adc #6
  sta trow
  lda #7
  jsr set_color
  lda #4
  sta tcol
  lda pidx
  cmp #RL_IDX
  bne @area
  ; 都道府県 이름
  ldx pbase
  jsr pref_ptr
  ldy #0
  lda (gp),y
  pha
  iny
  lda (gp),y
  tax
  pla
  jsr put_str
  ; 지금 고른 곳이 이 都道府県이면 오른쪽에 짧은 이름(하늘)
  lda pbase
  cmp rg_pi
  bne @next
  lda #5
  jsr set_color
  jsr cur_short
  lda #30
  jsr put_str_right
  jmp @next
@area:
  ldx dl_pref
  ldy pbase
  jsr area_ptr
  ldy #4
  lda (gq),y
  pha
  iny
  lda (gq),y
  tax
  pla
  jsr put_str
  ; 고른 구역이면 ●
  lda dl_pref
  cmp rg_pi
  bne @next
  lda pbase
  cmp rg_ai
  bne @next
  lda #5
  jsr set_color
  ldx #0
  lda #G_DOT_MARK
  jsr tb_put
  jsr tb_end
  lda #30
  jsr put_tbuf_right
@next:
  inc pcnt
  jmp @row
@marks:
  lda #5
  jsr set_color
  lda dl_top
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
: lda dl_top
  clc
  adc #8
  cmp dl_n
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
: jmp map_rom_cur

; 821 에 들어갈 때: 지금 고른 都道府県에 커서
dl_on_go:
  jsr gl_on_go
  lda pidx
  cmp #RL_IDX
  bne @no
  lda rg_pi
  sta dl_idx
  jmp dl_fix_top
@no:
  rts

; dl_idx 가 보이게 dl_top 맞추기(쪽 단위)
dl_fix_top:                ; 한 쪽(8줄)씩: dl_top = dl_idx 를 8 로 내림 (줄마다 다시 그리면 깜빡여서)
  lda dl_idx
  and #$F8
  sta dl_top
  rts

; 821 / 823 버튼
dl_input:
  lda padnew
  and #BTN_UP
  beq @dn
  lda dl_n
  beq @dn
  lda dl_idx
  bne :+
  lda dl_n
: sec
  sbc #1
  sta dl_idx
  jmp dl_moved
@dn:
  lda padnew
  and #BTN_DOWN
  beq @a
  lda dl_n
  beq @a
  ldx dl_idx
  inx
  cpx dl_n
  bcc :+
  ldx #0
: stx dl_idx
  jmp dl_moved
@a:
  lda padnew
  and #BTN_A
  jeq @b
  lda dl_n
  jeq @b
  lda pidx
  cmp #RL_IDX
  bne @pick
  ; 都道府県 → 823
  lda dl_idx
  sta dl_pref
  lda #0
  sta dl_top
  sta dl_idx
  lda dl_pref
  cmp rg_pi
  bne :+
  lda rg_ai
  sta dl_idx
: jsr dl_fix_top
  ldx #AL_IDX
  jmp dl_go
@pick:
  ; 구역 고르기
  lda dl_pref
  sta rg_pi
  lda dl_idx
  sta rg_ai
  jsr rg_prep
  ldx rg_pi
  ldy rg_ai
  jsr area_ptr
  ldy #3
: lda (gq),y
  sta rg_code,y
  dey
  bpl :-
  jsr map_rom_cur
  FAR rg_make_name
  FAR rg_save
  lda #0                   ; 날씨 다시 받기
  sta wx_ok
  sta wx_crc
  lda #1
  sta sync_req
  ldx pidx
  jmp dl_go
@b:
  lda padnew
  and #BTN_B
  beq @sel
  lda pidx
  cmp #AL_IDX
  bne :+
  lda dl_pref
  sta dl_idx
  lda #0
  sta dl_top
  jsr dl_fix_top
  ldx #RL_IDX
  jmp dl_go
: ldx pidx
  stx menu_from            ; 돌아간 페이지에서 이 페이지 줄에 커서
  lda t_parent,x
  tax
  lda #0
  sta sel
  jmp dl_go
@sel:                      ; SELECT 는 대기화면(idle_tick)
  rts

dl_moved:
  lda dl_top
  pha
  jsr dl_fix_top
  pla
  cmp dl_top
  bne :+
  lda dl_idx
  sec
  sbc dl_top
  sta sel
  jmp cursor_moved
: ldx pidx
dl_go:
  stx pidx
  lda #0
  sta sel
  jsr reset_act
  jmp load_page

; 설정 저장(ESP 파일 22)
.segment "MODN"
rg_save:
  lda #SET_FID
  jsr file_open
  lda #C_FILE_SET_CUR
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  lda #C_FILE_WRITE
  sta TXBUF+1
  ldx #0
: lda rg_code,x
  sta TXBUF+2,x
  inx
  cpx #4
  bne :-
  lda idle_i
  sta TXBUF+6
  lda al_on
  sta TXBUF+7
  lda al_h
  sta TXBUF+8
  lda al_m
  sta TXBUF+9
  lda al_jiho
  sta TXBUF+10
  ldx #13
: lda gb,x
  sta TXBUF+11,x
  dex
  bpl :-
  lda #0                   ; 예전 伝言板 자리(23~39바이트)는 0
  ldx #16
: sta TXBUF+25,x
  dex
  bpl :-
  lda al_snd
  sta TXBUF+42
  ldx #7
: lda bm_lo,x
  sta TXBUF+43,x
  dex
  bpl :-
  lda oy_on
  sta TXBUF+51
  lda oy_h
  sta TXBUF+52
  lda oy_m
  sta TXBUF+53
  ldx #13                  ; ごみ この日だけ
: lda go_m,x
  sta TXBUF+54,x
  lda go_d,x
  sta TXBUF+68,x
  lda go_t,x
  sta TXBUF+82,x
  dex
  bpl :-
.if TRAFFIC
  ldx #5                   ; 交通 고른 노선
: lda tr_sel,x
  sta TXBUF+96,x
  dex
  bpl :-
.endif
  ldx #96+TRAFFIC*6
  jsr tx_send
  jmp file_close

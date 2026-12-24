; =====================================================================
;  페이지 번호 입력 (목업 entryKey 와 같음) + 2P 버튼 (MODX)
;   1P START 또는 2P 십자로 시작. ↑↓ 숫자, ←→ 자리, A(START) 이동, B 그만
;   머리줄 「P」 뒤 1~3열에 숫자(정하지 않은 자리 「-」, 지금 자리는 깜빡임). NMI 가 ent_nt 를 씀
;   2P (입력 중이 아닐 때): 십자 = 북마크(840), A = 곡 재생/정지, B = 지금 받기
;   FC 2P 의 마이크($4016 bit 2)는 아직 안 씀
; =====================================================================

.segment "BSS"
ent_on:   .res 1
ent_d:    .res 3           ; $FF = 아직
ent_i:    .res 1
ent_k:    .res 1
ent_nt:   .res 10          ; 0~4열 「P」 숫자 3 빈칸 — 위 5 + 아래 5 (뱅크 3 UI 타일)

.segment "MODX"
h100_lo:  .byte <0, <100, <200, <300, <400, <500, <600, <700, <800, <900
h100_hi:  .byte >0, >100, >200, >300, >400, >500, >600, >700, >800, >900

; handle_input 맨 앞(키보드·알람 화면 밖). C = 1 이면 처리함
ent_input:
  lda ent_on
  bne @on
  lda ent_vis              ; 그만둔 뒤 몇 프레임만 원래 번호를 더 씀
  beq :+
  cmp #1
  beq :+
  dec ent_vis
: lda padnew
  and #BTN_START
  beq :+
  jsr ent_begin
  sec
  rts
: lda padnew2
  bne :+
  clc
  rts
: ldx #0                   ; 2P 십자: 북마크 ↑↓←→ = 0~3
  lsr
  bcs @bm3
  lsr
  bcs @bm2
  lsr
  bcs @bm1
  lsr
  bcs @bm0
  lda padnew2
  and #BTN_B
  beq :+
  lda #1                   ; 2P B: 지금 받기
  jsr do_sync
  sec
  rts
: lda padnew2
  and #BTN_A
  beq @x
  lda pidx                 ; 2P A: 곡 재생/정지 (660 에서는 화면도)
  cmp #MUS_IDX
  bne :+
  FAR mus_toggle
  sec
  rts
: lda mus_on
  beq :+
  jsr mus_stop
  sec
  rts
: lda #0
  jsr mus_play
@x:
  sec
  rts
@bm3:
  inx
@bm2:
  inx
@bm1:
  inx
@bm0:
  lda bm_lo,x
  sta tmp
  lda bm_hi,x
  sta tmp+1
  ora tmp
  beq @x                   ; なし
  jmp num_go
@on:
  lda padnew
  ora padnew2
  bne :+
  jsr ent_draw             ; 깜빡임
  sec
  rts
: jmp ent_key

ent_begin:
  lda #1
  sta ent_on
  sta ent_vis
  lda #$FF
  sta ent_d
  sta ent_d+1
  sta ent_d+2
  lda #0
  sta ent_i
  lda #3                   ; 0~4열 확장 속성 = 뱅크 3, 팔레트 0 (날짜·시각 글자와 같음)
  ldx #4
: sta EXT+64,x
  sta EXT+96,x
  dex
  bpl :-
  jmp ent_draw

; A = 눌린 버튼
ent_key:
  sta ent_k
  ldx ent_i
  and #BTN_UP
  beq :++
  lda ent_d,x
  cmp #9
  bcc :+
  lda #$FF                 ; - 또는 9 → 0
: clc
  adc #1
  sta ent_d,x
: lda ent_k
  and #BTN_DOWN
  beq :+++
  lda ent_d,x
  cmp #10
  bcc :+
  lda #10                  ; - → 9
: sec
  sbc #1
  bpl :+
  lda #9
: sta ent_d,x
: lda ent_k
  and #BTN_LEFT
  beq :+
  cpx #0
  beq :+
  dec ent_i
: lda ent_k
  and #BTN_RIGHT
  beq :+
  cpx #2
  beq :+
  inc ent_i
: lda ent_k
  and #BTN_B
  beq :+
  jsr ent_end
  sec
  rts
: lda ent_k
  and #(BTN_A|BTN_START)
  beq @d
  lda ent_d                ; 세 자리가 다 정해졌으면 이동
  ora ent_d+1
  ora ent_d+2
  bmi @d
  jmp ent_go
@d:
  jsr ent_draw
  sec
  rts

ent_go:
  ldx ent_d
  lda ent_d+1              ; ×10
  asl
  sta ttmp
  asl
  asl
  clc
  adc ttmp
  adc ent_d+2
  clc
  adc h100_lo,x
  sta tmp
  lda h100_hi,x
  adc #0
  sta tmp+1
  jsr ent_end
; tmp = 페이지 번호로 이동(없는 번호면 아무것도 안 함). C = 1
num_go:
  lda tmp+1                ; 900 = 대기화면
  cmp #>900
  bne :+
  lda tmp
  cmp #<900
  bne :+
  jsr enter_900
  sec
  rts
: ldx #0
@f:
  lda t_no_lo,x
  cmp tmp
  bne @n
  lda t_no_hi,x
  cmp tmp+1
  bne @n
  stx pidx                 ; handle_input @go 와 같음
  lda #0
  sta sel
  jsr reset_act
  FAR dl_on_go
  FAR ft_on_go
  FAR wn_on_go
  jsr load_page
  sec
  rts
@n:
  inx
  cpx #NPAGES
  bne @f
  sec                      ; 없는 번호: 그만두기만
  rts

; 그만두기: 지금 페이지 번호로 되돌려 몇 프레임 씀
ent_end:
  lda #0
  sta ent_on
  lda #4
  sta ent_vis
  ldx pidx
  lda t_no_lo,x
  sta ttmp
  lda t_no_hi,x
  ldx #0
@h:                        ; 백의 자리
  pha
  lda ttmp
  sec
  sbc #100
  tay
  pla
  sbc #0
  bcc @h2
  sty ttmp
  inx
  bne @h
@h2:
  stx ent_d
  lda ttmp
  ldx #0
: cmp #10
  bcc :+
  sbc #10
  inx
  bne :-
: stx ent_d+1
  sta ent_d+2
  lda #$FF
  sta ent_i                ; 깜빡임 없음
  ; (ent_draw 로 이어짐)

ent_draw:
  lda #UI_DASH+2           ; 「P」
  sta ent_nt
  lda #UI_DASH+3
  sta ent_nt+5
  lda #24                  ; 4열은 빈칸
  sta ent_nt+4
  lda #25
  sta ent_nt+9
  ldx #0
@l:
  lda ent_d,x
  cpx ent_i
  bne :+
  lda nmi_count
  and #32
  beq :+
  lda #12                  ; 빈칸(깜빡임)
  bne @t
: lda ent_d,x
  cmp #$FF
  bne @t
  lda #UI_DASH/2           ; 「-」
@t:
  asl
  sta ent_nt+1,x
  clc
  adc #1
  sta ent_nt+6,x
  inx
  cpx #3
  bne @l
  rts

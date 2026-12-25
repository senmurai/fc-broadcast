; =====================================================================
;  값 칸 (12/25): 값을 바꿀 때 페이지 전체를 다시 그리지 않음 (깜빡임 없음)
;   - 페이지 그릴 때(화면 꺼짐) vc_rsv 로 값 자리마다 전용 타일을 깔고, 내용을 그려 바로 올림
;   - 값이 바뀌면 vc_begin → (보통 그리기 코드: put_col 이 vcbuf 로) → vc_end. NMI 가 2열씩 올림
;   - 510·750·751·800·840 에서 씀. 저장은 sv_due(2초 뒤, main)
; =====================================================================

.segment "BSS"
VS_MAX = 10
vs_lo:    .res VS_MAX
vs_hi:    .res VS_MAX
vs_c0:    .res VS_MAX
vs_row:   .res VS_MAX
vs_n:     .res VS_MAX
vs_cnt:   .res 1
vs_k:     .res 1

.segment "MODX"
; 페이지 그리기 시작
vc_reset:
  lda #0
  sta vs_cnt
  rts

; 칸 깔기: tcol = 첫 열, trow = 줄(위), A = 열 수 → X = 칸 번호 (tcol·trow 그대로)
vc_rsv:
  ldx vs_cnt
  sta vs_n,x
  sta vs_k
  lda tcol
  sta vs_c0,x
  lda trow
  sta vs_row,x
  lda dyn
  sta vs_lo,x
  lda dyn+1
  sta vs_hi,x
  inc vs_cnt
  txa
  pha
@c:
  jsr nt_put               ; 위
  jsr @inc
  inc trow
  jsr nt_put               ; 아래
  jsr @inc
  dec trow
  inc tcol
  dec vs_k
  bne @c
  pla
  tax
  lda vs_c0,x
  sta tcol
  rts
@inc:
  inc dyn
  bne :+
  inc dyn+1
: rts

; 칸 X 에 그리기 시작: vcbuf 비우고 값 칸 모드. tcol = 첫 열, trow = 줄
vc_begin:
: lda kq_n                 ; 앞의 칸을 NMI 가 다 올릴 때까지(화면이 켜져 있을 때만 남아 있음)
  beq :+
  txa
  pha
  jsr wait_nmi
  pla
  tax
  jmp :-
: lda vs_lo,x
  sta vc_base
  lda vs_hi,x
  sta vc_base+1
  lda vs_c0,x
  sta vc_c0
  sta tcol
  lda vs_row,x
  sta trow
  lda vs_n,x
  sta vc_n
  ; vcbuf 를 열 수 × 32 바이트만큼 0
  lda #<vcbuf
  sta vcp
  lda #>vcbuf
  sta vcp+1
  ldx vc_n
@z:
  lda #0
  ldy #31
: sta (vcp),y
  dey
  bpl :-
  clc
  lda vcp
  adc #32
  sta vcp
  bcc :+
  inc vcp+1
: dex
  bne @z
  lda #$80
  sta vc_cap
  rts

; 그리기 끝: NMI 가 올리게
vc_end:
  jsr vc_q
  lda vc_n
  sta kq_n
  rts

; 그리기 끝: 지금 바로 올림(화면이 꺼져 있을 때 = 페이지 그리는 중)
vc_end_now:
  jsr vc_q
  lda vc_n
  sta kq_n
: jsr kq_cols
  lda kq_n
  bne :-
  rts

vc_q:
  lda #0
  sta vc_cap
  sta kq_d0
  lda #<vcbuf
  sta kq_src
  lda #>vcbuf
  sta kq_src+1
  lda vc_base
  sta kq_base
  lda vc_base+1
  sta kq_base+1
  rts

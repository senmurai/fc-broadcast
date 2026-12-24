; =====================================================================
;  850 受信状況  (main.s 에서 .include)
;   Wi-Fi SSID, 연결, 마지막 받은 시각(天気·交通·地震·放送局)과 결과, ESP 저장 공간
;   SSID·저장 공간은 받기(net_sync) 때 물어 두고, 화면은 그 값으로 그린다.
;   ASCII 글꼴은 gen_assets 가 850 페이지 뱅크에 넣는다.
; =====================================================================

C_WIFI_GET_SSID = 10
C_FILE_GET_FS_INFO = 51
R_SSID = 5
R_FILE_FS_INFO = 25
RX_WX = 0
RX_QK = 1
RX_BC = 2

.segment "ZEROPAGE"
asct:     .res 2

.segment "BSS"
ssid_len: .res 1
fs_used:  .res 2           ; KB
fs_total: .res 2
rx_h:     .res 3
rx_m:     .res 3
rx_st:    .res 3           ; 0 아직, 1 OK, 2 NG

.segment "WRAM"
ssid:     .res 32

.segment "CODE"
.segment "MODP"
st_rows:  .byte 13, 17, 19             ; 天気·地震·放送局 줄 (交通 15 은 「-」)

; 받기 결과 기록: X = 항목, C = 0 성공 / 1 실패
.segment "MODN"
rx_mark:
  bcs @ng
  lda hour
  sta rx_h,x
  lda min
  sta rx_m,x
  lda #1
  sta rx_st,x
  rts
@ng:
  lda #2
  sta rx_st,x
  rts

; SSID·저장 공간 묻기(실패해도 그냥)
st_query:
  lda #0
  sta ssid_len
  lda #C_WIFI_GET_SSID
  jsr tx_cmd1
  bcs @fs
  lda #<60
  ldx #>60
  jsr set_tmo
  lda #R_SSID
  jsr rx_wait
  bcs @fs
  lda RXBUF
  cmp #2
  bcc @ack
  lda RXBUF+2
  cmp #33
  bcs @ack
  sta ssid_len
  tax
  beq @ack
: lda RXBUF+2,x
  sta ssid-1,x
  dex
  bne :-
@ack:
  jsr rx_ack
@fs:
  lda #C_FILE_GET_FS_INFO
  sta TXBUF+1
  lda #0
  sta TXBUF+2
  ldx #3
  jsr tx_send
  bcs @end
  lda #<60
  ldx #>60
  jsr set_tmo
  lda #R_FILE_FS_INFO
  jsr rx_wait
  bcs @end
  lda RXBUF
  cmp #18
  bcc @ack2
  ; KB = 바이트 >> 10. 아래 4바이트(큰 끝) 중 [6][7][8] = >>8, 다시 >>2
  lda RXBUF+6
  sta nt+2
  lda RXBUF+7
  sta nt+1
  lda RXBUF+8
  sta nt
  jsr shr2
  lda nt
  sta fs_total
  lda nt+1
  sta fs_total+1
  lda RXBUF+14
  sta nt+2
  lda RXBUF+15
  sta nt+1
  lda RXBUF+16
  sta nt
  jsr shr2
  sec
  lda fs_total
  sbc nt
  sta fs_used
  lda fs_total+1
  sbc nt+1
  sta fs_used+1
@ack2:
  jsr rx_ack
@end:
  rts
shr2:
  lsr nt+2
  ror nt+1
  ror nt
  lsr nt+2
  ror nt+1
  ror nt
  rts

; ---------------------------------------------------------------------
; ASCII 한 글자(A) 쓰기
.segment "MODP"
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

; 0~99 두 자리
put_asc2:
  ldy #'0'
: cmp #10
  bcc :+
  sbc #10
  iny
  bne :-
: pha
  tya
  jsr put_ascii
  pla
  ora #'0'
  jmp put_ascii

; 16비트 nt 를 앞 0 없이
pow_lo: .byte <10000, <1000, <100, <10
pow_hi: .byte >10000, >1000, >100, >10
put_asc16:
  lda #0
  sta pcnt                 ; 숫자를 쓰기 시작했는지
  ldx #0
@d:
  ldy #'0'
@s:
  lda nt
  sec
  sbc pow_lo,x
  sta tmp
  lda nt+1
  sbc pow_hi,x
  bcc @n
  sta nt+1
  lda tmp
  sta nt
  iny
  jmp @s
@n:
  cpy #'0'
  bne :+
  lda pcnt
  beq @skip
: lda #1
  sta pcnt
  txa
  pha
  tya
  jsr put_ascii
  pla
  tax
@skip:
  inx
  cpx #4
  bne @d
  lda nt
  ora #'0'
  jmp put_ascii

; 문자열(A/X = 주소, 0 으로 끝) ASCII 로 (pp = 문자열, pw = 위치)
put_astr:
  sta pp
  stx pp+1
  lda #0
  sta pw
: ldy pw
  lda (pp),y
  beq :+
  jsr put_ascii
  inc pw
  bne :-
: rts

s_ok:   .byte "OK",0
s_ng:   .byte "NG",0
s_none: .byte "--:--",0
s_kb:   .byte "KB",0

; load_page 안(850 의 ROM 뱅크가 $8000)
st_overlay:
  lda #<asc850
  sta asct
  lda #>asc850
  sta asct+1
  ; Wi-Fi SSID (흰)
  lda #7
  jsr set_color
  lda #8
  sta tcol
  lda #6
  sta trow
  ldx #0
  lda ssid_len
  bne :+
  lda #'-'
  jsr put_ascii
  jmp @sig
: stx pcnt
: ldx pcnt
  lda ssid,x
  jsr put_ascii
  inc pcnt
  lda pcnt
  cmp ssid_len
  bne :-
@sig:
  ; 연결: OK(초록) / NG(빨강)
  lda #12
  sta tcol
  lda #8
  sta trow
  lda sig
  cmp #1
  beq :+
  lda #4
  jsr set_color
  lda #<s_ok
  ldx #>s_ok
  jsr put_astr
  jmp @rx
: lda #2
  jsr set_color
  lda #<s_ng
  ldx #>s_ng
  jsr put_astr
@rx:
  ; 마지막 받은 시각
  ldx #0
@row:
  stx pbase
  lda st_rows,x
  sta trow
  lda #14
  sta tcol
  lda #5
  jsr set_color
  ldx pbase
  lda rx_st,x
  bne :+
  lda #<s_none
  ldx #>s_none
  jsr put_astr
  jmp @res
: ldx pbase
  lda rx_h,x
  jsr put_asc2
  lda #':'
  jsr put_ascii
  ldx pbase
  lda rx_m,x
  jsr put_asc2
@res:
  lda #22
  sta tcol
  ldx pbase
  lda rx_st,x
  beq @next
  cmp #1
  bne :+
  lda #4
  jsr set_color
  lda #<s_ok
  ldx #>s_ok
  jsr put_astr
  jmp @next
: lda #2
  jsr set_color
  lda #<s_ng
  ldx #>s_ng
  jsr put_astr
@next:
  ldx pbase
  inx
  cpx #3
  bne @row
  ; 交通: 아직 없음
  lda #7
  jsr set_color
  lda #15
  sta trow
  lda #14
  sta tcol
  lda #<s_none
  ldx #>s_none
  jsr put_astr
  ; 저장 공간 「132KB/1024KB」 (초록)
  lda fs_total
  ora fs_total+1
  beq @end
  lda #4
  jsr set_color
  lda #24
  sta trow
  lda #11
  sta tcol
  lda fs_used
  sta nt
  lda fs_used+1
  sta nt+1
  jsr put_asc16
  lda #<s_kb
  ldx #>s_kb
  jsr put_astr
  lda #'/'
  jsr put_ascii
  lda fs_total
  sta nt
  lda fs_total+1
  sta nt+1
  jsr put_asc16
  lda #<s_kb
  ldx #>s_kb
  jsr put_astr
@end:
  rts
